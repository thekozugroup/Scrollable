use std::{
    collections::BTreeSet,
    fs::{self, File, OpenOptions, TryLockError},
    io,
    os::unix::fs::{DirBuilderExt, MetadataExt, OpenOptionsExt},
    path::Path,
};
use tempfile::{Builder, NamedTempFile};

const DIRECTORY: &str = ".mcp-sessions";
const PREFIX: &str = "session-";
const RECIPIENTS: [(&str, &[&str]); 4] = [
    ("claude", &["claude-ai", "Claude Desktop", "claude-desktop"]),
    ("codex", &["Codex", "codex-mcp-client"]),
    ("cursor", &["Cursor", "cursor-vscode"]),
    ("vsCode", &["vscode", "VS Code", "Visual Studio Code"]),
];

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

fn status_locked(directory: &Path) -> io::Result<(usize, BTreeSet<&'static str>)> {
    let mut active = 0;
    let mut recipients = BTreeSet::new();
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
            Err(TryLockError::WouldBlock) => {
                active += 1;
                if let Some(suffix) = path.extension().and_then(|suffix| suffix.to_str()) {
                    recipients.extend(
                        RECIPIENTS
                            .iter()
                            .map(|(key, _)| *key)
                            .filter(|key| *key == suffix),
                    );
                }
            }
            Ok(()) => {
                let _ = fs::remove_file(path);
            }
            Err(TryLockError::Error(_)) => {}
        }
    }
    Ok((active, recipients))
}

pub(super) fn recipient(name: &str) -> Option<&'static str> {
    RECIPIENTS.iter().find_map(|(key, aliases)| {
        aliases
            .iter()
            .any(|alias| name.eq_ignore_ascii_case(alias))
            .then_some(*key)
    })
}

pub(super) fn register(vault: &Path, recipient: Option<&'static str>) -> io::Result<NamedTempFile> {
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
    status_locked(&directory)?;
    let suffix = recipient.map_or_else(String::new, |key| format!(".{key}"));
    let session = Builder::new()
        .prefix(PREFIX)
        .suffix(&suffix)
        .tempfile_in(&directory)?;
    session.as_file().lock()?;
    Ok(session)
}

pub(super) fn status(vault: &Path) -> io::Result<(usize, BTreeSet<&'static str>)> {
    let directory = vault.join(DIRECTORY);
    match check_directory(&directory) {
        Ok(()) => {}
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok((0, BTreeSet::new())),
        Err(error) => return Err(error),
    }
    let registry = open_lock(&directory.join("registry.lock"), true)?;
    registry.lock()?;
    status_locked(&directory)
}
