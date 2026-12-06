use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn call(vault: &Path, name: &str, arguments: Value) -> Result<Value> {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--allow-write", "--vault"])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    writeln!(
        child.stdin.take().unwrap(),
        "{}",
        json!({
            "jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}
        })
    )?;
    let output = child.wait_with_output()?;
    assert!(output.status.success());
    Ok(serde_json::from_slice(&output.stdout)?)
}

fn result(response: Value) -> Value {
    assert_ne!(response["result"]["isError"], true, "{response}");
    serde_json::from_str(response["result"]["content"][0]["text"].as_str().unwrap()).unwrap()
}

#[test]
fn capture_write_receipts_include_current_revision_and_preserve_text() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let path = vault.path();
    fs::write(path.join("agent-permissions.json"), br#"{"add":true,"organize":true}"#)?;
    let create = call(path, "scrollable_create", json!({"markdown":"Synthetic receipt."}))?;
    let receipt = &create["result"]["structuredContent"];
    let id = &receipt["data"]["capture"]["id"];
    assert_eq!(receipt["command"], "capture.create");
    assert_eq!(receipt["data"]["outcome"], "created");
    assert_eq!(result(create.clone())["id"], *id);
    assert!(result(create.clone()).get("version").is_none());
    let mut version = receipt["data"]["capture"]["version"].as_i64().unwrap();
    for (tool, command, fields) in [
        ("scrollable_organize", "capture.organize", json!({"pin":true})),
        ("scrollable_update", "capture.update", json!({"title":"Revised"})),
    ] {
        let mut args = fields;
        args["id"] = id.clone();
        args["if_version"] = version.into();
        let response = call(path, tool, args)?;
        assert!(response["result"]["isError"].is_null());
        let receipt = &response["result"]["structuredContent"];
        assert_eq!(receipt["command"], command);
        assert_eq!(receipt["data"]["outcome"], "updated");
        assert_eq!(receipt["data"]["capture"]["id"], *id);
        assert_eq!(receipt["data"]["capture"]["pinned"], true);
        let next = receipt["data"]["capture"]["version"].as_i64().unwrap();
        assert!(next > version);
        version = next;
        assert_eq!(result(response)["favorite"], true);
    }
    Ok(())
}

#[test]
fn comment_on_missing_capture_returns_a_structured_error() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let path = vault.path();
    fs::write(path.join("agent-permissions.json"), br#"{"add":true}"#)?;
    let response = call(
        path,
        "scrollable_comment",
        json!({"id":"missing","text":"Comment"}),
    )?;
    let result = &response["result"];
    assert_eq!(result["isError"], true);
    let failure = &result["structuredContent"];
    assert_eq!(failure["command"], "comment.add");
    assert_eq!(failure["error"]["code"], "not_found");
    assert_eq!(
        serde_json::from_str::<Value>(result["content"][0]["text"].as_str().unwrap())?,
        *failure
    );
    Ok(())
}

#[test]
fn local_metadata_spaces_and_validation_are_durable() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path();
    let store = Store::open(path)?;
    store.call("add_space", &json!({"name":"Research"}))?;
    fs::write(
        path.join("agent-permissions.json"),
        br#"{"add":true,"organize":true}"#,
    )?;
    let missing = call(
        path,
        "scrollable_create",
        json!({"markdown":"Body","spaces":["research","New"]}),
    )?;
    assert_eq!(
        missing["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    assert_eq!(store.call("count", &json!({}))?, 0);
    let saved = result(call(
        path,
        "scrollable_create",
        json!({
            "markdown":"Body","description":"Summary","source_app":"Reader","source_url":"https://example.invalid",
            "spaces":["research","New"],"create_spaces":true,"tags":["sample"]
        }),
    )?);
    let id = &saved["id"];
    assert_eq!(saved["spaces"], json!(["Research", "New"]));
    assert_eq!(saved["description"], "Summary");
    assert_eq!(saved["source_app"], "Reader");
    assert_eq!(saved["url"], "https://example.invalid");
    let update = result(call(
        path,
        "scrollable_update",
        json!({
            "id":id,"description":"","source_app":"Updated","source_url":"",
            "add_spaces":["Third"],"remove_spaces":["research"],"create_spaces":true,"add_comments":["Text"]
        }),
    )?);
    assert_eq!(update["spaces"], json!(["New", "Third"]));
    assert!(update["description"].is_null());
    assert_eq!(update["source_app"], "Updated");
    assert!(update["url"].is_null());
    assert_eq!(update["body"], "Body");

    let denied = call(
        path,
        "scrollable_update",
        json!({"id":id,"source_url":"file:///outside"}),
    )?;
    assert_eq!(
        denied["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    assert_eq!(store.call("read", &json!({"id":id}))?, update);
    assert!(call(
        path,
        "scrollable_create",
        json!({"file_path":"/not/allowed"})
    )?["error"]
        .is_object());
    Ok(())
}

#[test]
fn mcp_create_derives_a_note_title_and_keeps_an_explicit_blank_title() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    fs::write(vault.join("agent-permissions.json"), br#"{"add":true}"#)?;
    let markdown = "# **Reference title**\r\n\r\nOriginal Markdown.\n";
    let derived = result(call(vault, "scrollable_create", json!({"markdown":markdown}))?);
    assert_eq!(derived["title"], "Reference title\r\n\r\nOriginal Markdown.");
    assert_eq!(derived["body"], markdown);
    let blank = result(call(vault, "scrollable_create", json!({"markdown":markdown,"title":" "}))?);
    assert!(blank.get("title").is_none());
    assert_eq!(blank["body"], markdown);
    Ok(())
}

#[test]
fn mcp_update_trims_and_clears_titles_without_changing_the_body() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    let store = Store::open(vault)?;
    let note = store.call(
        "save",
        &json!({"title":"Initial","body":"synthetic lichen notes"}),
    )?;
    let id = &note["id"];
    fs::write(vault.join("agent-permissions.json"), br#"{"organize":true}"#)?;

    for blank in ["", " \t "] {
        let renamed = result(call(
            vault,
            "scrollable_update",
            json!({"id":id,"title":"  Revised  "}),
        )?);
        assert_eq!(renamed["title"], "Revised");

        let cleared = result(call(
            vault,
            "scrollable_update",
            json!({"id":id,"title":blank}),
        )?);
        assert!(cleared.get("title").is_none());
        assert_eq!(cleared["body"], "synthetic lichen notes");
        let read = result(call(vault, "scrollable_get", json!({"ids":[id]}))?);
        let capture = &read["data"]["items"][0]["capture"];
        assert_eq!(capture["id"], *id);
        assert!(capture.get("title").is_none());
        assert_eq!(store.call("read", &json!({"id":id}))?["title"], "");
    }
    Ok(())
}

#[test]
fn stale_or_invalid_related_edits_roll_back_every_change() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path();
    let store = Store::open(path)?;
    fs::write(
        path.join("agent-permissions.json"),
        br#"{"organize":true,"add":true}"#,
    )?;
    let saved = store.call(
        "save",
        &json!({"kind":"quote","title":"Quote","body":"Keep body"}),
    )?;
    let id = &saved["id"];
    let before = store.call("capture_version", &json!({"id":id}))?;
    let saved = result(call(
        path,
        "scrollable_update",
        json!({
            "id":id,"quote_attribution":"A. Writer","if_version":before,"add_comments":["Original"]
        }),
    )?);
    let notes = store.call("annotations", &json!({"id":id}))?;
    assert_eq!(saved["attribution"], "A. Writer");
    let stale = call(
        path,
        "scrollable_organize",
        json!({"id":id,"if_version":before,"pin":true,
        "create_spaces":true,"add_spaces":["Never"]}),
    )?;
    assert_eq!(
        stale["result"]["structuredContent"]["error"]["code"],
        "conflict"
    );
    let invalid = call(
        path,
        "scrollable_update",
        json!({
            "id":id,"title":"Rollback","source_app":"Rollback","create_spaces":true,"add_spaces":["Never"],
            "update_comments":[{"id":notes[0]["key"],"text":"Rollback"}],"remove_comments":["unknown"]
        }),
    )?;
    assert_eq!(
        invalid["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    assert_eq!(store.call("read", &json!({"id":id}))?, saved);
    assert_eq!(store.call("spaces", &json!({}))?, json!([]));
    assert_eq!(store.call("annotations", &json!({"id":id}))?, notes);
    let updated = result(call(
        path,
        "scrollable_update",
        json!({
            "id":id,"update_comments":[{"id":notes[0]["key"],"text":"Revised"}]
        }),
    )?);
    assert_eq!(updated["body"], "Keep body");
    assert_eq!(
        store.call("annotations", &json!({"id":id}))?[0]["text"],
        "Revised"
    );
    Ok(())
}

struct Session {
    child: std::process::Child,
    input: std::process::ChildStdin,
    output: std::io::BufReader<std::process::ChildStdout>,
}

impl Session {
    fn open(vault: &Path, ceiling: u8) -> Result<Self> {
        let mut command = Command::new(env!("CARGO_BIN_EXE_scrollable"));
        command.args(["mcp", "serve", "--vault"]).arg(vault);
        if ceiling != 0 {
            command.arg("--allow-write");
            for (bit, flag) in [
                (1, "--allow-add"),
                (2, "--allow-organize"),
                (4, "--allow-trash"),
            ] {
                if ceiling & bit != 0 {
                    command.arg(flag);
                }
            }
        }
        let mut child = command
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()?;
        Ok(Self {
            input: child.stdin.take().unwrap(),
            output: std::io::BufReader::new(child.stdout.take().unwrap()),
            child,
        })
    }

    fn request(&mut self, method: &str, params: Value) -> Result<Value> {
        use std::io::BufRead;
        writeln!(
            self.input,
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":method,"params":params})
        )?;
        self.input.flush()?;
        let mut line = String::new();
        self.output.read_line(&mut line)?;
        Ok(serde_json::from_str(&line)?)
    }

    fn tool(&mut self, name: &str, arguments: Value) -> Result<Value> {
        self.request("tools/call", json!({"name":name,"arguments":arguments}))
    }

    fn finish(self) -> Result<()> {
        drop(self.input);
        let mut child = self.child;
        assert!(child.wait()?.success());
        Ok(())
    }
}

fn permissions(path: &Path, mask: u8) -> Result<()> {
    fs::write(
        path.join("agent-permissions.json"),
        serde_json::to_vec(&json!({
            "add":mask & 1 != 0,"organize":mask & 2 != 0,"trash":mask & 4 != 0
        }))?,
    )?;
    Ok(())
}

fn assert_scope(response: &Value, allowed: bool, label: &str) {
    if allowed {
        assert!(
            response["error"].is_null() && response["result"]["isError"] != true,
            "{label}: {response}"
        );
    } else {
        assert_eq!(
            response["result"]["structuredContent"]["error"]["code"], "scope_denied",
            "{label}: {response}"
        );
        assert_eq!(
            response["result"]["structuredContent"]["error"]["details"]["requiredScope"],
            "vault.write"
        );
    }
}

#[test]
fn discovery_and_six_tools_track_all_live_and_launch_scope_combinations() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let path = vault.path();
    let store = Store::open(path)?;
    let seed = store.call("save", &json!({"title":"Seed","body":"Original text"}))?;
    let id = &seed["id"];
    let config_order = [7, 0, 1, 2, 4, 3, 5, 6, 7, 0];
    for ceiling in 0..8 {
        let mut session = Session::open(path, ceiling)?;
        for live in config_order {
            permissions(path, live)?;
            let active = ceiling & live;
            let listed = session.request("tools/list", json!({}))?;
            let definitions = listed["result"]["tools"].as_array().unwrap();
            for (name, capability, destructive, idempotent) in [
                ("scrollable_create", 1, false, false),
                ("scrollable_submit", 1, false, false),
                ("scrollable_comment", 1, false, false),
                ("scrollable_organize", 2, true, false),
                ("scrollable_update", 3, true, false),
                ("scrollable_trash", 4, true, true),
            ] {
                let definition = definitions.iter().find(|definition| definition["name"] == name);
                assert_eq!(
                    definition.is_some(),
                    active & capability != 0,
                    "ceiling {ceiling}, live {live}: {name}"
                );
                if let Some(definition) = definition {
                    assert_eq!(
                        definition["annotations"],
                        json!({"readOnlyHint":false,"destructiveHint":destructive,
                            "idempotentHint":idempotent,"openWorldHint":false}),
                        "ceiling {ceiling}, live {live}: {name}"
                    );
                }
            }
            for (name, args, required) in [
                ("scrollable_create", json!({"markdown":"Matrix note"}), 1),
                (
                    "scrollable_submit",
                    json!({"request":{"items":[{"id":"fixture","content":{"kind":"text","text":"Matrix submit"}}]}}),
                    1,
                ),
                (
                    "scrollable_comment",
                    json!({"id":id,"text":"Matrix comment"}),
                    1,
                ),
                ("scrollable_organize", json!({"id":id,"pin":true}), 2),
                (
                    "scrollable_update",
                    json!({"id":id,"add_comments":["Field-only comment"]}),
                    1,
                ),
                (
                    "scrollable_update",
                    json!({"id":id,"title":"Metadata only"}),
                    2,
                ),
                (
                    "scrollable_update",
                    json!({"id":id,"title":"Mixed","add_comments":["Mixed"]}),
                    3,
                ),
                ("scrollable_trash", json!({"id":id,"action":"restore"}), 4),
            ] {
                let before = store.call("agent_read", &json!({"id":id}))?;
                let response = session.tool(name, args)?;
                let allowed = active & required == required;
                assert_scope(
                    &response,
                    allowed,
                    &format!("ceiling {ceiling}, live {live}: {name}/{required}"),
                );
                if !allowed {
                    assert_eq!(store.call("agent_read", &json!({"id":id}))?, before);
                }
            }
            let read = session.tool("scrollable_get", json!({"ids":[id]}))?;
            assert_scope(&read, true, "read remains permitted");
        }
        session.finish()?;
    }
    assert_eq!(
        store.call("read", &json!({"id":id}))?["body"],
        "Original text"
    );
    Ok(())
}

#[test]
fn add_only_edits_and_deletes_annotation_and_trash_is_reversible() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let path = vault.path();
    let store = Store::open(path)?;
    let seed = store.call("save", &json!({"title":"Original","body":"Original note"}))?;
    let id = &seed["id"];
    let annotation = store.call(
        "add_annotation",
        &json!({
            "id":id,"kind":"highlight","quote":"Original","text":"Old","start":0,"length":8
        }),
    )?;
    let mut session = Session::open(path, 7)?;
    permissions(path, 1)?;
    assert_scope(
        &session.tool(
            "scrollable_update",
            json!({
                "id":id,"update_comments":[{"id":annotation["key"],"text":"Edited"}]
            }),
        )?,
        true,
        "edit anchored comment",
    );
    let updated = store.call("annotations", &json!({"id":id}))?;
    assert_eq!(updated[0]["kind"], "highlight");
    assert_eq!(updated[0]["text"], "Edited");
    assert_eq!(updated[0]["length"], 8);
    let deny = session.tool(
        "scrollable_update",
        json!({"id":id,"title":"Denied","remove_comments":[annotation["key"]]}),
    )?;
    assert_scope(&deny, false, "mixed denial");
    assert_eq!(store.call("annotations", &json!({"id":id}))?, updated);
    assert_scope(
        &session.tool(
            "scrollable_update",
            json!({"id":id,"remove_comments":[annotation["key"]]}),
        )?,
        true,
        "remove anchored comment and highlight",
    );
    assert_eq!(store.call("annotations", &json!({"id":id}))?, json!([]));
    let note = session.tool("scrollable_update", json!({"id":id,"markdown":"Denied"}))?;
    assert_eq!(
        note["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );

    permissions(path, 4)?;
    let version = store.call("capture_version", &json!({"id":id}))?;
    let listing = session.request("tools/list", json!({}))?;
    let trash = listing["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .find(|tool| tool["name"] == "scrollable_trash")
        .unwrap();
    assert_eq!(
        trash["annotations"],
        json!({"readOnlyHint":false,"destructiveHint":true,
        "idempotentHint":true,"openWorldHint":false})
    );
    assert_eq!(
        trash["outputSchema"]["properties"]["data"]["type"],
        "object"
    );
    let changed = session.tool("scrollable_trash", json!({"id":id,"if_version":version}))?;
    assert_scope(&changed, true, "default trash");
    assert_eq!(result(changed.clone())["trashed"], true);
    let receipt = &changed["result"]["structuredContent"]["data"];
    assert_eq!(receipt["outcome"], "trashed");
    assert_eq!(&receipt["capture"]["id"], id);
    assert_eq!(receipt["capture"]["deleted"], true);
    assert!(receipt["capture"]["deletedAt"].is_string());
    let trashed_version = receipt["capture"]["version"].clone();
    let retried = session.tool(
        "scrollable_trash",
        json!({"id":id,"if_version":trashed_version}),
    )?;
    let retry_receipt = &retried["result"]["structuredContent"]["data"];
    assert_eq!(retry_receipt["outcome"], "unchanged");
    assert_eq!(retry_receipt["capture"], receipt["capture"]);
    assert_eq!(
        store.call("capture_version", &json!({"id":id}))?,
        trashed_version
    );
    assert_eq!(store.call("read", &json!({"id":id}))?["trashed"], true);
    let stale = session.tool(
        "scrollable_trash",
        json!({"id":id,"action":"restore","if_version":version}),
    )?;
    assert_eq!(
        stale["result"]["structuredContent"]["error"]["code"],
        "conflict"
    );
    assert_eq!(
        stale["result"]["structuredContent"]["error"]["details"],
        json!({"id":id,"expectedVersion":version,"currentVersion":trashed_version})
    );
    let permanent = session.tool("scrollable_trash", json!({"id":id,"action":"delete"}))?;
    assert_eq!(
        permanent["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    let changed = session.tool("scrollable_trash", json!({"id":id,"action":"restore"}))?;
    assert_scope(&changed, true, "restore");
    assert_eq!(result(changed.clone())["trashed"], false);
    let receipt = &changed["result"]["structuredContent"]["data"];
    assert_eq!(receipt["outcome"], "restored");
    assert_eq!(receipt["capture"]["deleted"], false);
    assert!(receipt["capture"].get("deletedAt").is_none());
    let restored = store.call("read", &json!({"id":id}))?;
    assert!(restored["updated_at"].as_i64() > seed["updated_at"].as_i64());
    let mut expected = seed;
    expected["updated_at"] = restored["updated_at"].clone();
    assert_eq!(restored, expected);
    session.finish()
}

#[test]
fn prefixed_preference_writes_follow_existing_scopes_and_revision_checks() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    let store = Store::open(vault)?;
    permissions(vault, 3)?;
    let mut session = Session::open(vault, 3)?;
    let discovery = session.request("tools/list", json!({}))?;
    let tools = discovery["result"]["tools"].as_array().unwrap();
    for name in ["scrollable_create", "scrollable_update", "save", "update"] {
        let tool = tools.iter().find(|tool| tool["name"] == name).unwrap();
        assert_eq!(
            tool["inputSchema"]["properties"]["preference"],
            json!({"type":"string","enum":["neutral","like","dislike"]})
        );
    }
    let organize = tools
        .iter()
        .find(|tool| tool["name"] == "scrollable_organize")
        .unwrap();
    assert!(organize["inputSchema"]["properties"]
        .get("preference")
        .is_none());

    permissions(vault, 1)?;
    let created = session.tool(
        "scrollable_create",
        json!({"title":"Taste fixture","markdown":"Fixture body","preference":"like"}),
    )?;
    assert_scope(&created, true, "Add can create a liked capture");
    let liked = result(session.tool("scrollable_find", json!({"preference":"like"}))?);
    let id = liked["data"]["items"][0]["id"].clone();
    assert!(id.is_string(), "{liked}");
    let key = json!({"id":id});
    let version = store.call("capture_version", &key)?;
    let denied = session.tool(
        "scrollable_update",
        json!({"id":id,"if_version":version,"preference":"dislike"}),
    )?;
    assert_scope(&denied, false, "Add alone cannot change preference");
    assert_eq!(store.call("capture_version", &key)?, version);
    assert_eq!(store.call("read", &key)?["preference"], "like");

    permissions(vault, 2)?;
    let changed = session.tool(
        "scrollable_update",
        json!({"id":id,"if_version":version,"preference":"dislike"}),
    )?;
    assert_scope(&changed, true, "Organize alone can change preference");
    let current = store.call("capture_version", &key)?;
    assert_ne!(current, version);
    let stale = session.tool(
        "scrollable_update",
        json!({"id":id,"if_version":version,"preference":"neutral","title":"Must not commit"}),
    )?;
    assert_eq!(
        stale["result"]["structuredContent"]["error"]["code"],
        "conflict"
    );
    let invalid = session.tool(
        "scrollable_update",
        json!({"id":id,"if_version":current,"preference":"liked"}),
    )?;
    assert_eq!(
        invalid["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    assert_eq!(store.call("capture_version", &key)?, current);
    let row = store.call("read", &key)?;
    assert_eq!(row["title"], "Taste fixture");
    assert_eq!(row["preference"], "dislike");
    let disliked = result(session.tool("scrollable_find", json!({"preference":"dislike"}))?);
    assert_eq!(disliked["data"]["items"][0]["id"], id);
    let liked = result(session.tool("scrollable_find", json!({"preference":"like"}))?);
    assert_eq!(liked["data"]["items"], json!([]));
    let neutral = session.tool(
        "scrollable_update",
        json!({"id":id,"if_version":current,"preference":"neutral"}),
    )?;
    assert_scope(&neutral, true, "Organize can reset taste");
    assert_eq!(store.call("read", &key)?["preference"], "neutral");
    session.finish()
}

#[test]
fn find_by_color_keeps_closest_first_and_rejects_invalid_hex() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path();
    let store = Store::open(path)?;
    let save = |hex| store.call("save_sampled_color", &json!({"color":hex}));
    let exact = save("#E63D2F")?;
    let nearby = save("#E13A30")?;
    save("#2244A3")?;
    let note = store.call(
        "save",
        &json!({"title":"Red pigment","body":"A red and scarlet field study."}),
    )?;
    let response = result(call(
        path,
        "scrollable_find",
        json!({"color":"#e63d2f","limit":1}),
    )?);
    assert_eq!(response["data"]["items"][0]["id"], exact["capture"]["id"]);
    let response = result(call(
        path,
        "scrollable_find",
        json!({"color":"#E63D2F","offset":1,"limit":1}),
    )?);
    assert_eq!(response["data"]["items"][0]["id"], nearby["capture"]["id"]);
    for query in ["#e63d2f", "RED,", "red red", "scarlet", "red scarlet"] {
        let response = result(call(
            path,
            "scrollable_find",
            json!({"query":query,"words_only":true}),
        )?);
        assert_eq!(response["page"]["total"], 2, "{query}");
        let hit = &response["data"]["items"][0];
        assert_eq!(hit["matchedBy"], "words");
        assert_eq!(hit["matchedField"], "Color");
        assert!(hit.get("snippet").is_none());
    }
    for (query, expected_field) in [
        ("\"red\"", Some("Title")),
        ("\"scarlet\"", Some("Content")),
        ("red pigment", None),
        ("red blue", None),
    ] {
        let response = result(call(
            path,
            "scrollable_find",
            json!({"query":query,"words_only":true}),
        )?);
        assert_eq!(
            response["page"]["total"],
            u64::from(expected_field.is_some()),
            "{query}"
        );
        if let Some(field) = expected_field {
            assert_eq!(response["data"]["items"][0]["id"], note["id"]);
            assert_eq!(response["data"]["items"][0]["matchedField"], field);
        }
    }
    save("#7130D5")?;
    save("#753E78")?;
    let mut purple_items = None;
    for query in ["purple", "violet", "purple violet"] {
        let response = result(call(path, "scrollable_find", json!({"query":query}))?);
        assert_eq!(response["page"]["total"], 2, "{query}");
        let items = &response["data"]["items"];
        assert_eq!(purple_items.get_or_insert_with(|| items.clone()), items);
    }
    let invalid = call(path, "scrollable_find", json!({"color":"#E63"}))?;
    assert_eq!(
        invalid["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    Ok(())
}

#[test]
fn find_words_match_space_names_on_cli_and_mcp() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    let store = Store::open(vault)?;
    let title = store.call("save", &json!({"title":"Calcitesilica Tile","body":"Archive"}))?;
    let tag = store.call("save", &json!({"title":"Tagged Tile","body":"Archive","tags":["calcitesilica"]}))?;
    let member = store.call("save", &json!({"title":"Filed Tile","body":"Archive","spaces":["Calcitesilica Studio"]}))?;
    let body = store.call("save", &json!({"title":"Loose Tile","body":"Archive calcitesilica"}))?;
    assert_eq!(
        store.call("list_ids", &json!({"query":"calcitesilica"}))?,
        json!([title["id"], body["id"], tag["id"]])
    );

    for (query, expected) in [
        ("calcitesilica", vec![(&title, "Title"), (&tag, "Tag"), (&member, "Space"), (&body, "Content")]),
        ("calcitesili", vec![(&title, "Title"), (&tag, "Tag"), (&member, "Space"), (&body, "Content")]),
        ("calcitesilica archive", vec![(&body, "Content"), (&member, "Space"), (&tag, "Tag"), (&title, "Content")]),
        ("\"Calcitesilica Studio\"", vec![(&member, "Metadata")]),
        ("calcitesilica missingword", vec![]),
    ] {
        let cli = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["find", query, "--words-only", "--json", "--vault"])
            .arg(vault)
            .output()?;
        assert!(cli.status.success(), "{}", String::from_utf8_lossy(&cli.stderr));
        let cli: Value = serde_json::from_slice(&cli.stdout)?;
        let mcp = call(vault, "scrollable_find", json!({
            "query":query, "words_only":true, "include":"summary"
        }))?;
        for response in [&cli, &mcp["result"]["structuredContent"]] {
            assert_eq!(response["page"]["total"], expected.len(), "{query}");
            let hits = response["data"]["items"].as_array().unwrap();
            assert_eq!(hits.len(), expected.len(), "{query}");
            for (hit, (capture, field)) in hits.iter().zip(&expected) {
                assert_eq!(hit["capture"]["id"], capture["id"], "{query}");
                assert_eq!(hit["matchedBy"], "words", "{query}");
                assert_eq!(hit["matchedField"], *field, "{query}");
            }
        }
    }

    let scoped = call(vault, "scrollable_find", json!({
        "query":"calcitesilica","words_only":true,"spaces":["Calcitesilica Studio"]
    }))?;
    assert_eq!(scoped["result"]["structuredContent"]["data"]["items"][0]["id"], member["id"]);

    let meaning = store.call("save", &json!({"title":"Similar palette","body":"A green tile."}))?;
    let hybrid = json!({"query":"calcitesilica","meaning_ids":[meaning["id"],member["id"]]});
    let hybrid = store.find_page(hybrid.as_object().unwrap(), false)?;
    assert_eq!(hybrid.meaning_total, 1);
    assert_eq!(hybrid.rows[2]["id"], member["id"]);
    assert_eq!(hybrid.rows[4]["id"], meaning["id"]);
    assert!(!hybrid.meaning_matches.contains(member["id"].as_str().unwrap()));
    assert!(hybrid.meaning_matches.contains(meaning["id"].as_str().unwrap()));
    Ok(())
}

#[test]
fn find_response_budget_advances_cursor_by_items_returned() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path();
    let store = Store::open(path)?;
    for index in 0..3 {
        store.call("save", &json!({
            "title":format!("MCP budget probe {index}"),"body":format!("budgetprobe {}", "é".repeat(14_000))
        }))?;
    }
    let mut options = json!({"query":"budgetprobe","limit":50,"include":"context"});
    let mut seen = std::collections::HashSet::new();
    for count in 1..=3 {
        let response = result(call(path, "scrollable_find", options.clone())?);
        assert_eq!(response["page"]["total"], 3);
        assert_eq!(response["page"]["returned"], 1);
        assert!(seen.insert(response["data"]["items"][0]["capture"]["id"].clone()));
        if count < 3 {
            assert_eq!(
                response["warnings"][0]["details"],
                json!({"requested":50,"returned":1})
            );
            assert_eq!(response["page"]["hasMore"], true);
            assert!(response["page"]["nextCursor"].is_string());
            options["cursor"] = response["page"]["nextCursor"].clone();
        } else {
            assert_eq!(response["warnings"], json!([]));
            assert_eq!(response["page"]["hasMore"], false);
            assert_eq!(response["page"]["nextCursor"], Value::Null);
        }
    }
    Ok(())
}

#[test]
fn find_detail_levels_control_note_disclosure_and_default_page_size() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path();
    let store = Store::open(path)?;
    for index in 0..8 {
        store.call("save", &json!({
            "title":format!("Type case {index}"), "body":format!("typetest {}", "letterpress ".repeat(32)),
            "preference":"like", "tags":["design"], "spaces":["Board"], "user_note":"Personal annotation"
        }))?;
    }
    let find =
        |arguments| -> Result<Value> { Ok(result(call(path, "scrollable_find", arguments)?)) };
    let args = || json!({"query":"typetest","words_only":true});
    let brief = find(args())?;
    let mut mode = args();
    mode["include"] = json!("brief");
    assert_eq!(brief, find(mode.clone())?);
    let hit = &brief["data"]["items"][0];
    assert_eq!(hit["rank"], 1);
    assert_eq!(hit["matchedField"], "Content");
    assert_eq!(hit["preference"], "like");
    assert!(hit.get("body").is_none());
    assert!(hit.get("userNote").is_none());
    assert!(hit.get("capture").is_none());
    assert!(hit.get("detail").is_none());
    assert_eq!(brief["page"]["returned"], 8);

    mode["include"] = json!("summary");
    let summary = find(mode.clone())?;
    let item = &summary["data"]["items"][0];
    assert_eq!(item["capture"]["id"], hit["id"]);
    let hydrated = result(call(path, "scrollable_get", json!({"ids":[hit["id"]]}))?);
    assert_eq!(
        item["capture"]["version"],
        hydrated["data"]["items"][0]["capture"]["version"]
    );
    assert!(item["capture"]["version"].is_i64());
    assert_eq!(item["capture"]["fileCount"], 1);
    assert_eq!(item["capture"]["userNote"], "Personal annotation");
    assert_eq!(item["spaces"][0]["name"], "Board");
    assert!(item["capture"].get("body").is_none());
    assert!(item.get("detail").is_none());

    mode["include"] = json!("context");
    let context = find(mode.clone())?;
    assert_eq!(context["page"]["returned"], 5);
    assert_eq!(context["page"]["total"], 8);
    assert_eq!(context["warnings"], json!([]));
    assert_eq!(
        context["data"]["items"][0]["detail"]["context"]["sections"][0]["kind"],
        "note"
    );
    assert!(
        context["data"]["items"][0]["detail"]["context"]["sections"][0]["text"]
            .as_str()
            .unwrap()
            .ends_with(&"letterpress ".repeat(32))
    );
    let context_item = &context["data"]["items"][0];
    let note = &context_item["detail"]["files"][0];
    assert_eq!(note["id"], "note");
    assert_eq!(
        context_item["detail"]["context"]["sections"][0]["fileId"],
        note["id"]
    );
    let exact = call(path, "scrollable_read", json!({"uri":note["uri"],"size":0}))?;
    assert_eq!(
        exact["result"]["content"][0]["text"],
        context_item["detail"]["context"]["sections"][0]["text"]
    );
    mode["cursor"] = context["page"]["nextCursor"].clone();
    let next = find(mode)?;
    assert_eq!(next["page"]["returned"], 3);
    assert_eq!(next["data"]["items"][0]["rank"], 6);

    let invalid = call(
        path,
        "scrollable_find",
        json!({"include":"context","limit":51}),
    )?;
    assert_eq!(
        invalid["result"]["structuredContent"]["error"]["details"],
        json!({"limit":51,"maximum":50})
    );
    Ok(())
}

#[test]
fn find_refinements_cover_filtered_matches_before_the_first_page() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    let store = Store::open(vault)?;
    for (suffix, space, tags) in [
        ("a", "Drafting", json!(["zulu", "sketch"])),
        ("b", "Drafting", json!(["sketch", "ruby"])),
        ("c", "Lettering", json!(["sketch", "ruby"])),
        ("d", "Excluded", json!(["outside"])),
    ] {
        store.call(
            "save",
            &json!({"title":format!("Refinement {suffix}"),"spaces":[space],"tags":tags,
            "preference":if suffix=="d" { "dislike" } else { "like" }}),
        )?;
    }
    let query =
        json!({"query":"Refinement","preference":"like","limit":1,"tags":["SKETCH","sketch"]});
    let first = result(call(vault, "scrollable_find", query.clone())?);
    assert_eq!(first["page"]["returned"], 1);
    assert_eq!(first["page"]["total"], 3);
    assert_eq!(
        first["data"]["refinements"]["tags"],
        json!([
            {"value":"sketch","count":3},{"value":"ruby","count":2},{"value":"zulu","count":1}
        ])
    );
    assert_eq!(
        first["data"]["refinements"]["types"],
        json!([{"value":"note","count":3}])
    );
    for (index, (name, count)) in [("Drafting", 2), ("Lettering", 1)].into_iter().enumerate() {
        let space = &first["data"]["refinements"]["spaces"][index];
        assert_eq!(space["name"], name);
        assert_eq!(space["count"], count);
        assert_eq!(space["id"], store.resolve_space_selector(name, false)?);
    }
    assert_eq!(
        first["data"]["interpretation"]["filters"]["tags"],
        json!(["sketch", "sketch"])
    );
    let mut next = query;
    next["cursor"] = first["page"]["nextCursor"].clone();
    let next_page = result(call(vault, "scrollable_find", next)?);
    assert_eq!(next_page["page"]["total"], 3);
    assert_eq!(next_page["data"]["items"][0]["rank"], 2);
    assert_eq!(
        next_page["data"]["refinements"],
        json!({"tags":[],"types":[],"spaces":[]})
    );
    let missing = call(vault, "scrollable_find", json!({"tags":["Missing"]}))?;
    assert_eq!(
        missing["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    assert_eq!(
        missing["result"]["structuredContent"]["error"]["details"]["selector"],
        "Missing"
    );

    let many: Vec<_> = (0..23).map(|i| format!("test-tag-{i:02}")).collect();
    store.call("save", &json!({"title":"Facet cap fixture","tags":many}))?;
    let cap = result(call(vault, "scrollable_find", json!({"query":"Facet"}))?);
    let tags = cap["data"]["refinements"]["tags"].as_array().unwrap();
    assert_eq!(tags.len(), 20);
    assert_eq!(tags[19]["value"], "test-tag-19");
    Ok(())
}

#[test]
fn find_cursor_detects_a_change_in_result_order() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    let store = Store::open(vault)?;
    let old = store.call("save", &json!({"title":"Cursorrank Older"}))?;
    let new = store.call("save", &json!({"title":"Cursorrank Newer"}))?;
    let outside = store.call("save", &json!({"title":"Excluded"}))?;
    let query = json!({"query":"Cursorrank","sort":"updated","limit":1});
    let page = result(call(vault, "scrollable_find", query.clone())?);
    assert_eq!(page["data"]["items"][0]["id"], new["id"]);
    let mut resume = query.clone();
    resume["cursor"] = page["page"]["nextCursor"].clone();
    resume["include"] = json!("context");
    store.call(
        "update",
        &json!({"id":outside["id"],"title":"Still excluded"}),
    )?;
    let continued = result(call(vault, "scrollable_find", resume.clone())?);
    assert_eq!(continued["data"]["items"][0]["capture"]["id"], old["id"]);
    assert_eq!(continued["data"]["items"][0]["rank"], 2);

    store.call(
        "agent_update",
        &json!({"id":old["id"],"description":"Newer edit"}),
    )?;
    let fresh = result(call(vault, "scrollable_find", query)?);
    assert_eq!(fresh["page"]["total"], page["page"]["total"]);
    assert_eq!(fresh["data"]["items"][0]["id"], old["id"]);
    let stale = call(vault, "scrollable_find", resume)?;
    assert_eq!(stale["result"]["isError"], true);
    let error = &stale["result"]["structuredContent"]["error"];
    assert_eq!(error["code"], "conflict");
    assert_eq!(error["retryable"], false);
    assert!(error["suggestions"][0]
        .as_str()
        .unwrap()
        .contains("Restart"));
    Ok(())
}
