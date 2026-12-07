use std::{
    io::Read,
    path::{Path, PathBuf},
    process::{Command, Stdio},
    time::{Duration, Instant},
};

pub fn bundled_preview_helper() -> Option<PathBuf> {
    let executable = std::env::current_exe().ok()?.canonicalize().ok()?;
    let directory = executable.parent()?;
    if directory.file_name()? != "Helpers"
        || directory.parent()?.file_name()? != "Contents"
        || directory.parent()?.parent()?.extension()? != "app"
    {
        return None;
    }
    let helper = directory.join("scrollable-preview");
    helper.is_file().then_some(helper)
}

pub(super) fn read(file: &Path, kind: &str, deadline: Instant) -> Option<String> {
    if !matches!(kind, "pdf" | "image" | "file") {
        return None;
    }
    const TEXT_LIMIT: usize = 2 * 1024 * 1024;
    let timeout_ms = deadline.checked_duration_since(Instant::now())?.as_millis();
    if timeout_ms == 0 {
        return None;
    }
    let mut child = Command::new(bundled_preview_helper()?)
        .arg("--extract-text")
        .arg(kind)
        .arg(file)
        .arg(
            timeout_ms
                .min(Duration::from_secs(10).as_millis())
                .to_string(),
        )
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()
        .ok()?;
    let mut bytes = Vec::new();
    let output = child.stdout.take().expect("stdout is piped");
    let read = output.take((TEXT_LIMIT + 1) as u64).read_to_end(&mut bytes);
    if read.is_err() || bytes.len() > TEXT_LIMIT {
        let _ = child.kill();
    }
    if !child.wait().ok()?.success() || read.is_err() || bytes.len() > TEXT_LIMIT {
        return None;
    }
    let body = String::from_utf8(bytes).ok()?;
    (!body.trim().is_empty() && !body.contains('\0')).then_some(body)
}
