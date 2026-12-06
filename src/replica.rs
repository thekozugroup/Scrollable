mod areas;
mod deletions;
mod remote_dir;
mod spaces;
mod tags;
use super::{
    is_link_cover, note_inline_image, reader_articles, validate_preference, validate_triage,
    Capture, LinkCover, Store,
};
use anyhow::{ensure, Context, Result};
use remote_dir::RemoteDir;
use rusqlite::{params, OptionalExtension, Transaction, TransactionBehavior};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    collections::{BTreeMap, BTreeSet, HashSet},
    fs::{self, File},
    io::{Read, Write},
    path::{Path, PathBuf},
};
use tempfile::NamedTempFile;

const MAX_RECORD: u64 = 32 * 1024 * 1024;

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Payload {
    title: String,
    body: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    user_note: Option<String>,
    kind: String,
    url: Option<String>,
    spaces: Vec<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    space_ids: Option<Vec<String>>,
    tags: Vec<String>,
    preference: String,
    triage: String,
    favorite: bool,
    trashed: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    trash_expires_at: Option<i64>,
    due_at: Option<i64>,
    created_at: i64,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    updated_at: Option<i64>,
    asset: Option<Asset>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    assets: Option<Vec<PostAsset>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    link_cover: Option<LinkCover>,
    annotations: Vec<Annotation>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    authors: Option<Vec<super::authors::Author>>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    attribution: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    source_metadata: Option<SourceMetadata>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    source_file_name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    device_name: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    reader_article: Option<super::reader_articles::ReaderArticle>,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct SourceMetadata {
    description: Option<String>,
    source_app: Option<String>,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Asset {
    hash: String,
    extension: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    original_filename: Option<String>,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct PostAsset {
    kind: String,
    asset: Asset,
}

#[derive(Clone, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Annotation {
    key: String,
    kind: String,
    text: String,
    quote: Option<String>,
    page: Option<i64>,
    start: Option<i64>,
    length: Option<i64>,
    created_at: i64,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Revision {
    id: String,
    parent: Option<String>,
    generation: u32,
    payload: Payload,
}

#[derive(Default, Serialize)]
struct Counts {
    published: usize,
    #[serde(skip_serializing_if = "is_zero")]
    spaces_published: usize,
    #[serde(skip_serializing_if = "is_zero")]
    spaces_applied: usize,
    #[serde(skip_serializing_if = "is_zero")]
    areas_published: usize,
    #[serde(skip_serializing_if = "is_zero")]
    areas_applied: usize,
    #[serde(skip_serializing_if = "is_zero")]
    tags_published: usize,
    #[serde(skip_serializing_if = "is_zero")]
    tags_applied: usize,
    #[serde(skip_serializing_if = "is_zero")]
    deletions_published: usize,
    #[serde(skip_serializing_if = "is_zero")]
    deletions_applied: usize,
    applied: usize,
    conflicts: usize,
    invalid: usize,
    deferred: usize,
}

fn is_zero(value: &usize) -> bool {
    *value == 0
}

struct Replica {
    records: PathBuf,
    blobs: PathBuf,
    revisions: BTreeMap<String, Revision>,
}

type State = (Option<String>, String);

#[cfg(target_os = "macos")]
thread_local! { static SYNC_GUARD: std::cell::RefCell<Option<FolderGuard>> = const { std::cell::RefCell::new(None) }; }

#[cfg(target_os = "macos")]
struct FolderGuard {
    path: PathBuf,
    handle: File,
    device: u64,
    inode: u64,
    birth_sec: i64,
    birth_nsec: i64,
}

#[cfg(target_os = "macos")]
fn check_guard() -> Result<()> {
    use std::os::macos::fs::MetadataExt;
    use std::os::unix::fs::MetadataExt as UnixMetadataExt;
    SYNC_GUARD.with(|slot| {
        if let Some(guard) = slot.borrow().as_ref() {
            let same = |metadata: &fs::Metadata| {
                metadata.is_dir()
                    && metadata.dev() == guard.device
                    && metadata.ino() == guard.inode
                    && metadata.st_birthtime() == guard.birth_sec
                    && metadata.st_birthtime_nsec() == guard.birth_nsec
            };
            ensure!(
                same(&guard.handle.metadata()?) && same(&fs::metadata(&guard.path)?),
                "sync folder identity changed"
            );
        }
        Ok(())
    })
}

#[cfg(target_os = "macos")]
fn guard_dir(path: &Path) -> Result<File> {
    use std::os::fd::{AsRawFd, FromRawFd};
    use std::os::unix::ffi::OsStrExt;
    SYNC_GUARD.with(|slot| {
        let guard = slot.borrow();
        let guard = guard.as_ref().context("sync guard unavailable")?;
        let relative = path
            .strip_prefix(&guard.path)
            .context("replica path outside guarded folder")?;
        let mut dir = guard.handle.try_clone()?;
        for component in relative.components() {
            let std::path::Component::Normal(name) = component else {
                anyhow::bail!("unsafe replica path")
            };
            let name = std::ffi::CString::new(name.as_bytes())?;
            let fd = unsafe {
                libc::openat(
                    dir.as_raw_fd(),
                    name.as_ptr(),
                    libc::O_RDONLY | libc::O_DIRECTORY | libc::O_NOFOLLOW | libc::O_CLOEXEC,
                )
            };
            if fd < 0 {
                return Err(std::io::Error::last_os_error().into());
            }
            dir = unsafe { File::from_raw_fd(fd) };
        }
        Ok(dir)
    })
}

#[cfg(target_os = "macos")]
fn guarded_directory(parent: &Path, name: &str) -> Option<Result<()>> {
    use std::os::fd::AsRawFd;
    if !SYNC_GUARD.with(|slot| slot.borrow().is_some()) {
        return None;
    }
    Some((|| {
        let dir = guard_dir(parent)?;
        let name = std::ffi::CString::new(name)?;
        let result = unsafe { libc::mkdirat(dir.as_raw_fd(), name.as_ptr(), 0o777) };
        if result != 0 {
            let error = std::io::Error::last_os_error();
            if error.kind() != std::io::ErrorKind::AlreadyExists {
                return Err(error.into());
            }
        }
        let child = guard_dir(&parent.join(name.to_str()?))?;
        if result == 0 {
            child.sync_all()?;
            dir.sync_all()?;
        }
        Ok(())
    })())
}

#[cfg(target_os = "macos")]
fn guarded_publish(
    path: &Path,
    expected: &str,
    input: &mut impl Read,
    max_existing_bytes: u64,
) -> Option<Result<bool>> {
    use std::os::fd::{AsRawFd, FromRawFd};
    use std::os::unix::ffi::OsStrExt;
    if !SYNC_GUARD.with(|slot| slot.borrow().is_some()) {
        return None;
    }
    Some((|| {
        let parent = path.parent().context("replica object has no parent")?;
        let name =
            std::ffi::CString::new(path.file_name().context("missing object name")?.as_bytes())?;
        let dir = guard_dir(parent)?;
        let verify_existing = || -> Result<Option<bool>> {
            let fd = unsafe {
                libc::openat(
                    dir.as_raw_fd(),
                    name.as_ptr(),
                    libc::O_RDONLY | libc::O_NOFOLLOW | libc::O_NONBLOCK | libc::O_CLOEXEC,
                )
            };
            if fd < 0 {
                let error = std::io::Error::last_os_error();
                if error.kind() == std::io::ErrorKind::NotFound {
                    return Ok(None);
                }
                return Err(error.into());
            }
            let existing = unsafe { File::from_raw_fd(fd) };
            ensure!(
                existing.metadata()?.is_file(),
                "expected regular replica object"
            );
            ensure!(
                copy_hash(
                    &mut existing.take(max_existing_bytes.saturating_add(1)),
                    &mut std::io::sink()
                )? == expected,
                "replica object checksum mismatch"
            );
            Ok(Some(false))
        };
        if let Some(result) = verify_existing()? {
            return Ok(result);
        }
        let temp = std::ffi::CString::new(format!(".upload-{}", uuid_for_stage()?))?;
        let fd = unsafe {
            libc::openat(
                dir.as_raw_fd(),
                temp.as_ptr(),
                libc::O_WRONLY | libc::O_CREAT | libc::O_EXCL | libc::O_NOFOLLOW | libc::O_CLOEXEC,
                0o600,
            )
        };
        if fd < 0 {
            return Err(std::io::Error::last_os_error().into());
        }
        let mut stage = unsafe { File::from_raw_fd(fd) };
        let result = (|| {
            ensure!(
                copy_hash(input, &mut stage)? == expected,
                "source changed during upload"
            );
            stage.sync_all()?;
            check_guard()?;
            let current = guard_dir(parent)?;
            use std::os::unix::fs::MetadataExt;
            ensure!(
                current.metadata()?.ino() == dir.metadata()?.ino()
                    && current.metadata()?.dev() == dir.metadata()?.dev(),
                "replica directory changed"
            );
            let linked = unsafe {
                libc::linkat(
                    dir.as_raw_fd(),
                    temp.as_ptr(),
                    dir.as_raw_fd(),
                    name.as_ptr(),
                    0,
                )
            };
            if linked == 0 {
                dir.sync_all()?;
                return Ok(true);
            }
            let error = std::io::Error::last_os_error();
            if error.kind() != std::io::ErrorKind::AlreadyExists {
                return Err(error.into());
            }
            verify_existing()?.context("replica object disappeared")
        })();
        unsafe {
            libc::unlinkat(dir.as_raw_fd(), temp.as_ptr(), 0);
        }
        result
    })())
}

#[cfg(target_os = "macos")]
fn uuid_for_stage() -> Result<String> {
    let mut bytes = [0u8; 16];
    File::open("/dev/urandom")?.read_exact(&mut bytes)?;
    Ok(bytes.iter().map(|byte| format!("{byte:02x}")).collect())
}
#[cfg(not(target_os = "macos"))]
fn check_guard() -> Result<()> {
    Ok(())
}

#[cfg(all(test, target_os = "macos"))]
mod guard_tests {
    use super::*;
    use std::os::macos::fs::MetadataExt;
    use std::os::unix::fs::MetadataExt as UnixMetadataExt;

    #[test]
    fn guarded_read_keeps_enumerated_directory_after_swap() -> Result<()> {
        let root = tempfile::tempdir()?;
        let shared = root.path().join("shared");
        let records = shared.join("records");
        fs::create_dir_all(&records)?;
        let original = records.join("record.json");
        let link = records.join("link.json");
        fs::write(&original, b"original")?;
        std::os::unix::fs::symlink(&original, &link)?;
        let baseline = inventory(&[&records])?;
        let canonical = shared.canonicalize()?;
        let metadata = fs::metadata(&canonical)?;
        let handle = File::open(&canonical)?;
        SYNC_GUARD.with(|slot| {
            *slot.borrow_mut() = Some(FolderGuard {
                path: canonical.clone(),
                handle,
                device: metadata.dev(),
                inode: metadata.ino(),
                birth_sec: metadata.st_birthtime(),
                birth_nsec: metadata.st_birthtime_nsec(),
            })
        });
        let records = canonical.join("records");
        assert_eq!(inventory(&[&records])?, baseline);
        let opened = RemoteDir::open(&records)?;
        let names = opened.names()?;
        fs::rename(&records, canonical.join("parked"))?;
        fs::create_dir(&records)?;
        fs::write(records.join("record.json"), b"replacement")?;
        fs::write(records.join("link.json"), b"replacement")?;
        let name = names.iter().find(|name| *name == "record.json").unwrap();
        let mut bytes = Vec::new();
        opened.file(name)?.read_to_end(&mut bytes)?;
        assert_eq!(bytes, b"original");
        assert_eq!(opened.inventory_entry(name)?.0, 8);
        assert!(opened.file("link.json".as_ref()).is_err());
        assert!(!opened.inventory_entry("link.json".as_ref())?.2);
        assert_ne!(inventory(&[&records])?, baseline);
        fs::rename(&canonical, root.path().join("parked-root"))?;
        fs::create_dir(&canonical)?;
        assert!(RemoteDir::open(&records).is_err());
        SYNC_GUARD.with(|slot| *slot.borrow_mut() = None);
        Ok(())
    }

    #[test]
    fn replacement_is_rejected_before_directory_creation_and_publication() -> Result<()> {
        let root = tempfile::tempdir()?;
        let folder = root.path().join("shared");
        fs::create_dir(&folder)?;
        let canonical = folder.canonicalize()?;
        let metadata = fs::metadata(&canonical)?;
        let handle = File::open(&canonical)?;
        SYNC_GUARD.with(|slot| {
            *slot.borrow_mut() = Some(FolderGuard {
                path: canonical.clone(),
                handle,
                device: metadata.dev() as u64,
                inode: metadata.ino(),
                birth_sec: metadata.st_birthtime(),
                birth_nsec: metadata.st_birthtime_nsec(),
            })
        });
        fs::rename(&folder, root.path().join("old"))?;
        fs::create_dir(&folder)?;
        assert!(directory(&canonical, "scrollable-replica-v1").is_err());
        assert_eq!(fs::read_dir(&folder)?.count(), 0);
        assert!(publish_file(&canonical.join("object"), "unused", &mut &b"data"[..]).is_err());
        assert_eq!(fs::read_dir(&folder)?.count(), 0);
        SYNC_GUARD.with(|slot| *slot.borrow_mut() = None);
        Ok(())
    }

    #[test]
    fn replacing_subdirectory_during_publish_cannot_write_replacement() -> Result<()> {
        let root = tempfile::tempdir()?;
        let folder = root.path().join("shared");
        fs::create_dir(&folder)?;
        let canonical = folder.canonicalize()?;
        let metadata = fs::metadata(&canonical)?;
        let handle = File::open(&canonical)?;
        SYNC_GUARD.with(|slot| {
            *slot.borrow_mut() = Some(FolderGuard {
                path: canonical.clone(),
                handle,
                device: metadata.dev() as u64,
                inode: metadata.ino(),
                birth_sec: metadata.st_birthtime(),
                birth_nsec: metadata.st_birthtime_nsec(),
            })
        });
        let objects = directory(&canonical, "objects")?;
        struct Swap {
            folder: PathBuf,
            parent: PathBuf,
            done: bool,
        }
        impl Read for Swap {
            fn read(&mut self, out: &mut [u8]) -> std::io::Result<usize> {
                if self.done {
                    return Ok(0);
                }
                fs::rename(&self.folder, self.parent.join("old"))?;
                fs::create_dir(&self.folder)?;
                out[..4].copy_from_slice(b"data");
                self.done = true;
                Ok(4)
            }
        }
        let mut input = Swap {
            folder: objects.clone(),
            parent: canonical.clone(),
            done: false,
        };
        assert!(publish_file(&objects.join("object"), &digest(b"data"), &mut input).is_err());
        assert_eq!(fs::read_dir(&objects)?.count(), 0);
        assert_eq!(fs::read_dir(canonical.join("old"))?.count(), 0);
        SYNC_GUARD.with(|slot| *slot.borrow_mut() = None);
        Ok(())
    }

    #[test]
    fn existing_object_is_verified_without_reading_source() -> Result<()> {
        let root = tempfile::tempdir()?;
        let canonical = root.path().canonicalize()?;
        let metadata = fs::metadata(&canonical)?;
        let handle = File::open(&canonical)?;
        SYNC_GUARD.with(|slot| {
            *slot.borrow_mut() = Some(FolderGuard {
                path: canonical.clone(),
                handle,
                device: metadata.dev() as u64,
                inode: metadata.ino(),
                birth_sec: metadata.st_birthtime(),
                birth_nsec: metadata.st_birthtime_nsec(),
            })
        });
        let objects = directory(&canonical, "objects")?;
        fs::write(objects.join("object"), b"data")?;
        struct NeverRead;
        impl Read for NeverRead {
            fn read(&mut self, _: &mut [u8]) -> std::io::Result<usize> {
                panic!("source must not be read")
            }
        }
        assert!(!publish_file(
            &objects.join("object"),
            &digest(b"data"),
            &mut NeverRead
        )?);
        assert!(publish_file(&objects.join("object"), &digest(b"other"), &mut NeverRead).is_err());
        std::os::unix::fs::symlink(objects.join("object"), objects.join("link"))?;
        assert!(publish_file(&objects.join("link"), &digest(b"data"), &mut NeverRead).is_err());
        SYNC_GUARD.with(|slot| *slot.borrow_mut() = None);
        Ok(())
    }
}

impl Store {
    pub(super) fn sync_guarded(&self, folder: &Path, identity: &Value) -> Result<Value> {
        #[cfg(target_os = "macos")]
        {
            let path = folder.canonicalize()?;
            let number = |name: &str| {
                identity[name]
                    .as_i64()
                    .with_context(|| format!("invalid sync identity {name}"))
            };
            let guard = FolderGuard {
                path: path.clone(),
                handle: File::open(&path)?,
                device: number("device")? as u64,
                inode: number("inode")? as u64,
                birth_sec: number("birth_sec")?,
                birth_nsec: number("birth_nsec")?,
            };
            SYNC_GUARD.with(|slot| *slot.borrow_mut() = Some(guard));
            let result = check_guard().and_then(|()| self.sync_resolved(path));
            SYNC_GUARD.with(|slot| *slot.borrow_mut() = None);
            result
        }
        #[cfg(not(target_os = "macos"))]
        {
            let _ = (folder, identity);
            anyhow::bail!("guarded sync requires macOS")
        }
    }
    pub(super) fn sync(&self, folder: &Path) -> Result<Value> {
        self.sync_resolved(folder.canonicalize()?)
    }
    fn sync_resolved(&self, folder: PathBuf) -> Result<Value> {
        check_guard()?;
        let _lock = self.capture_file_lock(true)?;
        let vault = self.files.parent().context("vault has no parent")?;
        ensure!(
            folder.is_dir() && !folder.starts_with(vault) && !vault.starts_with(&folder),
            "select a shared folder separate from the vault"
        );
        let channel = folder.to_str().context("sync path must be UTF-8")?;
        let mut counts = Counts::default();
        let root = directory(&folder, "scrollable-replica-v1")?;
        areas::sync(&self.db, &root, &mut counts)?;
        spaces::sync(&self.db, &root, channel, &mut counts)?;
        tags::sync(&self.db, &root, &mut counts)?;
        let records = directory(&root, "records")?;
        let blobs = directory(&root, "blobs")?;
        let deletions = directory(&root, "capture-deletions-v1")?;
        let initial_inventory = inventory(&[&records, &blobs, &deletions])?;
        let cached: Option<String> = self
            .db
            .query_row(
                "SELECT fingerprint FROM replica_inventory WHERE folder = ?",
                [channel],
                |row| row.get(0),
            )
            .optional()?;
        let ids = dirty_ids(&self.db, channel)?;
        if ids.is_empty()
            && cached.as_ref() == Some(&initial_inventory)
            && !self.trash_expiry_due()?
        {
            check_guard()?;
            return Ok(serde_json::to_value(counts)?);
        }
        let known_deletions = deletions::receive(self, &deletions, &mut counts)?;
        if counts.deletions_applied > 0 && self.clean_deleted_files().is_err() {
            counts.deferred += 1;
        }
        let mut replica = Replica::open(records, blobs, &mut counts)?;

        for id in ids {
            if crate::capture_deletion::retired(&self.db, &id)? {
                continue;
            }
            let (capture, mut payload, baseline, revision) = {
                let read = Transaction::new_unchecked(&self.db, TransactionBehavior::Deferred)?;
                let capture = self.read(&read, &id)?;
                let payload = local_payload(&read, &capture)?;
                let baseline = state(&read, channel, &id)?;
                let revision = change(&read, &id)?;
                read.commit()?;
                (capture, payload, baseline, revision)
            };
            if capture.explicit_attachments {
                payload.assets = Some(
                    capture
                        .attachments
                        .iter()
                        .map(|item| {
                            Ok(PostAsset {
                                kind: item.kind.clone(),
                                asset: local_asset(&item.path, item.original_filename.clone())?,
                            })
                        })
                        .collect::<Result<Vec<_>>>()?,
                );
            } else {
                payload.asset = capture
                    .attachments
                    .first()
                    .map(|item| local_asset(&item.path, item.original_filename.clone()))
                    .transpose()?;
            }
            let payload_hash = payload.hash()?;
            let parent = baseline.as_ref().and_then(|(head, _)| head.clone());
            if baseline
                .as_ref()
                .is_some_and(|(_, previous)| previous == &payload_hash)
            {
                let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
                if change(&tx, &id)? == revision && state(&tx, channel, &id)? == baseline {
                    save_state(&tx, channel, &id, parent.as_deref(), &payload_hash)?;
                }
                check_guard()?;
                tx.commit()?;
                continue;
            }
            let generation = match &parent {
                Some(hash) => {
                    let Some(previous) = replica.revisions.get(hash) else {
                        counts.deferred += 1;
                        continue;
                    };
                    previous
                        .generation
                        .checked_add(1)
                        .context("revision history exhausted")?
                }
                None => 0,
            };
            if let (Some(asset), Some(file)) = (&payload.asset, &capture.file) {
                replica.publish_blob(asset, file)?;
            }
            if let Some(assets) = &payload.assets {
                for (asset, file) in assets.iter().zip(&capture.attachments) {
                    replica.publish_blob(&asset.asset, &file.path)?;
                }
            }
            let record = Revision {
                id: id.clone(),
                parent,
                generation,
                payload,
            };
            let (head, created) = replica.publish(record)?;
            counts.published += usize::from(created);
            let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
            if change(&tx, &id)? == revision && state(&tx, channel, &id)? == baseline {
                save_state(&tx, channel, &id, Some(&head), &payload_hash)?;
            } else {
                counts.deferred += 1;
            }
            check_guard()?;
            tx.commit()?;
        }

        for (id, heads) in replica.heads(&mut counts) {
            if crate::capture_deletion::retired(&self.db, id)? {
                continue;
            }
            let current = state(&self.db, channel, id)?;
            let revision = change(&self.db, id)?;
            if revision.is_some() && !is_current(&self.db, channel, id)? {
                counts.deferred += 1;
                continue;
            }
            if current
                .as_ref()
                .and_then(|(head, _)| head.as_ref())
                .is_some_and(|head| !replica.revisions.contains_key(head))
            {
                counts.deferred += 1;
                continue;
            }
            let winner = heads[0];
            let winning_hash = winner.1.payload.hash()?;
            // A missing blob must not allow a winning edit to erase another head.
            // Timestamp differences alone do not need conflict copies.
            let mut seen_payloads = HashSet::from([winner.1.payload.content_hash()?]);
            let mut branches = Vec::new();
            for (hash, revision) in heads.into_iter().skip(1) {
                if seen_payloads.insert(revision.payload.content_hash()?) {
                    branches.push((hash, revision));
                }
            }
            let mut pending = Vec::new();
            for (hash, revision) in branches {
                let copy_id = format!("conflict-{}", digest(hash.as_bytes()));
                if !capture_exists(&self.db, &copy_id)?
                    && !crate::capture_deletion::retired(&self.db, &copy_id)?
                {
                    let mut copy = revision.payload.clone();
                    copy.title
                        .push_str(&format!(" (Sync conflict {})", &hash[..12]));
                    for annotation in &mut copy.annotations {
                        annotation.key = digest(format!("{copy_id}:{}", annotation.key).as_bytes());
                    }
                    pending.push((copy_id, copy, None));
                }
            }
            let same_payload = current.as_ref().is_some_and(|(head, hash)| {
                head.as_deref() == Some(winner.0) || hash == &winning_hash
            });
            if !same_payload {
                pending.push((id.to_owned(), winner.1.payload.clone(), Some(winner.0)));
            }
            if pending.is_empty()
                && current.as_ref().and_then(|(head, _)| head.as_deref()) == Some(winner.0)
            {
                continue;
            }
            let staged = pending
                .into_iter()
                .map(|(target, payload, head)| {
                    let attachment = payload
                        .asset
                        .as_ref()
                        .map(|asset| self.stage_replica_asset(&replica, asset, false))
                        .transpose()?;
                    let files = payload
                        .assets
                        .as_ref()
                        .map(|assets| {
                            assets
                                .iter()
                                .map(|item| {
                                    Ok((
                                        item.kind.clone(),
                                        self.stage_replica_asset(
                                            &replica,
                                            &item.asset,
                                            item.kind == note_inline_image::KIND
                                                || is_link_cover(&item.kind)
                                                || item.kind == super::LINK_FAVICON_KIND,
                                        )?,
                                        item.asset.original_filename.clone(),
                                    ))
                                })
                                .collect::<Result<Vec<_>>>()
                        })
                        .transpose()?;
                    Ok::<_, anyhow::Error>((target, payload, head, attachment, files))
                })
                .collect::<Result<Vec<_>>>();
            let Ok(mut staged) = staged else {
                check_guard()?;
                counts.deferred += 1;
                continue;
            };
            let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
            if change(&tx, id)? != revision
                || state(&tx, channel, id)? != current
                || (revision.is_some() && !is_current(&tx, channel, id)?)
            {
                counts.deferred += 1;
                continue;
            }
            spaces::register_legacy(&tx, staged.iter().map(|(_, p, _, _, _)| p))?;
            let resolved = staged
                .iter()
                .map(|(_, payload, _, _, _)| spaces::resolve(&tx, payload))
                .collect::<Result<Option<Vec<_>>>>()?;
            let Some(resolved) = resolved else {
                counts.deferred += 1;
                continue;
            };
            for ((target, payload, head, attachment, files), memberships) in
                staged.iter_mut().zip(resolved)
            {
                payload.spaces = memberships;
                let existed = capture_exists(&tx, target)?;
                if head.is_none() && existed {
                    continue;
                }
                self.apply_payload(&tx, target, payload, attachment.as_ref(), existed)?;
                if let Some(files) = files {
                    self.write_attachment_set(&tx, target, files, true)?;
                }
                let mode = payload
                    .link_cover
                    .filter(|mode| *mode != LinkCover::Default);
                tx.execute(
                    "UPDATE captures SET link_cover = ? WHERE id = ? AND link_cover IS NOT ?",
                    params![
                        mode.map(LinkCover::name),
                        target.as_str(),
                        mode.map(LinkCover::name)
                    ],
                )?;
                if let Some(updated_at) = payload
                    .updated_at
                    .or_else(|| (!existed).then(|| payload.created_at.saturating_mul(1000)))
                {
                    Self::restore_capture_timestamp(&tx, target, updated_at)?;
                }
                let mut actual = local_payload(&tx, &self.read(&tx, target)?)?;
                actual.asset.clone_from(&payload.asset);
                actual.assets.clone_from(&payload.assets);
                save_state(&tx, channel, target, *head, &actual.hash()?)?;
                if head.is_some() {
                    counts.applied += 1
                } else {
                    counts.conflicts += 1
                }
            }
            if same_payload {
                let (_, local_hash) = current.context("missing replica baseline")?;
                save_state(&tx, channel, id, Some(winner.0), &local_hash)?;
            }
            check_guard()?;
            tx.commit()?;
            for (_, _, _, attachment, files) in &mut staged {
                if let Some(files) = files {
                    for (_, file, _) in files {
                        file.disable_cleanup(true);
                    }
                }
                if let Some(file) = attachment {
                    file.disable_cleanup(true);
                }
            }
        }
        if self.trash_expiry_due()? && self.expire_trash_locked()?.1 {
            counts.deferred += 1;
        }
        deletions::publish(self, &deletions, &known_deletions, &mut counts)?;
        if counts.deferred == 0 && counts.invalid == 0 && counts.published == 0 {
            let final_inventory = inventory(&[&replica.records, &replica.blobs, &deletions])?;
            check_guard()?;
            if final_inventory == initial_inventory {
                self.db.execute(
                    "INSERT INTO replica_inventory VALUES (?,?) ON CONFLICT(folder)
                     DO UPDATE SET fingerprint=excluded.fingerprint",
                    params![channel, final_inventory],
                )?;
            }
        }
        check_guard()?;
        Ok(serde_json::to_value(counts)?)
    }

    fn stage_replica_asset(
        &self,
        replica: &Replica,
        asset: &Asset,
        validated_png: bool,
    ) -> Result<NamedTempFile> {
        let mut source = RemoteDir::open(&replica.blobs)?.file(asset.hash.as_ref())?;
        let suffix = if asset.extension.is_empty() {
            String::new()
        } else {
            format!(".{}", asset.extension)
        };
        let mut file = tempfile::Builder::new()
            .suffix(&suffix)
            .tempfile_in(&self.files)?;
        let actual = if validated_png {
            let bytes = note_inline_image::png_bytes(source)?;
            file.write_all(&bytes)?;
            digest(&bytes)
        } else {
            copy_hash(&mut source, file.as_file_mut())?
        };
        ensure!(actual == asset.hash, "attachment checksum mismatch");
        file.as_file().sync_all()?;
        File::open(&self.files)?.sync_all()?;
        Ok(file)
    }

    fn apply_payload(
        &self,
        tx: &Transaction<'_>,
        id: &str,
        payload: &Payload,
        attachment: Option<&NamedTempFile>,
        exists: bool,
    ) -> Result<()> {
        let mut args = json!({
            "id": id, "title": payload.title, "body": payload.body, "user_note": payload.user_note, "kind": payload.kind,
            "url": payload.url, "spaces": payload.spaces, "tags": payload.tags,
            "preference": payload.preference, "triage": payload.triage,
            "favorite": payload.favorite, "trashed": payload.trashed,
            "due_at": payload.due_at, "file": null, "source_file_name": payload.source_file_name
        });
        if let Some(asset) = &payload.asset {
            args["original_filename"] = serde_json::to_value(&asset.original_filename)?;
        }
        if let Some(authors) = &payload.authors {
            args["authors"] = serde_json::to_value(authors)?;
            args["attribution"] = serde_json::to_value(&payload.attribution)?;
        }
        let op = if exists { "update" } else { "save" };
        self.write_capture_with_device(
            tx,
            op,
            args.as_object().unwrap(),
            attachment,
            Some((id, Some(payload.created_at))),
            payload.device_name.as_deref(),
        )?;
        if let Some(deadline) = payload.trash_expires_at {
            tx.execute(
                "UPDATE captures SET trash_expires_at = ? WHERE id = ? AND trash_expires_at IS NOT ?",
                params![deadline, id, deadline],
            )?;
        }
        if let Some(metadata) = &payload.source_metadata {
            let fields =
                json!({"description": metadata.description, "source_app": metadata.source_app});
            super::agent_write::patch_source_metadata(tx, id, fields.as_object().unwrap())?;
        }
        if exists {
            tx.execute(
                "UPDATE captures SET created_at = ? WHERE id = ?",
                params![payload.created_at, id],
            )?;
        }
        if let Some(article) = &payload.reader_article {
            ensure!(
                super::reader_articles::link_kind(&payload.kind)
                    && payload.url.as_deref() == Some(article.source_url.as_str())
                    && super::reader_articles::valid_article(article),
                "invalid replica reader article"
            );
            super::reader_articles::write_reader_article(tx, id, article)?;
        }
        tx.execute("DELETE FROM annotations WHERE capture_id = ?", [id])?;
        for annotation in &payload.annotations {
            let other_owner: bool = tx.query_row(
                "SELECT EXISTS(SELECT 1 FROM annotations WHERE key = ?)",
                [&annotation.key],
                |row| row.get(0),
            )?;
            let key = if other_owner {
                digest(format!("{id}:{}", annotation.key).as_bytes())
            } else {
                annotation.key.clone()
            };
            tx.execute(
                "INSERT INTO annotations(key,capture_id,kind,text,quote,page,start,length,created_at)
                 VALUES (?,?,?,?,?,?,?,?,?)",
                params![key,id,annotation.kind,annotation.text,annotation.quote,annotation.page,
                    annotation.start,annotation.length,annotation.created_at],
            )?;
        }
        Ok(())
    }
}

impl Replica {
    fn open(records: PathBuf, blobs: PathBuf, counts: &mut Counts) -> Result<Self> {
        let mut revisions = BTreeMap::new();
        let directory = RemoteDir::open(&records)?;
        for entry in directory.names()? {
            let Some(name) = entry.to_str().filter(|name| !name.starts_with('.')) else {
                continue;
            };
            let Some(hash) = name.strip_suffix(".json").filter(|hash| is_hash(hash)) else {
                counts.invalid += 1;
                continue;
            };
            let revision = (|| -> Result<Revision> {
                let mut file = directory.file(&entry)?.take(MAX_RECORD + 1);
                let mut bytes = Vec::new();
                file.read_to_end(&mut bytes)?;
                ensure!(
                    bytes.len() as u64 <= MAX_RECORD && digest(&bytes) == hash,
                    "record checksum"
                );
                let revision: Revision = serde_json::from_slice(&bytes)?;
                revision.validate()?;
                Ok(revision)
            })();
            match revision {
                Ok(revision) => {
                    revisions.insert(hash.to_owned(), revision);
                }
                Err(_) => counts.invalid += 1,
            }
        }
        Ok(Self {
            records,
            blobs,
            revisions,
        })
    }

    fn publish(&mut self, revision: Revision) -> Result<(String, bool)> {
        revision.validate()?;
        let bytes = serde_json::to_vec(&revision)?;
        ensure!(
            bytes.len() as u64 <= MAX_RECORD,
            "capture revision exceeds 32 MiB"
        );
        let hash = digest(&bytes);
        let path = self.records.join(format!("{hash}.json"));
        let created = publish_file(&path, &hash, &mut bytes.as_slice())?;
        self.revisions.insert(hash.clone(), revision);
        Ok((hash, created))
    }

    fn publish_blob(&self, asset: &Asset, file: &Path) -> Result<()> {
        publish_file(
            &self.blobs.join(&asset.hash),
            &asset.hash,
            &mut regular_file(file)?,
        )?;
        Ok(())
    }

    fn heads<'a>(&'a self, counts: &mut Counts) -> BTreeMap<&'a str, Vec<(&'a str, &'a Revision)>> {
        let mut sorted: Vec<_> = self.revisions.iter().collect();
        sorted.sort_unstable_by_key(|(_, revision)| revision.generation);
        let mut ready = HashSet::new();
        let mut superseded = HashSet::new();
        let mut incomplete = HashSet::new();
        for (hash, revision) in &sorted {
            if let Some(parent) = &revision.parent {
                let Some(ancestor) = self.revisions.get(parent) else {
                    incomplete.insert(revision.id.as_str());
                    counts.deferred += 1;
                    continue;
                };
                if ancestor.id != revision.id
                    || ancestor.generation.checked_add(1) != Some(revision.generation)
                {
                    counts.invalid += 1;
                    continue;
                }
                if !ready.contains(parent.as_str()) {
                    incomplete.insert(revision.id.as_str());
                    counts.deferred += 1;
                    continue;
                }
                superseded.insert(parent.as_str());
            }
            ready.insert(hash.as_str());
        }
        let mut groups: BTreeMap<&str, Vec<_>> = BTreeMap::new();
        for (hash, revision) in sorted.into_iter().rev() {
            if ready.contains(hash.as_str())
                && !superseded.contains(hash.as_str())
                && !incomplete.contains(revision.id.as_str())
            {
                groups
                    .entry(&revision.id)
                    .or_default()
                    .push((hash.as_str(), revision));
            }
        }
        for group in groups.values_mut() {
            group.sort_unstable_by(|a, b| (b.1.generation, b.0).cmp(&(a.1.generation, a.0)));
        }
        groups
    }
}

impl Revision {
    fn validate(&self) -> Result<()> {
        ensure!(safe_id(&self.id), "invalid capture ID");
        ensure!(
            self.parent.as_deref().is_none_or(is_hash)
                && (self.generation == 0) == self.parent.is_none(),
            "invalid revision parent"
        );
        let payload = &self.payload;
        ensure!(
            payload.trash_expires_at.is_none_or(|deadline| {
                payload.trashed && chrono::DateTime::from_timestamp(deadline, 0).is_some()
            }),
            "invalid Trash expiry"
        );
        super::attachments::validate_display_name(payload.source_file_name.as_deref())?;
        ensure!(!payload.kind.trim().is_empty(), "invalid capture");
        ensure!(
            payload
                .updated_at
                .is_none_or(|value| chrono::DateTime::from_timestamp_millis(value).is_some()),
            "invalid updated_at timestamp"
        );
        validate_preference(&payload.preference)?;
        validate_triage(&payload.triage)?;
        for names in [&payload.spaces, &payload.tags] {
            let mut seen = BTreeSet::new();
            ensure!(
                names
                    .iter()
                    .all(|name| !name.is_empty() && name.trim() == name && seen.insert(name)),
                "invalid or duplicate membership"
            );
        }
        if let Some(ids) = &payload.space_ids {
            let mut unique = HashSet::new();
            ensure!(
                ids.len() == payload.spaces.len()
                    && ids
                        .iter()
                        .all(|id| spaces::valid_id(id) && unique.insert(id)),
                "invalid replica Space identities"
            );
        }
        if payload.link_cover.is_some() {
            ensure!(
                reader_articles::link_kind(&payload.kind)
                    && payload.url.is_some()
                    && payload
                        .assets
                        .as_ref()
                        .is_some_and(|assets| assets.iter().any(|item| is_link_cover(&item.kind))),
                "invalid replica link cover selection"
            );
        }
        if let Some(assets) = &payload.assets {
            let favicons = assets
                .iter()
                .filter(|item| item.kind == super::LINK_FAVICON_KIND)
                .collect::<Vec<_>>();
            ensure!(
                favicons.len() <= 1
                    && (favicons.is_empty()
                        || (reader_articles::link_kind(&payload.kind)
                            && payload.url.is_some()
                            && favicons[0].asset.extension == "png")),
                "invalid replica favicon"
            );
            let mut covers = HashSet::new();
            for item in assets.iter().filter(|item| is_link_cover(&item.kind)) {
                ensure!(
                    payload.link_cover.is_some()
                        && covers.insert(&item.kind)
                        && item.asset.extension == "png",
                    "invalid replica link cover"
                );
            }
            let inline = assets
                .iter()
                .filter(|item| item.kind == note_inline_image::KIND)
                .count();
            ensure!(
                inline <= 1
                    && (inline == 0
                        || note_inline_image::accepts_image(&payload.kind, &payload.body)),
                "invalid replica inline note image"
            );
            ensure!(
                payload.asset.is_none()
                    && !assets.is_empty()
                    && assets.len() - inline - covers.len() - favicons.len()
                        <= super::attachments::MAX_ATTACHMENTS,
                "invalid replica attachment set"
            );
            for item in assets {
                super::attachments::validate_kind(&item.kind)?;
                super::attachments::validate_display_name(item.asset.original_filename.as_deref())?;
                ensure!(
                    is_hash(&item.asset.hash) && safe_extension(&item.asset.extension),
                    "invalid attachment reference"
                );
            }
        }
        if let Some(asset) = &payload.asset {
            super::attachments::validate_display_name(asset.original_filename.as_deref())?;
            ensure!(
                is_hash(&asset.hash) && safe_extension(&asset.extension),
                "invalid attachment reference"
            );
        }
        if let Some(authors) = &payload.authors {
            super::authors::validate(authors)?;
        }
        let mut keys = HashSet::new();
        for annotation in &payload.annotations {
            ensure!(
                safe_id(&annotation.key) && keys.insert(&annotation.key),
                "invalid annotation key"
            );
            ensure!(
                matches!(annotation.kind.as_str(), "highlight" | "comment"),
                "invalid annotation kind"
            );
            ensure!(annotation.page.is_none_or(|page| page >= 0), "invalid page");
            ensure!(
                matches!((annotation.start, annotation.length), (None, None))
                    || matches!((annotation.start, annotation.length), (Some(start), Some(len))
                    if start >= 0 && len > 0 && start.checked_add(len).is_some()),
                "invalid annotation range"
            );
        }
        Ok(())
    }
}

impl Payload {
    fn content_hash(&self) -> Result<String> {
        let mut content = self.clone();
        content.updated_at = None;
        content.trash_expires_at = None;
        if content.space_ids.is_some() {
            content.spaces.clear();
        }
        content.hash()
    }

    fn hash(&self) -> Result<String> {
        Ok(digest(&serde_json::to_vec(self)?))
    }
}

fn local_payload(tx: &Transaction<'_>, capture: &Capture) -> Result<Payload> {
    let mut query = tx.prepare(
        "SELECT key,kind,text,quote,page,start,length,created_at FROM annotations
         WHERE capture_id = ? ORDER BY seq",
    )?;
    let annotations = query
        .query_map([&capture.id], |row| {
            Ok(Annotation {
                key: row.get(0)?,
                kind: row.get(1)?,
                text: row.get(2)?,
                quote: row.get(3)?,
                page: row.get(4)?,
                start: row.get(5)?,
                length: row.get(6)?,
                created_at: row.get(7)?,
            })
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    // A row with two NULLs represents an explicit clear. No row preserves the legacy payload hash.
    let has_metadata = capture.description.is_some()
        || capture.source_app.is_some()
        || tx.query_row(
            "SELECT EXISTS(SELECT 1 FROM capture_source_metadata WHERE capture_id = ?)",
            [&capture.id],
            |row| row.get::<_, bool>(0),
        )?;
    Ok(Payload {
        title: capture.title.clone(),
        body: capture.body.clone(),
        user_note: capture.user_note.clone(),
        kind: capture.kind.clone(),
        url: capture.url.clone(),
        // Older peers validate this legacy label vector even when they resolve by ID.
        // IDs are safe wire placeholders for repeated labels and never materialize as labels.
        spaces: {
            let unique: HashSet<_> = capture.spaces.iter().collect();
            if unique.len() == capture.spaces.len() {
                capture.spaces.clone()
            } else {
                capture.space_ids.clone()
            }
        },
        space_ids: (!capture.space_ids.is_empty()).then(|| capture.space_ids.clone()),
        tags: capture.tags.clone(),
        preference: capture.preference.clone(),
        triage: capture.triage.clone(),
        favorite: capture.favorite,
        trashed: capture.trashed,
        trash_expires_at: capture.trash_expires_at,
        due_at: capture.due_at,
        created_at: capture.created_at,
        updated_at: Some(capture.updated_at),
        asset: None,
        assets: None,
        // Coverless links keep the legacy wire shape, even with a local preference.
        link_cover: capture
            .attachments
            .iter()
            .any(|item| is_link_cover(&item.kind))
            .then_some(match capture.link_cover.as_deref() {
                Some("custom") => LinkCover::Custom,
                Some("page") => LinkCover::Page,
                Some("screenshot") => LinkCover::Screenshot,
                _ => LinkCover::Default,
            }),
        annotations,
        authors: Some(capture.authors.clone()),
        attribution: capture.attribution.clone(),
        source_metadata: has_metadata.then(|| SourceMetadata {
            description: capture.description.clone(),
            source_app: capture.source_app.clone(),
        }),
        source_file_name: capture.source_file_name.clone(),
        device_name: capture.device_name.clone(),
        reader_article: super::reader_articles::stored_reader_article(tx, &capture.id)?,
    })
}

fn state(tx: &rusqlite::Connection, folder: &str, id: &str) -> Result<Option<State>> {
    Ok(tx
        .query_row(
            "SELECT head,payload_hash FROM replica_state WHERE folder = ? AND capture_id = ?",
            params![folder, id],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
        .optional()?)
}

fn save_state(
    tx: &Transaction<'_>,
    folder: &str,
    id: &str,
    head: Option<&str>,
    hash: &str,
) -> Result<()> {
    tx.execute(
        "INSERT INTO replica_state(folder,capture_id,head,payload_hash,revision)
         VALUES (?,?,?,?,(SELECT revision FROM replica_changes WHERE capture_id = ?))
         ON CONFLICT(folder,capture_id) DO UPDATE SET head=excluded.head,
            payload_hash=excluded.payload_hash,revision=excluded.revision",
        params![folder, id, head, hash, id],
    )?;
    Ok(())
}

fn capture_exists(tx: &rusqlite::Connection, id: &str) -> Result<bool> {
    Ok(tx.query_row(
        "SELECT EXISTS(SELECT 1 FROM captures WHERE id=?)",
        [id],
        |row| row.get(0),
    )?)
}

fn safe_id(id: &str) -> bool {
    crate::capture_deletion::valid_id(id)
}

fn safe_extension(extension: &str) -> bool {
    extension.len() <= 32
        && extension
            .bytes()
            .all(|byte| byte.is_ascii_alphanumeric() || byte == b'-' || byte == b'_')
}

fn is_hash(value: &str) -> bool {
    value.len() == 64
        && value
            .bytes()
            .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte))
}

fn digest(bytes: &[u8]) -> String {
    format!("{:x}", Sha256::digest(bytes))
}

fn copy_hash(source: &mut impl Read, destination: &mut impl Write) -> Result<String> {
    let mut buffer = [0; 64 * 1024];
    let mut hash = Sha256::new();
    loop {
        let read = source.read(&mut buffer)?;
        if read == 0 {
            break;
        }
        let bytes = &buffer[..read];
        hash.update(bytes);
        destination.write_all(bytes)?;
    }
    Ok(format!("{:x}", hash.finalize()))
}

pub(super) fn regular_file(path: &Path) -> Result<File> {
    ensure!(
        path.symlink_metadata()?.is_file(),
        "expected a regular file: {}",
        path.display()
    );
    let mut options = File::options();
    options.read(true);
    #[cfg(any(target_os = "macos", target_os = "linux"))]
    {
        use std::os::unix::fs::OpenOptionsExt;
        #[cfg(target_os = "macos")]
        const FLAGS: i32 = 0x100 | 0x04; // O_NOFOLLOW | O_NONBLOCK
        #[cfg(target_os = "linux")]
        const FLAGS: i32 = 0x20000 | 0x800;
        options.custom_flags(FLAGS);
    }
    let file = options.open(path)?;
    ensure!(
        file.metadata()?.is_file(),
        "expected a regular file: {}",
        path.display()
    );
    Ok(file)
}

fn directory(parent: &Path, name: &str) -> Result<PathBuf> {
    check_guard()?;
    let path = parent.join(name);
    #[cfg(target_os = "macos")]
    if let Some(result) = guarded_directory(parent, name) {
        result?;
        return Ok(path);
    }
    match fs::create_dir(&path) {
        Ok(()) => File::open(parent)?.sync_all()?,
        Err(error) if error.kind() == std::io::ErrorKind::AlreadyExists => {}
        Err(error) => return Err(error.into()),
    }
    ensure!(
        path.symlink_metadata()?.is_dir() && path.canonicalize()? == path,
        "unsafe replica directory"
    );
    Ok(path)
}

fn publish_file(path: &Path, expected: &str, input: &mut impl Read) -> Result<bool> {
    publish_file_with_read_limit(path, expected, input, u64::MAX)
}

fn publish_file_with_read_limit(
    path: &Path,
    expected: &str,
    input: &mut impl Read,
    max_existing_bytes: u64,
) -> Result<bool> {
    check_guard()?;
    #[cfg(target_os = "macos")]
    if let Some(result) = guarded_publish(path, expected, input, max_existing_bytes) {
        return result;
    }
    let verify_existing = || -> Result<bool> {
        let file = regular_file(path)?;
        ensure!(
            copy_hash(
                &mut file.take(max_existing_bytes.saturating_add(1)),
                &mut std::io::sink()
            )? == expected,
            "replica object checksum mismatch"
        );
        Ok(false)
    };
    if path.try_exists()? {
        return verify_existing();
    }
    let parent = path.parent().context("replica object has no parent")?;
    let mut stage = tempfile::Builder::new()
        .prefix(".upload-")
        .tempfile_in(parent)?;
    ensure!(
        copy_hash(input, stage.as_file_mut())? == expected,
        "source changed during upload"
    );
    stage.as_file().sync_all()?;
    check_guard()?;
    match stage.persist_noclobber(path) {
        Ok(_) => {
            File::open(parent)?.sync_all()?;
            Ok(true)
        }
        Err(error) if error.error.kind() == std::io::ErrorKind::AlreadyExists => verify_existing(),
        Err(error) => Err(error.error.into()),
    }
}

fn local_asset(file: &Path, original_filename: Option<String>) -> Result<Asset> {
    let hash = copy_hash(&mut regular_file(file)?, &mut std::io::sink())?;
    let extension = file
        .extension()
        .and_then(|value| value.to_str())
        .unwrap_or("");
    Ok(Asset {
        hash,
        original_filename,
        extension: if safe_extension(extension) {
            extension.to_owned()
        } else {
            String::new()
        },
    })
}

fn dirty_ids(db: &rusqlite::Connection, channel: &str) -> Result<Vec<String>> {
    let mut query = db.prepare(
        "SELECT c.capture_id FROM replica_changes c LEFT JOIN replica_state s
         ON s.folder = ? AND s.capture_id = c.capture_id
         WHERE s.revision IS NULL OR s.revision != c.revision",
    )?;
    let rows = query.query_map([channel], |row| row.get(0))?;
    Ok(rows.collect::<rusqlite::Result<Vec<_>>>()?)
}

fn change(db: &rusqlite::Connection, id: &str) -> Result<Option<i64>> {
    Ok(db
        .query_row(
            "SELECT revision FROM replica_changes WHERE capture_id = ?",
            [id],
            |row| row.get(0),
        )
        .optional()?)
}

fn is_current(db: &rusqlite::Connection, channel: &str, id: &str) -> Result<bool> {
    Ok(db.query_row(
        "SELECT EXISTS(SELECT 1 FROM replica_state s JOIN replica_changes c USING(capture_id)
         WHERE s.folder = ? AND s.capture_id = ? AND s.revision = c.revision)",
        params![channel, id],
        |row| row.get(0),
    )?)
}

fn inventory(directories: &[&Path]) -> Result<String> {
    let mut hash = Sha256::new();
    for directory in directories {
        let directory = RemoteDir::open(directory)?;
        let mut entries = Vec::new();
        for name in directory.names()? {
            if name.to_string_lossy().starts_with('.') {
                continue;
            }
            let (size, modified, regular, identity) = directory.inventory_entry(&name)?;
            entries.push((name, size, modified, regular, identity));
        }
        entries.sort_unstable();
        hash.update(format!("{entries:?}"));
    }
    Ok(format!("{:x}", hash.finalize()))
}
