use super::*;
use serde::Deserialize;

pub(super) type StagedAttachment = (String, NamedTempFile, Option<String>);

pub(super) const MAX_ATTACHMENTS: usize = 64;

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Attachment {
    pub path: PathBuf,
    pub kind: String,
    #[serde(default)]
    pub original_filename: Option<String>,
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
        files: &[StagedAttachment],
        replace_inline_image: bool,
    ) -> Result<Capture> {
        let seq: i64 = tx.query_row("SELECT seq FROM captures WHERE id = ?", [id], |row| {
            row.get(0)
        })?;
        tx.execute(
            "DELETE FROM capture_attachments WHERE capture = ? AND (? OR (kind != ? AND kind NOT IN (?, ?, ?, ?)))",
            params![seq, replace_inline_image, note_inline_image::KIND,
                LinkCover::Custom.kind(), LinkCover::Page.kind(), LinkCover::Screenshot.kind(), LINK_FAVICON_KIND],
        )?;
        let mut position = 0;
        for (kind, file, original) in files {
            validate_kind(kind)?;
            let name = file
                .path()
                .file_name()
                .and_then(|name| name.to_str())
                .context("invalid managed file name")?;
            let reserved = if kind == note_inline_image::KIND {
                Some(MAX_ATTACHMENTS)
            } else if kind == LINK_FAVICON_KIND {
                Some(MAX_CAPTURE_ATTACHMENTS - 1)
            } else {
                link_cover_position(kind)
            };
            tx.execute(
                "INSERT INTO capture_attachments VALUES (?,?,?,?,?)",
                params![seq, reserved.unwrap_or(position), name, kind, original],
            )?;
            if reserved.is_none() {
                position += 1;
            }
        }
        let primary_file = files.iter().find(|(kind, _, _)| {
            kind != note_inline_image::KIND
                && !is_link_cover(kind)
                && !is_reader_sidecar(kind)
                && kind != LINK_FAVICON_KIND
        });
        let primary = primary_file
            .and_then(|(_, file, _)| file.path().file_name())
            .and_then(|name| name.to_str());
        // This update also advances the capture revision, even when only a secondary file changed.
        tx.execute(
            "UPDATE captures SET file = ?, original_filename = ? WHERE seq = ?",
            params![
                primary,
                primary_file.and_then(|(_, _, name)| name.as_deref()),
                seq
            ],
        )?;
        self.read(tx, id)
    }
}

pub(super) fn validate_display_name(name: Option<&str>) -> Result<Option<&str>> {
    if let Some(name) = name {
        ensure!(
            !name.trim().is_empty()
                && name.len() <= 1024
                && name != "."
                && name != ".."
                && !name.contains(['/', '\\'])
                && !name.chars().any(char::is_control),
            "invalid original filename"
        );
    }
    Ok(name)
}

pub(super) fn source_name(path: &Path) -> Option<&str> {
    validate_display_name(path.file_name().and_then(|part| part.to_str()))
        .ok()
        .flatten()
}

pub(super) fn display_name(name: Option<&str>, source: &Path) -> Result<Option<String>> {
    Ok(validate_display_name(name)?
        .or_else(|| source_name(source))
        .map(str::to_owned))
}
