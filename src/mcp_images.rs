use super::{base64, open_attachment, structured};
use anyhow::{ensure, Context, Result};
pub(super) use scrollable::bundled_preview_helper as helper;
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    fs::File,
    io::Read,
    path::Path,
    process::{Command, Stdio},
};

pub(super) const BYTE_LIMIT: usize = 8 * 1024 * 1024;
pub(super) const SOURCE_LIMIT: u64 = 64 * 1024 * 1024;
pub(super) const CAPTURE_LIMIT: usize = 20;

pub(super) fn is_pdf(path: &Path) -> bool {
    path.extension()
        .and_then(|value| value.to_str())
        .is_some_and(|value| value.eq_ignore_ascii_case("pdf"))
}

fn pdf_thumbnail(attachments: &Value, pdf_index: usize) -> Option<&Value> {
    let items = attachments.as_array()?;
    let thumbnail = items.get(pdf_index.checked_add(1)?)?;
    (thumbnail["kind"] == scrollable::PDF_THUMBNAIL_KIND
        && thumbnail["path"].as_str().is_some_and(|path| {
            Path::new(path)
                .extension()
                .is_some_and(|ext| ext.eq_ignore_ascii_case("png"))
        }))
    .then_some(thumbnail)
}

fn is_image(path: &Path) -> bool {
    path.extension()
        .and_then(|ext| ext.to_str())
        .is_some_and(|ext| {
            matches!(
                ext.to_ascii_lowercase().as_str(),
                "png"
                    | "jpeg"
                    | "jpg"
                    | "gif"
                    | "webp"
                    | "heic"
                    | "heif"
                    | "tif"
                    | "tiff"
                    | "bmp"
                    | "avif"
            )
        })
}

pub(super) fn signature(bytes: &[u8]) -> Option<&'static str> {
    if bytes.starts_with(b"\x89PNG\r\n\x1a\n") {
        Some("image/png")
    } else if bytes.starts_with(&[0xff, 0xd8, 0xff]) {
        Some("image/jpeg")
    } else if bytes.starts_with(b"GIF87a") || bytes.starts_with(b"GIF89a") {
        Some("image/gif")
    } else if bytes.starts_with(b"RIFF") && bytes.get(8..12) == Some(b"WEBP") {
        Some("image/webp")
    } else if bytes.starts_with(b"II*\0") || bytes.starts_with(b"MM\0*") {
        Some("image/tiff")
    } else if bytes.starts_with(b"BM") && bytes.len() >= 14 {
        Some("image/bmp")
    } else if bytes.get(4..8) == Some(b"ftyp") {
        match bytes.get(8..12) {
            Some(b"avif" | b"avis") => Some("image/avif"),
            Some(b"heic" | b"heix" | b"hevc" | b"hevx") => Some("image/heic"),
            Some(b"mif1" | b"msf1") => Some("image/heif"),
            _ => None,
        }
    } else {
        None
    }
}

fn bounded(mut file: impl Read, limit: usize) -> Result<Vec<u8>> {
    let mut bytes = Vec::new();
    (&mut file)
        .take((limit + 1) as u64)
        .read_to_end(&mut bytes)?;
    ensure!(
        bytes.len() <= limit,
        "Image exceeds the remaining inline byte budget"
    );
    Ok(bytes)
}

struct RenderedImage {
    bytes: Vec<u8>,
    mime: &'static str,
}

impl RenderedImage {
    fn block(&self) -> Value {
        json!({"type":"image","mimeType":self.mime,"data":base64(&self.bytes)})
    }
}

fn render(file: File, size: u64, limit: usize, png: bool) -> Result<RenderedImage> {
    let bytes = if size == 0 {
        bounded(file, limit)?
    } else {
        ensure!(
            file.metadata()?.len() <= SOURCE_LIMIT,
            "Image source exceeds 64 MiB"
        );
        let helper = helper().context("Image preview helper is unavailable")?;
        let mut command = Command::new(helper);
        command.arg(size.to_string());
        if png {
            command.arg("--png");
        }
        let mut child = command
            .stdin(Stdio::from(file))
            .stdout(Stdio::piped())
            .stderr(Stdio::null())
            .spawn()?;
        let output = bounded(child.stdout.take().context("Missing image output")?, limit);
        if output.is_err() {
            let _ = child.kill();
        }
        let status = child.wait()?;
        let bytes = output?;
        ensure!(status.success(), "Could not decode the managed image");
        bytes
    };
    let mime = signature(&bytes).context("Unsupported or invalid image encoding")?;
    ensure!(
        mime == "image/png" || (!png && (size == 0 || mime == "image/jpeg")),
        "Invalid preview output encoding"
    );
    Ok(RenderedImage { bytes, mime })
}

pub(super) fn read_verified_image(
    bytes: &[u8],
    mime: &'static str,
    uri: &str,
    size: Option<u64>,
    png: bool,
    original_dimensions: Option<(u64, u64)>,
) -> Result<Vec<Value>> {
    use std::io::{Seek, Write};

    let rendered;
    let (bytes, mime, label) = if let Some(size) = size {
        let mut snapshot = tempfile::tempfile()?;
        snapshot.write_all(bytes)?;
        snapshot.rewind()?;
        rendered = render(snapshot, size, BYTE_LIMIT, png)?;
        (&rendered.bytes[..], rendered.mime, "Image preview")
    } else {
        (bytes, mime, "Original image")
    };
    let mut content = Vec::with_capacity(2);
    let dimensions = original_dimensions.filter(|_| size.is_none()).or_else(|| {
        let encoded = imagesize::blob_size(bytes).ok()?;
        Some((encoded.width as u64, encoded.height as u64))
    });
    if let Some((width, height)) = dimensions {
        content.push(json!({"type":"text","text":format!("{label} ({width} × {height}): {uri}")}));
    }
    content.push(json!({"type":"image","mimeType":mime,"data":base64(bytes)}));
    Ok(content)
}

pub(super) fn read_visual(
    store: &Store,
    vault: &Path,
    id: &str,
    index: usize,
    size: u64,
    pdf_preview: bool,
) -> Result<Option<Value>> {
    let capture = store.call("read", &json!({"id":id}))?;
    let attachments = &capture["attachments"];
    let attachment = &attachments[index];
    let mut path = Path::new(
        attachment["path"]
            .as_str()
            .context("Capture has no attachment")?,
    );
    if pdf_preview {
        ensure!(is_pdf(path), "Preview URI requires a PDF attachment");
        if let Some(thumbnail) = pdf_thumbnail(attachments, index) {
            path = Path::new(thumbnail["path"].as_str().unwrap());
        } else {
            ensure!(size != 0, "Generated PDF previews have no original bytes. Read the attachment URI for the original PDF.");
        }
    } else if !is_image(path) {
        return Ok(None);
    }
    Ok(Some(
        render(
            open_attachment(vault, path)?,
            size,
            BYTE_LIMIT,
            pdf_preview || attachment["kind"] == scrollable::PDF_THUMBNAIL_KIND,
        )?
        .block(),
    ))
}

pub(super) fn read_error(id: Value, message: &str) -> Value {
    json!({"jsonrpc":"2.0","id":id,"result":{"content":[{"type":"text","text":message}],"isError":true}})
}

pub(super) fn get_previews(id: Value, mut value: Value, vault: &Path, size: u64) -> Value {
    let mut budget = BYTE_LIMIT;
    let mut blocks = Vec::new();
    let mut warnings = Vec::new();
    let items = value["data"]["items"].as_array().unwrap();
    for item in items {
        let attachments = item["capture"]["attachments"]
            .as_array()
            .map_or(&[][..], Vec::as_slice);
        let cover =
            scrollable::preferred_link_cover(item["capture"]["link_cover"].as_str(), attachments);
        for (index, attachment) in attachments.iter().enumerate() {
            if attachment["kind"] == scrollable::PDF_THUMBNAIL_KIND
                || attachment["kind"] == scrollable::LINK_FAVICON_KIND
                || (attachment["kind"]
                    .as_str()
                    .is_some_and(scrollable::is_link_cover)
                    && Some(index) != cover)
            {
                continue;
            }
            let Some(mut path) = attachment["path"]
                .as_str()
                .map(Path::new)
                .filter(|path| is_image(path) || is_pdf(path))
            else {
                continue;
            };
            let png = is_pdf(path);
            if png {
                if let Some(thumbnail) = pdf_thumbnail(&item["capture"]["attachments"], index) {
                    path = Path::new(thumbnail["path"].as_str().unwrap());
                }
            }
            let uri = attachment["preview_uri"]
                .as_str()
                .or_else(|| attachment["uri"].as_str())
                .unwrap_or_default();
            if budget == 0 {
                warnings.push(json!({"code":"image_budget_exceeded","message":"Image preview batch reached its byte limit.",
                    "details":{"id":item["id"],"uri":uri}}));
                continue;
            }
            match open_attachment(vault, path).and_then(|file| render(file, size, budget, png)) {
                Ok(image) => {
                    budget -= image.bytes.len();
                    blocks.push(json!({"type":"resource_link","uri":uri,"name":"Image preview","mimeType":image.mime}));
                    blocks.push(image.block());
                }
                Err(error) => {
                    let code = if error.to_string().contains("inline byte budget") {
                        "image_budget_exceeded"
                    } else {
                        "image_unavailable"
                    };
                    warnings.push(json!({"code":code,"message":format!("{error:#}"),
                        "details":{"id":item["id"],"uri":uri}}));
                }
            }
        }
    }
    value["warnings"] = Value::Array(warnings);
    let mut response = structured(id, value);
    response["result"]["content"]
        .as_array_mut()
        .unwrap()
        .extend(blocks);
    response
}
