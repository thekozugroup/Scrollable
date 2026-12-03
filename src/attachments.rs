use super::*;
use serde::Deserialize;

pub(super) const MAX_ATTACHMENTS: usize = 64;

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Attachment {
    pub path: PathBuf,
    pub kind: String,
}

pub(super) fn validate_kind(kind: &str) -> Result<()> {
    ensure!(
        !kind.trim().is_empty() && kind.len() <= 64 && !kind.chars().any(char::is_control),
        "invalid attachment kind"
    );
    Ok(())
}

impl Store {
    pub(super) fn write_attachment_set(
        &self,
        tx: &Transaction<'_>,
        id: &str,
        files: &[(String, NamedTempFile)],
    ) -> Result<Capture> {
        let seq: i64 = tx.query_row("SELECT seq FROM captures WHERE id = ?", [id], |row| {
            row.get(0)
        })?;
        tx.execute("DELETE FROM capture_attachments WHERE capture = ?", [seq])?;
        for (position, (kind, file)) in files.iter().enumerate() {
            validate_kind(kind)?;
            let name = file
                .path()
                .file_name()
                .and_then(|name| name.to_str())
                .context("invalid managed file name")?;
            tx.execute(
                "INSERT INTO capture_attachments VALUES (?,?,?,?)",
                params![seq, position, name, kind],
            )?;
        }
        let primary = files
            .first()
            .and_then(|(_, file)| file.path().file_name())
            .and_then(|name| name.to_str());
        // This update also advances the capture revision, even when only a secondary file changed.
        tx.execute(
            "UPDATE captures SET file = ? WHERE seq = ?",
            params![primary, seq],
        )?;
        self.read(tx, id)
    }
}
