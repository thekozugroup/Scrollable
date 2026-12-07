use super::Store;
use anyhow::{ensure, Context, Result};
use rusqlite::{Connection, OpenFlags};
use serde_json::{json, Value};
use std::{fs, path::Path};

impl Store {
    /// Creates a restorable vault in a new directory within an existing parent.
    pub(super) fn backup(&self, path: &str) -> Result<Value> {
        let _lock = self.capture_file_lock(false)?;
        let path = Path::new(path);
        let name = path
            .file_name()
            .context("backup directory name is required")?;
        let parent = path
            .parent()
            .filter(|path| !path.as_os_str().is_empty())
            .unwrap_or_else(|| Path::new("."))
            .canonicalize()?;
        let destination = parent.join(name);
        ensure!(
            !parent.starts_with(self.files.parent().unwrap()),
            "backup must be outside the source vault"
        );
        ensure!(!destination.exists(), "backup destination already exists");

        let stage = tempfile::Builder::new()
            .prefix(".scrollable-backup-")
            .tempdir_in(&parent)?;
        let database = stage.path().join("scrollable.sqlite3");
        let database_path = database.to_str().context("backup path must be UTF-8")?;
        self.db.execute("VACUUM INTO ?", [database_path])?;
        fs::File::open(&database)?.sync_all()?;

        let files = stage.path().join("files");
        fs::create_dir(&files)?;
        let snapshot = Connection::open_with_flags(&database, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
        let count = {
            let mut statement =
                snapshot.prepare("SELECT file FROM captures WHERE file IS NOT NULL UNION SELECT file FROM capture_attachments")?;
            let names = statement.query_map([], |row| row.get::<_, String>(0))?;
            let mut count = 0;
            for name in names {
                let name = name?;
                ensure!(
                    Path::new(&name)
                        .file_name()
                        .is_some_and(|part| part == name.as_str()),
                    "invalid managed attachment name"
                );
                // Published attachments are immutable and remain available after replacement.
                let target = files.join(&name);
                fs::copy(self.files.join(&name), &target)
                    .with_context(|| format!("copy managed attachment {name}"))?;
                fs::File::open(target)?.sync_all()?;
                count += 1;
            }
            count
        };
        drop(snapshot);
        fs::File::open(&files)?.sync_all()?;
        fs::File::open(stage.path())?.sync_all()?;

        // Reserve a new directory first so an existing destination is never replaced.
        fs::create_dir(&destination)?;
        if let Err(error) = fs::rename(stage.path(), &destination) {
            let _ = fs::remove_dir(&destination);
            return Err(error.into());
        }
        fs::File::open(&parent)?.sync_all()?;
        Ok(json!({"path": destination, "attachments": count}))
    }
}
