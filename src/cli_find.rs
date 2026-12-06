//! Build 144-shaped read output assembled from Scrollable's local fields.
use super::{capture_output, list_rows, Map, Result, Store, Value};
use anyhow::{ensure, Context};
use pulldown_cmark::{CodeBlockKind, Event, Parser, Tag, TagEnd};
use serde_json::json;
use sha2::{Digest, Sha256};
use std::{collections::HashMap, io::Read, path::Path};
use unicode_segmentation::UnicodeSegmentation;

pub(super) fn execute(
    store: &Store,
    dates: &SourceDates,
    vault: &Path,
    mut options: Map<String, Value>,
    query: Option<&str>,
    warnings: &mut Vec<Value>,
) -> Result<(Value, Value, Option<Value>)> {
    let query = query.map(str::trim).filter(|query| !query.is_empty());
    if query.is_none() && options.get("sort").is_some_and(|sort| sort == "relevance") {
        options.insert("sort".into(), json!("created"));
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
    if let Some(query) = query {
        validate_query_state(&options)?;
        scrollable::apply_query_colors(&mut options, query);
    }
    let space_ids = store.space_labels()?;
    if let Some(error) = resolve_filters(store, &mut options)? {
        return Ok((Value::Null, Value::Null, Some(error)));
    }
    let terms = reported_terms(query);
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
        "searchedFields":searched_fields(query)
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
    }
    ensure!(
        interpretation["sort"] != "relevance" || interpretation["order"] != "asc",
        "ascending relevance is unavailable; use --sort created --order asc"
    );
    let color_match = options.contains_key("query_colors");
    let meaning = super::mcp::meaning::integrate(
        store,
        vault,
        &mut options,
        words_only,
        super::mcp::saved_permissions(vault)["meaning"] == true,
    );
    let mut list = list_rows(store, options, !paths, true)?;
    if query.is_some() {
        interpretation["meaning"] = cli_meaning_status(meaning, list.meaning_total);
    }
    if paths {
        return Ok((json!(super::primary_paths(&list.rows)?), Value::Null, None));
    }
    let mut items = Vec::new();
    let mut budget = FindPageBudget::new(list.rows.len());
    for (index, capture) in list.rows.iter().enumerate() {
        let comments = capture["id"].as_str().and_then(|id| list.comments.get(id));
        let rank = list.offset + index as u64 + 1;
        let mut item = if list
            .meaning_matches
            .contains(capture["id"].as_str().unwrap_or_default())
        {
            meaning_match(capture, rank)
        } else {
            find_match(
                capture,
                comments.map(String::as_str),
                query,
                color_match,
                rank,
            )
        };
        item["spaces"] = json!(linked_spaces(capture));
        item["capture"] = find_summary(store, dates, capture)?;
        if context {
            item["detail"] = context_detail(store, dates, vault, capture)?;
        }
        if !budget.push(&mut items, item)? {
            break;
        }
    }
    if let Some(warning) = budget.warning(&mut list.page, limit, items.len()) {
        list.page["nextCursor"] = list.cli_cursor(items.len());
        warnings.push(warning);
    }
    let alternatives = render_alternatives(
        list.alternatives,
        query,
        color_match,
        |mut item, capture| {
            item["spaces"] = json!(linked_spaces(capture));
            item["capture"] = find_summary(store, dates, capture)?;
            Ok(item)
        },
    )?;
    let data = json!({"items":items,"alternatives":alternatives,"interpretation":interpretation,
        "refinements":list.refinements});
    Ok((data, list.page, None))
}

pub(super) fn cli_meaning_status(status: super::mcp::meaning::MeaningStatus, found: u64) -> Value {
    let mut status = status.json(found);
    if status["status"] == "not_ready" {
        status["note"] = json!("Search by meaning is unavailable. Check the selected vault’s meaning setting in Settings → MCP and use the macOS app’s bundled CLI.");
    }
    status
}

pub(super) fn meaning_match(capture: &Value, rank: u64) -> Value {
    let mut item = json!({"rank":rank,"matchedBy":"meaning"});
    if let Some(excerpt) = browse_excerpt(capture) {
        item["snippet"] = Value::String(excerpt);
    }
    item
}

pub(super) fn render_alternatives(
    alternative: Option<scrollable::FindAlternatives>,
    query: Option<&str>,
    color_match: bool,
    render: impl Fn(Value, &Value) -> Result<Value>,
) -> Result<Value> {
    let Some(alternative) = alternative else {
        return Ok(json!({}));
    };
    let mut samples = Vec::new();
    let mut budget = FindPageBudget::new(alternative.rows.len());
    for (index, capture) in alternative.rows.iter().enumerate() {
        let comments = capture["id"]
            .as_str()
            .and_then(|id| alternative.comments.get(id));
        let item = find_match(
            capture,
            comments.map(String::as_str),
            query,
            color_match,
            index as u64 + 1,
        );
        if !budget.push(&mut samples, render(item, capture)?)? {
            break;
        }
    }
    Ok(
        json!({"withoutFilters":{"count":alternative.total,"label":"Matches before filters","samples":samples}}),
    )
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

pub(super) fn find_match(
    capture: &Value,
    comments: Option<&str>,
    query: Option<&str>,
    color_match: bool,
    rank: u64,
) -> Value {
    let mut item = json!({"rank":rank});
    if color_match {
        item["matchedBy"] = json!("words");
        item["matchedField"] = json!("Color");
        return item;
    }
    if let Some(query) = query {
        let body = capture["body"].as_str().unwrap_or_default();
        let title = capture["title"].as_str().unwrap_or_default();
        let terms: Vec<_> = scrollable::query_terms(query)
            .map(|term| term.text.to_lowercase())
            .collect();
        if terms.is_empty() {
            return item;
        }
        let note = capture["user_note"].as_str().unwrap_or_default();
        let description = capture["description"].as_str().unwrap_or_default();
        let matches = |value: &str| {
            let value = scrollable::collapse_spaces(value).to_lowercase();
            terms.iter().any(|term| {
                value.match_indices(term).any(|(start, found)| {
                    if value.is_ascii() {
                        return true;
                    }
                    let end = start + found.len();
                    [start, end].into_iter().all(|offset| {
                        unicode_segmentation::GraphemeCursor::new(offset, value.len(), true)
                            .is_boundary(&value, 0)
                            .unwrap_or(false)
                    })
                })
            })
        };
        item["matchedBy"] = json!("words");
        let lower_title = title.to_lowercase();
        let quoted_phrase = terms.len() == 1
            && scrollable::query_terms(query).next().is_some_and(|term| term.quoted);
        let field = if terms.iter().all(|term| lower_title.contains(term)) {
            Some("Title")
        } else if string_array(capture, "tags").any(matches) {
            Some("Tag")
        } else if string_array(capture, "spaces").any(matches) {
            Some(if quoted_phrase { "Metadata" } else { "Space" })
        } else if capture["url"].as_str().is_some_and(matches) {
            Some("URL")
        } else if [note, description, body].into_iter().any(matches)
            || comments.is_some_and(matches)
        {
            Some("Content")
        } else if capture["source_app"].as_str().is_some_and(matches) {
            Some("Metadata")
        } else if matches(title) {
            Some("Title")
        } else {
            None
        };
        if let Some(field) = field {
            item["matchedField"] = json!(field);
        }
        let mut text = [note.trim(), description.trim(), body.trim()]
            .into_iter()
            .filter(|text| !text.is_empty())
            .map(markdown_excerpt)
            .filter(|text| !text.is_empty())
            .collect::<Vec<_>>()
            .join(" ");
        if let Some(comments) = comments {
            if !text.is_empty() {
                text.push(' ');
            }
            text.push_str(comments);
        }
        if !text.is_empty() {
            item["snippet"] = json!(query_excerpt(&scrollable::collapse_spaces(&text), &terms));
        }
    }
    item
}

pub(super) fn reported_terms(query: Option<&str>) -> Vec<String> {
    query.map_or_else(Vec::new, scrollable::reported_query_terms)
}

pub(super) fn searched_fields(query: Option<&str>) -> Value {
    if query.is_some() {
        json!([
            "title",
            "user note",
            "description",
            "note",
            "reader text",
            "comments",
            "highlights",
            "tags",
            "Space names",
            "URL",
            "source app",
            "author"
        ])
    } else {
        json!([])
    }
}

pub(super) fn browse_excerpt(capture: &Value) -> Option<String> {
    ["user_note", "description", "body"]
        .into_iter()
        .filter_map(|key| capture[key].as_str())
        .map(str::trim)
        .find(|text| !text.is_empty())
        .map(|text| {
            let flat = markdown_excerpt(text)
                .split_whitespace()
                .collect::<Vec<_>>()
                .join(" ");
            query_excerpt(&flat, &[])
        })
        .filter(|text| !text.is_empty())
}

fn markdown_excerpt(markdown: &str) -> String {
    // Normalize bare CR for the parser while keeping its byte offsets in the original text.
    let bare_cr = markdown.contains('\r') && !markdown.contains('\n');
    let normalized = bare_cr.then(|| markdown.replace('\r', "\n"));
    let input = normalized.as_deref().unwrap_or(markdown);
    let mut text = String::new();
    let mut in_code_block = false;
    let mut fence_ending = None;
    let mut quote_depth = 0;
    let mut quote_line = None;
    for (event, range) in Parser::new(input).into_offset_iter() {
        let source = &markdown[range.clone()];
        if quote_depth > 0
            && !in_code_block
            && matches!(
                event,
                Event::Text(_)
                    | Event::Code(_)
                    | Event::Start(Tag::Emphasis | Tag::Strong | Tag::Link { .. } | Tag::Item)
            )
        {
            let start = markdown[..range.start]
                .rfind(['\r', '\n'])
                .map_or(0, |i| i + 1);
            let line_prefix = &markdown[start..range.start];
            let mut prefix = line_prefix.trim_start_matches(' ');
            if let Some(ending) = LINE_ENDINGS
                .into_iter()
                .find(|ending| markdown[..start].ends_with(ending))
                .filter(|_| prefix.starts_with('>') && quote_line != Some(start))
            {
                let item = matches!(event, Event::Start(Tag::Item));
                if item && !text.is_empty() && !text.ends_with(['\r', '\n']) {
                    text.push_str(ending);
                }
                if ending.starts_with('\r') {
                    if line_prefix.starts_with(' ') {
                        text.push(' ');
                    }
                    while let Some(rest) = prefix.strip_prefix('>') {
                        text.push('>');
                        prefix = rest;
                        if let Some(rest) = prefix.strip_prefix(' ') {
                            text.push(' ');
                            prefix = rest;
                        }
                    }
                    if item {
                        if !text.ends_with(' ') {
                            text.push(' ');
                        }
                        let marker = source.split_ascii_whitespace().next().unwrap_or_default();
                        text.push_str(marker);
                        text.push(' ');
                    }
                }
                quote_line = Some(start);
            }
        }
        let mut breaks = match event {
            Event::Start(Tag::BlockQuote(_)) => {
                quote_depth += 1;
                0
            }
            Event::End(TagEnd::BlockQuote(_)) => {
                quote_depth -= 1;
                0
            }
            Event::Start(Tag::CodeBlock(ref kind)) => {
                in_code_block = true;
                fence_ending = None;
                if matches!(kind, CodeBlockKind::Fenced(info) if info.is_empty()) {
                    if bare_cr && source.contains('\r') {
                        fence_ending = Some("\r");
                    } else if source.contains("\r\n")
                        && source
                            .match_indices('\n')
                            .all(|(index, _)| source[..index].ends_with('\r'))
                    {
                        fence_ending = Some("\r\n");
                    }
                }
                if let Some(ending) = fence_ending.filter(|_| !text.is_empty()) {
                    text.push_str(ending);
                }
                0
            }
            Event::Text(ref value) | Event::Code(ref value) => {
                if in_code_block
                    && source.starts_with('\n')
                    && markdown[..range.start].ends_with('\r')
                {
                    text.push('\r');
                }
                if in_code_block && bare_cr && value.contains('\n') {
                    text.push_str(&value.replace('\n', "\r"));
                } else {
                    text.push_str(value);
                }
                0
            }
            Event::Start(Tag::Item) => {
                let preceding = &markdown[..range.start];
                let before_indent = preceding.trim_end_matches([' ', '\t']);
                let line_ending = LINE_ENDINGS
                    .into_iter()
                    .find(|ending| before_indent.ends_with(ending));
                if let Some(ending) = line_ending.filter(|_| !text.is_empty()) {
                    if !text.ends_with(['\r', '\n']) {
                        text.push_str(ending);
                    }
                    if ending.starts_with('\r') {
                        let marker = source.split_ascii_whitespace().next().unwrap_or_default();
                        if preceding.len() > before_indent.len() || marker == "*" {
                            text.push(' ');
                        }
                        if marker != "*" && !marker.is_empty() {
                            text.push_str(marker);
                            text.push(' ');
                        }
                    }
                }
                0
            }
            Event::Start(Tag::Heading { .. })
                if markdown[..range.start].ends_with('\r')
                    || markdown[..range.start].ends_with("\r\n") =>
            {
                let marker = source
                    .trim_start_matches([' ', '\t'])
                    .split([' ', '\t', '\r', '\n'])
                    .next()
                    .unwrap_or_default();
                if !marker.is_empty() && marker.bytes().all(|byte| byte == b'#') {
                    text.push_str(marker);
                    text.push(' ');
                }
                0
            }
            Event::HardBreak => {
                if source.starts_with('\\') {
                    text.push('\\');
                } else if source.contains('\r') {
                    text.push(' ');
                }
                1
            }
            Event::SoftBreak | Event::End(TagEnd::Item) => 1,
            Event::End(TagEnd::List(_))
                if quote_depth > 0
                    && LINE_ENDINGS
                        .iter()
                        .any(|ending| markdown[range.end..].starts_with(ending)) =>
            {
                2
            }
            Event::End(TagEnd::CodeBlock) => {
                in_code_block = false;
                if fence_ending.is_some() {
                    3
                } else {
                    2
                }
            }
            Event::End(TagEnd::Paragraph | TagEnd::Heading(_)) => 2,
            _ => 0,
        };
        if breaks != 0 && !text.is_empty() {
            let after = markdown[range.end..].trim_start_matches([' ', '\t']);
            let trailing_ending = LINE_ENDINGS
                .into_iter()
                .find(|ending| source.ends_with(ending));
            let next_ending = LINE_ENDINGS
                .into_iter()
                .find(|ending| after.starts_with(ending));
            let mut first = trailing_ending.or(next_ending).unwrap_or("\n");
            let mut second = next_ending;
            if matches!(event, Event::End(TagEnd::Paragraph))
                && quote_depth > 0
                && first.starts_with('\r')
                && trailing_ending.is_some()
            {
                let mut remaining = after;
                while let Some(index) = remaining.find(['\r', '\n']) {
                    let marker = remaining[..index].trim();
                    if !marker.starts_with('>') || !marker.chars().all(|ch| matches!(ch, '>' | ' ')) {
                        break;
                    }
                    let Some(ending) = LINE_ENDINGS
                        .into_iter()
                        .find(|ending| remaining[index..].starts_with(ending))
                    else {
                        break;
                    };
                    if remaining == after && !text.ends_with(['\r', '\n']) {
                        text.push_str(first);
                    }
                    text.push_str(marker);
                    text.push_str(ending);
                    remaining = remaining[index + ending.len()..].trim_start_matches([' ', '\t']);
                }
                if remaining != after {
                    continue;
                }
            }
            if matches!(event, Event::End(TagEnd::Item)) {
                // A tight list owns the blank line after its last item in the item's range.
                let mut endings = source[source.trim_end().len()..]
                    .graphemes(true)
                    .filter(|ending| LINE_ENDINGS.contains(ending));
                first = endings.next().unwrap_or(first);
                second = endings.next();
                if second.is_some() {
                    breaks = 2;
                }
            }
            let trailing = text
                .graphemes(true)
                .rev()
                .take(breaks)
                .take_while(|grapheme| matches!(*grapheme, "\r\n" | "\r" | "\n"))
                .count();
            for ending in [first, second.unwrap_or(first), first]
                .into_iter()
                .take(breaks)
                .skip(trailing)
            {
                text.push_str(ending);
            }
            if matches!(event, Event::End(TagEnd::Paragraph)) && first.starts_with('\r') {
                // The reference collapses LF paragraph gaps and retains extra CR gaps.
                let mut remaining = after;
                if trailing_ending.is_none() {
                    remaining = remaining.strip_prefix(first).unwrap_or(remaining);
                }
                if let Some(ending) = second {
                    remaining = remaining.strip_prefix(ending).unwrap_or(remaining);
                }
                loop {
                    let line = remaining.trim_start_matches([' ', '\t']);
                    let Some(ending) = LINE_ENDINGS.into_iter().find(|e| line.starts_with(e))
                    else {
                        break;
                    };
                    if line.len() != remaining.len() && ending.starts_with('\r') {
                        text.push(' ');
                    }
                    text.push_str(ending);
                    remaining = &line[ending.len()..];
                }
            }
        }
    }
    text.truncate(text.trim_end().len());
    text
}

const LINE_ENDINGS: [&str; 3] = ["\r\n", "\n", "\r"];

// Show enough preceding context for a late match. Indices refer to the original text,
// including when case folding changes the byte length of a word.
fn query_excerpt(text: &str, terms: &[String]) -> String {
    let lower = text.to_lowercase();
    let match_range = terms
        .iter()
        .filter_map(|term| lower.find(term).map(|start| (start, start + term.len())))
        .min_by_key(|&(start, _)| start)
        .map(|(start, end)| {
            if text.is_ascii() {
                return (start, end);
            }
            let mut first = None;
            let mut folded = 0;
            for (index, grapheme) in text.grapheme_indices(true) {
                folded += grapheme.to_lowercase().len();
                if start < folded {
                    first.get_or_insert(index);
                }
                if end <= folded {
                    return (first.unwrap_or(index), index + grapheme.len());
                }
            }
            (first.unwrap_or(0), text.len())
        });
    let (start, end) = if let Some((first, last)) = match_range {
        let before = text[..first]
            .grapheme_indices(true)
            .rev()
            .nth(47)
            .map_or(0, |(index, _)| index);
        let after = text[last..]
            .grapheme_indices(true)
            .nth(92)
            .map_or(text.len(), |(index, _)| last + index);
        (before, after)
    } else {
        (
            0,
            text.grapheme_indices(true)
                .nth(140)
                .map_or(text.len(), |(index, _)| index),
        )
    };
    format!(
        "{}{}{}",
        if start == 0 { "" } else { "..." },
        &text[start..end],
        if end == text.len() || match_range.is_none() {
            ""
        } else {
            "..."
        }
    )
}

fn string_array<'a>(capture: &'a Value, key: &str) -> impl Iterator<Item = &'a str> {
    capture[key]
        .as_array()
        .into_iter()
        .flatten()
        .filter_map(Value::as_str)
}

pub(super) fn find_summary(store: &Store, dates: &SourceDates, capture: &Value) -> Result<Value> {
    let mut result = summary_with_annotations(store, dates, capture.clone(), true)?;
    if let Some(note) = capture["user_note"]
        .as_str()
        .filter(|note| !note.is_empty())
    {
        result["userNote"] = json!(note);
    }
    Ok(result)
}

pub(super) fn summary(store: &Store, dates: &SourceDates, capture: Value) -> Result<Value> {
    summary_with_annotations(store, dates, capture, false)
}

fn summary_with_annotations(
    store: &Store,
    dates: &SourceDates,
    capture: Value,
    include_highlights: bool,
) -> Result<Value> {
    let id = capture["id"].as_str().context("capture id")?;
    let uri = format!("scrollable://open/{id}");
    let original = dates.for_capture(id)?;
    let annotations = store.call("annotations", &json!({"id":id}))?;
    let count = annotations
        .as_array()
        .context("capture annotations")?
        .iter()
        .filter(|item| include_highlights || item["kind"] == "comment")
        .count();
    let file_count = capture["attachments"].as_array().map_or(0, Vec::len)
        + usize::from(super::mcp::note_body(&capture).is_some());
    let author_ids = dates.author_ids(id)?;
    let created = capture["created_at"].as_i64();
    let mut capture = capture_output(capture, false);
    let fields = capture.as_object_mut().context("capture object")?;
    super::omit_blank_title(fields);
    fields.insert("uri".into(), json!(uri));
    add_source_fields(fields, original.as_ref());
    add_source_dates(fields, original.as_ref(), created);
    fields.insert("commentCount".into(), json!(count));
    fields.insert("fileCount".into(), json!(file_count));
    add_space_ids(fields)?;
    fields.insert("authorIds".into(), json!(author_ids));
    if let Some(attribution) = fields.get("attribution").and_then(Value::as_str) {
        fields.insert("quoteAttribution".into(), json!(attribution));
    }
    fields.retain(|_, value| !value.is_null());
    Ok(capture)
}

pub(super) fn add_source_dates(
    fields: &mut Map<String, Value>,
    receipt: Option<&Value>,
    created: Option<i64>,
) {
    if let Some(original) = receipt {
        for (source, target) in [("createdAt", "createdAt"), ("updatedAt", "sourceUpdatedAt")] {
            if let Some(date) = original[source]
                .as_str()
                .and_then(|value| chrono::DateTime::parse_from_rfc3339(value).ok())
            {
                if source == "createdAt" && created != Some(date.timestamp()) {
                    continue;
                }
                fields.insert(
                    target.into(),
                    json!(date
                        .with_timezone(&chrono::Utc)
                        .to_rfc3339_opts(chrono::SecondsFormat::AutoSi, true)),
                );
            }
        }
    }
}

pub(super) fn add_source_fields(fields: &mut Map<String, Value>, receipt: Option<&Value>) {
    let snapshot = receipt.map_or(&Value::Null, |receipt| &receipt["sourceSnapshot"]);
    let source_file_name = fields.remove("source_file_name").filter(Value::is_string);
    let mut source = Map::new();
    let mut url_kind = false;
    if let Some(url) = fields
        .get("url")
        .and_then(Value::as_str)
        .filter(|url| !url.is_empty())
    {
        source.insert("url".into(), json!(url));
        if let Some((scheme, _)) = url.split_once("://") {
            url_kind = scheme.eq_ignore_ascii_case("http") || scheme.eq_ignore_ascii_case("https");
        }
        if url_kind {
            if let Some(host) = source_host(url) {
                source.insert("domain".into(), json!(host));
            }
        }
    }
    if let Some(app) = fields
        .get("source_app")
        .and_then(Value::as_str)
        .filter(|app| !app.is_empty())
    {
        source.insert("app".into(), json!(app));
    }
    let original_kind = snapshot["kind"].as_str();
    let kind = match original_kind {
        Some(kind) if !matches!(kind, "manual" | "url") => Some(kind),
        None if source_file_name.is_some() => Some("file"),
        _ if url_kind || (original_kind == Some("url") && source.contains_key("app")) => {
            Some("url")
        }
        Some(_) => Some("manual"),
        None if source.contains_key("app") => Some("manual"),
        None => None,
    };
    if let Some(kind) = kind {
        source.insert("kind".into(), json!(kind));
    }
    for key in ["fileName", "metadata"] {
        if !snapshot[key].is_null() {
            source.insert(key.into(), snapshot[key].clone());
        }
    }
    if let Some(name) = source_file_name {
        source.entry("fileName").or_insert(name);
    }
    if !source.is_empty() {
        fields.insert("source".into(), Value::Object(source));
    }
    if let Some(device) = fields
        .remove("device_name")
        .filter(Value::is_string)
        .or_else(|| snapshot["deviceName"].as_str().map(|value| json!(value)))
    {
        fields.insert("deviceName".into(), device);
    }
}

#[cfg(target_os = "macos")]
fn source_host(url: &str) -> Option<String> {
    extern "C" {
        fn scrollable_source_host(
            url: *const u8,
            len: usize,
            output: *mut u8,
            capacity: usize,
        ) -> usize;
    }
    let mut output = [0u8; 1024];
    // Foundation parses locally. The shim copies at most capacity bytes.
    let len = unsafe {
        scrollable_source_host(url.as_ptr(), url.len(), output.as_mut_ptr(), output.len())
    };
    let host = std::str::from_utf8(output.get(..len)?).ok()?;
    (!host.is_empty()).then(|| host.to_owned())
}

#[cfg(not(target_os = "macos"))]
fn source_host(url: &str) -> Option<&str> {
    let authority = url.split_once("://")?.1.split(['/', '?', '#']).next()?;
    let host = authority.rsplit('@').next()?;
    let host = if let Some(address) = host.strip_prefix('[') {
        address.split_once(']')?.0
    } else {
        host.split(':').next()?
    };
    (!host.is_empty()).then_some(host)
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

fn files(vault: &Path, capture: &Value, mut budgets: Option<&mut (u64, u64)>) -> Vec<Value> {
    let id = &capture["id"];
    let mut files: Vec<_> = capture["attachments"]
        .as_array()
        .into_iter()
        .flatten()
        .enumerate()
        .map(|(index, item)| {
            let mut file = item.clone();
            file["id"] = json!(index.to_string());
            let kind = item["kind"].as_str().unwrap_or_default();
            if scrollable::is_derived_attachment(kind) {
                file.as_object_mut().unwrap().remove("path");
                file["kind"] = json!(super::mcp::attachment_role(kind));
                let mime = match kind {
                    scrollable::IMAGE_OCR_KIND
                    | scrollable::PDF_TEXT_KIND
                    | scrollable::READER_TEXT_KIND => Some("text/plain"),
                    scrollable::READER_HTML_KIND => Some("text/html"),
                    scrollable::READER_MARKDOWN_KIND => Some("text/markdown"),
                    scrollable::READER_METADATA_KIND => Some("application/json"),
                    _ => None,
                };
                if let Some(mime) = mime {
                    file["mimeType"] = json!(mime);
                }
            }
            if let Some(path) = item["path"].as_str() {
                let path = Path::new(path);
                if let Some((hash, dimensions)) = budgets.as_deref_mut() {
                    file["kind"] = json!(super::mcp::attachment_role(kind));
                    if let Some(name) = item["original_filename"].as_str() {
                        file["originalFilename"] = json!(name);
                    }
                    if let Ok(Value::Object(metadata)) =
                        super::mcp::attachment_metadata(vault, path, hash, dimensions, kind)
                    {
                        file.as_object_mut().unwrap().extend(metadata);
                    }
                } else if let Ok(size) = super::mcp::open_attachment(vault, path)
                    .and_then(|file| Ok(file.metadata()?.len()))
                {
                    file["sizeBytes"] = json!(size);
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
        let size = body.len() as u64;
        let can_hash = if let Some((hash, _)) = budgets {
            if size <= *hash {
                *hash -= size;
                true
            } else {
                false
            }
        } else {
            true
        };
        if can_hash && body.len() <= super::mcp::NOTE_LIMIT {
            note["checksum"] = json!(format!("sha256:{:x}", Sha256::digest(body.as_bytes())));
        }
        files.push(note);
    }
    files
}

pub(super) fn context_detail(
    store: &Store,
    dates: &SourceDates,
    vault: &Path,
    capture: &Value,
) -> Result<Value> {
    let id = capture["id"].as_str().context("capture id")?;
    let receipt = dates.for_capture(id)?;
    context_detail_with_files(
        store,
        vault,
        capture,
        files(vault, capture, None),
        receipt.as_ref(),
    )
}

fn context_detail_with_files(
    store: &Store,
    vault: &Path,
    capture: &Value,
    files: Vec<Value>,
    receipt: Option<&Value>,
) -> Result<Value> {
    let body = capture["body"].as_str().unwrap_or_default();
    let (derived, body_is_indexed_text) = derived_text_sections(vault, capture, body, false);
    let mut sections = Vec::new();
    if !body.is_empty() && !body_is_indexed_text {
        let kind = if matches!(capture["kind"].as_str(), Some("note" | "quote")) {
            "note"
        } else {
            "body"
        };
        let mut section = text_section(kind, "text/markdown", body, body.len() as u64);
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
            sections.push(text_section(
                "reader",
                "text/plain",
                text,
                text.len() as u64,
            ));
        }
    }
    sections.extend(derived);
    let complete = sections
        .iter()
        .all(|section| section["available"] == true && section["truncated"] == false);
    let annotations = store.call("annotations", &json!({"id":capture["id"]}))?;
    let comments = public_annotations(&annotations, receipt);
    Ok(
        json!({"comments":comments,"annotations":annotations,"files":files,
        "context":{"complete":complete,"sections":sections},
        "metadata":{"state":{"triage":if capture["triage"] == "archive" {json!("archived")} else {capture["triage"].clone()},"pinned":capture["favorite"],"deleted":capture["trashed"]}}}),
    )
}

pub(super) fn public_annotations(annotations: &Value, receipt: Option<&Value>) -> Vec<Value> {
    let provenance = receipt.and_then(|receipt| receipt["annotationProvenance"].as_object());
    annotations
        .as_array()
        .into_iter()
        .flatten()
        .cloned()
        .map(|mut item| {
            item["isHighlight"] = json!(item["kind"] == "highlight");
            item["id"] = item["key"].clone();
            if let Some(date) = super::capture_created_date(&item["created_at"]) {
                item["createdAt"] = date;
            }
            if let Some(page) = item["page"].as_i64() {
                item["pdfPageIndex"] = json!(page);
            }
            if let Some(source) = item["key"].as_str().and_then(|key| provenance?.get(key)) {
                for key in [
                    "sourceId",
                    "createdAt",
                    "source",
                    "textPrefix",
                    "textSuffix",
                    "pdfRects",
                ] {
                    if let Some(value) = source.get(key) {
                        item[key] = value.clone();
                    }
                }
                if let Some(updated) = source.get("updatedAt") {
                    let digest = format!(
                        "{:x}",
                        Sha256::digest(item["text"].as_str().unwrap_or_default().as_bytes())
                    );
                    item["sourceUpdatedAt"] = updated.clone();
                    if source["textDigest"].as_str() == Some(&digest) {
                        item["updatedAt"] = updated.clone();
                    }
                }
            }
            item
        })
        .collect()
}

pub(super) fn capture_detail_metadata(capture: &Value, receipt: Option<&Value>) -> Value {
    let triage = if capture["triage"] == "archive" {
        "archived"
    } else {
        capture["triage"].as_str().unwrap_or("inbox")
    };
    let mut state =
        json!({"triage":triage,"pinned":capture["favorite"],"deleted":capture["trashed"]});
    // A receipt describes the state at import. A later edit may have replaced that state.
    if let Some(imported) = receipt
        .filter(|receipt| {
            (receipt["updatedAt"]
                .as_str()
                .or_else(|| receipt["createdAt"].as_str()))
            .and_then(|date| chrono::DateTime::parse_from_rfc3339(date).ok())
            .is_some_and(|date| capture["updated_at"].as_i64() == Some(date.timestamp_millis()))
        })
        .and_then(|receipt| receipt["state"].as_object())
    {
        let imported_triage = if imported.get("laterAt").is_some_and(|v| v.is_string()) {
            "later"
        } else if imported.get("archivedAt").is_some_and(|v| v.is_string()) {
            "archived"
        } else {
            "inbox"
        };
        let return_at = imported
            .get("returnAt")
            .and_then(Value::as_str)
            .and_then(|time| chrono::DateTime::parse_from_rfc3339(time).ok())
            .map(|time| time.timestamp());
        for (current, keys) in [
            (
                state["triage"] == imported_triage && capture["due_at"].as_i64() == return_at,
                &[
                    "archivedAt",
                    "archiveChangedAt",
                    "laterAt",
                    "laterChangedAt",
                    "returnAt",
                ][..],
            ),
            (
                capture["favorite"] == imported.get("pinnedAt").is_some_and(Value::is_string),
                &["pinnedAt", "pinChangedAt"][..],
            ),
            (
                capture["trashed"] == imported.get("deletedAt").is_some_and(Value::is_string),
                &["deletedAt", "deleteChangedAt", "deletedChangedAt"][..],
            ),
        ] {
            if current {
                for &key in keys {
                    if let Some(value) = imported.get(key).and_then(Value::as_str) {
                        if let Ok(date) = chrono::DateTime::parse_from_rfc3339(value) {
                            state[key] = json!(date
                                .with_timezone(&chrono::Utc)
                                .to_rfc3339_opts(chrono::SecondsFormat::Millis, true));
                        }
                    }
                }
            }
        }
    }
    let mut content = json!({});
    if super::mcp::note_body(capture).is_some()
        || receipt.is_some_and(|receipt| receipt["sourceNotePath"] == "note.md")
    {
        content["notePath"] = json!("note.md");
    }
    if capture["link_cover"] == "screenshot" {
        content["coverSource"] = json!("screenshot");
    }
    if capture["kind"] == "quote" {
        if let Some(attribution) = capture["attribution"].as_str() {
            content["quoteAttribution"] = json!(attribution);
        }
    }
    let mut metadata = json!({"schemaVersion":1,"content":content,"state":state});
    if capture["version"].is_number() {
        metadata["sync"] = json!({"version":capture["version"]});
    }
    metadata
}

pub(super) fn derived_text_sections(
    vault: &Path,
    capture: &Value,
    body: &str,
    include_reader: bool,
) -> (Vec<Value>, bool) {
    // Reuse the importer's maximum searchable prefix when identifying the same
    // text stored in both the attachment and the search body.
    const INDEXED_TEXT_LIMIT: usize = 2 * 1024 * 1024;
    let mut body_is_indexed = false;
    let sections = capture["attachments"]
        .as_array()
        .into_iter()
        .flatten()
        .enumerate()
        .filter_map(|(index, item)| {
            let stored_kind = item["kind"].as_str()?;
            let indexed = matches!(
                stored_kind,
                scrollable::IMAGE_OCR_KIND | scrollable::PDF_TEXT_KIND
            );
            let mime = match stored_kind {
                scrollable::IMAGE_OCR_KIND | scrollable::PDF_TEXT_KIND => "text/plain",
                scrollable::READER_MARKDOWN_KIND if include_reader => "text/markdown",
                scrollable::READER_METADATA_KIND if include_reader => "application/json",
                _ => return None,
            };
            let kind = super::mcp::attachment_role(stored_kind);
            let prefix_limit = if indexed {
                body.len().clamp(CONTEXT_TEXT_LIMIT, INDEXED_TEXT_LIMIT)
            } else {
                CONTEXT_TEXT_LIMIT
            };
            let text = (|| -> Result<Value> {
                let path = Path::new(item["path"].as_str().context("missing attachment path")?);
                let file = super::mcp::open_attachment(vault, path)?;
                let size = file.metadata()?.len();
                let mut bytes = Vec::new();
                file.take(prefix_limit as u64 + 4).read_to_end(&mut bytes)?;
                let text = match std::str::from_utf8(&bytes) {
                    Ok(text) => text,
                    Err(error) if error.error_len().is_none() && (bytes.len() as u64) < size => {
                        std::str::from_utf8(&bytes[..error.valid_up_to()])?
                    }
                    Err(error) => return Err(error.into()),
                };
                ensure!(!text.contains('\0'), "attachment text contains NUL");
                let copied_len =
                    if size > INDEXED_TEXT_LIMIT as u64 && text.len() >= INDEXED_TEXT_LIMIT {
                        text.floor_char_boundary(INDEXED_TEXT_LIMIT)
                    } else {
                        size as usize
                    };
                body_is_indexed |= indexed && body.len() == copied_len && text.starts_with(body);
                Ok(text_section(kind, mime, text, size))
            })();
            let mut section = text.unwrap_or_else(|_| {
                json!({"kind":kind,"available":false,
                "mimeType":mime,"truncated":false})
            });
            section["fileId"] = json!(index.to_string());
            Some(section)
        })
        .collect();
    (sections, body_is_indexed)
}

pub(super) const CONTEXT_TEXT_LIMIT: usize = 256 * 1024;

pub(super) fn text_section(kind: &str, mime: &str, text: &str, size: u64) -> Value {
    bounded_text_section(kind, mime, text, size, CONTEXT_TEXT_LIMIT)
}

pub(super) fn bounded_text_section(
    kind: &str,
    mime: &str,
    text: &str,
    size: u64,
    limit: usize,
) -> Value {
    let max = text.len().min(limit);
    let end = text
        .grapheme_indices(true)
        .map(|(i, grapheme)| i + grapheme.len())
        .take(20_000)
        .take_while(|end| *end <= max)
        .last()
        .unwrap_or_default();
    json!({"kind":kind,"available":true,"mimeType":mime,
        "sizeBytes":size,"text":&text[..end],"truncated":(end as u64) < size})
}

pub(super) fn detail(
    store: &Store,
    dates: &SourceDates,
    vault: &Path,
    capture: Value,
    include: Option<&str>,
    compact: bool,
    budgets: &mut (u64, u64),
) -> Result<Value> {
    let mut output = summary_with_annotations(store, dates, capture.clone(), true)?;
    let inventory = files(vault, &capture, Some(budgets));
    let id = capture["id"].as_str().context("capture id")?;
    let receipt = dates.for_capture(id)?;
    if include == Some("context") {
        let mut detail =
            context_detail_with_files(store, vault, &capture, inventory, receipt.as_ref())?;
        for key in ["context", "files", "annotations"] {
            output[key] = detail[key].take();
        }
        output["metadata"] = capture_detail_metadata(&capture, receipt.as_ref());
        if !compact {
            output["comments"] = detail["comments"].take();
        }
    } else {
        output["files"] = json!(inventory);
        if !compact {
            output["comments"] = json!(public_annotations(
                &store.call("annotations", &json!({"id":capture["id"]}))?,
                receipt.as_ref()
            ));
        }
    }
    if let Some(note) = capture["user_note"].as_str() {
        output["userNote"] = json!(note);
    }
    if include == Some("content") {
        let mut content = json!({});
        if matches!(capture["kind"].as_str(), Some("note" | "quote")) {
            if let Some(body) = capture["body"].as_str().filter(|body| !body.is_empty()) {
                content["note"] = json!(body);
            }
        }
        output["content"] = content;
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

    pub(super) fn author_ids(&self, id: &str) -> Result<Vec<String>> {
        let mut query = self.0.prepare(
            "SELECT coalesce(json_extract(source.value, '$[0]'), CAST(ca.author AS TEXT))
            FROM capture_authors ca
            JOIN captures c ON c.seq = ca.capture
            LEFT JOIN resurf_imports r ON r.capture_id = c.id
            LEFT JOIN json_each(r.source_dates, '$.authorIds') source
              ON json_extract(source.value, '$[1]') = ca.author
            WHERE c.id = ? ORDER BY source.key IS NULL, source.key, ca.author",
        )?;
        let rows = query.query_map([id], |row| row.get(0))?;
        Ok(rows.collect::<rusqlite::Result<Vec<_>>>()?)
    }

    pub(super) fn for_capture(&self, id: &str) -> Result<Option<Value>> {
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
    for (key, registry, label) in [("spaces", "spaces", "Space"), ("tags", "tags", "tag")] {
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
                let resolution = if name.trim() == name {
                    store.resolve_space_selector(name, false)
                } else {
                    Err(anyhow::anyhow!("space selector contains outer whitespace"))
                };
                match resolution {
                    Ok(canonical) => {
                        *selector = json!(canonical);
                        continue;
                    }
                    Err(error) => {
                        let message = error.to_string();
                        let (code, message) = if message.contains("ambiguous") {
                            ("ambiguous_selector", message)
                        } else {
                            (
                                "not_found",
                                format!("No Space named “{name}” exists in this vault."),
                            )
                        };
                        return Ok(Some(
                            json!({"code":code,"message":message,"details":{"selector":name,"trashedCandidates":[]},"retryable":false}),
                        ));
                    }
                }
            }
            let folded = name.to_lowercase();
            let tags = available
                .as_array()
                .into_iter()
                .flatten()
                .filter_map(Value::as_str);
            let exact = tags
                .clone()
                .filter(|value| value.to_lowercase() == folded)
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
                let mut error = json!({"code":code,"message":message,
                    "details":{"selector":name,"candidates":exact},"retryable":false});
                if exact.is_empty() {
                    if !folded.is_empty() {
                        let candidates = tags
                            .filter(|tag| {
                                let tag = tag.to_lowercase();
                                folded.contains(&tag) || tag.contains(&folded)
                            })
                            .collect::<Vec<_>>();
                        error["details"]["candidates"] = json!(candidates);
                    }
                    error["suggestions"] = json!([
                        "Tag names come from capture data; pick one from a find result's tag refinements or the tags list."
                    ]);
                }
                return Ok(Some(error));
            }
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

pub(super) fn validate_query_state(options: &Map<String, Value>) -> Result<()> {
    if options.contains_key("all_states")
        || options.get("scope").is_some_and(|scope| scope == "trash")
    {
        return Err(InputError(json!({"code":"invalid_usage","message":"Text search currently supports live captures only.",
            "retryable":false,"suggestions":["Text search covers active captures only; drop the state filter, or omit the query to browse trashed captures."]})).into());
    }
    Ok(())
}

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
