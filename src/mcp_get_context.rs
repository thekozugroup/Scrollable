use super::{attachment_role, note_body, open_attachment};
use crate::cli_find::bounded_text_section;
use serde_json::{json, Value};
use std::{io::Read, path::Path};
use unicode_segmentation::UnicodeSegmentation;
const SECTION_LIMIT: usize = 1024 * 1024;
const BATCH_OUTPUT_LIMIT: usize = 24 * 1024 * 1024;

pub(super) fn original_mime(path: &Path) -> Option<&'static str> {
    Some(
        match path.extension()?.to_str()?.to_ascii_lowercase().as_str() {
            "txt" | "text" => "text/plain",
            "md" | "markdown" => "text/markdown",
            "json" => "application/json",
            "csv" => "text/csv",
            "tsv" => "text/tab-separated-values",
            "html" | "htm" | "xhtml" => "text/html",
            "css" => "text/css",
            "xml" => "application/xml",
            "svg" => "image/svg+xml",
            "rtf" => "text/rtf",
            "js" => "text/javascript",
            "ics" => "text/calendar",
            "vtt" => "text/vtt",
            _ => return None,
        },
    )
}

pub(super) struct Budget {
    read: u64,
    output: usize,
}

impl Budget {
    pub(super) fn new() -> Self {
        Self {
            read: 32 * 1024 * 1024,
            output: BATCH_OUTPUT_LIMIT,
        }
    }

    pub(super) fn capture(&mut self, vault: &Path, capture: &Value) -> Value {
        let mut sections = Vec::new();
        if let Some(body) = note_body(capture) {
            let mut section = self.excerpt("note", "text/markdown", body, body.len() as u64);
            section["fileId"] = json!("note");
            sections.push(section);
        }
        let mut has_reader_markdown = false;
        let mut has_image_ocr = false;
        for (index, attachment) in capture["attachments"]
            .as_array()
            .into_iter()
            .flatten()
            .enumerate()
        {
            let Some(path) = attachment["path"].as_str().map(Path::new) else {
                continue;
            };
            let kind = attachment["kind"].as_str().unwrap_or_default();
            let role = attachment_role(kind);
            let mime = match kind {
                scrollable::IMAGE_OCR_KIND => {
                    has_image_ocr = true;
                    "text/plain"
                }
                scrollable::PDF_TEXT_KIND => "text/plain",
                scrollable::READER_MARKDOWN_KIND => {
                    has_reader_markdown = true;
                    "text/markdown"
                }
                scrollable::READER_METADATA_KIND | scrollable::VIDEO_PREVIEW_METADATA_KIND => {
                    "application/json"
                }
                _ if role == "original" => {
                    let Some(mime) = original_mime(path) else {
                        continue;
                    };
                    if attachment["mimeType"]
                        .as_str()
                        .is_some_and(|detected| detected != mime)
                    {
                        continue;
                    }
                    mime
                }
                _ => continue,
            };
            let mut section =
                self.attachment(vault, path, role, mime, attachment["sizeBytes"].as_u64());
            section["fileId"] = capture["files"][index]["id"].clone();
            sections.push(section);
        }
        if !has_image_ocr && capture["kind"] == "image" {
            if let Some(body) = capture["body"].as_str().filter(|body| !body.is_empty()) {
                sections.push(self.excerpt("body", "text/plain", body, body.len() as u64));
            }
        }
        if !has_reader_markdown {
            if let Some(text) = capture["reader_article"]["text"]
                .as_str()
                .filter(|text| !text.is_empty())
            {
                sections.push(self.excerpt("readerText", "text/plain", text, text.len() as u64));
            }
        }
        let complete = sections
            .iter()
            .all(|section| section["available"] == true && section["truncated"] == false);
        json!({"complete":complete,"sections":sections})
    }

    fn attachment(
        &mut self,
        vault: &Path,
        path: &Path,
        kind: &str,
        mime: &str,
        size: Option<u64>,
    ) -> Value {
        let mut known_size = size;
        let prefix = (|| {
            let mut file = open_attachment(vault, path).map_err(|_| "content_unavailable")?;
            let size = file.metadata().map_err(|_| "content_unavailable")?.len();
            known_size = Some(size);
            if size > self.read || (size > 0 && self.output == 0) {
                return Err("context_budget_exceeded");
            }
            self.read -= size;
            let prefix = utf8_prefix(&mut file, size, self.output.min(SECTION_LIMIT))?;
            Ok(self.excerpt(kind, mime, &prefix, size))
        })();
        prefix.unwrap_or_else(|code| {
            let mut section = json!({"kind":kind,"mimeType":mime,"available":false,"truncated":false,"errorCode":code});
            if let Some(size) = known_size {
                section["sizeBytes"] = json!(size);
            }
            section
        })
    }

    fn excerpt(&mut self, kind: &str, mime: &str, text: &str, size: u64) -> Value {
        let (text, bom_bytes) = text
            .strip_prefix('\u{feff}')
            .map_or((text, 0), |stripped| (stripped, 3));
        let mut section = bounded_text_section(
            kind,
            mime,
            text,
            size - bom_bytes,
            self.output.min(SECTION_LIMIT),
        );
        section["sizeBytes"] = json!(size);
        self.output -= section["text"].as_str().unwrap_or_default().len();
        section
    }
}

// Validate the whole file within the batch read budget. Keep only the response prefix.
fn utf8_prefix(file: &mut std::fs::File, size: u64, limit: usize) -> Result<String, &'static str> {
    let mut remaining = size;
    let mut buffer = [0; 16 * 1024];
    let mut tail = 0;
    let mut prefix = String::new();
    let mut capped = false;
    while remaining > 0 {
        let count = remaining.min((buffer.len() - tail) as u64) as usize;
        file.read_exact(&mut buffer[tail..tail + count])
            .map_err(|_| "content_unavailable")?;
        remaining -= count as u64;
        let bytes = &buffer[..tail + count];
        let valid = match std::str::from_utf8(bytes) {
            Ok(_) => bytes.len(),
            Err(error) if error.error_len().is_none() && remaining > 0 => error.valid_up_to(),
            Err(_) => return Err("invalid_encoding"),
        };
        let text = std::str::from_utf8(&bytes[..valid]).map_err(|_| "invalid_encoding")?;
        if !capped {
            let available = limit + 7 - prefix.len();
            let end = text.floor_char_boundary(available.min(text.len()));
            prefix.push_str(&text[..end]);
            capped = end < text.len();
        }
        tail = bytes.len() - valid;
        buffer.copy_within(valid..valid + tail, 0);
    }
    if file.metadata().map_err(|_| "content_unavailable")?.len() != size {
        return Err("content_unavailable");
    }
    if capped {
        if let Some((start, _)) = prefix.grapheme_indices(true).next_back() {
            prefix.truncate(start);
        }
    }
    Ok(prefix)
}
