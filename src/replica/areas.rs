//! Immutable Area lifetimes. Deleted IDs are never revived.
use super::*;
use rusqlite::Connection;

#[derive(Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
struct Area {
    id: String,
    name: String,
    deleted: bool,
}

pub(super) fn sync(db: &Connection, root: &Path, counts: &mut Counts) -> Result<()> {
    let folder = directory(root, "areas-v1")?;
    let before = inventory(&[&folder])?;
    let cached: bool = db.query_row("SELECT EXISTS(SELECT 1 FROM area_replica_inventory i JOIN space_replica_control c ON c.singleton=1 WHERE i.folder=? AND i.fingerprint=? AND i.revision=c.revision)", params![folder.to_string_lossy(),before], |r| r.get(0))?;
    if cached {
        return Ok(());
    }
    let mut merged = BTreeMap::<String, Area>::new();
    let mut invalid_ids = HashSet::new();
    for entry in fs::read_dir(&folder)? {
        let entry = entry?;
        if entry.file_name().as_encoded_bytes().starts_with(b".") {
            continue;
        }
        let result = (|| -> Result<Area> {
            let name = entry.file_name();
            let hash = name
                .to_str()
                .and_then(|s| s.strip_suffix(".json"))
                .filter(|s| is_hash(s))
                .context("invalid Area filename")?;
            let mut bytes = Vec::new();
            regular_file(&entry.path())?
                .take(128 * 1024 + 1)
                .read_to_end(&mut bytes)?;
            ensure!(
                bytes.len() <= 128 * 1024 && digest(&bytes) == hash,
                "invalid Area bytes"
            );
            let record: Area = serde_json::from_slice(&bytes)?;
            ensure!(
                spaces::valid_id(&record.id)
                    && !record.name.is_empty()
                    && record.name.trim() == record.name
                    && record.name.len() <= 16384
                    && !record.name.contains('\0'),
                "invalid Area record"
            );
            Ok(record)
        })();
        match result {
            Ok(record) => match merged.get_mut(&record.id) {
                Some(old) if old.name != record.name => {
                    counts.invalid += 1;
                    invalid_ids.insert(record.id.clone());
                }
                Some(old) => old.deleted |= record.deleted,
                None => {
                    merged.insert(record.id.clone(), record);
                }
            },
            Err(_) => counts.invalid += 1,
        }
    }
    for id in &invalid_ids {
        merged.remove(id);
    }
    let tx = Transaction::new_unchecked(db, TransactionBehavior::Immediate)?;
    let local = {
        let mut q = tx.prepare("SELECT id,name,deleted FROM area_replica_lifetimes")?;
        let rows = q
            .query_map([], |r| {
                Ok(Area {
                    id: r.get(0)?,
                    name: r.get(1)?,
                    deleted: r.get(2)?,
                })
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        rows
    };
    for record in local {
        if invalid_ids.contains(&record.id) {
            continue;
        }
        if record.name.trim() != record.name
            || record.name.is_empty()
            || record.name.len() > 16384
            || record.name.contains('\0')
        {
            continue;
        }
        match merged.get_mut(&record.id) {
            Some(other) if other.name != record.name => {
                counts.invalid += 1;
                invalid_ids.insert(record.id.clone());
                continue;
            }
            Some(other) => other.deleted |= record.deleted,
            None => {
                merged.insert(record.id.clone(), record);
            }
        }
    }
    for id in &invalid_ids {
        merged.remove(id);
    }
    let mut changed = false;
    for record in merged.values() {
        let current: Option<(String, bool)> = tx
            .query_row(
                "SELECT name,deleted FROM area_replica_lifetimes WHERE id=?",
                [&record.id],
                |r| Ok((r.get(0)?, r.get(1)?)),
            )
            .optional()?;
        if current
            .as_ref()
            .is_none_or(|(name, deleted)| name != &record.name || *deleted != record.deleted)
        {
            tx.execute("INSERT INTO area_replica_lifetimes(id,name,deleted) VALUES(?,?,?) ON CONFLICT(id) DO UPDATE SET deleted=max(deleted,excluded.deleted)",params![record.id,record.name,record.deleted])?;
            changed = true;
            counts.areas_applied += 1;
        }
        let bytes = serde_json::to_vec(record)?;
        let hash = digest(&bytes);
        counts.areas_published += usize::from(publish_file(
            &folder.join(format!("{hash}.json")),
            &hash,
            &mut bytes.as_slice(),
        )?);
    }
    if changed {
        tx.execute(
            "UPDATE space_replica_control SET revision=revision+1 WHERE singleton=1",
            [],
        )?;
    }
    tx.execute(
        "UPDATE space_replica_control SET applying=1 WHERE singleton=1",
        [],
    )?;
    tx.execute("DELETE FROM areas WHERE NOT EXISTS (SELECT 1 FROM area_replica_lifetimes l WHERE l.name=areas.name AND l.deleted=0)",[])?;
    tx.execute("INSERT OR IGNORE INTO areas(name) SELECT DISTINCT name FROM area_replica_lifetimes WHERE deleted=0",[])?;
    tx.execute(
        "UPDATE space_replica_control SET applying=0 WHERE singleton=1",
        [],
    )?;
    if counts.invalid == 0 && before == inventory(&[&folder])? {
        tx.execute("INSERT INTO area_replica_inventory(folder,fingerprint,revision) SELECT ?,?,revision FROM space_replica_control WHERE singleton=1 ON CONFLICT(folder) DO UPDATE SET fingerprint=excluded.fingerprint,revision=excluded.revision", params![folder.to_string_lossy(),before])?;
    }
    tx.commit()?;
    Ok(())
}
