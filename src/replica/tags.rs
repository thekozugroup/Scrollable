//! Additive replication of explicit tag catalog entries.
use super::*;
use rusqlite::Connection;

const MAX_TAG_BYTES: usize = 500;

fn valid_tag(tag: &str) -> bool {
    !tag.is_empty()
        && tag.len() <= MAX_TAG_BYTES
        && tag.trim() == tag
        && !tag.chars().any(char::is_control)
}

pub(super) fn sync(db: &Connection, root: &Path, counts: &mut Counts) -> Result<()> {
    let folder = directory(root, "tags-v1")?;
    let remote = RemoteDir::open(&folder)?;
    let mut received = Vec::new();
    let mut occupied = HashSet::new();
    for name in remote.names()? {
        if name.as_encoded_bytes().starts_with(b".") {
            continue;
        }
        let result = (|| -> Result<String> {
            let hash = name
                .to_str()
                .and_then(|name| name.strip_suffix(".tag"))
                .filter(|hash| is_hash(hash))
                .context("invalid tag filename")?;
            // Preserve occupied addresses even when their contents fail validation.
            occupied.insert(hash.to_owned());
            let mut tag = String::new();
            remote
                .file(&name)?
                .take(MAX_TAG_BYTES as u64 + 1)
                .read_to_string(&mut tag)?;
            ensure!(
                valid_tag(&tag) && digest(tag.as_bytes()) == hash,
                "invalid tag record"
            );
            Ok(tag)
        })();
        match result {
            Ok(tag) => {
                received.push(tag);
            }
            Err(_) => counts.invalid += 1,
        }
    }

    let tx = Transaction::new_unchecked(db, TransactionBehavior::Immediate)?;
    {
        let mut query = tx.prepare("SELECT tag FROM tag_catalog ORDER BY tag")?;
        let tags = query.query_map([], |row| row.get::<_, String>(0))?;
        for tag in tags {
            let tag = tag?;
            if !valid_tag(&tag) {
                continue;
            }
            let hash = digest(tag.as_bytes());
            if occupied.contains(&hash) {
                continue;
            }
            counts.tags_published += usize::from(publish_file_with_read_limit(
                &folder.join(format!("{hash}.tag")),
                &hash,
                &mut tag.as_bytes(),
                MAX_TAG_BYTES as u64,
            )?);
        }
    }
    for tag in received {
        counts.tags_applied +=
            tx.execute("INSERT OR IGNORE INTO tag_catalog(tag) VALUES(?)", [tag])?;
    }
    check_guard()?;
    tx.commit()?;
    Ok(())
}
