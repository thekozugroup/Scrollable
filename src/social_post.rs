use super::*;
use serde::Deserialize;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::collections::HashSet;
use std::io::{Read, Write};

const MAX_ASSETS: usize = 32;
const MAX_BYTES: u64 = 256 * 1024 * 1024;

// Installed in the same transaction as the first social save. This private
// index is independent of the core schema migration sequence.
const SCHEMA: &str = "
    CREATE TABLE IF NOT EXISTS social_posts (
        id TEXT PRIMARY KEY,
        stack_id TEXT
    ) WITHOUT ROWID;
    CREATE TABLE IF NOT EXISTS social_post_assets (
        post_id TEXT NOT NULL REFERENCES social_posts(id) ON DELETE CASCADE,
        digest TEXT NOT NULL,
        capture_id TEXT NOT NULL UNIQUE REFERENCES captures(id) ON DELETE CASCADE,
        PRIMARY KEY(post_id, digest)
    ) WITHOUT ROWID;
";

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    source_url: String,
    handle: Option<String>,
    assets: Vec<Asset>,
    metadata: Option<Metadata>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Metadata {
    title: Option<String>,
    body: Option<String>,
    tags: Option<Vec<String>>,
    spaces: Option<Vec<String>>,
    triage: Option<String>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Asset {
    path: PathBuf,
    kind: String,
}

impl Store {
    pub(super) fn save_social_post(&self, args: &Map<String, Value>) -> Result<Value> {
        let request: Request = serde_json::from_value(Value::Object(args.clone()))?;
        let (post_id, source) = post_identity(&request.source_url)?;
        let handle = request.handle.as_deref().map(str::trim);
        if let Some(handle) = handle {
            ensure!(valid_handle(handle), "invalid social post handle");
        }
        ensure!(
            (1..=MAX_ASSETS).contains(&request.assets.len()),
            "social post requires 1–{MAX_ASSETS} assets"
        );

        // Take a bounded immutable snapshot before taking SQLite's writer lock.
        let mut remaining = MAX_BYTES;
        let mut staged = Vec::with_capacity(request.assets.len());
        let mut scratch: Option<(PathBuf, File)> = None;
        for asset in request.assets {
            ensure!(asset.path.is_absolute(), "asset path must be absolute");
            let name = attachments::display_name(None, &asset.path)?;
            let parent = asset
                .path
                .parent()
                .context("missing asset directory")?
                .canonicalize()?;
            let root = match &scratch {
                Some((root, dir)) => {
                    ensure!(
                        *root == parent,
                        "assets must share one private scratch directory"
                    );
                    dir
                }
                None => &scratch.insert((parent.clone(), open_scratch(&parent)?)).1,
            };
            let mut input = open_asset(
                root,
                asset.path.file_name().context("missing asset filename")?,
            )?;
            let metadata = input.metadata()?;
            ensure!(
                metadata.is_file() && metadata.len() > 0,
                "expected a nonempty regular file"
            );
            ensure!(metadata.len() <= remaining, "social post exceeds 256 MiB");
            let mut header = [0; 16];
            input
                .read_exact(&mut header)
                .context("asset header is incomplete")?;
            let suffix = media_suffix(&asset.kind, &header)?;
            let mut copy = tempfile::Builder::new()
                .prefix("social-")
                .suffix(suffix)
                .tempfile_in(&self.files)?;
            let mut digest = Sha256::new();
            let mut input = (&header[..]).chain(input).take(remaining + 1);
            let mut buffer = [0; 64 * 1024];
            let mut bytes = 0u64;
            loop {
                let count = input.read(&mut buffer)?;
                if count == 0 {
                    break;
                }
                bytes += count as u64;
                ensure!(bytes <= remaining, "social post exceeds 256 MiB");
                copy.write_all(&buffer[..count])?;
                digest.update(&buffer[..count]);
            }
            remaining -= bytes;
            if asset.kind == "image" {
                imagesize::size(copy.path()).context("image dimensions could not be read")?;
            }
            copy.as_file().sync_all()?;
            staged.push((format!("{:x}", digest.finalize()), asset.kind, name, copy));
        }
        File::open(&self.files)?.sync_all()?;

        let mut files = Vec::new();
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        tx.execute_batch(SCHEMA)?;
        tx.execute(
            "INSERT OR IGNORE INTO social_posts(id) VALUES (?)",
            [&post_id],
        )?;
        let previous_stack: Option<String> = tx.query_row(
            "SELECT stack_id FROM social_posts WHERE id=?",
            [&post_id],
            |row| row.get(0),
        )?;
        let mut stack_id = previous_stack
            .as_ref()
            .map(|id| {
                tx.query_row("SELECT id FROM library_stacks WHERE id=?", [id], |row| {
                    row.get::<_, String>(0)
                })
                .optional()
            })
            .transpose()?
            .flatten();
        let mut ids = Vec::new();
        let mut added = Vec::new();
        let mut seen = HashSet::new();
        for (digest, kind, name, file) in staged {
            if !seen.insert(digest.clone()) {
                continue;
            }
            if let Some(id) = tx
                .query_row(
                    "SELECT capture_id FROM social_post_assets WHERE post_id=? AND digest=?",
                    params![post_id, digest],
                    |row| row.get::<_, String>(0),
                )
                .optional()?
            {
                ids.push(id);
                continue;
            }
            ensure!(
                previous_stack.is_none() || stack_id.is_some(),
                "the original post stack was removed; cannot append new media"
            );
            let mut fields = json!({
                "title": handle.or(name.as_deref()).unwrap_or("Social media"),
                "attribution": handle,
                "url": source, "kind": kind, "original_filename": name
            });
            if let Some(metadata) = &request.metadata {
                if let Some(title) = &metadata.title {
                    fields["title"] = json!(title);
                }
                if let Some(body) = &metadata.body {
                    fields["body"] = json!(body);
                }
                if let Some(tags) = &metadata.tags {
                    fields["tags"] = json!(tags);
                }
                if let Some(spaces) = &metadata.spaces {
                    fields["spaces"] = json!(spaces);
                }
                if let Some(triage) = &metadata.triage {
                    fields["triage"] = json!(triage);
                }
            }
            let capture =
                self.write_capture(&tx, "save", fields.as_object().unwrap(), Some(&file), None)?;
            tx.execute(
                "INSERT INTO social_post_assets(post_id,digest,capture_id) VALUES(?,?,?)",
                params![post_id, digest, capture.id],
            )?;
            ids.push(capture.id.clone());
            added.push(capture.id);
            files.push(file);
        }

        if let Some(stack) = &stack_id {
            crate::stacks::append(&tx, stack, &added)?;
        } else if previous_stack.is_none() && !added.is_empty() {
            // A first singleton can join the stack later if it is still active
            // and ungrouped. Never move an item out of a user's other stack.
            let members = {
                let mut query = tx.prepare(
                    "SELECT c.id FROM captures c JOIN social_post_assets a ON a.capture_id=c.id
                     LEFT JOIN library_stack_members m ON m.capture_id=c.id
                     WHERE a.post_id=? AND NOT c.trashed AND m.capture_id IS NULL ORDER BY c.seq",
                )?;
                let rows = query.query_map([&post_id], |row| row.get::<_, String>(0))?;
                rows.collect::<rusqlite::Result<Vec<_>>>()?
            };
            if members.len() >= 2 {
                let stack = tx.query_row(
                    "INSERT INTO library_stacks(id,name) VALUES(lower(hex(randomblob(16))),?) RETURNING id",
                    [handle], |row| row.get::<_, String>(0)
                )?;
                crate::stacks::append(&tx, &stack, &members)?;
                tx.execute(
                    "UPDATE social_posts SET stack_id=? WHERE id=?",
                    params![stack, post_id],
                )?;
                stack_id = Some(stack);
            }
        }

        let result = json!({"post_id":post_id,"stack_id":stack_id,
            "capture_ids":ids,"added_ids":added,"first_added_id":added.first(),"added":added.len(),"reused":ids.len()-added.len()});
        tx.commit()?;
        for mut file in files {
            file.disable_cleanup(true);
        }
        Ok(result)
    }
}

fn valid_handle(value: &str) -> bool {
    let handle = value.strip_prefix('@').unwrap_or(value);
    !handle.is_empty()
        && !matches!(handle, "." | "..")
        && handle.len() <= 64
        && handle
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'.'))
}

fn post_identity(url: &str) -> Result<(String, String)> {
    ensure!(
        url.len() <= 2048
            && !url
                .chars()
                .any(|c| c.is_whitespace() || c.is_control() || c == '\\'),
        "invalid social post URL"
    );
    let (scheme, tail) = url
        .split_once("://")
        .context("expected a social post HTTPS URL")?;
    ensure!(
        scheme.eq_ignore_ascii_case("https"),
        "expected a social post HTTPS URL"
    );
    let (host, path) = tail.split_once('/').context("missing social post path")?;
    let host = host.to_ascii_lowercase();
    let host = host.strip_prefix("www.").unwrap_or(&host);
    let path = path.split(['?', '#']).next().unwrap_or_default();
    let segments: Vec<_> = path.strip_suffix('/').unwrap_or(path).split('/').collect();
    let numeric =
        |id: &str| !id.is_empty() && id.len() <= 32 && id.bytes().all(|b| b.is_ascii_digit());
    let shortcode = |id: &str| {
        !id.is_empty()
            && id.len() <= 64
            && id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-'))
    };
    let (platform, id, canonical) = match (host, segments.as_slice()) {
        ("x.com" | "twitter.com", [handle, "status", id])
            if valid_handle(handle) && numeric(id) =>
        {
            ("x", *id, format!("https://x.com/{handle}/status/{id}"))
        }
        ("instagram.com", [route @ ("p" | "reel"), id]) if shortcode(id) => (
            "instagram",
            *id,
            format!("https://www.instagram.com/{route}/{id}/"),
        ),
        ("threads.net" | "threads.com", [handle, "post", id])
            if handle.starts_with('@') && valid_handle(handle) && shortcode(id) =>
        {
            (
                "threads",
                *id,
                format!("https://www.threads.com/{handle}/post/{id}"),
            )
        }
        ("pinterest.com", ["pin", id]) if numeric(id) => (
            "pinterest",
            *id,
            format!("https://www.pinterest.com/pin/{id}/"),
        ),
        _ => bail!("unsupported social post URL"),
    };
    Ok((format!("{platform}:{id}"), canonical))
}

fn media_suffix(kind: &str, header: &[u8; 16]) -> Result<&'static str> {
    match kind {
        "image" if header.starts_with(b"\x89PNG\r\n\x1a\n") => Ok(".png"),
        "image" if header.starts_with(b"\xff\xd8\xff") => Ok(".jpg"),
        "image" if header.starts_with(b"GIF87a") || header.starts_with(b"GIF89a") => Ok(".gif"),
        "image" if header.starts_with(b"RIFF") && &header[8..12] == b"WEBP" => Ok(".webp"),
        "video"
            if &header[4..8] == b"ftyp"
                && matches!(
                    &header[8..12],
                    b"isom" | b"iso2" | b"mp41" | b"mp42" | b"avc1"
                ) =>
        {
            Ok(".mp4")
        }
        "video" if &header[4..12] == b"ftypqt  " => Ok(".mov"),
        _ => bail!("unsupported or mismatched visual asset"),
    }
}

#[cfg(unix)]
fn open_scratch(path: &Path) -> Result<File> {
    use std::os::unix::fs::{MetadataExt, OpenOptionsExt};

    let dir = std::fs::OpenOptions::new()
        .read(true)
        .custom_flags(libc::O_DIRECTORY | libc::O_NOFOLLOW)
        .open(path)?;
    let metadata = dir.metadata()?;
    // SAFETY: geteuid takes no arguments and does not modify memory.
    let uid = unsafe { libc::geteuid() };
    ensure!(
        metadata.uid() == uid && metadata.mode() & 0o077 == 0,
        "asset directory must be private to the current user"
    );
    Ok(dir)
}

#[cfg(unix)]
fn open_asset(dir: &File, name: &std::ffi::OsStr) -> Result<File> {
    use std::os::fd::{AsRawFd, FromRawFd};
    use std::os::unix::ffi::OsStrExt;

    let name = std::ffi::CString::new(name.as_bytes())?;
    // SAFETY: the directory FD and NUL-terminated basename remain live for openat.
    let fd = unsafe {
        libc::openat(
            dir.as_raw_fd(),
            name.as_ptr(),
            libc::O_RDONLY | libc::O_NOFOLLOW | libc::O_NONBLOCK | libc::O_CLOEXEC,
        )
    };
    if fd < 0 {
        return Err(std::io::Error::last_os_error().into());
    }
    // SAFETY: openat returned a fresh FD that is now owned by File.
    Ok(unsafe { File::from_raw_fd(fd) })
}

#[cfg(not(unix))]
fn open_scratch(_path: &Path) -> Result<File> {
    bail!("private social post scratch requires Unix")
}

#[cfg(not(unix))]
fn open_asset(_dir: &File, _name: &std::ffi::OsStr) -> Result<File> {
    bail!("private social post scratch requires Unix")
}
