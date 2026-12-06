use anyhow::{bail, ensure, Context, Result};
use scrollable::Store;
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
pub const USAGE: &str =
    "capture similar ID [--space NAME|ID] [--mode visual|composition] [--preference like|dislike|neutral] [--limit N] [--json]";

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
    let mut args = args.iter();
    while let Some(arg) = args.next() {
        let key = match arg.as_str() {
            "--json" => continue,
            "--vault" => {
                ensure!(vault.is_none(), "duplicate --vault");
                vault = Some(args.next().context("--vault requires a path")?.into());
                continue;
            }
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
    space: Option<String>,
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
}

pub fn search(store: &Store, vault: &Path, arguments: &Value) -> Result<Result<Value, Value>> {
    let failure = |code, message| Ok(Err(problem(code, message)));
    let Ok(request) = serde_json::from_value::<Request>(arguments.clone()) else {
        return failure(
            "invalid_input",
            "Expected an image capture ID, optional Space name or ID, optional mode, optional preference, and optional integer limit.",
        );
    };
    let limit = request.limit.unwrap_or(3);
    if !(1..=20).contains(&limit)
        || request.id.trim().is_empty()
        || request.id.chars().any(char::is_control)
        || !matches!(
            request.preference.as_deref(),
            None | Some("like" | "dislike" | "neutral")
        )
    {
        return failure("invalid_input", "Use a nonblank capture ID, a like, dislike, or neutral preference, and a limit from 1 to 20.");
    }
    let mut filters = serde_json::Map::new();
    if let Some(space) = &request.space {
        if space.trim().is_empty() || space.chars().any(char::is_control) {
            return failure("invalid_input", "Enter a Space name or ID.");
        }
        filters.insert("spaces".into(), json!([space]));
        if let Some(error) = super::cli_find::resolve_filters(store, &mut filters)? {
            return Ok(Err(error));
        }
    }
    let space_id = filters.get("spaces").and_then(|spaces| spaces[0].as_str());
    let vault = vault.canonicalize()?;
    let files = vault.join("files");
    let anchor = match store.call("read", &json!({"id":request.id})) {
        Ok(anchor) if anchor["trashed"] == false => anchor,
        Ok(_) => return failure("not_found", "No active capture with this ID."),
        Err(error)
            if matches!(
                error.downcast_ref(),
                Some(rusqlite::Error::QueryReturnedNoRows)
            ) =>
        {
            return failure("not_found", "No active capture with this ID.");
        }
        Err(error) => return Err(error),
    };
    let Some(anchor_name) = image_name(&anchor, &files) else {
        return failure(
            "invalid_input",
            "The selected capture must have a managed image.",
        );
    };
    let Some(helper) = crate::mcp::meaning::bundled_helper() else {
        return failure(
            "unavailable",
            "Image similarity requires the native Scrollable helper for macOS.",
        );
    };

    let candidates =
        store.image_candidates_in_space(&request.id, request.preference.as_deref(), space_id)?;
    let mut child = Command::new(helper)
        .arg("--similar-images")
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let result = (|| -> Result<Option<Vec<Match>>> {
        let mut writer = BufWriter::new(child.stdin.take().context("Missing image rank input")?);
        let mut send = |value: &Value| -> Result<()> {
            serde_json::to_writer(&mut writer, value)?;
            writer.write_all(b"\n")?;
            Ok(())
        };
        send(
            &json!({"vault":vault,"anchor":{"id":request.id,"name":anchor_name},"limit":limit,"mode":request.mode}),
        )?;
        for candidate in candidates {
            send(&json!({"id":candidate.id,"name":candidate.name}))?;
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
    let Some(matches) = matches else {
        return failure(
            "image_unreadable",
            "The selected image is unreadable or exceeds the native comparison limits.",
        );
    };
    ensure!(matches.len() <= limit, "Invalid image rank count");
    let ids: Vec<_> = std::iter::once(request.id.as_str())
        .chain(matches.iter().map(|result| result.id.as_str()))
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
    let Some(current_anchor) = rows.get(request.id.as_str()) else {
        return failure("not_found", "No active image capture with this ID.");
    };
    if image_name(current_anchor, &files) != Some(anchor_name) {
        return failure(
            "conflict",
            "The selected image changed during comparison. Run the search again.",
        );
    }
    let mut seen = HashSet::new();
    let mut items = Vec::new();
    for result in matches {
        ensure!(
            result.distance.is_finite()
                && result.distance >= 0.0
                && result.id != request.id
                && seen.insert(result.id.clone()),
            "Invalid image rank"
        );
        let Some(row) = rows.get(result.id.as_str()) else {
            continue;
        };
        if image_name(row, &files) == Some(result.name.as_str())
            && space_id.is_none_or(|id| {
                row["space_ids"]
                    .as_array()
                    .is_some_and(|spaces| spaces.iter().any(|space| space == id))
            })
            && request
                .preference
                .as_ref()
                .is_none_or(|preference| row["preference"] == *preference)
        {
            items.push(
                json!({"id":result.id,"title":row["title"],"preference":row["preference"],
                "uri":format!("scrollable://open/{}",result.id),"distance":result.distance}),
            );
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
    if path.parent()? != files {
        return None;
    }
    path.file_name()?.to_str()
}
