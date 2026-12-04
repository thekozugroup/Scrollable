use super::{Context, Path, Result, Store, Value};
use serde_json::json;

pub(super) fn perform(
    command: &str,
    vault: &Path,
    id: &str,
    primary: bool,
) -> Result<(Value, Option<Value>)> {
    let error = |code: &str, message: &str| {
        Ok((
            Value::Null,
            Some(json!({"code":code,"message":message,"retryable":false,"details":{"id":id}})),
        ))
    };
    if id.is_empty()
        || id.len() > 128
        || id.trim() != id
        || id.contains(['/', '?', '#', ':'])
        || id.chars().any(char::is_control)
    {
        return error("invalid_input", "Invalid capture ID.");
    }
    if !vault.join("scrollable.sqlite3").is_file() {
        return error(
            "vault_unavailable",
            "Selected Scrollable vault does not exist.",
        );
    }
    let vault = vault.canonicalize()?;
    if std::fs::symlink_metadata(vault.join("scrollable.sqlite3"))?.is_symlink() {
        return error(
            "vault_invalid",
            "The selected library database is a symlink.",
        );
    }

    let store = Store::open(&vault)?;
    let capture = match store.call("read", &json!({"id":id})) {
        Ok(capture) => capture,
        Err(error)
            if matches!(
                error.downcast_ref::<rusqlite::Error>(),
                Some(rusqlite::Error::QueryReturnedNoRows)
            ) =>
        {
            return Ok((
                Value::Null,
                Some(
                    json!({"code":"not_found","message":format!("No capture with ID {id} exists in this vault."),"retryable":false,"details":{"id":id}}),
                ),
            ));
        }
        Err(error) => return Err(error),
    };
    if command == "capture.open" {
        let uri = open_uri(&vault, id)?;
        let executable = std::env::current_exe()?;
        let app = executable
            .ancestors()
            .find(|path| path.extension().is_some_and(|ext| ext == "app"));
        if let Some(app) = app {
            run_open(&["-a".as_ref(), app.as_os_str(), uri.as_ref()])?;
        } else {
            run_open(&[
                "-b".as_ref(),
                "org.thekozugroup.Scrollable".as_ref(),
                uri.as_ref(),
            ])?;
        }
        return Ok((json!({"action":"opened","id":id,"uri":uri}), None));
    }
    let files = vault.join("files");
    let path = if primary {
        let Some(path) = capture["file"].as_str().map(Path::new) else {
            return error(
                "content_unavailable",
                "This capture has no primary attachment to reveal.",
            );
        };
        #[cfg(unix)]
        if super::mcp::open_attachment(&vault, path).is_err() {
            return error(
                "content_unavailable",
                "The primary attachment is missing or outside the managed files folder.",
            );
        }
        path
    } else {
        &files
    };
    run_open(&["-R".as_ref(), path.as_os_str()])?;
    Ok((json!({"action":"revealed","id":id,"path":path}), None))
}

#[cfg(target_os = "macos")]
fn open_uri(vault: &Path, id: &str) -> Result<String> {
    use sha2::{Digest, Sha256};
    use std::os::unix::fs::MetadataExt;
    let path = vault.to_str().context("Vault path must be UTF-8")?;
    let info = vault.join("scrollable.sqlite3").metadata()?;
    // Bind the route to the database's filesystem identity, independent of path normalization.
    let bytes = format!("{}:{}", info.dev() as i32, info.ino());
    let token = format!("{:x}", Sha256::digest(bytes));
    Ok(format!(
        "scrollable://capture-reader?id={}&vault={}&token={token}",
        encode(id),
        encode(path)
    ))
}

#[cfg(target_os = "macos")]
fn encode(value: &str) -> String {
    use std::fmt::Write;
    let mut encoded = String::new();
    for byte in value.bytes() {
        if byte.is_ascii_alphanumeric() || b"-._~".contains(&byte) {
            encoded.push(char::from(byte));
        } else {
            write!(encoded, "%{byte:02X}").unwrap();
        }
    }
    encoded
}

#[cfg(not(target_os = "macos"))]
fn open_uri(_: &Path, _: &str) -> Result<String> {
    anyhow::bail!("Capture opening requires macOS")
}

fn run_open(arguments: &[&std::ffi::OsStr]) -> Result<()> {
    let output = std::process::Command::new("/usr/bin/open")
        .args(arguments)
        .output()
        .context("Dispatch to macOS")?;
    anyhow::ensure!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr).trim()
    );
    Ok(())
}
