use super::{optional, required};
use anyhow::{ensure, Context, Result};
use oximedia_image::{
    jpeg::{JpegDecoder, JpegEncoder, JpegQuality},
    ColorSpace, ImageData, ImageFrame, PixelType,
};
use serde_json::{json, Map, Value};
use std::{
    fs,
    io::{BufReader, Read},
    path::{Path, PathBuf},
    process::Command,
};

/// Opt-in import compression. The original file stays the default, and a
/// compressed file replaces it only when the encoder succeeds and the result is smaller.
pub fn prepare(args: &Map<String, Value>) -> Result<Value> {
    let source = PathBuf::from(required(args, "file")?);
    let storage = optional(args, "storage")?.unwrap_or("original");
    let mode = Mode::parse(storage)?;
    let info = fs::metadata(&source).context("import file")?;
    ensure!(info.is_file(), "import file must be a regular file");
    let source_bytes = info.len();
    if mode == Mode::Original || source_bytes == 0 || source_bytes > MAX_BYTES {
        let reason = if mode == Mode::Original {
            "original"
        } else if source_bytes == 0 {
            "empty"
        } else {
            "too_large"
        };
        return Ok(report(&source, storage, "original", reason, source_bytes, source_bytes, None));
    }
    if !known_extension(&source) {
        return Ok(report(&source, storage, "original", "unsupported", source_bytes, source_bytes, None));
    }
    if extension(&source) == "png" {
        return prepare_png(&source, storage, mode, source_bytes);
    }
    let Some((ffmpeg, ffprobe)) = tools() else {
        return Ok(report(&source, storage, "original", "encoder_unavailable", source_bytes, source_bytes, None));
    };
    let probe = match inspect(&ffprobe, &source) {
        Ok(probe) => probe,
        Err(reason) => return Ok(report(&source, storage, "original", reason, source_bytes, source_bytes, None)),
    };
    let plan = match plan(&source, &probe, mode) {
        Some(plan) => plan,
        None => {
            return Ok(report(&source, storage, "original", probe.keep_reason, source_bytes, source_bytes, None));
        }
    };
    let directory = tempfile::Builder::new()
        .prefix("scrollable-import-")
        .tempdir()?;
    let output = directory.path().join(plan.filename);
    let encoded = match Command::new(&ffmpeg).args(&plan.args).arg(&output).output() {
        Ok(output) => output,
        Err(_) => return Ok(report(&source, storage, "original", "encode_failed", source_bytes, source_bytes, None)),
    };
    let output_bytes = fs::metadata(&output).ok().filter(|info| info.is_file()).map(|info| info.len());
    let usable = encoded.status.success()
        && output_bytes.is_some_and(|bytes| bytes > 0 && bytes < source_bytes)
        && inspect(&ffprobe, &output).is_ok_and(|media| !matches!(media.kind, Kind::Other));
    if !usable {
        let reason = if encoded.status.success() && output_bytes.is_some_and(|bytes| bytes >= source_bytes) {
            "not_smaller"
        } else {
            "encode_failed"
        };
        return Ok(report(&source, storage, "original", reason, source_bytes, source_bytes, None));
    }
    let bytes = output_bytes.unwrap_or(source_bytes);
    let kept = directory.keep();
    Ok(report(&kept.join(plan.filename), storage, "compressed", "smaller", source_bytes, bytes, Some(kept)))
}

fn prepare_png(source: &Path, storage: &str, mode: Mode, source_bytes: u64) -> Result<Value> {
    let keep = |reason| Ok(report(source, storage, "original", reason, source_bytes, source_bytes, None));
    let result = encode_png_as_jpeg(source, mode);
    let bytes = match result {
        Ok(bytes) => bytes,
        Err(error) => return keep(error),
    };
    if bytes.len() as u64 >= source_bytes {
        return keep("not_smaller");
    }
    let directory = tempfile::Builder::new().prefix("scrollable-import-").tempdir()?;
    fs::write(directory.path().join("stored.jpg"), &bytes)?;
    let kept = directory.keep();
    Ok(report(&kept.join("stored.jpg"), storage, "compressed", "smaller", source_bytes, bytes.len() as u64, Some(kept)))
}

fn encode_png_as_jpeg(source: &Path, mode: Mode) -> Result<Vec<u8>, &'static str> {
    let file = fs::File::open(source).map_err(|_| "encode_failed")?;
    let mut decoder = png::Decoder::new(BufReader::new(file.take(64 * 1024 * 1024)));
    decoder.set_transformations(png::Transformations::EXPAND);
    let header = decoder.read_header_info().map_err(|_| "unsupported")?;
    if header.bit_depth == png::BitDepth::Sixteen {
        return Err("hdr");
    }
    if u64::from(header.width) * u64::from(header.height) > 8_000_000 {
        return Err("too_large");
    }
    let mut reader = decoder.read_info().map_err(|_| "unsupported")?;
    if reader.info().animation_control.is_some() {
        return Err("animated");
    }
    let info = reader.info();
    if info.icc_profile.is_some() || info.exif_metadata.is_some()
        || (info.srgb.is_none() && (info.source_gamma.is_some() || info.source_chromaticities.is_some())) {
        return Err("color_or_orientation_metadata");
    }
    let mut pixels = vec![0; reader.output_buffer_size().ok_or("too_large")?];
    let frame = reader.next_frame(&mut pixels).map_err(|_| "encode_failed")?;
    reader.finish().map_err(|_| "encode_failed")?;
    pixels.truncate(frame.buffer_size());
    let (rgb, components) = match frame.color_type {
        png::ColorType::Rgb => (pixels, 3),
        png::ColorType::Grayscale => (pixels, 1),
        png::ColorType::Rgba | png::ColorType::GrayscaleAlpha => return Err("transparent"),
        _ => return Err("unsupported"),
    };
    let image = ImageFrame::new(0, frame.width, frame.height, PixelType::U8, components,
        if components == 1 { ColorSpace::Luma } else { ColorSpace::Srgb }, ImageData::interleaved(rgb));
    let bytes = JpegEncoder::new(JpegQuality::new(mode.rust_jpeg_quality())).encode(&image)
        .map_err(|_| "encode_failed")?;
    let verified = JpegDecoder::new().decode(&bytes).map_err(|_| "encode_failed")?;
    if verified.width != frame.width || verified.height != frame.height {
        return Err("encode_failed");
    }
    Ok(bytes)
}

const MAX_BYTES: u64 = 512 * 1024 * 1024;

#[derive(Clone, Copy, PartialEq, Eq)]
enum Mode {
    Original,
    High,
    Balanced,
    Small,
}

impl Mode {
    fn parse(value: &str) -> Result<Self> {
        Ok(match value {
            "original" => Self::Original,
            "high" => Self::High,
            "balanced" => Self::Balanced,
            "small" => Self::Small,
            _ => anyhow::bail!("storage must be original, high, balanced, or small"),
        })
    }

    fn jpeg_quality(self) -> &'static str {
        match self {
            Self::High => "3",
            Self::Balanced => "6",
            Self::Small | Self::Original => "10",
        }
    }

    fn rust_jpeg_quality(self) -> u8 {
        match self {
            Self::High => 92,
            Self::Balanced => 82,
            Self::Small | Self::Original => 66,
        }
    }

    fn webp_quality(self) -> &'static str {
        match self {
            Self::High => "85",
            Self::Balanced => "75",
            Self::Small | Self::Original => "55",
        }
    }

    fn crf(self) -> &'static str {
        match self {
            Self::High => "20",
            Self::Balanced => "26",
            Self::Small | Self::Original => "32",
        }
    }

    fn audio_rate(self) -> &'static str {
        match self {
            Self::High => "160k",
            Self::Balanced => "96k",
            Self::Small | Self::Original => "48k",
        }
    }
}

struct Media {
    kind: Kind,
    keep_reason: &'static str,
}

enum Kind {
    Still { alpha: bool },
    Video,
    Audio,
    Other,
}

struct Plan {
    filename: &'static str,
    args: Vec<String>,
}

fn tools() -> Option<(PathBuf, PathBuf)> {
    let ffmpeg = tool("ffmpeg")?;
    let ffprobe = tool("ffprobe")?;
    Some((ffmpeg, ffprobe))
}

fn tool(name: &str) -> Option<PathBuf> {
    let mut candidates = vec![
        PathBuf::from(format!("/opt/homebrew/bin/{name}")),
        PathBuf::from(format!("/usr/local/bin/{name}")),
    ];
    if let Some(path) = std::env::var_os("PATH") {
        candidates.extend(std::env::split_paths(&path).map(|dir| dir.join(name)));
    }
    candidates.into_iter().find(|path| path.is_file())
}

fn probe(ffprobe: &Path, file: &Path) -> Result<Media, &'static str> {
    let output = Command::new(ffprobe)
        .args(["-v", "error", "-protocol_whitelist", "file", "-print_format", "json", "-show_streams", "-show_format"])
        .arg(file)
        .output()
        .map_err(|_| "encode_failed")?;
    if !output.status.success() {
        return Err("unsupported");
    }
    let parsed: Value = serde_json::from_slice(&output.stdout).map_err(|_| "ambiguous")?;
    let format_name = parsed["format"]["format_name"].as_str().unwrap_or("");
    if format_name.is_empty() || remote_format(format_name) {
        return Err("ambiguous");
    }
    let streams = parsed["streams"].as_array().ok_or("ambiguous")?;
    if streams.iter().any(|stream| matches!(stream["codec_type"].as_str(), Some("subtitle" | "data" | "attachment")))
        || streams.iter().filter(|stream| stream["codec_type"] == "video").count() > 1
        || streams.iter().filter(|stream| stream["codec_type"] == "audio").count() > 1
    {
        return Err("extra_streams");
    }
    let video = streams.iter().find(|stream| stream["codec_type"] == "video");
    let audio = streams.iter().any(|stream| stream["codec_type"] == "audio");
    let Some(video) = video else {
        return Ok(Media {
            kind: if audio { Kind::Audio } else { Kind::Other },
            keep_reason: if audio { "audio" } else { "unsupported" },
        });
    };
    let codec = video["codec_name"].as_str().unwrap_or("");
    let pix = video["pix_fmt"].as_str().unwrap_or("");
    if pix.is_empty() {
        return Err("ambiguous");
    }
    if is_hdr(video) {
        return Err("hdr");
    }
    let frames = video["nb_frames"].as_str().and_then(|value| value.parse::<u64>().ok());
    let image = is_still_image(codec, file);
    if image {
        let frames = frames.filter(|count| *count > 0).or_else(|| count_frames(ffprobe, file));
        return match still_decision(frames) {
            "image" => Ok(Media {
                kind: Kind::Still { alpha: alpha_still(codec, file, pix) },
                keep_reason: "image",
            }),
            "animated" => Err("animated"),
            _ => Err("unknown_frames"),
        };
    }
    if !is_video_extension(file) {
        return Err("ambiguous");
    }
    if has_alpha(pix) {
        return Err("transparent");
    }
    Ok(Media { kind: Kind::Video, keep_reason: "video" })
}

fn inspect(ffprobe: &Path, file: &Path) -> Result<Media, &'static str> {
    probe(ffprobe, file)
}

fn is_still_image(codec: &str, file: &Path) -> bool {
    matches!(codec, "png" | "mjpeg" | "jpeg" | "ljpeg" | "gif" | "webp" | "bmp" | "tiff" | "apng" | "hevc")
        && matches!(
            extension(file).as_str(),
            "png" | "jpg" | "jpeg" | "gif" | "webp" | "bmp" | "tif" | "tiff" | "heic" | "heif" | "apng"
        )
}

fn alpha_still(codec: &str, file: &Path, pix: &str) -> bool {
    has_alpha(pix)
        || matches!(codec, "png" | "webp" | "gif" | "apng" | "tiff")
        || matches!(extension(file).as_str(), "png" | "webp" | "gif" | "tif" | "tiff" | "heic" | "heif")
}

fn has_alpha(pix: &str) -> bool {
    pix.contains("yuva")
        || matches!(
            pix,
            "rgba" | "bgra" | "argb" | "abgr" | "gbrap" | "ya8" | "ya16le" | "rgba64le" | "pal8"
        )
}

fn count_frames(ffprobe: &Path, file: &Path) -> Option<u64> {
    let output = Command::new(ffprobe)
        .args(["-v", "error", "-protocol_whitelist", "file", "-count_frames", "-select_streams", "v:0", "-show_entries", "stream=nb_read_frames", "-print_format", "json"])
        .arg(file)
        .output()
        .ok()?;
    if !output.status.success() {
        return None;
    }
    let parsed: Value = serde_json::from_slice(&output.stdout).ok()?;
    parsed["streams"][0]["nb_read_frames"].as_str()?.parse().ok()
}

fn plan(source: &Path, media: &Media, mode: Mode) -> Option<Plan> {
    let input = source.to_str()?.to_owned();
    let (filename, mut args) = match media.kind {
        Kind::Still { alpha: false } => ("stored.jpg", vec![
            "-frames:v".into(), "1".into(), "-q:v".into(), mode.jpeg_quality().into(),
        ]),
        Kind::Still { alpha: true } => ("stored.webp", vec![
            "-frames:v".into(), "1".into(), "-c:v".into(), "libwebp".into(), "-quality".into(), mode.webp_quality().into(),
        ]),
        Kind::Video => ("stored.mp4", vec![
            "-map".into(), "0:v:0".into(), "-map".into(), "0:a?".into(),
            "-c:v".into(), "libx264".into(), "-preset".into(), "veryfast".into(), "-crf".into(), mode.crf().into(),
            "-pix_fmt".into(), "yuv420p".into(), "-c:a".into(), "aac".into(), "-b:a".into(), mode.audio_rate().into(),
            "-movflags".into(), "+faststart".into(),
        ]),
        Kind::Audio => ("stored.m4a", vec!["-vn".into(), "-c:a".into(), "aac".into(), "-b:a".into(), mode.audio_rate().into()]),
        Kind::Other => return None,
    };
    let mut prefix = vec![
        "-y".into(), "-nostdin".into(), "-hide_banner".into(), "-loglevel".into(), "error".into(),
        "-protocol_whitelist".into(), "file".into(),
        "-timelimit".into(), if matches!(media.kind, Kind::Still { .. }) { "30" } else { "120" }.into(),
        "-i".into(), input,
    ];
    prefix.append(&mut args);
    Some(Plan { filename, args: prefix })
}

fn extension(file: &Path) -> String {
    file.extension().and_then(|ext| ext.to_str()).unwrap_or("").to_ascii_lowercase()
}

fn known_extension(file: &Path) -> bool {
    matches!(
        extension(file).as_str(),
        "jpg" | "jpeg" | "png" | "gif" | "webp" | "bmp" | "tif" | "tiff" | "heic" | "heif"
            | "mp4" | "mov" | "m4v" | "mkv" | "webm" | "avi"
            | "mp3" | "m4a" | "aac" | "wav" | "flac" | "ogg" | "opus" | "caf" | "aiff" | "aif"
    )
}

fn is_video_extension(file: &Path) -> bool {
    matches!(extension(file).as_str(), "mp4" | "mov" | "m4v" | "mkv" | "webm" | "avi")
}

fn remote_format(name: &str) -> bool {
    name.split(',').any(|part| {
        matches!(part.trim(), "hls" | "concat" | "dash" | "rtsp" | "rtp" | "applehttp" | "webm_dash_manifest")
    })
}

fn is_hdr(stream: &Value) -> bool {
    let transfer = stream["color_transfer"].as_str().unwrap_or("");
    let primaries = stream["color_primaries"].as_str().unwrap_or("");
    let space = stream["color_space"].as_str().unwrap_or("");
    matches!(transfer, "smpte2084" | "arib-std-b67")
        || primaries.contains("bt2020")
        || space.contains("bt2020")
        || stream["side_data_list"].as_array().is_some_and(|items| {
            items.iter().any(|item| {
                let kind = item["side_data_type"].as_str().unwrap_or("");
                kind.contains("Mastering") || kind.contains("Content light") || kind.contains("DOVI") || kind.contains("HDR")
            })
        })
}

fn still_decision(frames: Option<u64>) -> &'static str {
    match frames {
        Some(1) => "image",
        Some(_) => "animated",
        None => "unknown_frames",
    }
}

fn report(file: &Path, storage: &str, applied: &str, reason: &str, source_bytes: u64, bytes: u64, cleanup: Option<PathBuf>) -> Value {
    json!({
        "file": file,
        "storage": storage,
        "applied": applied,
        "reason": reason,
        "source_bytes": source_bytes,
        "bytes": bytes,
        "cleanup_directory": cleanup,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(file: &Path, storage: &str) -> Map<String, Value> {
        Map::from_iter([
            ("file".into(), json!(file)),
            ("storage".into(), json!(storage)),
        ])
    }

    fn render(args_in: &[&str], output: &Path) {
        let ffmpeg = tool("ffmpeg").expect("ffmpeg");
        let status = Command::new(ffmpeg).args(args_in).arg(output).status().unwrap();
        assert!(status.success());
    }

    #[test]
    fn oximedia_compresses_still_png_and_preserves_alpha() {
        let root = tempfile::tempdir().unwrap();
        let write = |name, color, channels: usize| {
            let path = root.path().join(name);
            let mut png = png::Encoder::new(fs::File::create(&path).unwrap(), 160, 160);
            png.set_color(color);
            png.set_compression(png::Compression::NoCompression);
            png.write_header().unwrap().write_image_data(&vec![128; 160 * 160 * channels]).unwrap();
            path
        };
        let original = write("original.png", png::ColorType::Rgb, 3);
        let result = prepare(&args(&original, "small")).unwrap();
        assert_eq!(result["applied"], "compressed", "{result}");
        assert!(result["bytes"].as_u64().unwrap() < result["source_bytes"].as_u64().unwrap());
        let stored = fs::read(result["file"].as_str().unwrap()).unwrap();
        assert!(JpegDecoder::new().decode(&stored).is_ok());
        assert!(original.exists());
        fs::remove_dir_all(result["cleanup_directory"].as_str().unwrap()).unwrap();

        let transparent = write("transparent.png", png::ColorType::Rgba, 4);
        let result = prepare(&args(&transparent, "small")).unwrap();
        assert_eq!(result["reason"], "transparent");
        assert_eq!(result["file"], json!(transparent));
    }

    #[test]
    fn original_is_unchanged_and_only_smaller_output_is_used() {
        if tools().is_none() {
            return;
        }
        let root = tempfile::tempdir().unwrap();
        let image = root.path().join("solid.bmp");
        render(&["-y", "-f", "lavfi", "-i", "color=c=red:s=320x320", "-frames:v", "1"], &image);
        let text = root.path().join("note.txt");
        fs::write(&text, b"leave this file").unwrap();
        let gif = root.path().join("motion.gif");
        render(&["-y", "-f", "lavfi", "-i", "color=c=blue:s=32x32:d=0.3"], &gif);

        let same = prepare(&args(&image, "original")).unwrap();
        assert_eq!(same["applied"], "original");
        assert_eq!(same["file"], json!(image));
        assert!(same["cleanup_directory"].is_null());

        let compressed = prepare(&args(&image, "small")).unwrap();
        assert_eq!(compressed["applied"].as_str().unwrap(), "compressed", "{compressed}");
        assert!(compressed["bytes"].as_u64().unwrap() < compressed["source_bytes"].as_u64().unwrap());
        let stored = PathBuf::from(compressed["file"].as_str().unwrap());
        assert_eq!(stored.extension().unwrap(), "jpg");
        assert!(stored.is_file());
        fs::remove_dir_all(compressed["cleanup_directory"].as_str().unwrap()).unwrap();

        assert_eq!(prepare(&args(&text, "small")).unwrap()["reason"], "unsupported");
        let playlist = root.path().join("clip.m3u8");
        fs::write(&playlist, b"#EXTM3U").unwrap();
        assert_eq!(prepare(&args(&playlist, "small")).unwrap()["reason"], "unsupported");
        let gif_reason = prepare(&args(&gif, "balanced")).unwrap()["reason"].as_str().unwrap().to_owned();
        assert!(gif_reason == "animated" || gif_reason == "unknown_frames", "{gif_reason}");
        assert!(prepare(&args(&image, "tiny")).is_err());
    }

    #[test]
    fn uncertain_media_is_not_compressed() {
        assert_eq!(still_decision(None), "unknown_frames");
        assert_eq!(still_decision(Some(1)), "image");
        assert_eq!(still_decision(Some(4)), "animated");
        assert!(is_hdr(&json!({"color_transfer": "smpte2084"})));
        assert!(is_hdr(&json!({"color_primaries": "bt2020"})));
        assert!(!is_hdr(&json!({"color_transfer": "bt709"})));
        assert!(remote_format("hls,applehttp"));
        assert!(!remote_format("mov,mp4,m4a,3gp,3g2,mj2"));
    }
}
