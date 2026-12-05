use anyhow::{bail, ensure, Context, Result};
use scrollable::{SemanticInput, Store};
use serde::Deserialize;
use serde_json::{json, Map, Value};
use std::{
    io::{BufWriter, Read, Write},
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

const MAX_RANKED: usize = 200;

pub(crate) enum MeaningStatus {
    WordsOnly,
    NotReady,
    Ready,
}

impl MeaningStatus {
    pub(crate) fn json(self, found: u64) -> Value {
        match self {
            Self::WordsOnly => json!({"status":"words_only","found":0}),
            Self::NotReady => json!({"status":"not_ready","found":0}),
            Self::Ready => json!({"status":"ready","found":found}),
        }
    }
}

pub(crate) fn integrate(
    store: &Store,
    vault: &Path,
    options: &mut Map<String, Value>,
    words_only: bool,
    enabled: bool,
) -> MeaningStatus {
    if words_only {
        return MeaningStatus::WordsOnly;
    }
    let Some(query) = options.get("query").and_then(Value::as_str).map(str::trim) else {
        return MeaningStatus::NotReady;
    };
    if !enabled
        || options.contains_key("color")
        || options.contains_key("query_colors")
        || options
            .get("cursor")
            .and_then(Value::as_str)
            .is_some_and(|cursor| !cursor.starts_with("p2:"))
        || query.chars().count() > 512
        || query.contains('\0')
        || scrollable::query_terms(query).next().is_none()
    {
        return MeaningStatus::NotReady;
    }
    let Some(helper) = bundled_helper() else {
        return MeaningStatus::NotReady;
    };
    let mut filters = options.clone();
    for key in ["query", "sort", "order", "offset", "cursor", "limit"] {
        filters.remove(key);
    }
    if filters.remove("all_states").is_some() {
        filters.insert("scope".into(), json!("any_state"));
    }
    if filters.get("triage") == Some(&json!("archived")) {
        filters.insert("triage".into(), json!("archive"));
    }
    match rank(
        store,
        vault,
        &helper,
        query,
        &Value::Object(filters),
        MAX_RANKED,
        RankMode::Agent,
    ) {
        Ok(result) if result.available => {
            options.insert("meaning_ids".into(), json!(result.ids));
            MeaningStatus::Ready
        }
        _ => MeaningStatus::NotReady,
    }
}

enum RankMode {
    Agent,
    Library { threshold: Option<f64> },
}

pub(super) fn definition() -> Value {
    json!({
        "name":"scrollable_find_meaning",
        "description":"Search this local vault using Apple embeddings when available. Check data.mode: keyword indicates a lexical fallback. Results are limited to the first 200 semantic ranks.",
        "inputSchema":{
            "type":"object","additionalProperties":false,"required":["query"],
            "properties":{
                "query":{"type":"string","minLength":1,"maxLength":512},
                "preference":{"type":"string","enum":["neutral","like","dislike"]},
                "space":{"type":"string","minLength":1,"description":"A Space name or its stable ID."},
                "scope":{"type":"string","enum":["all","inbox","later","archive","trash","favorites"]},
                "limit":{"type":"integer","minimum":1,"maximum":50,"default":20},
                "offset":{"type":"integer","minimum":0,"maximum":199,"default":0}
            }
        },
        "annotations":{"readOnlyHint":true,"destructiveHint":false,"idempotentHint":true,"openWorldHint":false}
    })
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Request {
    query: String,
    preference: Option<String>,
    space: Option<String>,
    scope: Option<String>,
    limit: Option<usize>,
    offset: Option<usize>,
}

#[derive(Deserialize)]
struct Ranked {
    ids: Vec<String>,
    total: usize,
    available: bool,
    #[serde(default)]
    shortlisted: bool,
}

pub(super) fn search(store: &Store, vault: &Path, args: &Value) -> Result<(Value, Value)> {
    let request: Request =
        serde_json::from_value(args.clone()).context("Invalid meaning search arguments.")?;
    let query = request.query.trim();
    ensure!(
        !query.is_empty() && query.chars().count() <= 512 && !query.contains('\0'),
        "Query must contain 1 to 512 characters."
    );
    let scope = request.scope.as_deref().unwrap_or("all");
    ensure!(
        matches!(
            scope,
            "all" | "inbox" | "later" | "archive" | "trash" | "favorites"
        ),
        "Invalid capture scope."
    );
    ensure!(
        request
            .preference
            .as_deref()
            .is_none_or(|value| matches!(value, "neutral" | "like" | "dislike")),
        "Invalid capture preference."
    );
    let limit = request.limit.unwrap_or(20);
    let offset = request.offset.unwrap_or(0);
    ensure!(
        (1..=50).contains(&limit) && offset < MAX_RANKED && offset + limit <= MAX_RANKED,
        "Use a limit of 1 to 50 and keep the page within the first 200 results."
    );
    let mut filters = json!({"scope":scope});
    if let Some(preference) = request.preference {
        filters["preference"] = json!(preference);
    }
    if let Some(space) = request.space {
        ensure!(
            !space.trim().is_empty() && !space.chars().any(char::is_control),
            "Invalid Space selector."
        );
        filters["space"] = json!(space);
    }

    if let Some(helper) = bundled_helper() {
        if let Ok(ranked) = rank(
            store,
            vault,
            &helper,
            query,
            &filters,
            offset + limit,
            RankMode::Agent,
        ) {
            if ranked.available {
                let mut items = Vec::new();
                for ids in ranked.ids[offset.min(ranked.ids.len())..].chunks(16) {
                    let batch = store.call("read_batch", &json!({"ids":ids}))?;
                    items.extend(serde_json::from_value::<Vec<Value>>(batch)?);
                }
                let mut page = pagination(offset, items.len(), ranked.total);
                if ranked.shortlisted {
                    page["shortlisted"] = json!(true);
                }
                return Ok((
                    json!({"mode":"semantic","items":summaries(items.iter())}),
                    page,
                ));
            }
        }
    }

    filters["query"] = json!(query);
    let total = store
        .call("count", &filters)?
        .as_u64()
        .context("Invalid capture count.")? as usize;
    filters["limit"] = json!(limit);
    filters["offset"] = json!(offset);
    let items = store.call("list", &filters)?;
    let page = pagination(
        offset,
        items.as_array().context("Invalid capture list.")?.len(),
        total,
    );
    Ok((
        json!({"mode":"keyword","notice":"The local embedding helper or usable model is unavailable. Showing keyword results.","items":summaries(items.as_array().context("Invalid capture list.")?.iter())}),
        page,
    ))
}

/// Private app RPC. The UI keeps these IDs for one Library search generation.
pub(crate) fn library_ids(store: &Store, vault: &Path, args: &Value) -> Result<Value> {
    let query = args["query"].as_str().unwrap_or_default().trim();
    if query.is_empty() || query.chars().count() > 512 {
        return Ok(json!([]));
    }
    let threshold = args
        .get("meaning_threshold")
        .map(|value| {
            value
                .as_f64()
                .filter(|threshold| (0.50..=0.95).contains(threshold))
                .context("Similarity threshold must be between 0.50 and 0.95.")
        })
        .transpose()?;
    let Some(helper) = bundled_helper() else {
        return Ok(json!([]));
    };
    let mut filters = args.clone();
    for field in [
        "query",
        "meaning_ids",
        "meaning_only",
        "meaning_threshold",
        "sort",
        "limit",
        "offset",
    ] {
        filters.as_object_mut().unwrap().remove(field);
    }
    Ok(
        match rank(
            store,
            vault,
            &helper,
            query,
            &filters,
            MAX_RANKED,
            RankMode::Library { threshold },
        ) {
            Ok(result) if result.available => json!(result.ids),
            _ => json!([]),
        },
    )
}

fn summaries<'a>(items: impl Iterator<Item = &'a Value>) -> Vec<Value> {
    items
        .map(|capture| {
            let id = capture["id"].as_str().unwrap_or_default();
            let snippet: String = capture["body"]
                .as_str()
                .unwrap_or_default()
                .chars()
                .take(512)
                .collect();
            json!({"id":id,"uri":format!("scrollable://open/{id}"),"title":capture["title"],
            "kind":capture["kind"],"snippet":snippet,"preference":capture["preference"],
            "tags":capture["tags"],"spaces":capture["spaces"],"favorite":capture["favorite"],
            "trashed":capture["trashed"]})
        })
        .collect()
}

fn pagination(offset: usize, returned: usize, total: usize) -> Value {
    let end = offset + returned;
    let next = (end < total.min(MAX_RANKED)).then_some(end);
    json!({"offset":offset,"returned":returned,"total":total,"hasMore":next.is_some(),"nextOffset":next,"truncated":total > MAX_RANKED})
}

pub(crate) fn bundled_helper() -> Option<PathBuf> {
    if !cfg!(target_os = "macos") {
        return None;
    }
    let executable = std::env::current_exe().ok()?.canonicalize().ok()?;
    let directory = executable.parent()?;
    if directory.file_name()? != "Helpers"
        || directory.parent()?.file_name()? != "Contents"
        || directory.parent()?.parent()?.extension()? != "app"
    {
        return None;
    }
    let helper = directory.join("scrollable-meaning");
    helper.is_file().then_some(helper)
}

fn rank(
    store: &Store,
    vault: &Path,
    helper: &Path,
    query: &str,
    filters: &Value,
    capacity: usize,
    mode: RankMode,
) -> Result<Ranked> {
    let mut command = Command::new(helper);
    let mut request = json!({"query":query,"vault":vault,"capacity":capacity});
    if let RankMode::Library { threshold } = mode {
        command.env("SCROLLABLE_MEANING_PARENT", std::process::id().to_string());
        if let Some(threshold) = threshold {
            request["threshold"] = json!(threshold);
        }
    }
    let mut child = command
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .spawn()?;
    let result = (|| {
        let mut writer = BufWriter::new(child.stdin.take().context("Missing helper input.")?);
        let mut filters = filters
            .as_object()
            .context("Invalid semantic filters.")?
            .clone();
        filters.insert("sort".into(), json!("oldest"));
        store.visit_semantic_documents(&filters, |input| {
            match input {
                SemanticInput::Count(count) => {
                    request["count"] = json!(count);
                    serde_json::to_writer(&mut writer, &request)?;
                }
                SemanticInput::Document(document) => serde_json::to_writer(&mut writer, &document)?,
            }
            writer.write_all(b"\n")?;
            Ok(())
        })?;
        writer.flush()?;
        drop(writer);
        let mut output = Vec::new();
        child
            .stdout
            .take()
            .context("Missing helper output.")?
            .take(256 * 1024)
            .read_to_end(&mut output)?;
        let ranked: Ranked = serde_json::from_slice(&output)?;
        ensure!(
            ranked.ids.len() == ranked.total.min(capacity),
            "Invalid ranked result."
        );
        Ok(ranked)
    })();
    if result.is_err() {
        let _ = child.kill();
    }
    if !child.wait()?.success() {
        bail!("Native meaning helper failed.");
    }
    result
}
