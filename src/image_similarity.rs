use anyhow::{bail, ensure, Context, Result};
use scrollable::{valid_image_similarity_id, Store};
use serde::Deserialize;
use serde_json::{json, Value};
use std::{
    collections::{HashMap, HashSet},
    io::{BufWriter, Read, Write},
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

pub const COMMAND: &str = "capture.similar";
pub const TOOL: &str = "scrollable_find_similar_images";
pub const MAX_REFERENCES: usize = 19;
pub const USAGE: &str =
    "capture similar ID [--reference ID]... [--space NAME|ID] [--exclude-space NAME|ID] [--mode visual|composition] [--preference like|dislike|neutral] [--limit N] [--json]";

pub fn run_cli(args: &[String]) -> Result<()> {
    if args
        .iter()
        .any(|arg| matches!(arg.as_str(), "--help" | "-h"))
    {
        println!("Usage: scrollable {USAGE} --vault PATH");
        return Ok(());
    }
    let (data, error) = match cli_arguments(args) {
        Ok((vault, fields)) if vault.join("scrollable.sqlite3").is_file() => {
            match search(&Store::open(&vault)?, &vault, &fields) {
                Ok(Ok(data)) => (data, None),
                Ok(Err(error)) => (Value::Null, Some(error)),
                Err(_) => (
                    Value::Null,
                    Some(problem(
                        "command_failed",
                        "Could not compare images in the selected library.",
                    )),
                ),
            }
        }
        Ok(_) => (
            Value::Null,
            Some(problem(
                "vault_unavailable",
                "Selected Scrollable vault does not exist.",
            )),
        ),
        Err(error) => (
            Value::Null,
            Some(problem("invalid_input", &error.to_string())),
        ),
    };
    let exit = match error.as_ref().and_then(|error| error["code"].as_str()) {
        None => 0,
        Some("invalid_input" | "ambiguous_selector") => 2,
        Some("not_found") => 3,
        Some("vault_unavailable") => 7,
        _ => 1,
    };
    let response = super::cli_capabilities::envelope(COMMAND, data, error);
    println!("{}", serde_json::to_string_pretty(&response)?);
    if exit != 0 {
        std::process::exit(exit);
    }
    Ok(())
}

fn cli_arguments(args: &[String]) -> Result<(PathBuf, Value)> {
    let mut vault: Option<PathBuf> = None;
    let mut fields = serde_json::Map::new();
    let mut references = Vec::new();
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        let key = match arg.as_str() {
            "--json" => continue,
            "--vault" => {
                ensure!(vault.is_none(), "duplicate --vault");
                vault = Some(args.next().context("--vault requires a path")?.into());
                continue;
            }
            "--reference" => {
                references.push(
                    args.next()
                        .filter(|id| !id.starts_with('-'))
                        .context("--reference requires an ID")?,
                );
                continue;
            }
            "--exclude-space" => "exclude_space",
            "--mode" | "--preference" | "--space" | "--limit" => &arg[2..],
            _ if arg.starts_with('-') => bail!("Unsupported argument: {arg}"),
            _ => "id",
        };
        let value = if key == "id" {
            arg
        } else {
            args.next()
                .with_context(|| format!("{arg} requires a value"))?
        };
        let value = if key == "limit" {
            json!(value
                .parse::<u64>()
                .context("Expected a nonnegative --limit")?)
        } else {
            json!(value)
        };
        ensure!(
            fields.insert(key.into(), value).is_none(),
            "Duplicate argument: {key}"
        );
    }
    if !references.is_empty() {
        fields.insert("reference_ids".into(), json!(references));
    }
    Ok((vault.context("--vault is required")?, Value::Object(fields)))
}

fn problem(code: &str, message: &str) -> Value {
    json!({"code":code,"message":message,"retryable":false})
}

#[derive(Default, Deserialize, serde::Serialize)]
#[serde(rename_all = "lowercase")]
enum Mode {
    #[default]
    Visual,
    Composition,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    id: String,
    #[serde(default)]
    reference_ids: Vec<String>,
    space: Option<String>,
    exclude_space: Option<String>,
    preference: Option<String>,
    limit: Option<usize>,
    #[serde(default)]
    mode: Mode,
}

#[derive(Deserialize)]
struct Match {
    id: String,
    name: String,
    distance: f64,
    #[serde(default)]
    signals: Value,
}

fn validated_signals(signals: &Value) -> Option<Value> {
    let score = |key: &str, min: f64| signals[key].as_f64().filter(|x| (min..=1.0).contains(x));
    let mut result = json!({
        "palette": score("palette", 0.0)?,
        "composition": score("composition", 0.0)?,
        "texture": score("texture", 0.0)?,
    });
    for key in ["context", "preference"] {
        if let Some(value) = score(key, -1.0) {
            result[key] = json!(value);
        }
    }
    Some(result)
}

pub fn search(store: &Store, vault: &Path, arguments: &Value) -> Result<Result<Value, Value>> {
    let failure = |code, message| Ok(Err(problem(code, message)));
    let Ok(request) = serde_json::from_value::<Request>(arguments.clone()) else {
        return failure(
            "invalid_input",
            "Expected an image capture ID, optional reference ID array, Space name or ID, mode, preference, and integer limit.",
        );
    };
    let limit = request.limit.unwrap_or(3);
    if !(1..=20).contains(&limit)
        || !valid_image_similarity_id(&request.id)
        || !matches!(
            request.preference.as_deref(),
            None | Some("like" | "dislike" | "neutral")
        )
    {
        return failure("invalid_input", "Use a nonblank capture ID, a like, dislike, or neutral preference, and a limit from 1 to 20.");
    }
    let mut reference_ids = HashSet::from([request.id.as_str()]);
    if request.reference_ids.len() > MAX_REFERENCES
        || !request
            .reference_ids
            .iter()
            .all(|id| valid_image_similarity_id(id) && reference_ids.insert(id.as_str()))
    {
        return failure(
            "invalid_input",
            "Use up to 19 distinct additional image capture IDs, excluding the primary ID.",
        );
    }
    let mut filters = serde_json::Map::new();
    let selectors: Vec<_> = request.space.iter().chain(&request.exclude_space).collect();
    if !selectors.is_empty() {
        if selectors
            .iter()
            .any(|space| space.trim().is_empty() || space.chars().any(char::is_control))
        {
            return failure("invalid_input", "Enter a Space name or ID.");
        }
        filters.insert("spaces".into(), json!(selectors));
        if let Some(error) = super::cli_find::resolve_filters(store, &mut filters)? {
            return Ok(Err(error));
        }
        if request.exclude_space.is_some() {
            let spaces = filters["spaces"]
                .as_array_mut()
                .context("Invalid Space selectors")?;
            let excluded = spaces.pop().context("Missing Space selector")?;
            if spaces.contains(&excluded) {
                return failure(
                    "invalid_input",
                    "Choose different Spaces to include and exclude.",
                );
            }
            if spaces.is_empty() {
                filters.remove("spaces");
            }
            filters.insert("exclude_space".into(), excluded);
        }
    }
    let vault = vault.canonicalize()?;
    let files = vault.join("files");
    let helper = crate::mcp::meaning::bundled_helper()
        .filter(|path| path.symlink_metadata().is_ok_and(|info| info.is_file()));
    filters.insert("anchor".into(), json!(request.id));
    filters.insert("reference_ids".into(), json!(request.reference_ids));
    filters.insert("preference".into(), json!(request.preference));
    if helper.is_none() {
        filters.insert("related_ids".into(), json!([]));
    }
    let inputs = store.image_similarity_inputs(&filters)?;
    if inputs.anchors.len() != reference_ids.len() {
        let missing = std::iter::once(&request.id)
            .chain(&request.reference_ids)
            .find(|id| !inputs.anchors.iter().any(|anchor| &anchor.id == *id))
            .context("Missing reference ID")?;
        return match store.call("read", &json!({"id":missing})) {
            Ok(row) if row["trashed"] == false => failure(
                "invalid_input",
                "Each reference capture must have a managed image.",
            ),
            Ok(_) => failure("not_found", "No active capture with this ID."),
            Err(error)
                if matches!(
                    error.downcast_ref(),
                    Some(rusqlite::Error::QueryReturnedNoRows)
                ) =>
            {
                failure("not_found", "No active capture with this ID.")
            }
            Err(error) => Err(error),
        };
    }
    let Some(helper) = helper else {
        return failure(
            "unavailable",
            "Image similarity requires the native Scrollable helper for macOS.",
        );
    };
    let (anchor, references) = inputs
        .anchors
        .split_first()
        .context("Missing image rank anchor")?;
    let mut child = Command::new(helper)
        .arg("--similar-images")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let result = (|| -> Result<Option<Vec<Match>>> {
        let mut writer = BufWriter::new(child.stdin.take().context("Missing image rank input")?);
        serde_json::to_writer(
            &mut writer,
            &json!({"vault":vault,"anchor":anchor,"references":references,"limit":limit,"mode":request.mode}),
        )?;
        writer.write_all(b"\n")?;
        for candidate in &inputs.candidates {
            serde_json::to_writer(&mut writer, candidate)?;
            writer.write_all(b"\n")?;
        }
        writer.flush()?;
        drop(writer);
        let mut out = Vec::new();
        child
            .stdout
            .take()
            .context("Missing image rank output")?
            .take(65_537)
            .read_to_end(&mut out)?;
        ensure!(out.len() <= 65_536, "Image rank output exceeds its limit");
        Ok(serde_json::from_slice(&out)?)
    })();
    if result.is_err() {
        let _ = child.kill();
    }
    let status = child.wait()?;
    let matches = result?;
    ensure!(status.success(), "Native image similarity helper failed");
    ensure!(
        matches
            .as_ref()
            .is_none_or(|matches| matches.len() <= limit),
        "Invalid image rank count"
    );
    let ids: Vec<_> = inputs
        .anchors
        .iter()
        .map(|anchor| anchor.id.as_str())
        .chain(matches.iter().flatten().map(|result| result.id.as_str()))
        .collect();
    let current = store.call(
        "list",
        &json!({"kind":"image","related_ids":ids,"limit":ids.len()}),
    )?;
    let rows: HashMap<_, _> = current
        .as_array()
        .context("Missing image captures")?
        .iter()
        .filter_map(|row| Some((row["id"].as_str()?, row)))
        .collect();
    for anchor in &inputs.anchors {
        let Some(current) = rows.get(anchor.id.as_str()) else {
            return failure("not_found", "No active image capture with this ID.");
        };
        if image_name(current, &files) != Some(anchor.name.as_str()) {
            return failure(
                "conflict",
                "A reference image changed during comparison. Run the search again.",
            );
        }
    }
    let Some(matches) = matches else {
        return failure(
            "image_unreadable",
            "The selected image is unreadable or exceeds the native comparison limits.",
        );
    };
    let space_id = filters.get("spaces").and_then(|spaces| spaces[0].as_str());
    let excluded = filters.get("exclude_space");
    let candidates: HashMap<_, _> = inputs
        .candidates
        .iter()
        .map(|candidate| (candidate.id.as_str(), candidate.name.as_str()))
        .collect();
    let mut seen = HashSet::new();
    let mut items = Vec::new();
    for result in matches {
        ensure!(
            result.distance.is_finite()
                && result.distance >= 0.0
                && !reference_ids.contains(result.id.as_str())
                && seen.insert(result.id.clone()),
            "Invalid image rank"
        );
        let Some(row) = rows.get(result.id.as_str()) else {
            continue;
        };
        if candidates.get(result.id.as_str()) == Some(&result.name.as_str())
            && image_name(row, &files) == Some(result.name.as_str())
            && space_id.is_none_or(|id| {
                row["space_ids"]
                    .as_array()
                    .is_some_and(|spaces| spaces.iter().any(|space| space == id))
            })
            && excluded.is_none_or(|id| {
                row["space_ids"]
                    .as_array()
                    .is_some_and(|spaces| !spaces.contains(id))
            })
            && request
                .preference
                .as_ref()
                .is_none_or(|preference| row["preference"] == *preference)
        {
            let mut item = json!({"id":result.id,"title":row["title"],"preference":row["preference"],
                "uri":format!("scrollable://open/{}",result.id),"distance":result.distance});
            if matches!(request.mode, Mode::Visual) {
                if let Some(signals) = validated_signals(&result.signals) {
                    item["signals"] = signals;
                }
            }
            items.push(item);
        }
    }
    let model = match request.mode {
        Mode::Visual => "apple-vision-r2",
        Mode::Composition => "scrollable-composition-v1",
    };
    Ok(Ok(json!({"model":model,"items":items})))
}

fn image_name<'a>(capture: &'a Value, files: &Path) -> Option<&'a str> {
    if capture["kind"] != "image" {
        return None;
    }
    let path = Path::new(capture["file"].as_str()?);
    let name = path.file_name()?.to_str()?;
    (path.as_os_str() == files.join(name).as_os_str()
        && files.symlink_metadata().ok()?.is_dir()
        && path.symlink_metadata().ok()?.is_file())
    .then_some(name)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn signals_preserve_legacy_matches_and_omit_invalid_optional_scores() {
        let legacy: Match =
            serde_json::from_value(json!({"id":"a","name":"a.png","distance":0.4})).unwrap();
        assert!(validated_signals(&legacy.signals).is_none());
        assert_eq!(
            validated_signals(&json!({"palette":0.2,"composition":1.0,"texture":0.0,
            "context":-1.0,"preference":1.01})),
            Some(json!({
                "palette":0.2,"composition":1.0,"texture":0.0,"context":-1.0
            }))
        );
    }
}
