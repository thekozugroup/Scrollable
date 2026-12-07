use anyhow::Result;
use scrollable::Store;
use serde_json::json;

#[test]
fn receipt_batch_rolls_back_when_one_photo_changed() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let a = store.call("save", &json!({"title":"First", "kind":"image"}))?;
    let b = store.call("save", &json!({"title":"Second", "kind":"image"}))?;
    let read = |id| store.call("agent_read", &json!({"id":id}));
    let before = [read(&a["id"])?, read(&b["id"])?];
    let mut patches = before.map(
        |capture| json!({"id":capture["id"],"if_version":capture["version"],"add_tags":["batch"]}),
    );
    let valid_version = patches[1]["if_version"].clone();
    patches[1]["if_version"] = json!(i64::MAX);
    assert!(store
        .call("receipt_update_batch", &json!({"patches":patches}))
        .is_err());
    assert_eq!(read(&a["id"])?["tags"], json!([]));
    patches[1]["if_version"] = valid_version;
    let updated = store.call("receipt_update_batch", &json!({"patches":patches}))?;
    assert_eq!(updated[0]["tags"], json!(["batch"]));
    assert_eq!(updated[1]["tags"], json!(["batch"]));
    Ok(())
}

#[test]
fn note_is_separate_and_survives_receipt_csv_backup_and_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let a = Store::open(&root.path().join("a"))?;
    let capture = a.call("save", &json!({"title":"Synthetic","body":"Original body"}))?;
    let id = capture["id"].as_str().unwrap();
    let comment = a.call(
        "add_annotation",
        &json!({"id":id,"kind":"comment","text":"Existing comment"}),
    )?;
    let version = a.call("agent_read", &json!({"id":id}))?["version"]
        .as_i64()
        .unwrap();
    let saved = a.call(
        "receipt_update",
        &json!({"id":id,"if_version":version,"user_note":"Personal note\nsecond line"}),
    )?;
    assert_eq!(saved["user_note"], "Personal note\nsecond line");
    assert_eq!(saved["body"], "Original body");
    assert_eq!(
        a.call("list_ids", &json!({"query":"Personal second"}))?,
        json!([id])
    );
    assert_eq!(
        a.call("list_ids", &json!({"query":"Original"}))?,
        json!([id])
    );
    let semantic = a.call("semantic_documents", &json!({}))?;
    assert_eq!(semantic[0]["body"], "Original body");
    assert_eq!(semantic[0]["user_note"], "Personal note\nsecond line");
    assert!(a
        .call(
            "receipt_update",
            &json!({"id":id,"if_version":version,"user_note":"stale"})
        )
        .is_err());
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_get","arguments":{"ids":[id]}}});
    use std::io::Write;
    use std::process::{Command, Stdio};
    let mut process = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args([
            "mcp",
            "serve",
            "--vault",
            root.path().join("a").to_str().unwrap(),
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    writeln!(process.stdin.take().unwrap(), "{request}")?;
    let output = process.wait_with_output()?;
    let result: serde_json::Value = serde_json::from_slice(&output.stdout)?;
    assert_eq!(
        result["result"]["structuredContent"]["data"]["items"][0]["capture"]["user_note"],
        saved["user_note"]
    );
    let output = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args([
            "read",
            &format!("scrollable://open/{id}"),
            "--vault",
            root.path().join("a").to_str().unwrap(),
        ])
        .output()?;
    let markdown = String::from_utf8(output.stdout)?;
    assert!(markdown.contains("### User note\n\nPersonal note\nsecond line"));
    assert_eq!(a.call("annotations", &json!({"id":id}))?, json!([comment]));
    let exported = root.path().join("export");
    a.call("csv_export", &json!({"path":exported}))?;
    let b = Store::open(&root.path().join("b"))?;
    b.call("csv_import", &json!({"path":exported}))?;
    let read = b.call("read", &json!({"id":id}))?;
    assert_eq!(read["user_note"], saved["user_note"]);
    assert_eq!(read["body"], "Original body");
    let backup = root.path().join("backup");
    a.call("backup", &json!({"path":backup}))?;
    let restored = Store::open(&backup)?;
    assert_eq!(
        restored.call("read", &json!({"id":id}))?["user_note"],
        saved["user_note"]
    );
    assert_eq!(
        restored.call("annotations", &json!({"id":id}))?,
        json!([comment])
    );
    let shared = root.path().join("shared");
    std::fs::create_dir(&shared)?;
    let peer = Store::open(&root.path().join("peer"))?;
    a.call("sync", &json!({"path":shared}))?;
    peer.call("sync", &json!({"path":shared}))?;
    assert_eq!(
        peer.call("read", &json!({"id":id}))?["user_note"],
        saved["user_note"]
    );
    let current = a.call("agent_read", &json!({"id":id}))?["version"].clone();
    a.call(
        "receipt_update",
        &json!({"id":id,"if_version":current,"user_note":null}),
    )?;
    a.call("sync", &json!({"path":shared}))?;
    peer.call("sync", &json!({"path":shared}))?;
    assert!(peer.call("read", &json!({"id":id}))?["user_note"].is_null());
    assert_eq!(
        peer.call("list_ids", &json!({"query":"Personal"}))?,
        json!([])
    );
    assert_eq!(
        peer.call("list_ids", &json!({"query":"Original"}))?,
        json!([id])
    );
    Ok(())
}

#[test]
fn semantic_source_and_note_have_independent_character_limits() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let body = format!("{}source ending", "é".repeat(3840));
    let note = format!("{}note ending", "日".repeat(3840));
    let capture = store.call("save", &json!({"title":"Long rationale", "body":body}))?;
    let id = capture["id"].as_str().unwrap();
    let documents = store.call("semantic_documents", &json!({}))?;
    assert!(documents[0]["user_note"].is_null());
    let version = store.call("agent_read", &json!({"id":id}))?["version"].clone();
    store.call(
        "receipt_update",
        &json!({"id":id, "if_version":version, "user_note":note}),
    )?;
    let documents = store.call("semantic_documents", &json!({}))?;
    assert_eq!(documents[0]["body"], "é".repeat(3840));
    assert_eq!(documents[0]["user_note"], "日".repeat(3840));
    Ok(())
}
