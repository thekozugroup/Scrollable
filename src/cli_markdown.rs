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

        let capture = &item["capture"];
        let title = capture["title"]
            .as_str()
            .filter(|title| !title.trim().is_empty());
        writeln!(output, "## {}\n\n- ID: `{id}`", title.unwrap_or("Untitled")).unwrap();
        field(&mut output, "Type", &capture["type"]);
        for (label, key) in [("Tags", "tags"), ("Spaces", "spaces")] {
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
        field(&mut output, "Source", &capture["source"]["url"]);
        field(&mut output, "Description", &capture["description"]);
        field(&mut output, "Created", &capture["createdAt"]);
        field(&mut output, "Updated", &capture["updatedAt"]);
        field(&mut output, "Opened", &capture["openedAt"]);
        field(&mut output, "Resource", &capture["uri"]);

        if let Some(body) = capture["content"]["note"]
            .as_str()
            .or_else(|| capture["content"]["body"].as_str())
        {
            writeln!(output, "\n{body}").unwrap();
        }
        if let Some(sections) = capture["context"]["sections"].as_array() {
            if let Some(files) = capture["files"]
                .as_array()
                .filter(|files| !files.is_empty())
            {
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
            if let Some(annotations) = capture["annotations"]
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
    output
}

fn field(output: &mut String, label: &str, value: &Value) {
    if let Some(text) = value.as_str().filter(|text| !text.is_empty()) {
        writeln!(output, "- {label}: {text}").unwrap();
    }
}
