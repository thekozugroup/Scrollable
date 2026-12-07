use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn assert_assets(capture: &Value, expected: &[(&str, &[u8])]) -> Result<()> {
    let items = capture["attachments"].as_array().unwrap();
    assert_eq!(items.len(), expected.len());
    assert_eq!(
        capture["file"],
        items
            .first()
            .map_or(Value::Null, |item| item["path"].clone())
    );
    for (item, (kind, bytes)) in items.iter().zip(expected) {
        assert_eq!(item["kind"], *kind);
        assert_eq!(fs::read(item["path"].as_str().unwrap())?, *bytes);
    }
    Ok(())
}

#[test]
fn ordered_post_is_atomic_and_survives_backup_and_replication() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let first = root.path().join("first.txt");
    let second = root.path().join("second.txt");
    fs::write(&first, "first content")?;
    fs::write(&second, "second content")?;
    let files = json!([{"path":first,"kind":"file"},{"path":second,"kind":"video"}]);
    let saved = store.call(
        "save",
        &json!({"title":"Post","kind":"post","attachments":files}),
    )?;
    let id = &saved["id"];
    let assets: &[(&str, &[u8])] = &[("file", b"first content"), ("video", b"second content")];
    assert_assets(&saved, assets)?;
    assert_eq!(saved["attachments"][0]["original_filename"], "first.txt");
    assert_eq!(saved["attachments"][1]["original_filename"], "second.txt");
    assert!(store.call("update", &json!({"id":id,"file":null})).is_err());
    let mut invalid = files.clone();
    invalid[1]["path"] = json!(root.path().join("missing.txt"));
    assert!(store
        .call(
            "update",
            &json!({"id":id,"title":"Bad","attachments":invalid})
        )
        .is_err());
    assert_eq!(store.call("read", &json!({"id":id}))?, saved);
    assert_eq!(fs::read_dir(vault.join("files"))?.count(), 2);

    let backup = root.path().join("backup");
    assert_eq!(
        store.call("backup", &json!({"path":backup}))?["attachments"],
        2
    );
    let restored = Store::open(&backup)?.call("read", &json!({"id":id}))?;
    assert_assets(&restored, assets)?;
    assert_eq!(
        restored["attachments"][1]["original_filename"],
        "second.txt"
    );
    let csv = root.path().join("csv");
    assert!(store.call("csv_export", &json!({"path":csv})).is_err());
    assert!(!csv.exists());

    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    store.call("sync", &json!({"path":shared}))?;
    let other = Store::open(&root.path().join("other"))?;
    assert_eq!(other.call("sync", &json!({"path":shared}))?["applied"], 1);
    let synced = other.call("read", &json!({"id":id}))?;
    assert_assets(&synced, assets)?;
    assert_eq!(synced["attachments"][0]["original_filename"], "first.txt");
    assert_eq!(synced["attachments"][1]["original_filename"], "second.txt");
    assert_eq!(other.call("sync", &json!({"path":shared}))?["published"], 0);
    store.call("update", &json!({"id":id,"attachments":[]}))?;
    store.call("sync", &json!({"path":shared}))?;
    other.call("sync", &json!({"path":shared}))?;
    assert_assets(&other.call("read", &json!({"id":id}))?, &[])?;
    drop(store);
    assert_assets(&Store::open(&vault)?.call("read", &json!({"id":id}))?, &[])?;
    Ok(())
}

fn mcp(vault: &Path, name: &str, arguments: Value) -> Result<Value> {
    request(
        vault,
        "tools/call",
        json!({"name":name,"arguments":arguments}),
    )
}

fn request(vault: &Path, method: &str, params: Value) -> Result<Value> {
    let mut process = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--vault"])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    writeln!(
        process.stdin.take().unwrap(),
        "{}",
        json!({
            "jsonrpc":"2.0","id":1,"method":method,"params":params
        })
    )?;
    let output = process.wait_with_output()?;
    assert!(output.status.success());
    Ok(serde_json::from_slice(&output.stdout)?)
}

#[test]
fn mcp_enumerates_and_reads_ordered_subfiles() -> Result<()> {
    let root = tempfile::tempdir()?;
    let first = root.path().join("one.txt");
    let second = root.path().join("two.txt");
    fs::write(&first, "one")?;
    fs::write(&second, "two")?;
    let store = Store::open(root.path())?;
    let capture = store.call(
        "save",
        &json!({"title":"Post","attachments":[
        {"path":first,"kind":"file"},{"path":second,"kind":"file"}]}),
    )?;
    let id = capture["id"].as_str().unwrap();
    let found = mcp(root.path(), "scrollable_get", json!({"ids":[id]}))?;
    let content = &found["result"]["structuredContent"]["data"]["items"][0]["capture"];
    let uri = format!("scrollable://file/{id}/attachment/1");
    assert_eq!(content["attachments"][1]["uri"], uri);
    let read = mcp(root.path(), "scrollable_read", json!({"uri":uri}))?;
    assert_eq!(read["result"]["content"][0]["text"], "two");
    let legacy = mcp(
        root.path(),
        "scrollable_read",
        json!({"uri":format!("scrollable://file/{id}/attachment")}),
    )?;
    assert_eq!(legacy["result"]["content"][0]["text"], "one");
    Ok(())
}

#[test]
fn mcp_attachment_resources_use_native_text_and_blob_shapes() -> Result<()> {
    let root = tempfile::tempdir()?;
    let plain = root.path().join("note.txt");
    let binary = root.path().join("raw.bin");
    let large = root.path().join("large.bin");
    fs::write(&plain, "attachment text")?;
    fs::write(&binary, [0, 255, 0])?;
    fs::File::create(&large)?.set_len(1024 * 1024 + 1)?;
    let store = Store::open(root.path())?;
    let capture = store.call(
        "save",
        &json!({"title":"Resources","attachments":[
            {"path":plain,"kind":"file"},{"path":binary,"kind":"file"},{"path":large,"kind":"file"}
        ]}),
    )?;
    let id = capture["id"].as_str().unwrap();
    let templates = request(root.path(), "resources/templates/list", json!({}))?;
    assert!(templates["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://file/{id}/attachment/{index}"));
    for (index, mime, field, value) in [
        (0, "text/plain", "text", "attachment text"),
        (1, "application/octet-stream", "blob", "AP8A"),
    ] {
        let uri = format!("scrollable://file/{id}/attachment/{index}");
        let data = request(root.path(), "resources/read", json!({"uri":uri}))?;
        let item = &data["result"]["contents"][0];
        assert_eq!(item["uri"], uri);
        assert_eq!(item["mimeType"], mime);
        assert_eq!(item[field], value);
        assert!(item.get("type").is_none());
    }
    for index in [2, 3] {
        let read = request(
            root.path(),
            "resources/read",
            json!({"uri":format!("scrollable://file/{id}/attachment/{index}")}),
        )?;
        assert_eq!(read["error"]["code"], -32002);
    }
    #[cfg(unix)]
    {
        let managed = capture["attachments"][0]["path"].as_str().unwrap();
        fs::remove_file(managed)?;
        std::os::unix::fs::symlink(&plain, managed)?;
        let read = request(
            root.path(),
            "resources/read",
            json!({"uri":format!("scrollable://file/{id}/attachment")}),
        )?;
        assert_eq!(read["error"]["code"], -32002);
    }
    Ok(())
}

#[test]
fn v7_vault_keeps_legacy_attachment_without_inventing_an_original_name() -> Result<()> {
    let root = tempfile::tempdir()?;
    let db = rusqlite::Connection::open(root.path().join("scrollable.sqlite3"))?;
    for schema in [
        include_str!("../src/store.sql"),
        include_str!("../src/store_v2.sql"),
        include_str!("../src/store_v3.sql"),
        include_str!("../src/store_v4.sql"),
        include_str!("../src/store_v5.sql"),
        include_str!("../src/store_v6.sql"),
        include_str!("../src/store_v7.sql"),
    ] {
        db.execute_batch(schema)?;
    }
    db.execute_batch(
        "INSERT INTO captures(id,title,kind,body,tags,preference,file)
        VALUES ('old','Old','file','','[]','neutral','opaque.txt');",
    )?;
    drop(db);
    fs::create_dir(root.path().join("files"))?;
    fs::write(root.path().join("files/opaque.txt"), "legacy")?;
    let store = Store::open(root.path())?;
    let capture = store.call("read", &json!({"id":"old"}))?;
    assert_assets(&capture, &[("file", b"legacy")])?;
    assert!(capture["attachments"][0]["original_filename"].is_null());
    Ok(())
}
