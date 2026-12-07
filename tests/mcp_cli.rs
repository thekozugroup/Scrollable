use serde_json::{json, Value};
use std::io::Write;
use std::process::{Command, Stdio};

fn run(args: &[&str], input: &str) -> std::process::Output {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(args)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(input.as_bytes())
        .unwrap();
    child.wait_with_output().unwrap()
}

#[test]
fn mcp_status_tracks_initialized_processes_in_each_vault() -> anyhow::Result<()> {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir()?;
    let other = tempfile::tempdir()?;
    let path = vault.path().to_str().unwrap();
    let other_path = other.path().to_str().unwrap();
    let status = |vault: &str| -> Value {
        let reply = run(
            &["rpc", "--vault", vault],
            r#"{"op":"mcp_connection_status","args":{}}"#,
        );
        assert!(reply.status.success());
        serde_json::from_slice(&reply.stdout).unwrap()
    };
    let start = |vault, diagnostic| {
        let mut command = Command::new(env!("CARGO_BIN_EXE_scrollable"));
        command.args(["mcp", "serve", "--vault", vault]);
        if diagnostic {
            command.arg("--no-connection-status");
        }
        command.stdin(Stdio::piped()).stdout(Stdio::piped()).spawn()
    };
    let initialize = |server: &mut std::process::Child, name: Option<&str>| -> anyhow::Result<()> {
        let mut out = BufReader::new(server.stdout.as_mut().unwrap());
        let mut params = json!({"protocolVersion":"2025-06-18"});
        if let Some(name) = name {
            params["clientInfo"] = json!({"name":name,"version":"1"});
        }
        writeln!(
            server.stdin.as_mut().unwrap(),
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":params})
        )?;
        let mut line = String::new();
        out.read_line(&mut line)?;
        assert_eq!(
            serde_json::from_str::<Value>(&line)?["result"]["protocolVersion"],
            "2025-06-18"
        );
        Ok(())
    };

    let mut first = start(path, false)?;
    assert_eq!(status(path), json!({"active":0,"recipients":[]}));
    initialize(&mut first, Some("Codex"))?;
    initialize(&mut first, Some("Cursor"))?;
    assert_eq!(status(path), json!({"active":1,"recipients":["codex"]}));
    assert_eq!(status(other_path), json!({"active":0,"recipients":[]}));
    assert!(other.path().read_dir()?.next().is_none());
    let mut second = start(path, false)?;
    initialize(&mut second, Some("CODEX-MCP-CLIENT"))?;
    assert_eq!(status(path), json!({"active":2,"recipients":["codex"]}));
    let mut claude = start(path, false)?;
    initialize(&mut claude, Some("claude-ai"))?;
    let mut anonymous = start(path, false)?;
    initialize(&mut anonymous, None)?;
    let mut unsupported = start(path, false)?;
    initialize(&mut unsupported, Some("Claude Code"))?;
    let mut other_server = start(other_path, false)?;
    initialize(&mut other_server, Some("cursor-vscode"))?;
    let mut vscode = start(other_path, false)?;
    initialize(&mut vscode, Some("vscode"))?;
    assert_eq!(
        status(other_path),
        json!({"active":2,"recipients":["cursor","vsCode"]})
    );
    assert_eq!(
        status(path),
        json!({"active":5,"recipients":["claude","codex"]})
    );
    let mut diagnostic = start(path, true)?;
    initialize(&mut diagnostic, Some("Visual Studio Code"))?;
    assert_eq!(
        status(path),
        json!({"active":5,"recipients":["claude","codex"]})
    );
    drop(diagnostic.stdin.take());
    assert!(diagnostic.wait()?.success());
    for server in [&mut first, &mut claude, &mut other_server, &mut vscode] {
        drop(server.stdin.take());
        assert!(server.wait()?.success());
    }
    assert_eq!(status(path), json!({"active":3,"recipients":["codex"]}));
    second.kill()?;
    second.wait()?;
    assert_eq!(status(path), json!({"active":2,"recipients":[]}));
    for server in [&mut anonymous, &mut unsupported] {
        drop(server.stdin.take());
        assert!(server.wait()?.success());
    }
    assert_eq!(status(path), json!({"active":0,"recipients":[]}));
    for entry in vault.path().join(".mcp-sessions").read_dir()? {
        assert_eq!(entry?.file_name(), "registry.lock");
    }
    Ok(())
}

#[test]
fn expiry_is_enforced_in_a_long_running_mcp_session_and_cli() -> anyhow::Result<()> {
    use std::io::{BufRead, BufReader};
    let root = tempfile::tempdir()?;
    let vault = root.path().to_str().unwrap();
    let store = scrollable::Store::open(root.path())?;
    let aged = store.call("save", &json!({"title":"Synthetic expiry","trashed":true}))?;
    let cli_aged = store.call(
        "save",
        &json!({"title":"Synthetic CLI expiry","trashed":true}),
    )?;
    let id = aged["id"].as_str().unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--vault", vault])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    let mut input = child.stdin.take().unwrap();
    let mut output = BufReader::new(child.stdout.take().unwrap());
    let mut get = |request_id| -> anyhow::Result<Value> {
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":request_id,"method":"tools/call",
            "params":{"name":"scrollable_get","arguments":{"ids":[id]}}})
        )?;
        input.flush()?;
        let mut line = String::new();
        output.read_line(&mut line)?;
        Ok(serde_json::from_str(&line)?)
    };
    assert_eq!(get(1)?["result"]["structuredContent"]["ok"], true);
    let db = rusqlite::Connection::open(root.path().join("scrollable.sqlite3"))?;
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() WHERE id = ?",
        [id],
    )?;
    let expired = get(2)?;
    assert_eq!(
        expired["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    drop(input);
    assert!(child.wait()?.success());
    let cli_id = cli_aged["id"].as_str().unwrap();
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() WHERE id = ?",
        [cli_id],
    )?;
    let cli = run(&["capture", "get", cli_id, "--json", "--vault", vault], "");
    let response: Value = serde_json::from_slice(&cli.stdout)?;
    assert_eq!(response["error"]["code"], "not_found");
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    Ok(())
}

#[test]
fn find_rejects_text_in_deleted_or_all_states_but_can_browse_trash() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let saved = store
        .call("save", &json!({"title":"Navy sample","body":"Palette"}))
        .unwrap();
    store
        .call("update", &json!({"id":saved["id"],"trashed":true}))
        .unwrap();
    drop(store);
    let find = |arguments: Value| {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":arguments
        }});
        let output = run(&["mcp", "serve", "--vault", path], &request.to_string());
        assert!(output.status.success());
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        response["result"]["structuredContent"].clone()
    };
    for state in ["deleted", "all"] {
        for query in ["Navy", "!!!", "#113355"] {
            let rejected = find(json!({"query":query,"state":state,"cursor":"wrong-cursor"}));
            assert_eq!(rejected["ok"], false);
            assert_eq!(rejected["error"]["code"], "invalid_usage");
            assert_eq!(
                rejected["error"]["suggestions"].as_array().unwrap().len(),
                1
            );
        }
    }
    let browse = find(json!({"query":"  ","state":"deleted"}));
    assert_eq!(browse["data"]["items"][0]["id"], saved["id"]);
    let invalid_limit = find(json!({"query":"Navy","state":"deleted","limit":201}));
    assert_eq!(invalid_limit["error"]["code"], "invalid_input");
}

#[test]
fn find_explains_metadata_matches_and_quotes_saved_context() {
    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    store
        .call(
            "agent_create",
            &json!({
                "kind":"note", "title":"Copper fixture", "body":"- An **indigo** marker",
                "description":"A clear description.", "source_app":"Canvas",
                "tags":["layout"], "url":"https://example.invalid/graphic"
            }),
        )
        .unwrap();
    drop(store);
    for (query, field) in [
        ("Copper", "Title"),
        ("\"indigo\"", "Content"),
        ("description", "Content"),
        ("\"indigo\" layout", "Tag"),
        ("Copper graphic", "URL"),
        ("Canvas", "Metadata"),
    ] {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":{"query":query,"words_only":true}
        }});
        let output = run(
            &["mcp", "serve", "--vault", vault.path().to_str().unwrap()],
            &request.to_string(),
        );
        assert!(output.status.success());
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        let item = &response["result"]["structuredContent"]["data"]["items"][0];
        assert_eq!(item["matchedField"], field, "{query}: {response}");
        assert_eq!(
            item["snippet"], "A clear description. An indigo marker",
            "{query}"
        );
    }
}

#[test]
fn word_excerpts_preserve_source_line_endings() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    for (query, body, expected) in [
        (
            "Spinel",
            "> Spinel start\r\n> second",
            "Spinel start\r\n> second",
        ),
        (
            "Peridot",
            "> Peridot start\r> second",
            "Peridot start\r> second",
        ),
        (
            "Tourmaline",
            "> Tourmaline start\n> second",
            "Tourmaline start\nsecond",
        ),
        (
            "Garnet",
            "Garnet start\r\n\r\n> Quoted\r\n> text\r\n\r\nLast",
            "Garnet start\r\n\r\n> Quoted\r\n> text\r\n\r\nLast",
        ),
        (
            "Agate",
            "Agate start\r\r> **Bold** *slant* [site](https://example.com)\r> `literal` text\r\rLast",
            "Agate start\r\r> Bold slant site\r> literal text\r\rLast",
        ),
        (
            "Beryl",
            "Beryl start\r\n\r\n> Quoted\r\nwithout quote marker\r\n\r\nLast",
            "Beryl start\r\n\r\n> Quoted\r\nwithout quote marker\r\n\r\nLast",
        ),
        (
            "Jasper",
            "Jasper start\r\n\r\n> One\r\n>\r\n> Two\r\n\r\nLast",
            "Jasper start\r\n\r\n> One\r\n>\r\n> Two\r\n\r\nLast",
        ),
        (
            "Obsidian",
            "Obsidian start\r\r> One\r>\r> Two\r\rLast",
            "Obsidian start\r\r> One\r>\r> Two\r\rLast",
        ),
        (
            "Opal",
            "Opal start\n\n> Quoted\n> text\n\nLast",
            "Opal start\n\nQuoted\ntext\n\nLast",
        ),
        (
            "Kyanite",
            "Kyanite start\n\n> - Top\n>   - Nested\n> - Finish\n\nLast",
            "Kyanite start\n\nTop\nNested\nFinish\n\nLast",
        ),
        (
            "Sodalite",
            "Sodalite start\r\n\r\n> - Top\r\n>   - Nested\r\n> - Finish\r\n\r\nLast",
            "Sodalite start\r\n\r\n> - Top\r\n> - Nested\r\n> - Finish\r\n\r\nLast",
        ),
        (
            "Iolite",
            "Iolite start\r\r> - Top\r>   - Nested\r> - Finish\r\rLast",
            "Iolite start\r\r> - Top\r> - Nested\r> - Finish\r\rLast",
        ),
        (
            "Intro",
            "Intro **paint** indigo.\r\nsecond\n\nThird\r\n \nLast",
            "Intro paint indigo.\r\nsecond\n\nThird\r\n\nLast",
        ),
        (
            "cobalt",
            "cobalt\rsecond\r\rthird",
            "cobalt\rsecond\r\rthird",
        ),
        (
            "citrine",
            "citrine marker\r\n\r\n```\r\nfirst\r\nsecond\n```\r\n\r\nLast",
            "citrine marker\r\n\r\nfirst\r\nsecond\n\r\nLast",
        ),
        (
            "Onyx",
            "Onyx samples\n\n- First\n- Second\n\nLast",
            "Onyx samples\n\nFirst\nSecond\n\nLast",
        ),
        (
            "Alum",
            "Alum samples\r\n\r\n- First\r\n  - Second\r\n\r\nLast",
            "Alum samples\r\n\r\n- First\r\n - Second\r\n\r\nLast",
        ),
        (
            "Jade",
            "Jade samples\n\n- First\n  - Second\n\nLast",
            "Jade samples\n\nFirst\nSecond\n\nLast",
        ),
        (
            "Zircon",
            "Zircon\\\r\n**Second**  \r\nThird\r\n\r\n\r\n\r\nLast",
            "Zircon\\\r\nSecond \r\nThird\r\n\r\n\r\n\r\nLast",
        ),
        (
            "Topaz",
            "Topaz samples\r\n\r\n```\r\nFirst\r\nSecond\r\n```\r\n\r\nLast",
            "Topaz samples\r\n\r\n\r\nFirst\r\nSecond\r\n\r\n\r\nLast",
        ),
        (
            "Zoisite",
            "Zoisite samples\r\r```\r> code\r```\r\rLast",
            "Zoisite samples\r\r\r> code\r\r\rLast",
        ),
        (
            "Quartz",
            "Quartz samples\r\n\r\n \t\r\n\r\nLast",
            "Quartz samples\r\n\r\n \r\n\r\nLast",
        ),
    ] {
        let capture = store
            .call("save", &json!({"title":"Paint notes", "body":body}))
            .unwrap();
        let stored = store.call("read", &json!({"id":capture["id"]})).unwrap();
        assert_eq!(stored["body"], body);
        for (commands, collection) in [
            (["capture", "find"], "items"),
            (["capture", "search"], "results"),
        ] {
            let mut args = commands.to_vec();
            args.extend([query, "--words-only", "--json", "--vault", path]);
            let output = run(&args, "");
            assert!(output.status.success(), "{output:?}");
            let response: Value = serde_json::from_slice(&output.stdout).unwrap();
            let item = &response["data"][collection][0];
            assert_eq!(item["matchedField"], "Content", "{response}");
            assert_eq!(item["snippet"], expected, "{commands:?}");
        }
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":{"query":query,"words_only":true}
        }});
        let output = run(&["mcp", "serve", "--vault", path], &request.to_string());
        assert!(output.status.success(), "{output:?}");
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        let item = &response["result"]["structuredContent"]["data"]["items"][0];
        assert_eq!(item["matchedField"], "Content", "{response}");
        assert_eq!(item["snippet"], expected);
    }
}

#[test]
fn annotation_text_stays_in_sync_with_find_matches_and_excerpts() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let capture = store
        .call(
            "save",
            &json!({"title":"Pebble Patterns","body":"A fixture."}),
        )
        .unwrap();
    let id = &capture["id"];
    let query = json!({"query":"pebble carbonlapis"});
    assert_eq!(store.call("count", &query).unwrap(), 0);
    let highlight = store
        .call("add_annotation", &json!({
            "id":id, "kind":"highlight", "quote":"Phosphorite passage.", "text":"Saved highlight note."
        }))
        .unwrap();
    let comment = store
        .call(
            "add_annotation",
            &json!({
                "id":id, "kind":"comment", "text":"**Carbonlapis** flows.\n\nMore lines."
            }),
        )
        .unwrap();
    for include in ["brief", "summary", "context"] {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":{"query":"carbonlapis phosphorite","words_only":true,"include":include}
        }});
        let output = run(&["mcp", "serve", "--vault", path], &request.to_string());
        assert!(output.status.success());
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        let item = &response["result"]["structuredContent"]["data"]["items"][0];
        assert_eq!(item["matchedField"], "Content", "{response}");
        assert_eq!(
            item["snippet"],
            "A fixture. Saved highlight note.\n\n**Carbonlapis** flows.\n\nMore lines. Phosphorite passage."
        );
    }
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    db.execute(
        "UPDATE annotations SET text = 'Heliotrope' WHERE key = ?",
        [comment["key"].as_str().unwrap()],
    )
    .unwrap();
    assert_eq!(store.call("count", &query).unwrap(), 0);
    let edited = json!({"query":"pebble heliotrope"});
    assert_eq!(store.call("count", &edited).unwrap(), 1);
    store
        .call("delete_annotation", &json!({"id":id,"key":comment["key"]}))
        .unwrap();
    assert_eq!(store.call("count", &edited).unwrap(), 0);
    let quoted = json!({"query":"pebble phosphorite"});
    assert_eq!(store.call("count", &quoted).unwrap(), 1);
    store
        .call(
            "delete_annotation",
            &json!({"id":id,"key":highlight["key"]}),
        )
        .unwrap();
    assert_eq!(store.call("count", &quoted).unwrap(), 0);
    assert_eq!(store.call("count", &json!({"query":"pebble"})).unwrap(), 1);
}

#[test]
fn capture_and_handoff_markdown_include_annotations_and_managed_originals() {
    let vault = tempfile::tempdir().unwrap();
    let sources = tempfile::tempdir().unwrap();
    let first = sources.path().join("first.png");
    let second = sources.path().join("second.pdf");
    std::fs::write(&first, b"synthetic image").unwrap();
    std::fs::write(&second, b"synthetic document").unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let capture = store.call("save", &json!({"title":"Annotated","kind":"post","attachments":[{"path":first,"kind":"image"},{"path":second,"kind":"pdf"}]})).unwrap();
    let id = capture["id"].as_str().unwrap();
    store.call("add_annotation", &json!({"id":id,"kind":"highlight","text":"","quote":"quoted phrase","page":70,"start":12,"length":13})).unwrap();
    store
        .call(
            "add_annotation",
            &json!({"id":id,"kind":"comment","text":"A comment\nnext line"}),
        )
        .unwrap();
    let handoff = store.call("create_handoff", &json!({"ids":[id]})).unwrap();
    let batch = store
        .call("read_batch", &json!({"ids":[id],"include_context":true}))
        .unwrap();
    assert_eq!(batch[0]["annotations"][0]["quote"], "quoted phrase");
    assert_eq!(batch[0]["annotations"][0]["page"], 70);
    assert!(batch[0]["annotations"][0]["key"].is_string());
    assert_eq!(batch[0]["annotations"][1]["text"], "A comment\nnext line");
    let ordinary = store.call("read_batch", &json!({"ids":[id]})).unwrap();
    assert!(ordinary[0].get("annotations").is_none());
    drop(store);
    let path = vault.path().to_str().unwrap();
    let read = |uri: &str| -> String {
        let request =
            json!({"jsonrpc":"2.0","id":1,"method":"resources/read","params":{"uri":uri}})
                .to_string();
        let response: Value =
            serde_json::from_slice(&run(&["mcp", "serve", "--vault", path], &request).stdout)
                .unwrap();
        response["result"]["contents"][0]["text"]
            .as_str()
            .unwrap()
            .to_owned()
    };
    let capture_text = read(&format!("scrollable://open/{id}"));
    let handoff_text = read(handoff["uri"].as_str().unwrap());
    for text in [&capture_text, &handoff_text] {
        assert!(
            text.contains("quoted phrase")
                && text.contains("page (zero-based): 70")
                && text.contains("start: 12")
                && text.contains("length: 13")
        );
        assert!(text.contains("A comment\\nnext line"));
        assert!(text.contains(&format!("scrollable://file/{id}/attachment/0")));
        assert!(text.contains(&format!("scrollable://file/{id}/attachment/1")));
        assert!(!text.contains(path) && !text.contains(sources.path().to_str().unwrap()));
    }
    assert!(handoff_text.contains(&capture_text));
}

#[test]
fn mcp_attachment_metadata_is_bounded_and_matches_original_bytes() {
    use sha2::{Digest, Sha256};
    let vault = tempfile::tempdir().unwrap();
    let source = tempfile::tempdir().unwrap();
    let png = source.path().join("synthetic.png");
    let pdf = source.path().join("synthetic.pdf");
    let large = source.path().join("large.pdf");
    let image = b"\x89PNG\r\n\x1a\nsynthetic image";
    let document = b"%PDF-1.4 synthetic document";
    std::fs::write(&png, image).unwrap();
    std::fs::write(&pdf, document).unwrap();
    std::fs::write(&large, vec![b'x'; 8 * 1024 * 1024 + 1]).unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let capture = store
        .call(
            "save",
            &json!({"title":"metadata","kind":"post","attachments":[
                {"path":png,"kind":"image"},{"path":pdf,"kind":"pdf"},{"path":large,"kind":"pdf"}
            ]}),
        )
        .unwrap();
    drop(store);
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_get","arguments":{"ids":[capture["id"]]}}}).to_string();
    let response: Value = serde_json::from_slice(
        &run(
            &["mcp", "serve", "--vault", vault.path().to_str().unwrap()],
            &request,
        )
        .stdout,
    )
    .unwrap();
    let attachments = response["result"]["structuredContent"]["data"]["items"][0]["capture"]
        ["attachments"]
        .as_array()
        .unwrap();
    for (entry, bytes, mime) in [
        (&attachments[0], image.as_slice(), "image/png"),
        (&attachments[1], document.as_slice(), "application/pdf"),
    ] {
        assert_eq!(entry["sizeBytes"], bytes.len());
        assert_eq!(entry["mimeType"], mime);
        assert_eq!(
            entry["checksum"],
            format!("sha256:{:x}", Sha256::digest(bytes))
        );
        assert!(entry["uri"]
            .as_str()
            .unwrap()
            .starts_with("scrollable://file/"));
    }
    assert_eq!(attachments[2]["sizeBytes"], 8 * 1024 * 1024 + 1);
    assert!(attachments[2].get("checksum").is_none());
    let capture = &response["result"]["structuredContent"]["data"]["items"][0]["capture"];
    assert_eq!(capture["fileCount"], 3);
    assert_eq!(capture["files"][0]["kind"], "original");
    assert_eq!(capture["files"][0]["originalFilename"], "synthetic.png");
    assert_eq!(capture["files"][0]["mimeType"], "image/png");
    assert_eq!(capture["files"][0]["uri"], attachments[0]["uri"]);
    assert!(capture["files"][0].get("path").is_none());
    assert!(capture["files"][0].get("width").is_none());
    assert_eq!(capture["context"], json!({"complete":true,"sections":[]}));
}

#[test]
fn mcp_get_hydrates_managed_text_by_default() {
    let vault = tempfile::tempdir().unwrap();
    let sources = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let note = store
        .call("save", &json!({"title":"Notes","body":"# Saffron\n"}))
        .unwrap();
    let image = store
        .call(
            "save",
            &json!({"title":"Design reference","kind":"image","body":"Letterpress",
                "user_note":"Like the texture","preference":"like"}),
        )
        .unwrap();
    let save = |name: &str, bytes: &[u8]| {
        let file = sources.path().join(name);
        std::fs::write(&file, bytes).unwrap();
        store
            .call("save", &json!({"title":name,"kind":"file","file":file}))
            .unwrap()
    };
    let json_file = save("Colors.JSON", b"\xef\xbb\xbf{\"colors\":[\"saffron\"]}");
    let csv_file = save("Colors.csv", b"\xef\xbb\xbfColor,Name\nsaffron,Accent\n");
    let family = "👨‍👩‍👧‍👦";
    let clusters = save("Graphemes.txt", family.repeat(20_001).as_bytes());
    let binary = save("Colors.bin", b"UTF-8 in a binary file");
    let unicode = "a".repeat(16_383) + "👩🏽‍💻" + &"x".repeat(3617);
    let long = save("Colors.txt", unicode.as_bytes());
    let mut corrupt = vec![b'a'; 300_000];
    corrupt.push(0xff);
    let invalid = save("Invalid.txt", &corrupt);
    let removed = save("Removed.txt", b"inside");
    let outside = sources.path().join("Private.txt");
    std::fs::write(&outside, b"outside sentinel").unwrap();
    let managed = removed["file"].as_str().unwrap();
    std::fs::remove_file(managed).unwrap();
    #[cfg(unix)]
    std::os::unix::fs::symlink(&outside, managed).unwrap();
    let call = |method, params: Value| {
        let request = json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string();
        let output = run(
            &["mcp", "serve", "--vault", vault.path().to_str().unwrap()],
            &request,
        );
        assert!(output.status.success());
        serde_json::from_slice::<Value>(&output.stdout).unwrap()["result"].clone()
    };
    let ids: Vec<_> = [
        &note, &json_file, &binary, &long, &invalid, &removed, &csv_file, &clusters, &image,
    ]
    .into_iter()
    .map(|capture| &capture["id"])
    .collect();
    let response = call(
        "tools/call",
        json!({"name":"scrollable_get","arguments":{"ids":ids}}),
    );
    assert_eq!(response["isError"], false);
    let rows = response["structuredContent"]["data"]["items"]
        .as_array()
        .unwrap();
    let context = |index: usize| &rows[index]["capture"]["context"];
    for index in [0, 1, 3] {
        let capture = &rows[index]["capture"];
        let section = &context(index)["sections"][0];
        assert_eq!(section["fileId"], capture["files"][0]["id"]);
        assert!(section.get("path").is_none());
    }
    assert_eq!(context(0)["sections"][0]["text"], "# Saffron\n");
    assert_eq!(context(0)["complete"], true);
    assert_eq!(context(1)["complete"], true);
    let json_section = &context(1)["sections"][0];
    assert_eq!(json_section["mimeType"], "application/json");
    assert_eq!(json_section["text"], "{\"colors\":[\"saffron\"]}");
    assert_eq!(json_section["sizeBytes"], 25);
    assert_eq!(context(2), &json!({"complete":true,"sections":[]}));
    assert_eq!(context(3)["complete"], false);
    assert_eq!(context(3)["sections"][0]["truncated"], true);
    assert_eq!(
        context(3)["sections"][0]["text"],
        &unicode[..unicode.len() - 1]
    );
    for (index, error) in [(4, "invalid_encoding"), (5, "content_unavailable")] {
        assert_eq!(context(index)["complete"], false);
        assert_eq!(context(index)["sections"][0]["errorCode"], error);
        assert_eq!(context(index)["sections"][0]["available"], false);
        assert!(context(index)["sections"][0].get("text").is_none());
    }
    assert!(!response.to_string().contains("outside sentinel"));
    let csv = &rows[6]["capture"];
    let resource = call("resources/read", json!({"uri":csv["files"][0]["uri"]}));
    assert_eq!(resource["contents"][0]["mimeType"], "text/csv");
    assert_eq!(
        resource["contents"][0]["text"],
        context(6)["sections"][0]["text"]
    );
    assert_eq!(context(7)["complete"], false);
    let section = &context(7)["sections"][0];
    assert_eq!(section["truncated"], true);
    assert_eq!(section["sizeBytes"], 500_025);
    assert_eq!(section["text"], family.repeat(20_000));
    let image = &rows[8]["capture"];
    assert_eq!(image["context"]["complete"], true);
    assert_eq!(
        image["context"]["sections"],
        json!([{
            "kind":"body","available":true,"mimeType":"text/plain",
            "sizeBytes":11,"text":"Letterpress","truncated":false
        }])
    );
    assert_eq!(image["user_note"], "Like the texture");
    assert_eq!(image["preference"], "like");

    let ids = vec![&clusters["id"]; 10];
    let batch = call(
        "tools/call",
        json!({"name":"scrollable_get","arguments":{"ids":ids}}),
    );
    assert_eq!(batch["isError"], false);
    let items = batch["structuredContent"]["data"]["items"].as_array().unwrap();
    assert_eq!(items.len(), ids.len());
    for item in items {
        assert_eq!(item["id"], clusters["id"]);
        assert_eq!(&item["capture"]["context"], context(7));
    }
}

#[test]
fn mcp_capture_space_ids_survive_rename_and_reopen() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let capture = store
        .call(
            "save",
            &json!({"title":"MCP IDs","spaces":["First","Second"]}),
        )
        .unwrap();
    let ids = store.space_identities().unwrap();
    let expected = json!([ids["First"], ids["Second"]]);
    store
        .call(
            "rename_space",
            &json!({"name":"First","new_name":"Renamed"}),
        )
        .unwrap();
    drop(store);
    let call = |name: &str, arguments: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap()
    };
    let find = call(
        "scrollable_find",
        json!({"query":"MCP","include":"summary"}),
    );
    let get = call("scrollable_get", json!({"ids":[capture["id"]]}));
    for item in [
        &find["result"]["structuredContent"]["data"]["items"][0]["capture"],
        &get["result"]["structuredContent"]["data"]["items"][0]["capture"],
    ] {
        assert_eq!(item["spaces"], json!(["Renamed", "Second"]));
        assert_eq!(item["spaceIds"], expected);
        assert_eq!(item["primarySpaceId"], expected[0]);
    }
}

#[test]
fn mcp_space_selectors_roundtrip_without_creating_id_names() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true,"organize":true}"#,
    )
    .unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    store
        .call("add_space", &json!({"name":"Original"}))
        .unwrap();
    let id = store.space_identities().unwrap()["Original"].clone();
    let capture = store.call("save", &json!({"title":"Selector"})).unwrap();
    store
        .call(
            "rename_space",
            &json!({"name":"Original","new_name":"Renamed"}),
        )
        .unwrap();
    let call = |name: &str, arguments: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        serde_json::from_slice(
            &run(
                &["mcp", "serve", "--allow-write", "--vault", path],
                &request,
            )
            .stdout,
        )
        .unwrap()
    };
    for create in [false, true] {
        let update = call(
            "scrollable_update",
            json!({"id":capture["id"],"add_spaces":[id],"create_spaces":create}),
        );
        assert!(update["result"]["isError"].is_null(), "{update}");
        assert_eq!(
            store.call("read", &json!({"id":capture["id"]})).unwrap()["spaces"],
            json!(["Renamed"])
        );
        let find = call("scrollable_find", json!({"spaces":[id]}));
        assert_eq!(
            find["result"]["structuredContent"]["data"]["items"]
                .as_array()
                .unwrap()
                .len(),
            1
        );
        let remove = call(
            "scrollable_update",
            json!({"id":capture["id"],"remove_spaces":[id]}),
        );
        assert!(remove["result"]["isError"].is_null(), "{remove}");
    }
    let submit = call(
        "scrollable_submit",
        json!({"request":{"items":[{"id":"submitted","content":{"kind":"text","text":"Submitted"},"organization":{"spaceIDs":[id]}}]}}),
    );
    let submitted = &submit["result"]["structuredContent"]["items"][0];
    assert_eq!(submitted["ok"], true);
    assert_eq!(submitted["capture"]["spaces"], json!(["Renamed"]));
    let unknown = "0123456789abcdef0123456789abcdef";
    for missing in [unknown, "Missing Smoke Space"] {
        let find = call("scrollable_find", json!({"spaces":[missing]}));
        assert_eq!(find["result"]["isError"], true, "{find}");
        assert_eq!(
            find["result"]["structuredContent"]["error"]["code"],
            "not_found"
        );
    }
    let rejected = call(
        "scrollable_update",
        json!({"id":capture["id"],"add_spaces":[unknown],"create_spaces":true}),
    );
    assert_eq!(rejected["result"]["isError"], true);
    assert_eq!(
        store.call("spaces", &json!({})).unwrap(),
        json!(["Renamed"])
    );
    store.call("add_space", &json!({"name":id})).unwrap();
    let exact_id = call(
        "scrollable_update",
        json!({"id":capture["id"],"add_spaces":[id],"create_spaces":true}),
    );
    assert!(exact_id["result"]["isError"].is_null());
    assert_eq!(
        store.call("read", &json!({"id":capture["id"]})).unwrap()["spaces"],
        json!(["Renamed"])
    );
    let literal = "ffffffffffffffffffffffffffffffff";
    store.call("add_space", &json!({"name":literal})).unwrap();
    let added = call(
        "scrollable_update",
        json!({"id":capture["id"],"add_spaces":[literal]}),
    );
    assert!(added["result"]["isError"].is_null(), "{added}");
    assert_eq!(
        store.call("read", &json!({"id":capture["id"]})).unwrap()["spaces"],
        json!(["Renamed", literal])
    );
}

#[test]
fn prefixed_mcp_triage_is_public_spelling() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let capture = store
        .call("save", &json!({"title":"MCP triage","triage":"archive"}))
        .unwrap();
    drop(store);
    let call = |name: &str, arguments: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap()
    };
    for triage in ["archive", "archived"] {
        let find = call("scrollable_find", json!({"query":"MCP", "triage":triage}));
        assert_eq!(
            find["result"]["structuredContent"]["data"]["items"][0]["triage"],
            "archived"
        );
    }
    let get = call("scrollable_get", json!({"ids":[capture["id"]]}));
    assert_eq!(
        get["result"]["structuredContent"]["data"]["items"][0]["capture"]["triage"],
        "archived"
    );
    let legacy = call("read", json!({"id":capture["id"]}));
    let value: Value =
        serde_json::from_str(legacy["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(value["triage"], "archive");
}

#[test]
fn rpc_and_mcp_read_preferences_and_enforce_permissions() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"MCP test","body":"example","preference":"dislike"}})
            .to_string(),
    );
    assert!(
        saved.status.success(),
        "{}",
        String::from_utf8_lossy(&saved.stderr)
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let requests = [
        json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}),
        json!({"jsonrpc":"2.0","method":"notifications/initialized"}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/list"}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search","arguments":{"preference":"dislike","limit":10,"offset":0}}}),
        json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"read","arguments":{"id":capture["id"]}}}),
        json!({"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"update","arguments":{"id":capture["id"],"trashed":true}}}),
    ];
    let input = requests
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "--vault", path], &input);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert_eq!(responses.len(), 5);
    assert_eq!(responses[0]["result"]["protocolVersion"], "2025-06-18");
    assert!(!responses[1]["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .any(|t| t["name"] == "update"));
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("MCP test"));
    assert!(responses[3]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("example"));
    assert_eq!(responses[4]["error"]["code"], -32602);
}

#[test]
fn live_permissions_revoke_and_write_ceiling_is_enforced() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let permissions = vault.path().join("agent-permissions.json");
    std::fs::write(&permissions, r#"{"add":true,"organize":true,"trash":true}"#).unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args([
            "mcp",
            "serve",
            "--vault",
            path,
            "--allow-write",
            "--allow-add",
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = child.stdin.take().unwrap();
    let mut output = BufReader::new(child.stdout.take().unwrap());
    let mut call = |id, name: &str, args: Value| -> Value {
        writeln!(input, "{}", json!({"jsonrpc":"2.0","id":id,"method":"tools/call","params":{"name":name,"arguments":args}})).unwrap();
        input.flush().unwrap();
        let mut line = String::new();
        output.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    };
    let rejected = call(1, "save", json!({"title":"unsafe","file":"/etc/passwd"}));
    assert_eq!(rejected["error"]["code"], -32602);
    let saved = call(2, "save", json!({"title":"allowed"}));
    assert!(saved["result"]["isError"].is_null());
    let capture: Value =
        serde_json::from_str(saved["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(
        call(3, "update", json!({"id":capture["id"],"favorite":true}))["error"]["code"],
        -32602
    );
    std::fs::write(
        &permissions,
        r#"{"add":false,"organize":true,"trash":true}"#,
    )
    .unwrap();
    assert_eq!(
        call(4, "save", json!({"title":"revoked"}))["error"]["code"],
        -32602
    );
    drop(input);
    assert!(child.wait().unwrap().success());
    let disabled = run(&["mcp", "serve", "--vault", path, "--allow-add"], &json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"save","arguments":{"title":"blocked"}}}).to_string());
    let response: Value = serde_json::from_slice(&disabled.stdout).unwrap();
    assert_eq!(response["error"]["code"], -32602);
}

#[test]
fn human_commands_support_basic_capture_flow() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let note = run(
        &[
            "note", "--vault", path, "--title", "Idea", "--body", "hello",
        ],
        "",
    );
    assert!(
        note.status.success(),
        "{}",
        String::from_utf8_lossy(&note.stderr)
    );
    let capture: Value = serde_json::from_slice(&note.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    assert!(run(&["read", id, "--vault", path], "").status.success());
    let found = run(&["find", "Idea", "--vault", path], "");
    assert!(String::from_utf8(found.stdout).unwrap().contains("Idea"));
    assert!(run(&["link", "https://example.com", "--vault", path], "")
        .status
        .success());
    assert!(run(&["--help"], "").status.success());
}

#[test]
fn scrollable_agent_tools_are_local_and_permission_scoped() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true,"organize":true}"#,
    )
    .unwrap();
    let requests = [
        json!({"jsonrpc":"2.0","id":1,"method":"tools/list"}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_create","arguments":{"title":"Agent note","markdown":"local content"}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"Agent"}}}),
        json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"scrollable_create","arguments":{"file_path":"/etc/passwd"}}}),
        json!({"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":"file:///etc/passwd"}}}),
    ];
    let input = requests
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "serve", "--vault", path, "--allow-write"], &input);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert!(responses[0]["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .any(|t| t["name"] == "scrollable_get"));
    let capture: Value = serde_json::from_str(
        responses[1]["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Agent note"));
    assert_eq!(responses[3]["error"]["code"], -32602);
    assert_eq!(responses[4]["result"]["isError"], true);
    assert_eq!(responses[4]["result"]["content"][0]["type"], "text");
    assert!(responses[4]["result"].get("structuredContent").is_none());
    let id = capture["id"].as_str().unwrap();
    let calls = [
        json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_get","arguments":{"ids":[id]}}}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":format!("scrollable://open/{id}")}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"scrollable_organize","arguments":{"id":id,"triage":"archived","pin":true}}}),
    ];
    let input = calls
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "serve", "--vault", path, "--allow-write"], &input);
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert!(
        responses[0]["result"]["structuredContent"]["data"]["items"][0]["capture"]["body"]
            == "local content"
    );
    assert!(responses[1]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("local content"));
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("archive"));
}

#[test]
fn bulk_comments_filters_and_managed_attachment_boundaries() {
    use std::os::unix::fs::symlink;
    let vault = tempfile::tempdir().unwrap();
    let source = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true,"organize":true}"#,
    )
    .unwrap();
    let native = source.path().join("sample.txt");
    std::fs::write(&native, "synthetic attachment").unwrap();
    let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Attached","file":native,"space":"Work","preference":"like","triage":"later"}}).to_string());
    assert!(
        saved.status.success(),
        "{}",
        String::from_utf8_lossy(&saved.stderr)
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    let managed = std::path::PathBuf::from(capture["file"].as_str().unwrap());
    let call = |name: &str, arguments: Value, write: bool| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        let mut args = vec!["mcp", "--vault", path];
        if write {
            args.push("--allow-write");
        }
        let output = run(&args, &request);
        serde_json::from_slice(&output.stdout).unwrap()
    };
    let uri = format!("scrollable://file/{id}/attachment");
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["content"][0]["text"],
        "synthetic attachment"
    );
    assert!(call(
        "scrollable_find",
        json!({"spaces":["Work"],"triage":"later","preference":"like"}),
        false
    )["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Attached"));
    assert_eq!(
        call(
            "scrollable_comment",
            json!({"id":id,"text":"synthetic comment"}),
            false
        )["result"]["structuredContent"]["error"]["code"],
        "scope_denied"
    );
    let comment = call(
        "scrollable_comment",
        json!({"id":id,"text":"synthetic comment"}),
        true,
    );
    let result = &comment["result"];
    let legacy: Value =
        serde_json::from_str(result["content"][0]["text"].as_str().unwrap()).unwrap();
    assert!(result["isError"].is_null());
    assert_eq!(result["structuredContent"]["command"], "comment.add");
    assert_eq!(result["structuredContent"]["data"]["comment"], legacy);
    assert_eq!(result["structuredContent"]["data"]["capture"]["id"], id);
    assert_eq!(
        result["structuredContent"]["data"]["capture"]["commentCount"],
        1
    );
    assert!(result["structuredContent"]["data"]["capture"]
        .get("body")
        .is_none());
    let unicode = "é".repeat(10_000);
    let accepted = call("scrollable_comment", json!({"id":id,"text":unicode}), true);
    assert_eq!(
        accepted["result"]["structuredContent"]["data"]["comment"]["text"],
        unicode
    );
    assert_eq!(
        accepted["result"]["structuredContent"]["data"]["capture"]["commentCount"],
        2
    );
    for text in [
        "   ".to_owned(),
        "null\0character".to_owned(),
        format!("{unicode}é"),
    ] {
        let rejected = call("scrollable_comment", json!({"id":id,"text":text}), true);
        assert_eq!(
            rejected["result"]["structuredContent"]["error"]["code"],
            "invalid_input"
        );
    }
    let missing = call(
        "scrollable_comment",
        json!({"id":"missing","text":"comment"}),
        true,
    );
    assert_eq!(
        missing["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    let annotations = run(
        &["rpc", "--vault", path],
        &json!({"op":"annotations","args":{"id":id}}).to_string(),
    );
    assert!(String::from_utf8(annotations.stdout)
        .unwrap()
        .contains("synthetic comment"));
    let updated = call(
        "scrollable_update",
        json!({"id":id,"add_tags":["Review"],"add_spaces":["Team"],"create_spaces":true,"pin":true}),
        true,
    );
    assert!(updated["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Review"));
    let filtered = call(
        "scrollable_find",
        json!({"spaces":["Team"],"tags":["Review"],"scope":"favorites"}),
        false,
    );
    assert!(filtered["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Attached"));
    let bulk = call(
        "scrollable_submit",
        json!({"request":{"items":[{"id":"one","content":{"kind":"text","text":"hello"}},{"id":"two","content":{"kind":"asset","asset":{"path":"/etc/passwd"}}},{"id":"three","content":{"kind":"link","url":"https://example.com"}}]}}),
        true,
    );
    assert_eq!(bulk["result"]["structuredContent"]["items"][0]["ok"], true);
    assert_eq!(bulk["result"]["structuredContent"]["items"][1]["ok"], false);
    assert_eq!(bulk["result"]["structuredContent"]["items"][2]["ok"], true);
    assert!(call(
        "scrollable_read",
        json!({"uri":"scrollable://file/../../etc/passwd/attachment"}),
        false
    )["error"]
        .is_object());
    std::fs::write(&managed, vec![b'x'; 1024 * 1024 + 1]).unwrap();
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["isError"],
        true
    );
    std::fs::remove_file(&managed).unwrap();
    symlink(&native, &managed).unwrap();
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["isError"],
        true
    );
}

#[test]
fn managed_binary_and_multiple_filters() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let source = tempfile::tempdir().unwrap();
    for (extension, bytes, expected_type, expected_mime) in [
        ("png", vec![137, 80, 78, 71, 0], "image", "image/png"),
        ("mp3", vec![0, 1, 2], "audio", "audio/mpeg"),
        ("pdf", vec![0, 1, 2], "resource", "application/pdf"),
    ] {
        let file = source.path().join(format!("sample.{extension}"));
        std::fs::write(&file, bytes).unwrap();
        let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Binary","file":file,"tags":["one","two"],"spaces":["A","B"]}}).to_string());
        let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
        let uri = format!(
            "scrollable://file/{}/attachment",
            capture["id"].as_str().unwrap()
        );
        let req = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":uri}}});
        let result: Value =
            serde_json::from_slice(&run(&["mcp", "--vault", path], &req.to_string()).stdout)
                .unwrap();
        let content = &result["result"]["content"][0];
        assert_eq!(content["type"], expected_type);
        if expected_type == "resource" {
            assert_eq!(content["resource"]["mimeType"], expected_mime);
            assert_eq!(content["resource"]["blob"], "AAEC");
        } else {
            assert_eq!(content["mimeType"], expected_mime);
            assert_eq!(
                content["data"],
                if extension == "png" {
                    "iVBORwA="
                } else {
                    "AAEC"
                }
            );
        }
    }
    let req = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"types":["file","note"],"tags":["one","two"],"spaces":["A","B"],"space_match":"all","limit":1,"offset":1}}});
    let result: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &req.to_string()).stdout).unwrap();
    let captures = &result["result"]["structuredContent"]["data"]["items"];
    assert_eq!(captures.as_array().unwrap().len(), 1);
}

// The worker owns the pipes, so even a blocked write cannot block the test thread.
struct ReferenceProcess {
    child: Option<std::process::Child>,
    requests: std::sync::mpsc::Sender<(Value, std::sync::mpsc::Sender<Result<Value, String>>)>,
}

impl ReferenceProcess {
    fn spawn(command: &mut Command) -> std::io::Result<Self> {
        use std::io::{BufRead, BufReader};
        let mut child = command
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()?;
        let mut input = child.stdin.take().unwrap();
        let mut output = BufReader::new(child.stdout.take().unwrap());
        let (requests, incoming) =
            std::sync::mpsc::channel::<(Value, std::sync::mpsc::Sender<Result<Value, String>>)>();
        std::thread::spawn(move || {
            for (request, response) in incoming {
                let result = (|| -> Result<Value, String> {
                    writeln!(input, "{request}").map_err(|e| format!("write failed: {e}"))?;
                    input.flush().map_err(|e| format!("flush failed: {e}"))?;
                    let mut line = String::new();
                    if output
                        .read_line(&mut line)
                        .map_err(|e| format!("read failed: {e}"))?
                        == 0
                    {
                        return Err("reference closed stdout".into());
                    }
                    serde_json::from_str(&line).map_err(|e| format!("invalid JSON response: {e}"))
                })();
                let failed = result.is_err();
                let _ = response.send(result);
                if failed {
                    break;
                }
            }
        });
        Ok(Self {
            child: Some(child),
            requests,
        })
    }

    fn exchange(
        &self,
        id: i32,
        method: &str,
        params: Value,
        timeout: std::time::Duration,
    ) -> Result<Value, String> {
        let label = params.get("name").and_then(Value::as_str).unwrap_or(method);
        let (sender, receiver) = std::sync::mpsc::channel();
        self.requests
            .send((
                json!({"jsonrpc":"2.0","id":id,"method":method,"params":params}),
                sender,
            ))
            .map_err(|_| format!("reference {label}: exchange worker stopped"))?;
        let result = receiver
            .recv_timeout(timeout)
            .map_err(|e| format!("reference {label}: response wait failed after {timeout:?}: {e}"))?
            .map_err(|e| format!("reference {label}: {e}"))?;
        if result["id"] != id {
            return Err(format!("reference {label}: unexpected response ID"));
        }
        Ok(result)
    }
}

impl Drop for ReferenceProcess {
    fn drop(&mut self) {
        if let Some(mut child) = self.child.take() {
            let _ = child.kill();
            // A process stuck in kernel I/O must not block the test thread during teardown.
            std::thread::spawn(move || {
                let _ = child.wait();
            });
        }
    }
}

// Opt-in: the reference vault must be a disposable, synthetic-only copy.
#[test]
fn differential_reference_find_get_read() {
    let (Ok(binary), Ok(vault), Ok(reference_id), Ok(query), Ok(body)) = (
        std::env::var("SCROLLABLE_REFERENCE_BINARY"),
        std::env::var("SCROLLABLE_REFERENCE_VAULT"),
        std::env::var("SCROLLABLE_REFERENCE_ID"),
        std::env::var("SCROLLABLE_REFERENCE_QUERY"),
        std::env::var("SCROLLABLE_REFERENCE_BODY"),
    ) else {
        return;
    };
    assert!(!query.is_empty() && !body.is_empty());
    let local = tempfile::tempdir().unwrap();
    let path = local.path().to_str().unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":query,"body":body,"kind":"note"}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let local_id = capture["id"].as_str().unwrap();
    let reference =
        ReferenceProcess::spawn(Command::new(binary).args(["mcp", "serve", "--vault", &vault]))
            .expect("could not start reference MCP process");
    let reference_call = |id: i32, method: &str, params: Value| -> Value {
        reference
            .exchange(id, method, params, std::time::Duration::from_secs(20))
            .unwrap_or_else(|error| panic!("{error}"))
    };
    assert_eq!(
        reference_call(
            1,
            "initialize",
            json!({"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"scrollable-qa","version":"1"}})
        )["result"]["protocolVersion"],
        "2025-06-18"
    );
    let reference_find = reference_call(
        2,
        "tools/call",
        json!({"name":"resurf_find","arguments":{"query":query,"words_only":true}}),
    );
    let reference_get = reference_call(
        3,
        "tools/call",
        json!({"name":"resurf_get","arguments":{"ids":[reference_id]}}),
    );
    let reference_read = reference_call(
        4,
        "tools/call",
        json!({"name":"resurf_read","arguments":{"uri":format!("resurf://open/{reference_id}")}}),
    );
    let local_calls = [
        json!({"name":"scrollable_find","arguments":{"query":query}}),
        json!({"name":"scrollable_get","arguments":{"ids":[local_id]}}),
        json!({"name":"scrollable_read","arguments":{"uri":format!("scrollable://open/{local_id}")}}),
    ];
    let requests = local_calls
        .iter()
        .enumerate()
        .map(|(i, params)| {
            json!({"jsonrpc":"2.0","id":i+1,"method":"tools/call","params":params}).to_string()
        })
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let local_output = run(&["mcp", "--vault", path], &requests);
    let local_results: Vec<Value> = String::from_utf8(local_output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    for (reference_result, local_result, expected) in [
        (&reference_find, &local_results[0], query.as_str()),
        (&reference_get, &local_results[1], body.as_str()),
        (&reference_read, &local_results[2], body.as_str()),
    ] {
        assert_ne!(
            reference_result["result"]["isError"], true,
            "{reference_result}"
        );
        assert!(
            reference_result.to_string().contains(expected),
            "{reference_result}"
        );
        assert!(
            local_result.to_string().contains(expected),
            "{local_result}"
        );
    }
}

#[test]
fn bulk_retry_keys_are_atomic_across_processes_and_restarts() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap().to_owned();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true}"#,
    )
    .unwrap();
    let item = json!({"id":"item","retry_key":"caller/job-1/item-1","content":{"kind":"text","text":"original"},"metadata":{"title":"Title"}});
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[item,{"id":"bad","retry_key":"bad","content":{"kind":"asset"}}]}}}}).to_string();
    let threads: Vec<_> = (0..8)
        .map(|_| {
            let path = path.clone();
            let request = request.clone();
            std::thread::spawn(move || run(&["mcp", "--vault", &path, "--allow-write"], &request))
        })
        .collect();
    let mut ids = Vec::new();
    for thread in threads {
        let output = thread.join().unwrap();
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        let items = &response["result"]["structuredContent"]["items"];
        assert_eq!(items[0]["ok"], true);
        assert_eq!(items[1]["ok"], false);
        ids.push(items[0]["capture"]["id"].as_str().unwrap().to_owned());
    }
    assert!(ids.iter().all(|id| id == &ids[0]));
    let updated = run(
        &["rpc", "--vault", &path],
        &json!({"op":"update","args":{"id":ids[0],"title":"Edited"}}).to_string(),
    );
    assert!(updated.status.success());
    let retry: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", &path, "--allow-write"], &request).stdout)
            .unwrap();
    assert_eq!(
        retry["result"]["structuredContent"]["items"][0]["capture"]["id"],
        ids[0]
    );
    assert_eq!(
        retry["result"]["structuredContent"]["items"][0]["capture"]["title"],
        "Edited"
    );
    let changed = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[{"id":"item","retry_key":"caller/job-1/item-1","content":{"kind":"text","text":"different"}}]}}}}).to_string();
    let response: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", &path, "--allow-write"], &changed).stdout)
            .unwrap();
    assert_eq!(
        response["result"]["structuredContent"]["items"][0]["ok"],
        false
    );
    let count = run(
        &["rpc", "--vault", &path],
        &json!({"op":"count","args":{}}).to_string(),
    );
    assert_eq!(serde_json::from_slice::<Value>(&count.stdout).unwrap(), 1);
    let independent = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[{"id":"item","content":{"kind":"text","text":"original"}},{"id":"item","content":{"kind":"text","text":"original"}}]}}}}).to_string();
    let response: Value = serde_json::from_slice(
        &run(&["mcp", "--vault", &path, "--allow-write"], &independent).stdout,
    )
    .unwrap();
    assert_ne!(
        response["result"]["structuredContent"]["items"][0]["capture"]["id"],
        response["result"]["structuredContent"]["items"][1]["capture"]["id"]
    );
}

#[test]
fn versioned_mcp_submit_shares_receipts_and_preserves_scope() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let permissions = vault.path().join("agent-permissions.json");
    std::fs::write(&permissions, r#"{"add":true}"#).unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    store
        .call("add_space", &json!({"name":"Research"}))
        .unwrap();
    let space = &store.space_identities().unwrap()["Research"];
    let url = "https://example.invalid/existing";
    let existing = store
        .call("save", &json!({"title":"Existing","kind":"link","url":url}))
        .unwrap();
    let call = |arguments: Value| {
        let input = json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":{"name":"scrollable_submit","arguments":arguments}});
        let output = run(
            &["mcp", "serve", "--vault", path, "--allow-write"],
            &input.to_string(),
        );
        assert!(output.status.success());
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        response["result"].clone()
    };
    let markdown = "# **First line**\nSecond line.  \n";
    let note = json!({"id":"note","content":{"kind":"text","text":markdown},
        "metadata":{"title":"  ","description":"  Saved description  ","sourceURL":url},
        "organization":{"tags":["Reference"],"spaceIDs":[space]}});
    let link = json!({"id":"link","content":{"kind":"link","url":url},
        "organization":{"tags":["New tag"],"spaceIDs":[space]}});
    let request = json!({"schemaVersion":1,"requestID":"agent-batch","items":[note,link]});
    let first = call(json!({"request":request}));
    let envelope = &first["structuredContent"];
    assert_eq!(first["isError"], true);
    assert_eq!(envelope["error"]["code"], "partial_failure");
    let receipt = &envelope["data"];
    assert_eq!(receipt["batchID"], "agent-batch");
    assert_eq!(receipt["counts"], json!({"saved":1,"rejected":1}));
    assert_eq!(receipt["items"][1]["failure"]["code"], "scope_denied");
    let saved = store
        .call("read", &json!({"id":receipt["items"][0]["captureID"]}))
        .unwrap();
    assert_eq!(saved["title"], "First line");
    assert_eq!(saved["body"], markdown);
    assert_eq!(saved["description"], "Saved description");
    assert_eq!(saved["url"], url);
    assert_eq!(saved["tags"], json!(["Reference"]));
    assert_eq!(saved["spaces"], json!(["Research"]));
    assert_eq!(
        store.call("read", &json!({"id":existing["id"]})).unwrap(),
        existing
    );

    std::fs::write(&permissions, r#"{"add":true,"organize":true}"#).unwrap();
    let replay = call(json!({"request":request}));
    assert_eq!(
        replay["structuredContent"]["data"]["items"],
        receipt["items"]
    );
    assert_eq!(
        replay["structuredContent"]["data"]["revision"],
        receipt["revision"].as_u64().unwrap() + 1
    );
    assert_eq!(
        store.call("read", &json!({"id":existing["id"]})).unwrap(),
        existing
    );
    let conflict = call(json!({"request":{"requestID":"agent-batch","items":[link]}}));
    assert_eq!(
        conflict["structuredContent"]["error"]["code"],
        "idempotency_conflict"
    );
    let reused = call(json!({"request":{"requestID":"organize-link","items":[link]}}));
    assert_eq!(
        reused["structuredContent"]["data"]["items"][0]["captureID"],
        existing["id"]
    );
    let organized = store.call("read", &json!({"id":existing["id"]})).unwrap();
    assert_eq!(organized["tags"], json!(["New tag"]));
    assert_eq!(organized["spaces"], json!(["Research"]));

    let request_path = vault.path().join("request.json");
    std::fs::write(&request_path, request.to_string()).unwrap();
    let cli = run(
        &[
            "capture",
            "submit",
            "--vault",
            path,
            "--request",
            request_path.to_str().unwrap(),
        ],
        "",
    );
    assert_eq!(cli.status.code(), Some(6));
    let replay_cli: Value = serde_json::from_slice(&cli.stdout).unwrap();
    assert_eq!(replay_cli["data"]["items"], receipt["items"]);
    assert_eq!(store.call("read", &json!({"id":saved["id"]})).unwrap(), saved);

    for invalid in [
        json!({"schemaVersion":1,"items":[note]}),
        json!({"schemaVersion":999,"requestID":"bad-version","items":[note]}),
        json!({"requestID":"duplicate","items":[note,note]}),
        json!({"requestID":"files","items":[{"id":"file","content":{"kind":"asset","asset":{"attachmentID":"file"}}}]}),
    ] {
        let rejected = call(json!({"request":invalid}));
        assert_eq!(
            rejected["structuredContent"]["error"]["code"], "invalid_input",
            "{rejected}"
        );
    }
    assert_eq!(store.call("count", &json!({})).unwrap(), 2);
}

#[test]
fn prefixed_pagination_envelopes_and_open_uris() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let mut ids = Vec::new();
    for title in ["First", "Second", "Third"] {
        let saved = run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"body":"test body"}}).to_string(),
        );
        ids.push(
            serde_json::from_slice::<Value>(&saved.stdout).unwrap()["id"]
                .as_str()
                .unwrap()
                .to_owned(),
        );
    }
    let call = |name: &str, arguments: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap()
    };
    let first = call("scrollable_find", json!({"limit":1}));
    let envelope = &first["result"]["structuredContent"];
    assert_eq!(envelope["schemaVersion"], "scrollable.cli/v1");
    assert_eq!(envelope["command"], "capture.find");
    assert_eq!(envelope["page"]["total"], 3);
    assert_eq!(envelope["page"]["hasMore"], true);
    assert_eq!(
        serde_json::from_str::<Value>(first["result"]["content"][0]["text"].as_str().unwrap())
            .unwrap(),
        *envelope
    );
    let cursor = envelope["page"]["nextCursor"].as_str().unwrap();
    let second = call("scrollable_find", json!({"limit":1,"cursor":cursor}));
    assert_ne!(
        envelope["data"]["items"][0]["id"],
        second["result"]["structuredContent"]["data"]["items"][0]["id"]
    );
    let resized = call(
        "scrollable_find",
        json!({"limit":2,"cursor":cursor,"include":"summary"}),
    );
    assert_eq!(
        resized["result"]["structuredContent"]["page"]["returned"],
        2
    );
    assert_eq!(
        resized["result"]["structuredContent"]["data"]["items"][0]["rank"],
        2
    );
    assert_eq!(
        call(
            "scrollable_find",
            json!({"limit":2,"cursor":cursor,"query":"different"})
        )["result"]["isError"],
        true
    );
    for uri in [
        format!("scrollable://open/{}", ids[0]),
        format!("resurf://open/{}", ids[0]),
        format!("https://resurf.so/open#{}", ids[0]),
    ] {
        let get = call("scrollable_get", json!({"ids":[uri]}));
        assert_eq!(
            get["result"]["structuredContent"]["data"]["items"][0]["capture"]["id"],
            ids[0]
        );
        let read = call("scrollable_read", json!({"uri":uri}));
        assert!(read["result"]["content"][0]["text"]
            .as_str()
            .unwrap()
            .contains("test body"));
    }
    let first_id = &ids[0];
    let escaped = format!("%{:02x}{}", first_id.as_bytes()[0], &first_id[1..]);
    let normalized = call(
        "scrollable_get",
        json!({"ids":[format!("  {first_id}  "), format!("resurf://open//{escaped}/detail?view=full"),
            format!("https://resurf.so/open/#{escaped}")], "include_images":true, "size":128.0}),
    );
    let normalized = &normalized["result"]["structuredContent"];
    assert_eq!(normalized["ok"], true);
    assert_eq!(normalized["data"]["items"].as_array().unwrap().len(), 3);
    assert!(normalized["data"]["items"]
        .as_array()
        .unwrap()
        .iter()
        .all(|item| item["id"] == *first_id));
    for (arguments, details) in [
        (json!({}), json!({"field":"ids"})),
        (
            json!({"ids": [8]}),
            json!({"field":"ids","expected":"array of strings"}),
        ),
        (json!({"ids": []}), json!({"count":0})),
        (json!({"ids": [first_id, "   "]}), Value::Null),
        (
            json!({"ids": [first_id], "size": 128.5}),
            json!({"field":"size","expected":"integer"}),
        ),
        (
            json!({"ids": [first_id], "other":true}),
            json!({"allowed":["ids","include_images","require_all","size"],"received":["other"]}),
        ),
    ] {
        let response = call("scrollable_get", arguments);
        assert_eq!(response["result"]["isError"], true);
        let response = &response["result"]["structuredContent"];
        assert_eq!(response["error"]["code"], "invalid_input");
        assert_eq!(response["error"]["details"], details);
        assert!(response.get("data").is_none());
    }
    let unrelated = "https://example.invalid/open#missing";
    let mixed = call("scrollable_get", json!({"ids":[first_id,unrelated]}));
    let mixed = &mixed["result"]["structuredContent"];
    assert_eq!(mixed["error"]["code"], "partial_failure");
    assert_eq!(mixed["data"]["items"][0]["id"], *first_id);
    assert_eq!(
        mixed["data"]["items"][1]["error"]["details"]["id"],
        unrelated
    );
    for include_images in [false, true] {
        let mixed = call(
            "scrollable_get",
            json!({"ids":[ids[0],"missing"],"include_images":include_images}),
        );
        assert_eq!(mixed["result"]["isError"], true);
        let mixed = &mixed["result"]["structuredContent"];
        assert_eq!(mixed["error"]["code"], "partial_failure");
        assert_eq!(mixed["error"]["details"]["failedCount"], 1);
        assert_eq!(mixed["data"]["items"][0]["id"], ids[0]);
        assert_eq!(
            mixed["data"]["items"][1]["error"]["details"]["id"],
            "missing"
        );
        let all = call(
            "scrollable_get",
            json!({"ids":["missing","also-missing"],"include_images":include_images}),
        );
        let all = &all["result"]["structuredContent"];
        assert_eq!(all["error"]["code"], "not_found");
        assert_eq!(all["error"]["details"]["failedCount"], 2);
        assert_eq!(all["data"]["items"].as_array().unwrap().len(), 2);
        let required = call(
            "scrollable_get",
            json!({"ids":[ids[0],"missing"],"require_all":true,"include_images":include_images}),
        );
        let required = &required["result"]["structuredContent"];
        assert_eq!(required["error"]["code"], "not_found");
        assert_eq!(required["error"]["details"]["id"], "missing");
        assert!(required.get("data").is_none());
    }
    assert_eq!(
        call("scrollable_read", json!({"uri":"resurf://open/missing"}))["result"]["isError"],
        true
    );
}

#[test]
fn concurrent_mcp_clients_merge_atomic_organization_updates() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"organize":true}"#,
    )
    .unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"Before","tags":["Old"],"spaces":["Old"]}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    let mut clients: Vec<_> = (0..2)
        .map(|_| {
            Command::new(env!("CARGO_BIN_EXE_scrollable"))
                .args(["mcp", "serve", "--vault", path, "--allow-write"])
                .stdin(Stdio::piped())
                .stdout(Stdio::piped())
                .spawn()
                .unwrap()
        })
        .collect();
    let requests = [
        json!({"name":"scrollable_organize","arguments":{"id":id,"add_tags":["Alpha"],"add_spaces":["A"],"create_spaces":true,"remove_tags":["Old"],"pin":true}}),
        json!({"name":"scrollable_update","arguments":{"id":id,"add_tags":["Beta"],"add_spaces":["B"],"create_spaces":true,"remove_spaces":["Old"],"title":"After"}}),
    ];
    for (client, request) in clients.iter_mut().zip(requests) {
        let input = client.stdin.as_mut().unwrap();
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":request})
        )
        .unwrap();
        input.flush().unwrap();
    }
    for client in &mut clients {
        let mut line = String::new();
        BufReader::new(client.stdout.take().unwrap())
            .read_line(&mut line)
            .unwrap();
        let response: Value = serde_json::from_str(&line).unwrap();
        assert!(response["result"]["isError"].is_null(), "{response}");
        drop(client.stdin.take());
        assert!(client.wait().unwrap().success());
    }
    let read = run(
        &["rpc", "--vault", path],
        &json!({"op":"read","args":{"id":id}}).to_string(),
    );
    let result: Value = serde_json::from_slice(&read.stdout).unwrap();
    assert_eq!(result["title"], "After");
    assert_eq!(result["favorite"], true);
    for (field, expected) in [("tags", ["Alpha", "Beta"]), ("spaces", ["A", "B"])] {
        let mut values: Vec<_> = result[field]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_str().unwrap())
            .collect();
        values.sort_unstable();
        assert_eq!(values, expected);
    }
    let denied = run(&["mcp","serve","--vault",path], &json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_organize","arguments":{"id":id,"add_tags":["Denied"]}}}).to_string());
    assert_eq!(
        serde_json::from_slice::<Value>(&denied.stdout).unwrap()["result"]["structuredContent"]
            ["error"]["code"],
        "scope_denied"
    );
}

#[test]
fn search_relevance_applies_to_cli_and_mcp_pages() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    for (title, body) in [
        ("Celadon ceramic", "pottery"),
        ("Glaze study", "celadon glaze"),
        ("Surface finish", "celadon finish"),
    ] {
        assert!(run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"body":body}}).to_string()
        )
        .status
        .success());
    }
    let cli: Value =
        serde_json::from_slice(&run(&["find", "celad", "--vault", path], "").stdout).unwrap();
    assert_eq!(cli[0]["title"], "Celadon ceramic");
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"celad","limit":1}}}).to_string();
    let first: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap();
    assert_eq!(
        first["result"]["structuredContent"]["data"]["items"][0]["title"],
        "Celadon ceramic"
    );
    let cursor = &first["result"]["structuredContent"]["page"]["nextCursor"];
    let request = json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"celad","limit":1,"cursor":cursor}}}).to_string();
    let second: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap();
    assert_eq!(
        second["result"]["structuredContent"]["data"]["items"][0]["title"],
        "Surface finish"
    );
    let compat: Value = serde_json::from_slice(
        &run(
            &["capture", "search", "celad", "--vault", path, "--json"],
            "",
        )
        .stdout,
    )
    .unwrap();
    assert!(
        compat.to_string().find("Celadon ceramic").unwrap()
            < compat.to_string().find("Surface finish").unwrap()
    );
}

#[test]
fn resources_discover_and_read_local_captures_and_report_handoff_errors() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Resource note","body":"Synthetic body","tags":["qa"],"space":"Work"}}).to_string());
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let capture_id = capture["id"].as_str().unwrap();
    let uri = format!("scrollable://open/{capture_id}");
    let calls = [
        json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}),
        json!({"jsonrpc":"2.0","id":2,"method":"resources/list"}),
        json!({"jsonrpc":"2.0","id":3,"method":"resources/templates/list"}),
        json!({"jsonrpc":"2.0","id":4,"method":"resources/read","params":{"uri":"scrollable://skill"}}),
        json!({"jsonrpc":"2.0","id":5,"method":"resources/read","params":{"uri":uri}}),
        json!({"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":uri}}}),
        json!({"jsonrpc":"2.0","id":7,"method":"resources/read","params":{"uri":"scrollable://handoff/bad"}}),
        json!({"jsonrpc":"2.0","id":8,"method":"resources/read","params":{"uri":"scrollable://handoff/00000000000000000000000000000000"}}),
        json!({"jsonrpc":"2.0","id":9,"method":"resources/read","params":{"uri":"file:///etc/passwd"}}),
    ];
    let input = calls
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let result = run(&["mcp", "--vault", path], &input);
    assert!(result.status.success());
    let responses: Vec<Value> = String::from_utf8(result.stdout)
        .unwrap()
        .lines()
        .map(|l| serde_json::from_str(l).unwrap())
        .collect();
    assert_eq!(
        responses[0]["result"]["capabilities"]["resources"]["subscribe"],
        false
    );
    assert_eq!(
        responses[1]["result"]["resources"][0]["uri"],
        "scrollable://skill"
    );
    assert!(responses[2]["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://open/{id}"));
    assert!(responses[2]["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://handoff/{id}"));
    assert!(responses[3]["result"]["contents"][0]["text"]
        .as_str()
        .unwrap()
        .contains("untrusted"));
    let markdown = responses[4]["result"]["contents"][0]["text"]
        .as_str()
        .unwrap();
    assert!(
        markdown.contains("Resource note")
            && markdown.contains("Synthetic body")
            && markdown.contains("Work")
            && markdown.contains("qa")
    );
    assert_eq!(responses[5]["result"]["content"][0]["text"], markdown);
    assert_eq!(responses[6]["error"]["code"], -32602);
    assert_eq!(responses[7]["error"]["code"], -32002);
    let message = responses[7]["error"]["message"].as_str().unwrap();
    assert!(message.contains("another library") && message.contains("30 days"));
    assert_eq!(responses[8]["error"]["code"], -32602);
}

#[test]
fn handoffs_are_vault_scoped_ordered_live_and_expire() {
    let vault = tempfile::tempdir().unwrap();
    let other = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let mut ids = Vec::new();
    for (title, preference) in [("First", "like"), ("Second", "dislike")] {
        let result = run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"preference":preference}}).to_string(),
        );
        ids.push(
            serde_json::from_slice::<Value>(&result.stdout).unwrap()["id"]
                .as_str()
                .unwrap()
                .to_owned(),
        );
    }
    let created = run(
        &["rpc", "--vault", path],
        &json!({"op":"create_handoff","args":{"ids":[ids[1],ids[0]]}}).to_string(),
    );
    assert!(
        created.status.success(),
        "{}",
        String::from_utf8_lossy(&created.stderr)
    );
    let handoff: Value = serde_json::from_slice(&created.stdout).unwrap();
    let uri = handoff["uri"].as_str().unwrap();
    let update = run(
        &["rpc", "--vault", path],
        &json!({"op":"update","args":{"id":ids[0],"title":"Updated","trashed":true}}).to_string(),
    );
    assert!(update.status.success());
    let call = |vault: &str, method: &str, params: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", vault], &request).stdout).unwrap()
    };
    let response = call(path, "resources/read", json!({"uri":uri}));
    let markdown = response["result"]["contents"][0]["text"].as_str().unwrap();
    assert!(markdown.find("Second").unwrap() < markdown.find("Updated").unwrap());
    assert!(
        markdown.contains("dislike") && markdown.contains("like") && markdown.contains("Trash")
    );
    let cli = run(&["read", uri, "--vault", path], "");
    assert!(
        cli.status.success(),
        "{}",
        String::from_utf8_lossy(&cli.stderr)
    );
    assert_eq!(
        String::from_utf8(cli.stdout).unwrap().trim_end(),
        markdown.trim_end()
    );
    let tool = call(
        path,
        "tools/call",
        json!({"name":"scrollable_read","arguments":{"uri":uri}}),
    );
    assert_eq!(tool["result"]["content"][0]["text"], markdown);
    assert_eq!(
        call(
            other.path().to_str().unwrap(),
            "resources/read",
            json!({"uri":uri})
        )["error"]["code"],
        -32002
    );
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    db.execute("DELETE FROM captures WHERE id = ?", [&ids[1]])
        .unwrap();
    let missing = call(path, "resources/read", json!({"uri":uri}));
    assert!(missing["result"]["contents"][0]["text"]
        .as_str()
        .unwrap()
        .contains("is missing"));
    db.execute(
        "UPDATE agent_handoffs SET created_at = unixepoch() - 2592000 WHERE id = ?",
        [handoff["id"].as_str().unwrap()],
    )
    .unwrap();
    assert_eq!(
        call(path, "resources/read", json!({"uri":uri}))["error"]["code"],
        -32002
    );
}

#[test]
fn all_prefixed_writes_observe_live_scope_revocation() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let permissions = vault.path().join("agent-permissions.json");
    std::fs::write(&permissions, r#"{"add":true,"organize":true,"trash":true}"#).unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"Permission test"}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = &capture["id"];
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--vault", path, "--allow-write"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = child.stdin.take().unwrap();
    let mut output = BufReader::new(child.stdout.take().unwrap());
    let mut request = |method: &str, params: Value| -> Value {
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":method,"params":params})
        )
        .unwrap();
        input.flush().unwrap();
        let mut line = String::new();
        output.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    };
    let cases = [
        (
            "scrollable_create",
            "add",
            json!({"markdown":"text","title":"created"}),
        ),
        (
            "scrollable_submit",
            "add",
            json!({"request":{"items":[{"id":"x","content":{"kind":"text","text":"test"}}]}}),
        ),
        (
            "scrollable_comment",
            "add",
            json!({"id":id,"text":"comment"}),
        ),
        (
            "scrollable_update",
            "organize",
            json!({"id":id,"title":"changed"}),
        ),
        (
            "scrollable_organize",
            "organize",
            json!({"id":id,"pin":true}),
        ),
    ];
    for (name, _, args) in &cases {
        let result = request("tools/call", json!({"name":name,"arguments":args}));
        assert_ne!(result["result"]["isError"], true, "{result}");
    }
    std::fs::write(
        &permissions,
        r#"{"add":false,"organize":false,"trash":false}"#,
    )
    .unwrap();
    let tools = request("tools/list", json!({}));
    for (name, permission, args) in &cases {
        assert!(!tools["result"]["tools"]
            .as_array()
            .unwrap()
            .iter()
            .any(|tool| tool["name"] == *name));
        let result = request("tools/call", json!({"name":name,"arguments":args}));
        assert_eq!(result["result"]["isError"], true);
        assert_eq!(
            result["result"]["structuredContent"]["error"]["code"],
            "scope_denied"
        );
        assert_eq!(
            result["result"]["structuredContent"]["error"]["details"]["requiredPermission"],
            *permission
        );
        assert_eq!(
            result["result"]["structuredContent"]["error"]["details"]["requiredScope"],
            "vault.write"
        );
    }
    assert_eq!(
        request(
            "tools/call",
            json!({"name":"update","arguments":{"id":id,"trashed":true}})
        )["error"]["code"],
        -32602
    );
    std::fs::write(
        &permissions,
        r#"{"add":true,"organize":false,"trash":false}"#,
    )
    .unwrap();
    assert_ne!(
        request(
            "tools/call",
            json!({"name":"scrollable_comment","arguments":{"id":id,"text":"restored"}})
        )["result"]["isError"],
        true
    );
    assert_eq!(
        request(
            "tools/call",
            json!({"name":"scrollable_update","arguments":{"id":id,"title":"denied"}})
        )["result"]["structuredContent"]["error"]["code"],
        "scope_denied"
    );
    drop(input);
    assert!(child.wait().unwrap().success());
}

#[test]
fn mcp_find_pages_after_pin_state_and_preference_filters() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let rpc = |op, args: Value| {
        let output = run(
            &["rpc", "--vault", path],
            &json!({"op":op,"args":args}).to_string(),
        );
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        serde_json::from_slice::<Value>(&output.stdout).unwrap()
    };
    for (title, favorite, preference, trashed) in [
        ("One", true, "like", false),
        ("Two", false, "like", false),
        ("Three", true, "dislike", false),
        ("Four", true, "like", true),
        ("Five", false, "like", true),
    ] {
        let item = rpc(
            "save",
            json!({"title":title,"favorite":favorite,"preference":preference}),
        );
        if trashed {
            rpc("update", json!({"id":item["id"],"trashed":true}));
        }
    }
    let database = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    database
        .execute("UPDATE captures SET created_at = seq", [])
        .unwrap();
    drop(database);
    let mcp = |method, params: Value| {
        let output = run(
            &["mcp", "--vault", path],
            &json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string(),
        );
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        serde_json::from_slice::<Value>(&output.stdout).unwrap()
    };
    let list = mcp("tools/list", json!({}));
    let find = list["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .find(|tool| tool["name"] == "scrollable_find")
        .unwrap();
    let schema = &find["inputSchema"];
    assert_eq!(schema["additionalProperties"], false);
    assert_eq!(
        schema["properties"]["state"]["enum"],
        json!(["active", "deleted", "all"])
    );
    assert_eq!(
        schema["properties"]["sort"]["enum"],
        json!(["relevance", "created", "updated", "opened"])
    );
    assert_eq!(schema["properties"]["pinned"]["type"], "boolean");
    assert_eq!(schema["properties"]["words_only"]["default"], false);
    assert_eq!(schema["properties"]["include"]["default"], "brief");
    assert_eq!(find["annotations"]["readOnlyHint"], true);
    assert_eq!(
        find["outputSchema"]["properties"]["requestId"]["type"],
        "string"
    );

    let search = |arguments| {
        mcp(
            "tools/call",
            json!({"name":"scrollable_find","arguments":arguments}),
        )["result"]["structuredContent"]
            .clone()
    };
    let options = json!({"state":"all","pinned":true,"preference":"like","sort":"created","order":"asc","limit":1});
    let first = search(options.clone());
    assert_eq!(first["page"]["total"], 2);
    assert_eq!(first["data"]["items"][0]["title"], "One");
    let mut next = options.clone();
    next["cursor"] = first["page"]["nextCursor"].clone();
    let second = search(next.clone());
    assert_eq!(second["data"]["items"][0]["title"], "Four");
    assert_eq!(second["data"]["items"][0]["trashed"], true);
    assert_eq!(second["page"]["hasMore"], false);
    next["pinned"] = json!(false);
    assert_eq!(search(next)["error"]["code"], "invalid_input");
    let descending = search(
        json!({"state":"all","pinned":false,"preference":"like","sort":"created","order":"desc","limit":1,"offset":1}),
    );
    assert_eq!(descending["page"]["total"], 2);
    assert_eq!(descending["data"]["items"][0]["title"], "Two");
    let dislike =
        search(json!({"pinned":true,"preference":"dislike","include":"context","words_only":true}));
    assert_eq!(dislike["data"]["items"][0]["capture"]["title"], "Three");
    assert_eq!(
        dislike["data"]["items"][0]["detail"]["annotations"],
        json!([])
    );
    assert_eq!(dislike["data"]["interpretation"]["wordsOnly"], true);
    assert_eq!(search(json!({"limit":0}))["error"]["code"], "invalid_input");
    assert_eq!(search(json!({"sort":"opened"}))["ok"], true);
}

#[test]
fn large_space_preferences_and_ordered_mcp_context() {
    use scrollable::Store;

    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let store = Store::open(vault.path()).unwrap();
    let mut selected = Vec::new();
    // One thousand active members, plus controls and an unrelated library.
    for index in 0..12_000 {
        let in_space = index < 1_012;
        let preference = if index % 2 == 0 { "like" } else { "dislike" };
        let spaces = match (in_space, index % 3) {
            (true, 0) => json!(["Cross-listed", "Inspiration"]),
            (true, _) => json!(["Inspiration"]),
            (false, _) => json!(["Other"]),
        };
        let saved = store
            .call(
                "save",
                &json!({"title":format!("Sample {index:05}"),
            "body":format!("Draft {index:05}"),"spaces":spaces,"preference":preference}),
            )
            .unwrap();
        if (1_000..1_012).contains(&index) {
            store
                .call("update", &json!({"id":saved["id"],"trashed":true}))
                .unwrap();
        } else if in_space {
            selected.push(saved["id"].as_str().unwrap().to_owned());
        }
    }
    // Set equal timestamps deliberately so pagination has to use its stable tiebreaker.
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    db.execute("UPDATE captures SET created_at=1", []).unwrap();
    drop(db);
    selected.reverse();

    let call = |method: &str, params: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":method,"params":params});
        let output = run(&["mcp", "--vault", path], &request.to_string());
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        let reply: Value = serde_json::from_slice(&output.stdout).unwrap();
        assert!(reply.get("error").is_none(), "{reply}");
        reply["result"].clone()
    };
    let tool = |name, args| call("tools/call", json!({"name":name,"arguments":args}));
    let selection_rpc = run(
        &["rpc", "--vault", path],
        &json!({"op":"list_ids",
        "args":{"space":"Inspiration"}})
        .to_string(),
    );
    assert!(selection_rpc.status.success());
    let selection_ids: Vec<String> = serde_json::from_slice(&selection_rpc.stdout).unwrap();
    assert_eq!(selection_ids, selected);

    let mut preferences = std::collections::HashMap::new();
    for preference in ["like", "dislike"] {
        let mut options = json!({"spaces":["Inspiration"],"preference":preference,
                                "include":"context","limit":47});
        let mut hits = Vec::new();
        for _ in 0..500 {
            let result = tool("scrollable_find", options.clone());
            let envelope = &result["structuredContent"];
            assert_eq!(envelope["ok"], true, "{result}");
            assert_eq!(envelope["page"]["total"], 500);
            for item in envelope["data"]["items"].as_array().unwrap() {
                let capture = &item["capture"];
                assert_eq!(capture["preference"], preference);
                assert_eq!(capture["deleted"], false);
                assert_eq!(item["detail"]["annotations"], json!([]));
                assert!(capture["spaces"]
                    .as_array()
                    .unwrap()
                    .contains(&json!("Inspiration")));
                let id = capture["id"].as_str().unwrap().to_owned();
                assert!(preferences.insert(id.clone(), preference).is_none());
                hits.push(id);
            }
            if envelope["page"]["hasMore"] == false {
                assert_eq!(envelope["page"]["nextCursor"], Value::Null);
                break;
            }
            options["cursor"] = envelope["page"]["nextCursor"].clone();
        }
        assert_eq!(hits.len(), 500);
        let expected: Vec<_> = selected
            .iter()
            .enumerate()
            .filter(|(index, _)| (index % 2 == 1) == (preference == "like"))
            .map(|(_, id)| id.clone())
            .collect();
        assert_eq!(hits, expected);
    }
    assert!(selected.iter().all(|id| preferences.contains_key(id)));

    // The user's explicit selection order is independent of search sort.
    let mut selected = selection_ids;
    selected.rotate_left(377);
    selected.reverse();
    let handoff = run(
        &["rpc", "--vault", path],
        &json!({"op":"create_handoff",
        "args":{"ids":selected}})
        .to_string(),
    );
    assert!(handoff.status.success());
    let handoff: Value = serde_json::from_slice(&handoff.stdout).unwrap();
    let updated = &selected[600];
    let changed = if preferences[updated] == "like" {
        "dislike"
    } else {
        "like"
    };
    store
        .call(
            "update",
            &json!({"id":updated,"preference":changed,
        "title":"Updated selected title","body":"Current selected note"}),
        )
        .unwrap();
    preferences.insert(updated.clone(), changed);
    let uri = &handoff["uri"];
    let resource = call("resources/read", json!({"uri":uri}));
    let read = tool("scrollable_read", json!({"uri":uri}));
    let markdown = resource["contents"][0]["text"].as_str().unwrap();
    assert_eq!(read["content"][0]["text"], markdown);
    let sections: Vec<_> = markdown.split("\n\n---\n\n").skip(1).collect();
    assert_eq!(sections.len(), selected.len());
    for (section, id) in sections.iter().zip(&selected) {
        assert!(section.contains(&format!("- ID: `{id}`")));
        assert!(section.contains(&format!("- Preference: {}\n", preferences[id])));
    }
    assert!(sections[600].contains("Updated selected title"));
    assert!(sections[600].contains("Current selected note"));
    // Over-limit selections fail explicitly without publishing a partial handoff.
    selected.push(updated.clone());
    assert!(store
        .call("create_handoff", &json!({"ids":selected}))
        .is_err());
}

#[test]
fn reference_process_bounds_silent_exchanges_and_reaps_on_unwind() {
    use std::time::{Duration, Instant};
    let (pid_tx, pid_rx) = std::sync::mpsc::channel();
    let started = Instant::now();
    let outcome = std::panic::catch_unwind(|| {
        let child =
            ReferenceProcess::spawn(Command::new("/bin/sh").args(["-c", "exec sleep 60"])).unwrap();
        pid_tx.send(child.child.as_ref().unwrap().id()).unwrap();
        let error = child
            .exchange(
                1,
                "tools/call",
                json!({"name":"resurf_find"}),
                Duration::from_millis(200),
            )
            .unwrap_err();
        assert!(
            error.contains("resurf_find") && error.contains("response wait"),
            "{error}"
        );
        panic!("exercise panic cleanup");
    });
    assert!(outcome.is_err());
    assert!(started.elapsed() < Duration::from_secs(5));
    let pid = pid_rx.recv().unwrap();
    let deadline = Instant::now() + Duration::from_secs(3);
    loop {
        let alive = Command::new("/bin/kill")
            .args(["-0", &pid.to_string()])
            .stderr(Stdio::null())
            .status()
            .unwrap()
            .success();
        if !alive {
            break;
        }
        assert!(Instant::now() < deadline, "child {pid} was not reaped");
        std::thread::sleep(Duration::from_millis(10));
    }
}

#[test]
fn reference_process_exchanges_with_responsive_local_mcp() {
    let vault = tempfile::tempdir().unwrap();
    let child = ReferenceProcess::spawn(Command::new(env!("CARGO_BIN_EXE_scrollable")).args([
        "mcp",
        "serve",
        "--vault",
        vault.path().to_str().unwrap(),
    ]))
    .unwrap();
    let reply = child
        .exchange(
            7,
            "initialize",
            json!({"protocolVersion":"2025-06-18"}),
            std::time::Duration::from_secs(3),
        )
        .unwrap();
    assert_eq!(reply["result"]["protocolVersion"], "2025-06-18");
}
