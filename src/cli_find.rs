//! Build 144-shaped read output assembled from Scrollable's local fields.
use super::{capture_comments, capture_output, list_rows, Map, Result, Store, Value};
use anyhow::{ensure, Context};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::collections::HashMap;

pub(super) fn execute(
    store: &Store,
    dates: &SourceDates,
    mut options: Map<String, Value>,
    query: Option<&str>,
    warnings: &mut Vec<Value>,
) -> Result<(Value, Value, Option<Value>)> {
    let query = query.map(str::trim).filter(|query| !query.is_empty());
    if let Some(query) = query {
        options.insert("query".into(), json!(query));
    }
    options.entry("limit").or_insert(json!(20));
    options.entry("tag_match").or_insert(json!("all"));
    options.entry("space_match").or_insert(json!("any"));
    for key in ["tag_match", "space_match"] {
        ensure!(
            matches!(options[key].as_str(), Some("all" | "any")),
            "invalid {key}: use all or any"
        );
    }
    let space_ids = store.space_labels()?;
    if let Some(error) = resolve_filters(store, &mut options)? {
        return Ok((Value::Null, Value::Null, Some(error)));
    }
    let paths = options.remove("paths").is_some();
    let words_only = options.remove("words_only").is_some();
    let include = options.remove("include");
    ensure!(
        include.as_ref().is_none_or(|value| value == "context"),
        "--include expects context"
    );
    let context = include.is_some();
    let limit = options["limit"].as_u64().unwrap_or_default();
    validate_limit(limit, if context { 50 } else { 200 })?;
    let terms: Vec<_> = query
        .into_iter()
        .flat_map(str::split_whitespace)
        .map(str::to_lowercase)
        .collect();
    let mut interpretation = json!({
        "contextIncluded":context,
        "filters":{
            "types":options.get("kinds").cloned().unwrap_or(json!([])),
            "tags":options.get("tags").cloned().unwrap_or(json!([])),
            "spaces":options.get("spaces").and_then(Value::as_array).into_iter().flatten()
                .filter_map(Value::as_str).map(|name| json!({"id":name,"name":space_ids.get(name),"available":true}))
                .collect::<Vec<_>>(),
            "state":if options.contains_key("all_states") {"all"} else if options.get("scope")==Some(&json!("trash")) {"deleted"} else {"active"},
            "tagMatch":options["tag_match"],"spaceMatch":options["space_match"]
        },
        "sort":options.get("sort").and_then(Value::as_str).unwrap_or(if query.is_some() {"relevance"} else {"created"}),
        "order":options.get("order").and_then(Value::as_str).unwrap_or("desc"),
        "terms":terms,
        "searchedFields":if query.is_some() {json!(["title","user note","description","note","reader text","tags","URL","source app","author"])} else {json!([])}
    });
    for (from, to) in [("triage", "triage"), ("favorite", "pinned")] {
        if let Some(value) = options.get(from) {
            interpretation["filters"][to] = if from == "triage" && value == "archive" {
                json!("archived")
            } else {
                value.clone()
            };
        }
    }
    if let Some(query) = query {
        interpretation["text"] = json!(query);
        interpretation["meaning"] = if words_only {
            json!({"status":"words_only","found":0})
        } else {
            json!({"status":"not_ready","found":0,"note":"Search by meaning is unavailable in this CLI."})
        };
    }
    ensure!(
        interpretation["sort"] != "relevance" || interpretation["order"] != "asc",
        "ascending relevance is unavailable; use --sort created --order asc"
    );
    let mut list = list_rows(store, options, !paths, true)?;
    if paths {
        return Ok((json!(super::primary_paths(&list.rows)?), Value::Null, None));
    }
    let mut items = Vec::new();
    let mut budget = FindPageBudget::new(list.rows.len());
    for (index, capture) in list.rows.iter().enumerate() {
        let mut item = find_match(capture, query, list.offset + index as u64 + 1);
        item["spaces"] = json!(linked_spaces(capture));
        item["capture"] = find_summary(store, dates, capture)?;
        if context {
            item["detail"] = context_detail(store, capture)?;
        }
        if !budget.push(&mut items, item)? {
            break;
        }
    }
    if let Some(warning) = budget.warning(&mut list.page, limit, items.len()) {
        list.page["nextCursor"] = list.cli_cursor(items.len());
        warnings.push(warning);
    }
    Ok((
        json!({"items":items,"alternatives":{},"interpretation":interpretation,
        "refinements":list.refinements}),
        list.page,
        None,
    ))
}

pub(super) struct FindRefinements {
    pub(super) tags: HashMap<String, usize>,
    pub(super) spaces: HashMap<String, usize>,
    pub(super) kinds: HashMap<String, usize>,
}

impl FindRefinements {
    pub(super) fn json(self, space_labels: &HashMap<String, String>) -> Value {
        let facet = |counts: HashMap<String, usize>| {
            let mut values: Vec<_> = counts.into_iter().collect();
            values
                .sort_by(|(a, count_a), (b, count_b)| count_b.cmp(count_a).then_with(|| a.cmp(b)));
            values
                .into_iter()
                .take(20)
                .map(|(value, count)| json!({"value":value,"count":count}))
                .collect::<Vec<_>>()
        };
        let mut spaces: Vec<_> = self.spaces.into_iter().collect();
        spaces.sort_by(|(a, count_a), (b, count_b)| {
            count_b
                .cmp(count_a)
                .then_with(|| space_labels.get(a).cmp(&space_labels.get(b)))
                .then_with(|| a.cmp(b))
        });
        let spaces: Vec<_> = spaces.into_iter().take(20).map(|(id, count)|
            json!({"name":space_labels.get(&id),"id":id,"count":count,"available":true})).collect();
        json!({"tags":facet(self.tags),"spaces":spaces,"types":facet(self.kinds)})
    }
}

pub(super) struct FindPageBudget {
    remaining: usize,
    candidates: usize,
}

impl FindPageBudget {
    pub(super) fn new(candidates: usize) -> Self {
        // shortcut: Bound compact JSON item bytes; calibrate envelope overhead if exact page cutoffs are needed.
        Self {
            remaining: 22 * 1024,
            candidates,
        }
    }

    pub(super) fn push(&mut self, items: &mut Vec<Value>, item: Value) -> Result<bool> {
        let bytes = serde_json::to_vec(&item)?.len() + 1;
        if bytes > self.remaining && !items.is_empty() {
            return Ok(false);
        }
        self.remaining = self.remaining.saturating_sub(bytes);
        items.push(item);
        Ok(true)
    }

    pub(super) fn warning(&self, page: &mut Value, limit: u64, returned: usize) -> Option<Value> {
        if returned == self.candidates {
            return None;
        }
        page["returned"] = json!(returned);
        page["hasMore"] = json!(true);
        Some(
            json!({"code":"page_truncated","details":{"requested":limit,"returned":returned},
            "message":format!("This page contains {returned} results to limit response size. Use page.nextCursor to continue.")}),
        )
    }
}

pub(super) fn linked_spaces(capture: &Value) -> Vec<Value> {
    string_array(capture, "space_ids")
        .zip(string_array(capture, "spaces"))
        .map(|(id, name)| json!({"id":id,"name":name,"available":true}))
        .collect()
}

pub(super) fn find_match(capture: &Value, query: Option<&str>, rank: u64) -> Value {
    let mut item = json!({"rank":rank});
    if let Some(query) = query {
        let body = capture["body"].as_str().unwrap_or_default();
        let title = capture["title"].as_str().unwrap_or_default();
        let terms: Vec<_> = words(query).collect();
        item["matchedBy"] = json!("words");
        for (name, value) in [
            ("Title", title),
            ("Content", body),
            ("URL", capture["url"].as_str().unwrap_or_default()),
        ] {
            if !terms.is_empty()
                && terms
                    .iter()
                    .all(|term| words(value).any(|word| word.starts_with(term)))
            {
                item["matchedField"] = json!(name);
                break;
            }
        }
        let snippet = body
            .lines()
            .find(|line| !line.trim().is_empty())
            .unwrap_or(title);
        item["snippet"] = json!(snippet.chars().take(240).collect::<String>());
    }
    item
}

fn words(value: &str) -> impl Iterator<Item = String> + '_ {
    value
        .split(|ch: char| !ch.is_alphanumeric())
        .filter(|word| !word.is_empty())
        .map(str::to_lowercase)
}

fn string_array<'a>(capture: &'a Value, key: &str) -> impl Iterator<Item = &'a str> {
    capture[key]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
}

pub(super) fn find_summary(store: &Store, dates: &SourceDates, capture: &Value) -> Result<Value> {
    let mut result = summary(store, dates, capture_output(capture.clone(), false))?;
    if super::mcp::note_body(capture).is_some() {
        let file_count = result["fileCount"].as_u64().context("capture file count")?;
        result["fileCount"] = json!(file_count + 1);
    }
    Ok(result)
}

pub(super) fn summary(store: &Store, dates: &SourceDates, mut capture: Value) -> Result<Value> {
    let id = capture["id"].as_str().context("capture id")?;
    let uri = format!("scrollable://open/{id}");
    let original = dates.for_capture(id)?;
    let count = capture_comments(store, &json!({"id":capture["id"]}))?.len();
    let file_count = capture["attachments"]
        .as_array()
        .into_iter()
        .flatten()
        .filter(|item| {
            !scrollable::is_derived_attachment(item["kind"].as_str().unwrap_or_default())
        })
        .count();
    let author_ids = dates.author_ids(id)?;
    let fields = capture.as_object_mut().context("capture object")?;
    fields.insert("uri".into(), json!(uri));
    let mut source = Map::new();
    if fields["url"]
        .as_str()
        .is_some_and(|url| url.starts_with("http://") || url.starts_with("https://"))
    {
        source.insert("kind".into(), json!("url"));
    }
    for (from, to) in [("url", "url"), ("source_app", "app")] {
        if let Some(value) = fields.get(from).and_then(Value::as_str) {
            source.insert(to.into(), json!(value));
        }
    }
    if !source.is_empty() {
        fields.insert("source".into(), Value::Object(source));
    }
    if let Some(original) = original {
        for (source, target) in [("createdAt", "createdAt"), ("updatedAt", "sourceUpdatedAt")] {
            if let Some(date) = original[source]
                .as_str()
                .and_then(|value| chrono::DateTime::parse_from_rfc3339(value).ok())
            {
                fields.insert(
                    target.into(),
                    json!(date
                        .with_timezone(&chrono::Utc)
                        .to_rfc3339_opts(chrono::SecondsFormat::AutoSi, true)),
                );
            }
        }
    }
    fields.insert("commentCount".into(), json!(count));
    fields.insert("fileCount".into(), json!(file_count));
    add_space_ids(fields)?;
    fields.insert("authorIds".into(), json!(author_ids));
    fields.retain(|_, value| !value.is_null());
    Ok(capture)
}

pub(super) fn add_space_ids(fields: &mut Map<String, Value>) -> Result<()> {
    let ids = fields
        .get("space_ids")
        .and_then(Value::as_array)
        .cloned()
        .context("missing ordered Space IDs")?;
    if let Some(primary) = ids.first() {
        fields.insert("primarySpaceId".into(), json!(primary));
    }
    fields.insert("spaceIds".into(), json!(ids));
    Ok(())
}

fn files(capture: &Value) -> Vec<Value> {
    let id = &capture["id"];
    let mut files: Vec<_> = capture["attachments"]
        .as_array()
        .into_iter()
        .flatten()
        .enumerate()
        .filter(|(_, item)| {
            !scrollable::is_derived_attachment(item["kind"].as_str().unwrap_or_default())
        })
        .map(|(index, item)| {
            let mut file = item.clone();
            file["id"] = json!(index.to_string());
            if let Some(path) = item["path"].as_str() {
                if let Ok(metadata) = std::fs::metadata(path) {
                    file["sizeBytes"] = json!(metadata.len());
                }
            }
            file["uri"] = json!(format!(
                "scrollable://file/{}/attachment/{index}",
                id.as_str().unwrap_or_default()
            ));
            file
        })
        .collect();
    if let (Some(id), Some(body)) = (id.as_str(), super::mcp::note_body(capture)) {
        let mut note = json!({
            "id":"note","kind":"note","uri":format!("scrollable://file/{id}/note"),
            "originalFilename":"note.md","mimeType":"text/markdown","sizeBytes":body.len()
        });
        if body.len() <= super::mcp::NOTE_LIMIT {
            note["checksum"] = json!(format!("sha256:{:x}", Sha256::digest(body.as_bytes())));
        }
        files.push(note);
    }
    files
}

pub(super) fn context_detail(store: &Store, capture: &Value) -> Result<Value> {
    let body = capture["body"].as_str().unwrap_or_default();
    let mut sections = Vec::new();
    if !body.is_empty() {
        let kind = if matches!(capture["kind"].as_str(), Some("note" | "quote")) {
            "note"
        } else {
            "body"
        };
        let mut section = text_section(kind, body);
        if super::mcp::note_body(capture).is_some() {
            section["fileId"] = json!("note");
        }
        sections.push(section);
    }
    if capture["kind"]
        .as_str()
        .is_some_and(|kind| matches!(kind, "link" | "url" | "web" | "article"))
        && capture["trashed"] == false
    {
        let article = store.call("reader_article", &json!({"id":capture["id"]}))?;
        if let Some(text) = article["text"].as_str().filter(|text| !text.is_empty()) {
            sections.push(text_section("reader", text));
        }
    }
    Ok(
        json!({"comments":capture_comments(store, &json!({"id":capture["id"]}))?,"files":files(capture),
        "context":{"complete":true,"sections":sections},
        "metadata":{"state":{"triage":if capture["triage"] == "archive" {json!("archived")} else {capture["triage"].clone()},"pinned":capture["favorite"],"deleted":capture["trashed"]}}}),
    )
}

fn text_section(kind: &str, text: &str) -> Value {
    json!({"kind":kind,"available":true,"mimeType":if kind == "reader" {"text/plain"} else {"text/markdown"},
        "sizeBytes":text.len(),"text":text,"truncated":false})
}

pub(super) fn detail(
    store: &Store,
    dates: &SourceDates,
    capture: Value,
    include: Option<&str>,
    compact: bool,
) -> Result<Value> {
    let mut output = summary(store, dates, capture_output(capture.clone(), false))?;
    output["files"] = json!(files(&capture));
    if let Some(note) = capture["user_note"].as_str() {
        output["userNote"] = json!(note);
    }
    if include == Some("content") {
        let mut content = json!({});
        if let Some(body) = capture["body"].as_str().filter(|body| !body.is_empty()) {
            let field = if matches!(capture["kind"].as_str(), Some("note" | "quote")) {
                "note"
            } else {
                "body"
            };
            content[field] = json!(body);
        }
        output["content"] = content;
    } else if include == Some("context") {
        let detail = context_detail(store, &capture)?;
        output["context"] = detail["context"].clone();
        output["metadata"] = detail["metadata"].clone();
    }
    if !compact {
        output["comments"] = json!(capture_comments(store, &json!({"id":capture["id"]}))?);
    }
    Ok(output)
}

pub(super) struct SourceDates(rusqlite::Connection);

impl SourceDates {
    pub(super) fn open(vault: &std::path::Path) -> Result<Self> {
        let db = rusqlite::Connection::open_with_flags(
            vault.join("scrollable.sqlite3"),
            rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY,
        )?;
        db.busy_timeout(std::time::Duration::from_secs(5))?;
        Ok(Self(db))
    }

    fn author_ids(&self, id: &str) -> Result<Vec<String>> {
        let mut query = self.0.prepare(
            "SELECT CAST(ca.author AS TEXT) FROM capture_authors ca
            JOIN captures c ON c.seq = ca.capture WHERE c.id = ? ORDER BY ca.author",
        )?;
        let rows = query.query_map([id], |row| row.get(0))?;
        Ok(rows.collect::<rusqlite::Result<Vec<_>>>()?)
    }

    fn for_capture(&self, id: &str) -> Result<Option<Value>> {
        use rusqlite::OptionalExtension;
        let value: Option<String> = self
            .0
            .query_row(
                "SELECT source_dates FROM resurf_imports WHERE capture_id = ?",
                [id],
                |row| row.get(0),
            )
            .optional()?;
        value
            .map(|value| serde_json::from_str(&value).map_err(Into::into))
            .transpose()
    }
}

pub(super) fn resolve_filters(
    store: &Store,
    options: &mut Map<String, Value>,
) -> Result<Option<Value>> {
    for (key, registry, label) in [("tags", "tags", "tag"), ("spaces", "spaces", "Space")] {
        let Some(selectors) = options.get_mut(key).and_then(Value::as_array_mut) else {
            continue;
        };
        let available = if key == "tags" {
            store.call(registry, &json!({}))?
        } else {
            Value::Null
        };
        for selector in selectors {
            let name = selector.as_str().context("invalid filter name")?;
            if key == "spaces" {
                match store.resolve_space_selector(name, false) {
                    Ok(canonical) => {
                        *selector = json!(canonical);
                        continue;
                    }
                    Err(error) => {
                        let message = error.to_string();
                        let code = if message.contains("ambiguous") {
                            "ambiguous_selector"
                        } else {
                            "not_found"
                        };
                        return Ok(Some(
                            json!({"code":code,"message":message,"details":{"selector":name,"trashedCandidates":[]},"retryable":false}),
                        ));
                    }
                }
            }
            let exact = available
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(Value::as_str)
                .filter(|value| value.to_lowercase() == name.to_lowercase())
                .collect::<Vec<_>>();
            let canonical = exact
                .iter()
                .find(|value| **value == name)
                .or_else(|| (exact.len() == 1).then(|| &exact[0]));
            if let Some(canonical) = canonical {
                *selector = json!(canonical);
            } else {
                let code = if exact.is_empty() {
                    "not_found"
                } else {
                    "ambiguous_selector"
                };
                let message = if exact.is_empty() {
                    format!("No {label} named “{name}” exists in this vault.")
                } else {
                    format!("{label} name “{name}” is ambiguous.")
                };
                return Ok(Some(json!({"code":code,"message":message,
                    "details":{"selector":name,"candidates":exact},"retryable":false})));
            }
        }
    }
    if let Some(types) = options.get("kinds").and_then(Value::as_array) {
        const STANDARD: &[&str] = &[
            "note",
            "quote",
            "color",
            "link",
            "product",
            "article",
            "pdf",
            "image",
            "video",
            "audio",
            "voiceNote",
            "file",
            "social",
            "post",
        ];
        let mut invalid = Vec::new();
        for value in types {
            let kind = value.as_str().context("invalid type filter")?;
            if !STANDARD.contains(&kind)
                && store.call("count", &json!({"kind":kind}))? == 0
                && store.call("count", &json!({"kind":kind,"scope":"trash"}))? == 0
            {
                invalid.push(kind);
            }
        }
        if !invalid.is_empty() {
            return Ok(Some(
                json!({"code":"invalid_input","details":{"received":invalid,"allowed":STANDARD},
                "message":format!("Unknown capture type: {}.",invalid.join(", ")),"retryable":false}),
            ));
        }
    }
    Ok(None)
}

#[derive(Debug)]
pub(super) struct InputError(pub Value);
impl std::fmt::Display for InputError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.0["message"].as_str().unwrap_or("invalid input"))
    }
}
impl std::error::Error for InputError {}

pub(super) fn validate_limit(limit: u64, max: u64) -> Result<()> {
    if (1..=max).contains(&limit) {
        return Ok(());
    }
    Err(InputError(
        json!({"code":"invalid_input","details":{"minimum":1,"maximum":max},
        "message":format!("limit must be between 1 and {max}."),"retryable":false}),
    )
    .into())
}

pub(super) fn cursor_error() -> InputError {
    InputError(
        json!({"code":"invalid_input","message":"The cursor is invalid or came from an incompatible version.",
        "retryable":false,"suggestions":["Restart the query without a cursor."]}),
    )
}

pub(super) fn cursor_query_error() -> InputError {
    InputError(json!({"code":"invalid_input","retryable":false,
        "message":"This cursor belongs to a different query or filter set.",
        "suggestions":["Use the cursor with its original query, or restart without one."]}))
}

pub(super) fn validate_cursor_result(expected: Option<&str>, actual: &str) -> Result<()> {
    if expected.is_some_and(|expected| expected != actual) {
        return Err(InputError(json!({"code":"conflict","retryable":false,
            "message":"The matching captures changed after this cursor was created.",
            "suggestions":["Restart the query without a cursor to avoid skipped or duplicated results."]})).into());
    }
    Ok(())
}
