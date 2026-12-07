use super::*;
use std::io::{Cursor, Read, Write};

pub(super) const KIND: &str = "note_inline_image";
pub(super) const MAX_BYTES: u64 = 20 * 1024 * 1024;
const MAX_PIXELS: u64 = 16 * 1024 * 1024;

pub(super) fn accepts_image(kind: &str, body: &str) -> bool {
    matches!(kind, "note" | "markdown" | "md")
        && body
            .split([
                '\r', '\n', '\u{b}', '\u{c}', '\u{85}', '\u{2028}', '\u{2029}',
            ])
            .any(|line| {
                matches!(
                    line,
                    "![Pasted image](scrollable-inline:note-image)"
                        | "![Pasted image](scrollable-inline:note-image-small)"
                        | "![Pasted image](scrollable-inline:note-image-medium)"
                        | "![Pasted image](scrollable-inline:note-image-full)"
                )
            })
}

pub(super) fn png_bytes(file: File) -> Result<Vec<u8>> {
    ensure!(
        file.metadata()?.len() <= MAX_BYTES,
        "inline note PNG exceeds 20 MiB"
    );
    let mut bytes = Vec::new();
    file.take(MAX_BYTES + 1).read_to_end(&mut bytes)?;
    ensure!(
        bytes.len() as u64 <= MAX_BYTES,
        "inline note PNG exceeds 20 MiB"
    );

    let mut decoder = png::Decoder::new(Cursor::new(&bytes));
    let header = decoder
        .read_header_info()
        .context("invalid inline note PNG")?;
    ensure!(
        u64::from(header.width) * u64::from(header.height) <= MAX_PIXELS,
        "inline note PNG exceeds the pixel limit"
    );
    let mut reader = decoder.read_info().context("invalid inline note PNG")?;
    ensure!(
        reader.info().animation_control.is_none(),
        "inline note PNG must be static"
    );
    while reader
        .next_interlaced_row()
        .context("invalid inline note PNG")?
        .is_some()
    {}
    reader.finish().context("invalid inline note PNG")?;
    Ok(bytes)
}

impl Store {
    pub(super) fn stage_inline_image(&self, source: &Path) -> Result<NamedTempFile> {
        let bytes = png_bytes(replica::regular_file(source)?)?;
        let mut staged = tempfile::Builder::new()
            .suffix(".png")
            .tempfile_in(&self.files)?;
        staged.write_all(&bytes)?;
        staged.as_file().sync_all()?;
        File::open(&self.files)?.sync_all()?;
        Ok(staged)
    }

    pub(super) fn set_inline_image(
        &self,
        tx: &Transaction<'_>,
        id: &str,
        file: Option<&NamedTempFile>,
    ) -> Result<()> {
        let removed = tx.execute(
            "DELETE FROM capture_attachments
             WHERE capture = (SELECT seq FROM captures WHERE id = ?) AND kind = ?",
            params![id, KIND],
        )?;
        if let Some(file) = file {
            let name = file
                .path()
                .file_name()
                .and_then(|name| name.to_str())
                .context("invalid managed file name")?;
            tx.execute(
                "INSERT INTO capture_attachments(capture, position, file, kind)
                 SELECT seq, ?, ?, ? FROM captures WHERE id = ?",
                params![attachments::MAX_ATTACHMENTS, name, KIND, id],
            )?;
        }
        if removed == 0 && file.is_none() {
            return Ok(());
        }
        // The ordinary capture update already marks the replica revision dirty.
        tx.execute(
            "UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
             WHERE capture_id = ?",
            [id],
        )?;
        Ok(())
    }
}
