use std::{
    fs::{self, File, OpenOptions, TryLockError},
    io,
    os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt},
    path::Path,
};
use tempfile::{Builder, NamedTempFile};

const DIRECTORY: &str = ".mcp-sessions";
const PREFIX: &str = "session-";

fn open_lock(path: &Path, create: bool) -> io::Result<File> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .create(create)
        .mode(0o600)
        .custom_flags(libc::O_NOFOLLOW | libc::O_NONBLOCK)
        .open(path)?;
    let metadata = file.metadata()?;
    if !metadata.is_file() || metadata.uid() != unsafe { libc::geteuid() } {
        return Err(io::Error::new(
            io::ErrorKind::PermissionDenied,
            "Invalid MCP session lock",
        ));
    }
    Ok(file)
}

fn check_directory(path: &Path) -> io::Result<()> {
    let metadata = path.symlink_metadata()?;
    if !metadata.is_dir()
        || metadata.uid() != unsafe { libc::geteuid() }
        || metadata.mode() & 0o077 != 0
    {
        return Err(io::Error::new(
            io::ErrorKind::PermissionDenied,
            "Invalid MCP session directory",
        ));
    }
    Ok(())
}

fn count_locked(directory: &Path) -> io::Result<usize> {
    let mut active = 0;
    for entry in directory.read_dir()? {
        let entry = entry?;
        if !entry
            .file_name()
            .as_encoded_bytes()
            .starts_with(PREFIX.as_bytes())
        {
            continue;
        }
        let path = entry.path();
        let Ok(file) = open_lock(&path, false) else {
            continue;
        };
        match file.try_lock() {
            Err(TryLockError::WouldBlock) => active += 1,
            Ok(()) => {
                let _ = fs::remove_file(path);
            }
            Err(TryLockError::Error(_)) => {}
        }
    }
    Ok(active)
}

pub(super) fn register(vault: &Path) -> io::Result<NamedTempFile> {
    let directory = vault.canonicalize()?.join(DIRECTORY);
    match fs::DirBuilder::new().mode(0o700).create(&directory) {
        Ok(()) => {}
        Err(error) if error.kind() == io::ErrorKind::AlreadyExists => {}
        Err(error) => return Err(error),
    }
    check_directory(&directory)?;
    // Hold the registry lock until the new session file is exclusively locked.
    let registry = open_lock(&directory.join("registry.lock"), true)?;
    registry.lock()?;
    count_locked(&directory)?;
    let session = Builder::new().prefix(PREFIX).tempfile_in(&directory)?;
    session.as_file().lock()?;
    Ok(session)
}

pub(super) fn count(vault: &Path) -> io::Result<usize> {
    let directory = vault.join(DIRECTORY);
    match check_directory(&directory) {
        Ok(()) => {}
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(0),
        Err(error) => return Err(error),
    }
    let registry = open_lock(&directory.join("registry.lock"), true)?;
    registry.lock()?;
    count_locked(&directory)
}
