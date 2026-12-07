use super::*;
use serde_json::json;

pub(super) const RETENTION_SECONDS: i64 = 30 * 24 * 60 * 60;

pub(super) fn valid_id(id: &str) -> bool {
    !id.is_empty() && id.len() <= 256 && !id.chars().any(char::is_control)
}

pub(super) fn retired(db: &Connection, id: &str) -> Result<bool> {
    Ok(db.query_row(
        "SELECT EXISTS(SELECT 1 FROM capture_deletions WHERE id = ?)",
        [id],
        |row| row.get(0),
    )?)
}

pub(super) fn retire(tx: &Transaction<'_>, id: &str) -> Result<bool> {
    let inserted = tx.execute("INSERT OR IGNORE INTO capture_deletions VALUES (?)", [id])?;
    tx.execute(
        "INSERT OR IGNORE INTO deleted_capture_files
         SELECT file FROM captures WHERE id = ?1 AND file IS NOT NULL
         UNION SELECT a.file FROM capture_attachments a JOIN captures c ON c.seq = a.capture
         WHERE c.id = ?1",
        [id],
    )?;
    tx.execute("DELETE FROM archive_imports WHERE capture_id = ?", [id])?;
    tx.execute("DELETE FROM captures WHERE id = ?", [id])?;
    Ok(inserted != 0)
}

impl Store {
    pub(super) fn agent_trash(&self, args: &Map<String, Value>) -> Result<Value> {
        let id = required(args, "id")?;
        let trashed = args["trashed"].as_bool().context("trashed is required")?;
        let version = args
            .get("if_version")
            .map(|value| value.as_i64().context("if_version must be an integer"))
            .transpose()?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let mut capture = self.read(&tx, id)?;
        if let Some(expected) = version.filter(|expected| *expected != capture.version) {
            return Ok(
                json!({"conflict":{"id":id,"expectedVersion":expected,"currentVersion":capture.version}}),
            );
        }
        let outcome = if capture.trashed == trashed {
            "unchanged"
        } else {
            tx.execute(
                "UPDATE captures SET trashed = ? WHERE id = ?",
                params![trashed, id],
            )?;
            capture = self.read(&tx, id)?;
            if trashed {
                "trashed"
            } else {
                "restored"
            }
        };
        let deleted_at = capture
            .trash_expires_at
            .map(|time| time - RETENTION_SECONDS);
        let result = json!({"capture":capture,"outcome":outcome,"version":capture.version,
            "deleted_at":deleted_at});
        tx.commit()?;
        Ok(result)
    }

    // Backups and sync take this lock before reading a database and its immutable files.
    pub(super) fn capture_file_lock(&self, exclusive: bool) -> Result<File> {
        let lock = fs::OpenOptions::new()
            .read(true)
            .write(true)
            .create(true)
            .truncate(false)
            .open(self.files.parent().unwrap().join(".capture-files.lock"))?;
        if exclusive {
            lock.lock()?;
        } else {
            lock.lock_shared()?;
        }
        Ok(lock)
    }

    pub(super) fn delete_trashed(&self, args: &Map<String, Value>) -> Result<Value> {
        let ids = organization::capture_selection(args)?;
        let _lock = self.capture_file_lock(true)?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let mut deleted = 0;
        for id in ids {
            ensure!(valid_id(&id), "invalid capture ID");
            let trashed: Option<bool> = tx
                .query_row("SELECT trashed FROM captures WHERE id = ?", [&id], |row| {
                    row.get(0)
                })
                .optional()?;
            if trashed.is_none() && retired(&tx, &id)? {
                continue;
            }
            ensure!(trashed == Some(true), "capture {id} is no longer in Trash");
            deleted += usize::from(retire(&tx, &id)?);
        }
        if deleted != 0 {
            Self::prune_empty_stacks(&tx)?;
        }
        tx.commit()?;
        let cleanup_pending = self.clean_deleted_files().is_err();
        Ok(json!({"deleted":deleted,"cleanup_pending":cleanup_pending}))
    }

    /// Retire captures due for automatic Trash cleanup before serving vault data.
    pub fn expire_trash(&self) -> Result<()> {
        if !self.trash_expiry_due()? {
            return Ok(());
        }
        let _lock = self.capture_file_lock(true)?;
        self.expire_trash_locked()?;
        Ok(())
    }

    pub(super) fn trash_expiry_due(&self) -> Result<bool> {
        Ok(self.db.query_row(
            "SELECT EXISTS(SELECT 1 FROM captures WHERE trashed = 1 AND trash_expires_at <= unixepoch())",
            [],
            |row| row.get(0),
        )?)
    }

    pub(super) fn expire_trash_locked(&self) -> Result<(usize, bool)> {
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let ids = {
            let mut query = tx.prepare(
                "SELECT id FROM captures WHERE trashed = 1 AND trash_expires_at <= unixepoch()",
            )?;
            let rows = query.query_map([], |row| row.get::<_, String>(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        };
        for id in &ids {
            retire(&tx, id)?;
        }
        if !ids.is_empty() {
            Self::prune_empty_stacks(&tx)?;
        }
        tx.commit()?;
        Ok((
            ids.len(),
            !ids.is_empty() && self.clean_deleted_files().is_err(),
        ))
    }

    pub(super) fn retry_deleted_files(&self) -> Result<()> {
        let pending: bool = self.db.query_row(
            "SELECT EXISTS(SELECT 1 FROM deleted_capture_files)",
            [],
            |row| row.get(0),
        )?;
        if pending {
            let _lock = self.capture_file_lock(true)?;
            self.clean_deleted_files()?;
        }
        Ok(())
    }

    pub(super) fn clean_deleted_files(&self) -> Result<()> {
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let names = {
            let mut statement = tx.prepare(
                "SELECT name FROM deleted_capture_files d
                 WHERE NOT EXISTS (SELECT 1 FROM captures WHERE file = d.name)
                   AND NOT EXISTS (SELECT 1 FROM capture_attachments WHERE file = d.name)",
            )?;
            let rows = statement.query_map([], |row| row.get::<_, String>(0))?;
            rows.collect::<rusqlite::Result<Vec<_>>>()?
        };
        if names.is_empty() {
            return Ok(());
        }
        for name in &names {
            ensure!(
                Path::new(name)
                    .file_name()
                    .is_some_and(|part| part == name.as_str()),
                "invalid managed attachment name"
            );
            match fs::remove_file(self.files.join(name)) {
                Ok(()) => (),
                Err(error) if error.kind() == std::io::ErrorKind::NotFound => (),
                Err(error) => return Err(error.into()),
            }
            tx.execute("DELETE FROM deleted_capture_files WHERE name = ?", [name])?;
        }
        File::open(&self.files)?.sync_all()?;
        tx.commit()?;
        Ok(())
    }
}
