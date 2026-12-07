use super::*;
use crate::capture_deletion;

pub(super) fn receive(
    store: &Store,
    folder: &Path,
    counts: &mut Counts,
) -> Result<HashSet<String>> {
    let remote = RemoteDir::open(folder)?;
    let mut valid = HashSet::new();
    for name in remote.names()? {
        if name.as_encoded_bytes().starts_with(b".") {
            continue;
        }
        let result = (|| -> Result<String> {
            let hash = name
                .to_str()
                .and_then(|name| name.strip_suffix(".id"))
                .filter(|hash| is_hash(hash))
                .context("invalid capture deletion filename")?;
            let mut id = String::new();
            remote.file(&name)?.take(257).read_to_string(&mut id)?;
            ensure!(
                safe_id(&id) && digest(id.as_bytes()) == hash,
                "invalid capture deletion record"
            );
            Ok(id)
        })();
        match result {
            Ok(id) => {
                valid.insert(id);
            }
            Err(_) => counts.invalid += 1,
        }
    }
    if !valid.is_empty() {
        let tx = Transaction::new_unchecked(&store.db, TransactionBehavior::Immediate)?;
        let mut applied = 0;
        for id in &valid {
            if !capture_deletion::retired(&tx, id)? {
                capture_deletion::retire(&tx, id)?;
                applied += 1;
            }
        }
        if applied > 0 {
            Store::prune_empty_stacks(&tx)?;
        }
        check_guard()?;
        tx.commit()?;
        counts.deletions_applied += applied;
    }
    Ok(valid)
}

pub(super) fn publish(
    store: &Store,
    folder: &Path,
    known: &HashSet<String>,
    counts: &mut Counts,
) -> Result<()> {
    let mut query = store
        .db
        .prepare("SELECT id FROM capture_deletions ORDER BY id")?;
    let ids = query.query_map([], |row| row.get::<_, String>(0))?;
    for id in ids {
        let id = id?;
        if known.contains(&id) {
            continue;
        }
        let hash = digest(id.as_bytes());
        let path = folder.join(format!("{hash}.id"));
        counts.deletions_published += usize::from(publish_file(&path, &hash, &mut id.as_bytes())?);
    }
    Ok(())
}
