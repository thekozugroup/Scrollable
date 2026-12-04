use super::*;
use rusqlite::functions::FunctionFlags;
use serde::Deserialize;
use std::collections::HashMap;
use std::io::Read;

const MAX_DISTANCE: i64 = 7_500;

macro_rules! distance_sql {
    () => {
        "capture_color_distance(c.kind,
         CASE WHEN c.kind = 'color' THEN c.body END,
         (SELECT file FROM capture_attachments WHERE capture = c.seq AND kind = 'image_colors' LIMIT 1),
         CASE WHEN c.kind IN ('image', 'post', 'file') THEN c.file END, ?)"
    };
}
pub(super) use distance_sql;

type Rgb = [u8; 3];

fn hex_rgb(hex: &str) -> Option<Rgb> {
    let hex = hex.strip_prefix('#')?;
    if hex.len() != 6 || !hex.bytes().all(|byte| byte.is_ascii_hexdigit()) {
        return None;
    }
    let value = u32::from_str_radix(hex, 16).ok()?;
    let [_, red, green, blue] = value.to_be_bytes();
    Some([red, green, blue])
}

pub(super) fn normalized(hex: &str) -> Result<String> {
    ensure!(hex_rgb(hex).is_some(), "expected a color in #RRGGBB format");
    Ok(hex.to_ascii_uppercase())
}

pub(super) fn filter(args: &Map<String, Value>) -> Result<Option<String>> {
    optional(args, "color")?.map(normalized).transpose()
}

pub(super) fn register(db: &Connection, files: PathBuf) -> Result<()> {
    let mut palettes = HashMap::new();
    db.create_scalar_function(
        "capture_color_distance",
        5,
        FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DIRECTONLY,
        move |ctx| {
            let kind: String = ctx.get(0)?;
            let body: Option<String> = ctx.get(1)?;
            let sidecar: Option<String> = ctx.get(2)?;
            let image: Option<String> = ctx.get(3)?;
            let target: String = ctx.get(4)?;
            let Some(color) = hex_rgb(&target) else {
                return Ok(None);
            };
            if kind == "color" {
                return Ok(body
                    .as_deref()
                    .and_then(hex_rgb)
                    .and_then(|rgb| distance(color, &[rgb])));
            }
            let key = (sidecar, image);
            if key == (None, None) {
                return Ok(None);
            }
            if palettes.len() >= 32_768 && !palettes.contains_key(&key) {
                palettes.clear();
            }
            let palette = palettes.entry(key).or_insert_with_key(|(sidecar, image)| {
                sidecar
                    .as_deref()
                    .and_then(|name| imported_palette(&files, name))
                    .filter(|colors| !colors.is_empty())
                    .or_else(|| image.as_deref().map(|name| image_palette(&files, name)))
                    .unwrap_or_default()
            });
            Ok(distance(color, palette))
        },
    )?;
    Ok(())
}

fn distance(target: Rgb, candidates: &[Rgb]) -> Option<i64> {
    candidates
        .iter()
        .map(|rgb| {
            target
                .iter()
                .zip(rgb)
                .map(|(a, b)| (i64::from(*a) - i64::from(*b)).pow(2))
                .sum()
        })
        .min()
        .filter(|score| *score <= MAX_DISTANCE)
}

fn managed_file(root: &Path, name: &str) -> Option<File> {
    let path = Path::new(name);
    if path.file_name()? != path.as_os_str() {
        return None;
    }
    super::replica::regular_file(&root.join(path)).ok()
}

#[derive(Deserialize)]
struct PaletteColor {
    red: u8,
    green: u8,
    blue: u8,
}

fn imported_palette(root: &Path, name: &str) -> Option<Vec<Rgb>> {
    let mut bytes = Vec::new();
    managed_file(root, name)?
        .take(16_385)
        .read_to_end(&mut bytes)
        .ok()?;
    if bytes.len() > 16_384 {
        return None;
    }
    let colors: Vec<PaletteColor> = serde_json::from_slice(&bytes).ok()?;
    Some(
        colors
            .into_iter()
            .map(|color| [color.red, color.green, color.blue])
            .collect(),
    )
}

#[cfg(target_os = "macos")]
fn image_palette(root: &Path, name: &str) -> Vec<Rgb> {
    fn read(root: &Path, name: &str) -> Option<Vec<Rgb>> {
        const MAX_FILE: u64 = 64 * 1024 * 1024;
        let mut file = managed_file(root, name)?;
        if file.metadata().ok()?.len() > MAX_FILE {
            return None;
        }
        let mut bytes = Vec::new();
        (&mut file).take(64 * 1024).read_to_end(&mut bytes).ok()?;
        let (width, height) = imagesize::blob_size(&bytes)
            .ok()
            .map(|size| (size.width, size.height))?;
        if width == 0
            || height == 0
            || width > 32_768
            || height > 32_768
            || width > 100_000_000 / height
        {
            return None;
        }
        let remaining = MAX_FILE + 1 - bytes.len() as u64;
        file.take(remaining).read_to_end(&mut bytes).ok()?;
        if bytes.len() as u64 > MAX_FILE {
            return None;
        }
        unsafe extern "C" {
            fn scrollable_color_thumbnail(
                bytes: *const u8,
                length: usize,
                pixels: *mut u8,
            ) -> usize;
        }
        let mut pixels = [0u8; 48 * 48 * 4];
        // The synchronous ImageIO bridge reads the input slice and writes only to the 48 × 48 buffer.
        let count =
            unsafe { scrollable_color_thumbnail(bytes.as_ptr(), bytes.len(), pixels.as_mut_ptr()) };
        let mut bins = [[0u32; 4]; 64];
        for pixel in pixels.get(..count * 4)?.as_chunks::<4>().0 {
            let alpha = u32::from(pixel[3]);
            if alpha < 128 {
                continue;
            }
            let [red, green, blue] = [pixel[0], pixel[1], pixel[2]]
                .map(|value| (u32::from(value) * 255 / alpha).min(255));
            let bin = &mut bins[((red / 64) * 16 + (green / 64) * 4 + blue / 64) as usize];
            bin[0] += 1;
            bin[1] += red;
            bin[2] += green;
            bin[3] += blue;
        }
        // shortcut: Match the three most populated colors on the first frame. Revisit for animated media.
        bins.sort_by_key(|bin| std::cmp::Reverse(bin[0]));
        Some(
            bins.iter()
                .take(3)
                .filter(|bin| bin[0] > 0)
                .map(|bin| [bin[1], bin[2], bin[3]].map(|sum| (sum / bin[0]) as u8))
                .collect(),
        )
    }
    read(root, name).unwrap_or_default()
}

#[cfg(not(target_os = "macos"))]
fn image_palette(_: &Path, _: &str) -> Vec<Rgb> {
    Vec::new()
}
