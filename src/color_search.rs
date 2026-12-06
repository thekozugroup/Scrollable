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

const LIBRARY_COLORS: &[&str] = &[
    "amber", "beige", "black", "blue", "brown", "cream", "cyan", "gray", "green", "indigo", "lime",
    "maroon", "navy", "orange", "pink", "purple", "red", "rose", "silver", "sky", "teal", "white",
    "yellow",
];
const COLOR_ALIASES: &[(&str, &str)] = &[
    ("aqua", "cyan"),
    ("blue", "sky"),
    ("fuchsia", "pink"),
    ("gold", "amber"),
    ("grey", "gray"),
    ("magenta", "pink"),
    ("tan", "beige"),
    ("violet", "purple"),
];

pub(super) fn library_options(query: &str) -> Value {
    color_options(query, false)
}

pub(super) fn quick_search_options(query: &str) -> Value {
    color_options(query, true)
}

fn color_options(query: &str, allow_substring: bool) -> Value {
    let query = query.trim().to_ascii_lowercase();
    let hex = if allow_substring && query.starts_with('#') {
        query_color(&query)
    } else {
        normalized(&query).ok()
    };
    if let Some(hex) = hex {
        return serde_json::json!([{"name":hex,"hex":hex,"is_prefix":true}]);
    }
    if query.is_empty() || !query.bytes().all(|ch| ch.is_ascii_alphabetic()) {
        return serde_json::json!([]);
    }
    let mut suggestions = Vec::new();
    let matches = |name: &str| name.starts_with(&query) || allow_substring && name.contains(&query);
    let canonical = LIBRARY_COLORS.iter().copied().filter(|name| matches(name));
    let aliases = COLOR_ALIASES
        .iter()
        .filter(|(alias, _)| matches(alias));
    for (name, is_alias) in canonical
        .map(|name| (name, false))
        .chain(aliases.map(|(_, name)| (*name, true)))
    {
        if suggestions.iter().any(|(found, _)| *found == name) {
            continue;
        }
        suggestions.push((name, is_alias));
    }
    serde_json::json!(suggestions
        .into_iter()
        .filter_map(|(name, is_alias)| {
            query_color(name).map(|hex| serde_json::json!({
                "name":name,"hex":hex,"is_prefix":!is_alias && name.starts_with(&query),
            }))
        })
        .collect::<Vec<_>>())
}

pub(super) fn named_filter(args: &Map<String, Value>) -> Result<Option<String>> {
    optional(args, "named_color")?
        .map(|name| {
            ensure!(LIBRARY_COLORS.contains(&name), "unknown Library color name");
            let hex = query_color(name).context("missing named color anchor")?;
            Ok(serde_json::json!([hex]).to_string())
        })
        .transpose()
}

/// Route recognized, unquoted terms through the capture color index.
pub fn apply_query_colors(args: &mut Map<String, Value>, query: &str) {
    let mut colors = Vec::new();
    let mut text = Vec::new();
    for term in crate::query_terms(query) {
        if term.quoted {
            text.push(format!("\"{}\"", term.text));
        } else if let Some(hex) = query_color(term.text) {
            if !colors.contains(&hex) {
                colors.push(hex);
            }
        } else {
            text.push(term.text.to_owned());
        }
    }
    if colors.is_empty() {
        args.insert("query".into(), Value::from(query));
    } else {
        if text.is_empty() {
            args.remove("query");
        } else {
            args.insert("query".into(), Value::from(text.join(" ")));
        }
        args.insert("query_colors".into(), serde_json::json!(colors));
    }
}

pub(super) fn quick_search_query(query: &str) -> (Map<String, Value>, bool) {
    let mut explicit = false;
    let mut terms = Vec::new();
    for term in crate::query_terms(query) {
        if !term.quoted {
            if let Some(hex) = term.text.to_ascii_lowercase().strip_prefix("color:").and_then(query_color) {
                terms.push(hex);
                explicit = true;
                continue;
            }
        }
        terms.push(if term.quoted { format!("\"{}\"", term.text) } else { term.text.to_owned() });
    }
    let mut filters = Map::new();
    apply_query_colors(&mut filters, &terms.join(" "));
    (filters, explicit)
}

fn query_color(term: &str) -> Option<String> {
    if let Some(hex) = term.strip_prefix('#') {
        return match hex.len() {
            3 if hex.bytes().all(|byte| byte.is_ascii_hexdigit()) => {
                let [r, g, b] = <[u8; 3]>::try_from(hex.as_bytes()).ok()?;
                let [r, g, b] = [r, g, b].map(|c| c.to_ascii_uppercase() as char);
                Some(format!("#{r}{r}{g}{g}{b}{b}"))
            }
            _ => normalized(term).ok(),
        };
    }
    // shortcut: Common sRGB anchors for the names confirmed in Build 144.
    Some(
        match term.to_ascii_lowercase().as_str() {
            "red" | "scarlet" => "#FF0000",
            "blue" => "#007AFF",
            "green" => "#34A853",
            "yellow" => "#EAB308",
            "orange" => "#F06818",
            "purple" | "violet" => "#8828E0",
            "pink" => "#E2397A",
            "brown" => "#A52A2A",
            "black" => "#000000",
            "white" => "#FFFFFF",
            "gray" | "grey" => "#888888",
            "indigo" => "#5453CB",
            "cyan" | "aqua" => "#40C0C0",
            "teal" => "#009088",
            "gold" | "amber" => "#F2AA25",
            "silver" => "#C0C0C0",
            "beige" | "tan" => "#C8A870",
            "navy" => "#1818AD",
            "maroon" => "#800000",
            "lime" => "#00FF00",
            "magenta" | "fuchsia" => "#F80878",
            "rose" => "#F03356",
            "cream" => "#FFE680",
            "sky" => "#70B5F5",
            _ => return None,
        }
        .into(),
    )
}

pub(super) fn library_swatches(db: &Connection, files: &Path) -> Result<Value> {
    // shortcut: Sample up to 64 recent captures. A stored color index can cover the full vault.
    let mut statement = db.prepare(
        "SELECT CASE WHEN c.kind = 'color' THEN c.body END,
                (SELECT file FROM capture_attachments WHERE capture = c.seq AND kind = 'image_colors' LIMIT 1),
                CASE WHEN c.kind IN ('image', 'post', 'file') THEN c.file END
         FROM captures c WHERE c.trashed = 0 AND (c.kind = 'color' OR c.kind = 'image'
             OR EXISTS (SELECT 1 FROM capture_attachments WHERE capture = c.seq AND kind = 'image_colors'))
         ORDER BY c.created_at DESC, c.seq DESC LIMIT 64",
    )?;
    let rows = statement.query_map([], |row| {
        Ok((row.get::<_, Option<String>>(0)?, row.get::<_, Option<String>>(1)?, row.get::<_, Option<String>>(2)?))
    })?;
    let mut counts = HashMap::<Rgb, u32>::new();
    for row in rows {
        let (sample, sidecar, image) = row?;
        let mut palette = if let Some(sample) = sample {
            hex_rgb(&sample).into_iter().collect()
        } else {
            capture_palette(files, sidecar.as_deref(), image.as_deref())
        };
        palette.truncate(8);
        palette.sort_unstable();
        palette.dedup();
        for color in palette {
            *counts.entry(color).or_default() += 1;
        }
    }
    let mut swatches: Vec<_> = counts.into_iter().collect();
    swatches.sort_unstable_by_key(|(color, count)| (std::cmp::Reverse(*count), *color));
    Ok(serde_json::json!(swatches.into_iter().take(7).map(|([r, g, b], count)| {
        serde_json::json!({"hex":format!("#{r:02X}{g:02X}{b:02X}"),"count":count})
    }).collect::<Vec<_>>()))
}

fn capture_palette(files: &Path, sidecar: Option<&str>, image: Option<&str>) -> Vec<Rgb> {
    sidecar
        .and_then(|name| imported_palette(files, name))
        .filter(|colors| !colors.is_empty())
        .or_else(|| image.map(|name| image_palette(files, name)))
        .unwrap_or_default()
}

pub(super) fn register(db: &Connection, files: PathBuf) -> Result<()> {
    let mut palettes: HashMap<_, Vec<(Rgb, SearchColor)>> = HashMap::new();
    let mut query_colors = HashMap::<String, Vec<SearchColor>>::new();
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
            let explicit = hex_rgb(&target);
            let colors: &[_] = if explicit.is_some() {
                &[]
            } else {
                if query_colors.len() >= 256 && !query_colors.contains_key(&target) {
                    query_colors.clear();
                }
                query_colors.entry(target).or_insert_with_key(|target| {
                    serde_json::from_str::<Vec<String>>(target)
                        .unwrap_or_default()
                        .iter()
                        .filter_map(|value| hex_rgb(value))
                        .map(search_color)
                        .collect()
                })
            };
            let score = |palette: &[(Rgb, SearchColor)]| {
                if let Some(color) = explicit {
                    return distance(color, palette).map(|value| value as f64);
                }
                colors
                    .iter()
                    .try_fold(0.0, |sum, query| {
                        let distance = palette
                            .iter()
                            .filter_map(|(_, value)| query.distance(*value))
                            .min_by(f64::total_cmp)?;
                        Some(sum + distance)
                    })
                    .filter(|_| !colors.is_empty())
            };
            if kind == "color" {
                return Ok(body
                    .as_deref()
                    .and_then(hex_rgb)
                    .and_then(|rgb| score(&[(rgb, search_color(rgb))])));
            }
            let key = (sidecar, image);
            if key == (None, None) {
                return Ok(None);
            }
            if palettes.len() >= 32_768 && !palettes.contains_key(&key) {
                palettes.clear();
            }
            let palette = palettes.entry(key).or_insert_with_key(|(sidecar, image)| {
                capture_palette(&files, sidecar.as_deref(), image.as_deref())
                    .into_iter()
                    .map(|rgb| (rgb, search_color(rgb)))
                    .collect()
            });
            Ok(score(palette))
        },
    )?;
    Ok(())
}

fn distance(target: Rgb, candidates: &[(Rgb, SearchColor)]) -> Option<i64> {
    candidates
        .iter()
        .map(|(rgb, _)| {
            target
                .iter()
                .zip(rgb)
                .map(|(a, b)| (i64::from(*a) - i64::from(*b)).pow(2))
                .sum()
        })
        .min()
        .filter(|score| *score <= MAX_DISTANCE)
}

#[derive(Clone, Copy)]
struct SearchColor {
    lab: [f64; 3],
    neutral: bool,
    hue: f64,
}

impl SearchColor {
    fn distance(self, other: Self) -> Option<f64> {
        if self.neutral != other.neutral
            || (!self.neutral
                && ((self.hue - other.hue + 180.0).rem_euclid(360.0) - 180.0).abs() > 30.0)
        {
            return None;
        }
        let squared: f64 = self
            .lab
            .iter()
            .zip(other.lab)
            .map(|(a, b)| (a - b).powi(2))
            .sum();
        (squared <= 0.22_f64.powi(2)).then_some(squared)
    }
}

fn search_color(rgb: Rgb) -> SearchColor {
    // Convert linear sRGB to Oklab for perceptual distance and hue.
    let [r, g, b] = rgb.map(|channel| {
        let channel = f64::from(channel) / 255.0;
        if channel <= 0.04045 {
            channel / 12.92
        } else {
            ((channel + 0.055) / 1.055).powf(2.4)
        }
    });
    let l = (0.412_221_470_8 * r + 0.536_332_536_3 * g + 0.051_445_992_9 * b).cbrt();
    let m = (0.211_903_498_2 * r + 0.680_699_545_1 * g + 0.107_396_956_6 * b).cbrt();
    let s = (0.088_302_461_9 * r + 0.281_718_837_6 * g + 0.629_978_700_5 * b).cbrt();
    let lightness = 0.210_454_255_3 * l + 0.793_617_785_0 * m - 0.004_072_046_8 * s;
    let a = 1.977_998_495_1 * l - 2.428_592_205_0 * m + 0.450_593_709_9 * s;
    let b = 0.025_904_037_1 * l + 0.782_771_766_2 * m - 0.808_675_766_0 * s;
    SearchColor {
        lab: [lightness, a, b],
        neutral: a.hypot(b) <= 0.045,
        hue: b.atan2(a).to_degrees(),
    }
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
