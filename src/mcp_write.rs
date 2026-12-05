use anyhow::{ensure, Context, Result};
use serde_json::{json, Map, Value};

pub(super) fn properties(name: &str) -> Value {
    if name == "scrollable_trash" {
        return json!({"id":{"type":"string"},
            "action":{"type":"string","enum":["trash","restore"],"default":"trash"},
            "if_version":{"type":"integer"}});
    }
    let text = json!({"type":"string"});
    let names =
        |max| json!({"type":"array","maxItems":max,"items":{"type":"string","minLength":1}});
    let mut fields = if name == "scrollable_create" {
        json!({"title":text,"markdown":{"type":"string","minLength":1},"url":text,
            "tags":names(100),"spaces":names(50)})
    } else {
        json!({"id":{"type":"string","minLength":1},"pin":{"type":"boolean"},
            "triage":{"type":"string","enum":["inbox","later","archive","archived"]},"due_at":{"type":"integer"},
            "if_version":{"type":"integer","minimum":0},
            "add_tags":names(100),"remove_tags":names(100),"add_spaces":names(50),"remove_spaces":names(50)})
    };
    fields["create_spaces"] = json!({"type":"boolean","default":false});
    if name != "scrollable_organize" {
        for field in ["title", "description", "source_app", "source_url"] {
            fields[field] = text.clone();
        }
    }
    if matches!(name, "scrollable_create" | "scrollable_update") {
        fields["preference"] = json!({"type":"string","enum":["neutral","like","dislike"]});
    }
    if name == "scrollable_update" {
        fields["quote_attribution"] = text;
        fields["add_comments"] = names(100);
        fields["remove_comments"] = names(100);
        fields["update_comments"] = json!({"type":"array","maxItems":100,"items":{
            "type":"object","additionalProperties":false,"required":["id","text"],
            "properties":{"id":{"type":"string","minLength":1},"text":{"type":"string","minLength":1,"maxLength":10000}}}});
    }
    fields
}

pub(super) fn command(name: &str) -> Option<&'static str> {
    match name {
        "scrollable_create" => Some("capture.create"),
        "scrollable_update" => Some("capture.update"),
        "scrollable_organize" => Some("capture.organize"),
        "scrollable_trash" => Some("capture.trash"),
        _ => None,
    }
}

fn valid_url(url: &str) -> bool {
    url.strip_prefix("https://")
        .or_else(|| url.strip_prefix("http://"))
        .and_then(|tail| tail.split(['/', '?', '#']).next())
        .is_some_and(|host| {
            !host.is_empty()
                && !host.contains('@')
                && !url.contains(char::is_whitespace)
                && !url.contains(char::is_control)
                && !url.contains('\\')
        })
}

pub(super) fn trash_args(fields: &Map<String, Value>) -> std::result::Result<Value, Value> {
    let invalid = |message: String, details: Value| json!({"code":"invalid_input","message":message,"details":details,"retryable":false});
    let allowed = ["action", "id", "if_version"];
    let unknown: Vec<&str> = fields
        .keys()
        .map(String::as_str)
        .filter(|name| !allowed.contains(name))
        .collect();
    if !unknown.is_empty() {
        return Err(invalid(
            format!("Unknown tool argument: {}.", unknown.join(", ")),
            json!({"allowed":allowed,"received":unknown}),
        ));
    }
    if fields.get("id").is_some_and(|value| !value.is_string()) {
        return Err(invalid(
            "id must be a string.".into(),
            json!({"field":"id","expected":"string"}),
        ));
    }
    let Some(id) = fields
        .get("id")
        .and_then(Value::as_str)
        .filter(|id| !id.trim().is_empty())
    else {
        return Err(invalid(
            "Missing required tool argument: id.".into(),
            json!({"field":"id"}),
        ));
    };
    if fields.get("action").is_some_and(|value| !value.is_string()) {
        return Err(invalid(
            "action must be a string.".into(),
            json!({"field":"action","expected":"string"}),
        ));
    }
    let action = fields
        .get("action")
        .and_then(Value::as_str)
        .unwrap_or("trash");
    if !matches!(action, "restore" | "trash") {
        return Err(invalid(
            "action must be one of: restore, trash.".into(),
            json!({"field":"action","allowed":["restore","trash"],"received":action}),
        ));
    }
    let mut args = json!({"id":id,"trashed":action == "trash"});
    if let Some(version) = fields.get("if_version") {
        if version.as_i64().is_none() {
            return Err(invalid(
                "if_version must be a integer.".into(),
                json!({"field":"if_version","expected":"integer"}),
            ));
        }
        args["if_version"] = version.clone();
    }
    Ok(args)
}

pub(crate) fn map(name: &str, mut fields: Map<String, Value>) -> Result<Value> {
    for (key, max) in [
        ("spaces", 50),
        ("add_spaces", 50),
        ("remove_spaces", 50),
        ("tags", 100),
        ("add_tags", 100),
        ("remove_tags", 100),
        ("add_comments", 100),
        ("remove_comments", 100),
    ] {
        if let Some(values) = fields.get_mut(key).and_then(Value::as_array_mut) {
            ensure!(values.len() <= max, "{key} exceeds {max} entries");
            for entry in values {
                let text = entry.as_str().context("expected text")?;
                ensure!(
                    !text.trim().is_empty() && !text.contains('\0'),
                    "{key} contains invalid text"
                );
                if key == "add_comments" {
                    ensure!(
                        text.chars().count() <= 10_000,
                        "comment exceeds 10000 characters"
                    );
                } else {
                    *entry = json!(text.trim());
                }
            }
        }
    }
    if let Some(items) = fields.get("update_comments").and_then(Value::as_array) {
        ensure!(items.len() <= 100, "update_comments exceeds 100 entries");
        for item in items {
            let object = item
                .as_object()
                .context("comment update must be an object")?;
            ensure!(
                object.len() == 2
                    && object
                        .get("id")
                        .and_then(Value::as_str)
                        .is_some_and(
                            |id| !id.trim().is_empty() && !id.chars().any(char::is_control)
                        )
                    && object
                        .get("text")
                        .and_then(Value::as_str)
                        .is_some_and(|text| !text.trim().is_empty()
                            && !text.contains('\0')
                            && text.chars().count() <= 10_000),
                "comment update requires only a valid id and text"
            );
        }
    }
    let requires_nonblank_title = name == "scrollable_create" && !fields.contains_key("markdown");
    for key in [
        "title",
        "description",
        "source_app",
        "quote_attribution",
        "id",
    ] {
        if let Some(value) = fields.get(key).and_then(Value::as_str) {
            ensure!(
                !value.contains('\0') && (key != "id" || !value.chars().any(char::is_control)),
                "{key} contains an invalid character"
            );
            ensure!(
                !(key == "id" || (key == "title" && requires_nonblank_title))
                    || !value.trim().is_empty(),
                "{key} must not be blank"
            );
        }
    }
    if let Some(Value::String(title)) = fields
        .get_mut("title")
        .filter(|_| name == "scrollable_update" || !requires_nonblank_title && name == "scrollable_create")
    {
        *title = title.trim().to_owned();
    }
    let source = fields.remove("source_url");
    if let Some(url) = source.as_ref().and_then(Value::as_str) {
        ensure!(
            url.is_empty() || valid_url(url),
            "source_url must use HTTP or HTTPS"
        );
    }
    if name == "scrollable_create" {
        let markdown = fields.remove("markdown");
        ensure!(
            markdown.is_some() != fields.contains_key("url"),
            "supply exactly one of markdown or url"
        );
        if let Some(body) = markdown {
            ensure!(
                body.as_str()
                    .is_some_and(|text| !text.trim().is_empty() && !text.contains('\0')),
                "markdown must not be blank"
            );
            fields.insert("body".into(), body);
            fields.insert("kind".into(), json!("note"));
            if let Some(source) = source.filter(|value| value != "") {
                fields.insert("url".into(), source);
            }
        } else {
            let url = fields["url"].as_str().context("URL must be text")?;
            ensure!(valid_url(url), "url must use HTTP or HTTPS");
            ensure!(
                source
                    .as_ref()
                    .is_none_or(|source| source == "" || source == url),
                "url and source_url must match for a link"
            );
            let title = json!(url);
            fields.entry("title").or_insert(title);
            fields.insert("kind".into(), json!("link"));
        }
    } else {
        ensure!(
            fields
                .keys()
                .any(|key| !matches!(key.as_str(), "id" | "if_version" | "create_spaces"))
                || source.is_some(),
            "supply at least one change"
        );
        if let Some(source) = source {
            fields.insert(
                "url".into(),
                if source == "" { Value::Null } else { source },
            );
        }
        if let Some(pin) = fields.remove("pin") {
            fields.insert("favorite".into(), pin);
        }
        if let Some(value) = fields.remove("quote_attribution") {
            fields.insert("attribution".into(), value);
        }
        if let Some(triage) = fields.get("triage").and_then(Value::as_str) {
            match triage {
                "later" => {
                    if !fields.contains_key("due_at") {
                        let now = std::time::SystemTime::now()
                            .duration_since(std::time::UNIX_EPOCH)?
                            .as_secs();
                        fields.insert("due_at".into(), json!(now + 86_400));
                    }
                }
                "inbox" | "archive" | "archived" => {
                    ensure!(
                        !fields.contains_key("due_at"),
                        "due_at requires later triage"
                    );
                    if triage == "archived" {
                        fields.insert("triage".into(), json!("archive"));
                    }
                    fields.insert("due_at".into(), Value::Null);
                }
                _ => unreachable!("validated by schema"),
            }
        }
    }
    Ok(Value::Object(fields))
}

pub(super) fn update_scope(field: &str) -> Option<&'static str> {
    match field {
        "id" | "if_version" => None,
        "add_comments" | "update_comments" | "remove_comments" => Some("add"),
        _ => Some("organize"),
    }
}
