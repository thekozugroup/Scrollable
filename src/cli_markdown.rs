use serde_json::Value;
use std::fmt::Write;

pub(super) fn capture_get(items: &[Value]) -> String {
    let mut output = String::new();
    for item in items {
        if !output.is_empty() {
            output.push('\n');
        }
        let id = item["id"].as_str().unwrap_or_default();
        if item["ok"] != true {
            writeln!(
                output,
                "## {id}\n\n- Error: {}",
                item["error"]["message"].as_str().unwrap_or("Read failed")
            )
            .unwrap();
            continue;
        }

        capture_detail(&mut output, &item["capture"], &item["capture"]);
    }
    output
}

fn capture_detail(output: &mut String, capture: &Value, detail: &Value) {
    let id = capture["id"].as_str().unwrap_or_default();
    let title = capture["title"]
        .as_str()
        .filter(|title| !title.trim().is_empty());
    writeln!(output, "## {}\n\n- ID: `{id}`", title.unwrap_or("Untitled")).unwrap();
    field(output, "Type", &capture["type"]);
    for (label, key) in [("Spaces", "spaces"), ("Tags", "tags")] {
        let names = capture[key]
            .as_array()
            .into_iter()
            .flatten()
            .filter_map(Value::as_str)
            .collect::<Vec<_>>();
        if !names.is_empty() {
            writeln!(output, "- {label}: {}", names.join(", ")).unwrap();
        }
    }
    field(output, "Source", &capture["source"]["url"]);
    field(output, "Description", &capture["description"]);
    field(output, "Created", &capture["createdAt"]);
    field(output, "Updated", &capture["updatedAt"]);
    field(output, "Opened", &capture["openedAt"]);
    field(output, "Resource", &capture["uri"]);

    if let Some(body) = capture["content"]["note"]
        .as_str()
        .or_else(|| capture["content"]["body"].as_str())
    {
        writeln!(output, "\n{body}").unwrap();
    }
    if let Some(sections) = detail["context"]["sections"].as_array() {
        if let Some(files) = detail["files"].as_array().filter(|files| !files.is_empty()) {
            output.push_str("\n### Files\n\n");
            for file in files {
                let kind = file["kind"].as_str().unwrap_or("file");
                let name = file["path"]
                    .as_str()
                    .or_else(|| file["originalFilename"].as_str())
                    .unwrap_or(kind);
                write!(output, "- {kind}: {name}").unwrap();
                if let (Some(mime), Some(bytes)) =
                    (file["mimeType"].as_str(), file["sizeBytes"].as_u64())
                {
                    write!(output, " ({mime}, {bytes} bytes)").unwrap();
                }
                output.push('\n');
                if let Some(uri) = file["uri"].as_str() {
                    writeln!(output, "  Resource: {uri}").unwrap();
                }
            }
        }
        if let Some(annotations) = detail["annotations"]
            .as_array()
            .filter(|items| !items.is_empty())
        {
            output.push_str("\n### Comments and highlights\n\n");
            for annotation in annotations {
                let key = annotation["key"].as_str().unwrap_or_default();
                let label = if annotation["kind"] == "highlight" {
                    "Highlight"
                } else {
                    "Comment"
                };
                let text = annotation["text"]
                    .as_str()
                    .filter(|text| !text.is_empty())
                    .or_else(|| annotation["quote"].as_str())
                    .unwrap_or_default();
                writeln!(output, "- ID: `{key}`\n  {label}: {text}").unwrap();
            }
        }
        if !sections.is_empty() {
            output.push_str("\n### Text context\n");
            for section in sections {
                let kind = section["kind"].as_str().unwrap_or("text");
                let text = section["text"].as_str().unwrap_or("Text unavailable.");
                writeln!(output, "\n#### {kind}\n\n{text}").unwrap();
                if section["truncated"] == true {
                    output.push_str("\n_Text truncated._\n");
                }
            }
        }
    }
}

pub(super) fn capture_list(data: &Value, page: &Value) -> String {
    let mut output = String::new();
    for capture in entries(&data["captures"]) {
        output.push_str("- ");
        capture_summary(&mut output, capture);
        suffix(&mut output, "tags", names(&capture["tags"]));
        suffix(&mut output, "spaces", names(&capture["spaces"]));
        if capture["pinned"] == true {
            output.push_str("; pinned");
        }
        output.push('\n');
    }
    if output.is_empty() {
        output.push_str("No captures matched.\n");
    }
    next_page(&mut output, page);
    output
}

fn next_page(output: &mut String, page: &Value) {
    if let Some(cursor) = page["nextCursor"].as_str() {
        writeln!(
            output,
            "\n_{} of {} shown._\nNext: --cursor {cursor}",
            page["returned"], page["total"]
        )
        .unwrap();
    }
}

pub(super) fn capture_search(data: &Value, page: &Value, pretty: bool) -> String {
    let mut output = String::new();
    for item in entries(&data["results"]) {
        let capture = &item["capture"];
        let id = word(&capture["id"], "");
        let title = word(&capture["title"], "Untitled");
        let kind = word(&capture["type"], "capture");
        let excerpt = item["snippet"].as_str();
        if pretty {
            write!(output, "{}. {title}  [{id}, {kind}]", item["rank"]).unwrap();
            if let Some(excerpt) = excerpt {
                write!(output, "\n   {excerpt}").unwrap();
            }
        } else {
            write!(output, "- `{id}` **{title}** — {kind}").unwrap();
            if let Some(excerpt) = excerpt {
                write!(output, ": {excerpt}").unwrap();
            }
        }
        output.push('\n');
    }
    if output.is_empty() {
        output.push_str("No captures matched.\n");
    }
    if let Some(note) = data["meaning"]["note"].as_str() {
        writeln!(output, "\n{note}").unwrap();
    }
    next_page(&mut output, page);
    output
}

pub(super) fn capture_find(data: &Value, page: &Value, warnings: &[Value]) -> String {
    let interpretation = &data["interpretation"];
    let mut output = String::from("## Find interpretation\n\n");
    if let Some(text) = interpretation["text"].as_str() {
        writeln!(
            output,
            "- Text: `{text}`\n- Searched: {}",
            names(&interpretation["searchedFields"])
        )
        .unwrap();
    } else {
        output.push_str("- Text: none (browsing all captures)\n");
    }
    let filters = &interpretation["filters"];
    let mut active = Vec::new();
    for (label, selection) in [
        ("types".to_owned(), names(&filters["types"])),
        (
            format!("tags({})", word(&filters["tagMatch"], "all")),
            names(&filters["tags"]),
        ),
        (
            format!("spaces({})", word(&filters["spaceMatch"], "any")),
            space_names(&filters["spaces"]),
        ),
    ] {
        if !selection.is_empty() {
            active.push(format!("{label}={selection}"));
        }
    }
    if let Some(state) = filters["state"].as_str().filter(|state| *state != "active") {
        active.push(format!("state={state}"));
    }
    if let Some(triage) = filters["triage"].as_str() {
        active.push(format!("triage={triage}"));
    }
    if let Some(pinned) = filters["pinned"].as_bool() {
        active.push(format!("pinned={pinned}"));
    }
    let filters = if active.is_empty() {
        "none".to_owned()
    } else {
        active.join("; ")
    };
    writeln!(
        output,
        "- Filters: {filters}\n- Sort: {} {}\n\n## Results\n",
        word(&interpretation["sort"], "created"),
        word(&interpretation["order"], "desc")
    )
    .unwrap();
    let items = data["items"].as_array().map_or(&[][..], Vec::as_slice);
    if items.is_empty() {
        output.push_str("No captures matched.\n");
    }
    for item in items {
        let capture = &item["capture"];
        write!(output, "{}. ", item["rank"]).unwrap();
        capture_summary(&mut output, capture);
        suffix(
            &mut output,
            "matched",
            word(&item["matchedField"], "").to_owned(),
        );
        suffix(&mut output, "spaces", space_names(&item["spaces"]));
        suffix(&mut output, "tags", names(&capture["tags"]));
        if capture["pinned"] == true {
            output.push_str("; pinned");
        }
        output.push('\n');
        if let Some(snippet) = item["snippet"].as_str() {
            writeln!(output, "   - {snippet}").unwrap();
        }
    }
    output.push('\n');
    if let Some(note) = interpretation["meaning"]["note"].as_str() {
        writeln!(output, "{note}").unwrap();
    }
    if let Some(count) = data["alternatives"]["withoutFilters"]["count"].as_u64() {
        writeln!(output, "Alternative: {count} matches before filters.").unwrap();
    }
    for (label, key, value, prefix) in [
        ("Types", "types", "value", ""),
        ("Tags", "tags", "value", "#"),
        ("Spaces", "spaces", "name", ""),
    ] {
        let values = entries(&data["refinements"][key])
            .filter_map(|entry| {
                Some(format!(
                    "{prefix}{} {}",
                    entry[value].as_str()?,
                    entry["count"].as_u64()?
                ))
            })
            .collect::<Vec<_>>();
        if !values.is_empty() {
            writeln!(output, "{label}: {}", values.join(", ")).unwrap();
        }
    }
    writeln!(output, "Showing {} of {}.", page["returned"], page["total"]).unwrap();
    if let Some(cursor) = page["nextCursor"].as_str() {
        writeln!(output, "Next: --cursor {cursor}").unwrap();
    }
    for warning in warnings {
        if let Some(message) = warning["message"].as_str() {
            writeln!(output, "Warning: {message}").unwrap();
        }
    }
    for item in items.iter().filter(|item| !item["detail"].is_null()) {
        output.push_str("\n---\n\n");
        capture_detail(&mut output, &item["capture"], &item["detail"]);
    }
    output
}

fn capture_summary(output: &mut String, capture: &Value) {
    let created = word(&capture["createdAt"], "");
    let date = created.split('T').next().unwrap_or(created);
    write!(
        output,
        "`{}` **{}** — {}",
        word(&capture["id"], ""),
        word(&capture["title"], "Untitled"),
        word(&capture["type"], "capture")
    )
    .unwrap();
    if !date.is_empty() {
        write!(output, ", {date}").unwrap();
    }
}

fn entries(value: &Value) -> impl Iterator<Item = &Value> {
    value.as_array().into_iter().flatten()
}

fn word<'a>(value: &'a Value, default: &'a str) -> &'a str {
    value
        .as_str()
        .filter(|text| !text.trim().is_empty())
        .unwrap_or(default)
}

fn names(value: &Value) -> String {
    entries(value)
        .filter_map(Value::as_str)
        .collect::<Vec<_>>()
        .join(", ")
}

fn space_names(value: &Value) -> String {
    entries(value)
        .filter_map(|space| space["name"].as_str().or_else(|| space["id"].as_str()))
        .collect::<Vec<_>>()
        .join(", ")
}

fn suffix(output: &mut String, label: &str, value: String) {
    if !value.is_empty() {
        write!(output, "; {label}: {value}").unwrap();
    }
}

fn field(output: &mut String, label: &str, value: &Value) {
    if let Some(text) = value.as_str().filter(|text| !text.is_empty()) {
        writeln!(output, "- {label}: {text}").unwrap();
    }
}
