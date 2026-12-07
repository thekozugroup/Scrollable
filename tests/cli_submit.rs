use anyhow::Result;
use serde_json::{json, Value};
use std::{fs, process::Command};

#[test]
fn file_and_submit_reuse_the_active_single_image_and_merge_organization() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let first = root.path().join("first.png");
    let renamed = root.path().join("renamed.png");
    let original = b"synthetic original image bytes";
    fs::write(&first, original)?;
    fs::write(&renamed, original)?;
    let store = scrollable::Store::open(&vault)?;
    let cli = |file: &std::path::Path, space: &str, title: Option<&str>| -> Result<Value> {
        let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"));
        child
            .arg("file")
            .arg(file)
            .args([
                "--space",
                space,
                "--create-spaces",
                "--no-enrich",
                "--json",
                "--vault",
            ])
            .arg(&vault);
        if let Some(title) = title {
            child.args(["--title", title]);
        }
        let output = child.output()?;
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stdout)
        );
        Ok(serde_json::from_slice::<Value>(&output.stdout)?["data"].clone())
    };
    let initial = cli(&first, "First Space", Some("Initial title"))?;
    assert_eq!(initial["outcome"], "created");
    let id = &initial["capture"]["id"];
    store.call(
        "update",
        &json!({"id":id,"user_note":"Keep this rationale",
        "preference":"like","triage":"archive","favorite":true}),
    )?;
    let reused = cli(&renamed, "Second Space", Some("Updated title"))?;
    assert_eq!(reused["outcome"], "existing");
    assert_eq!(&reused["capture"]["id"], id);
    assert_eq!(reused["capture"]["source"]["fileName"], "first.png");
    let request = json!({"requestID":"cross-entry-image","items":[{"id":"asset",
        "content":{"kind":"asset","asset":{"attachmentID":"a","filename":"new.png","mimeType":"image/png"}},
        "metadata":{"title":"Ignored replacement", "description":"New description"},
        "organization":{"spaceIDs":["Third Space"],"tags":["ink"]}}]});
    let paths =
        std::collections::BTreeMap::from([("a".to_owned(), renamed.to_str().unwrap().to_owned())]);
    let submitted =
        store.submit_local(scrollable::LocalSubmission::parse(request.clone())?, &paths)?;
    assert_eq!(submitted["items"][0]["state"], "reused");
    assert_eq!(&submitted["items"][0]["captureID"], id);
    let capture = store.call("read", &json!({"id":id}))?;
    assert_eq!(capture["title"], "Updated title");
    assert_eq!(capture["user_note"], "Keep this rationale");
    assert_eq!(capture["preference"], "like");
    assert_eq!(capture["description"], "New description");
    assert_eq!(capture["triage"], "inbox");
    assert_eq!(capture["favorite"], true);
    assert_eq!(
        capture["spaces"],
        json!(["First Space", "Second Space", "Third Space"])
    );
    assert_eq!(capture["tags"], json!(["ink"]));
    assert_eq!(fs::read(capture["file"].as_str().unwrap())?, original);
    assert_eq!(fs::read_dir(vault.join("files"))?.count(), 1);
    let replay = store.submit_local(scrollable::LocalSubmission::parse(request)?, &paths)?;
    assert_eq!(replay["items"], submitted["items"]);
    fs::write(capture["file"].as_str().unwrap(), b"replacement image file")?;
    let fresh = cli(&renamed, "First Space", None)?;
    assert_eq!(fresh["outcome"], "created");
    assert_ne!(&fresh["capture"]["id"], id);
    store.call(
        "update",
        &json!({"id":fresh["capture"]["id"],"trashed":true}),
    )?;
    let after_trash = cli(&first, "First Space", None)?;
    assert_eq!(after_trash["outcome"], "created");
    assert_ne!(after_trash["capture"]["id"], fresh["capture"]["id"]);
    Ok(())
}

#[test]
fn submit_sequence_includes_direct_captures_but_keeps_replays() -> Result<()> {
    use scrollable::{LocalSubmission, Store};

    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call("save", &json!({"title":"Direct"}))?;
    let submit = |request_id: &str, kind: &str, field: &str, value: &str| {
        store.submit_mcp(LocalSubmission::parse(json!({"schemaVersion":1,"requestID":request_id,
            "items":[{"id":"item","content":{"kind":kind,(field):value}}]}))?, true)
    };
    let link = "http://127.0.0.1:1/fixture";
    let first = submit("first", "link", "url", link)?;
    assert_eq!(first["items"][0]["sequence"], 2);
    let reused = submit("second", "link", "url", link)?;
    assert_eq!(reused["items"][0]["state"], "reused");
    assert_eq!(reused["items"][0]["sequence"], 3);
    let rejected = submit("third", "text", "text", " ")?;
    assert_eq!(rejected["items"][0]["state"], "rejected");
    assert_eq!(rejected["items"][0]["sequence"], 4);
    store.call("save", &json!({"title":"Between batches"}))?;
    let replay = submit("first", "link", "url", link)?;
    assert_eq!(replay["items"], first["items"]);
    let next = submit("fourth", "text", "text", "New note")?;
    assert_eq!(next["items"][0]["sequence"], 6);
    Ok(())
}

#[test]
fn submit_resolves_stable_space_ids_and_rejects_unknown_ids_per_item() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault)?;
    store.call("add_space", &json!({"name":"Old"}))?;
    let id = store.space_identities()?["Old"].clone();
    store.call("rename_space", &json!({"name":"Old","new_name":"New"}))?;
    let request = json!({"requestID":"space-ids","items":[
        {"id":"good","content":{"kind":"text","text":"Good"},"organization":{"spaceIDs":[id]}},
        {"id":"bad","content":{"kind":"text","text":"Bad"},"organization":{"spaceIDs":["0123456789abcdef0123456789abcdef"]}}
    ]});
    let path = root.path().join("request.json");
    fs::write(&path, serde_json::to_vec(&request)?)?;
    let output = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["capture", "submit", "--vault"])
        .arg(&vault)
        .arg("--request")
        .arg(&path)
        .arg("--json")
        .output()?;
    assert_eq!(output.status.code(), Some(6));
    let result: Value = serde_json::from_slice(&output.stdout)?;
    assert_eq!(result["data"]["counts"], json!({"saved":1,"rejected":1}));
    assert_eq!(
        store.call(
            "read",
            &json!({"id":result["data"]["items"][0]["captureID"]})
        )?["spaces"],
        json!(["New"])
    );
    assert_eq!(store.call("spaces", &json!({}))?, json!(["New"]));
    Ok(())
}

#[test]
fn capture_request_receipts_and_retries() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let request_path = root.path().join("request.json");
    let paths_path = root.path().join("paths.json");
    let red = root.path().join("red.png");
    let blue = root.path().join("blue.png");
    fs::write(&red, b"synthetic red bytes")?;
    fs::write(&blue, b"synthetic blue bytes")?;
    let note = json!({"id":"note","content":{"kind":"text","text":"Personal note"},
        "metadata":{"title":"Explicit title"},"organization":{"tags":["fixture"],"spaceIDs":["Second Space","First Space"]}});
    let link = json!({"id":"link","content":{"kind":"link","url":"https://example.invalid/"}});
    let asset = |id| {
        json!({"id":id,"content":{"kind":"asset",
        "asset":{"attachmentID":id,"filename":format!("{id}.png"),"mimeType":"image/png"}}})
    };
    let submit = |request: &Value, paths: Value| -> Result<(i32, Value)> {
        fs::write(&request_path, serde_json::to_vec(request)?)?;
        fs::write(&paths_path, serde_json::to_vec(&paths)?)?;
        let output = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["capture", "submit", "--vault"])
            .arg(&vault)
            .arg("--request")
            .arg(&request_path)
            .arg("--attachment-paths")
            .arg(&paths_path)
            .args(["--json", "--non-interactive"])
            .output()?;
        Ok((
            output.status.code().unwrap(),
            serde_json::from_slice(&output.stdout)?,
        ))
    };

    let mut malformed_space = note.clone();
    malformed_space["organization"]["spaceIDs"] = json!("Second Space");
    for request in [
        json!({"requestID":"invalid","items":[malformed_space]}),
        json!({"schemaVersion":999,"requestID":"invalid","items":[note]}),
        json!({"requestID":"invalid","items":[note,note]}),
        json!({"requestID":"invalid","items":[note,{"id":"array","content":{"kind":"asset","assets":[asset("red")["content"]["asset"]]}}]}),
    ] {
        let (status, rejected) = submit(&request, json!({"red":red}))?;
        assert_eq!(status, 2);
        assert_eq!(rejected["error"]["code"], "invalid_input");
        assert!(rejected["data"].is_null());
        assert!(!vault.exists());
    }

    let mut request = json!({"requestID":"partial","items":[note,asset("red")]});
    let (status, partial) = submit(&request, json!({}))?;
    assert_eq!(status, 6);
    assert_eq!(partial["error"]["code"], "partial_failure");
    assert_eq!(partial["ok"], false);
    assert_eq!(partial["data"]["counts"], json!({"saved":1,"rejected":1}));
    assert_eq!(
        partial["data"]["items"][1]["failure"]["code"],
        "sourceUnavailable"
    );
    let store = scrollable::Store::open(&vault)?;
    let capture = store.call(
        "read",
        &json!({"id":partial["data"]["items"][0]["captureID"]}),
    )?;
    assert_eq!(capture["title"], "Explicit title");
    assert_eq!(capture["tags"], json!(["fixture"]));
    assert_eq!(capture["spaces"], json!(["Second Space", "First Space"]));
    assert_eq!(store.call("count", &json!({}))?, 1);
    request["schemaVersion"] = json!(1);
    request["unrecognized"] = json!(true);
    for (index, paths) in [json!({}), json!({"red":red})].into_iter().enumerate() {
        let (status, replay) = submit(&request, paths)?;
        assert_eq!(status, 6);
        assert_eq!(replay["data"]["items"], partial["data"]["items"]);
        assert_eq!(replay["data"]["revision"], 6 + index);
    }

    request["items"][0]["content"]["text"] = json!("Changed text");
    let (status, conflict) = submit(&request, json!({"red":red}))?;
    assert_eq!(status, 5);
    assert_eq!(conflict["error"]["code"], "idempotency_conflict");
    assert_eq!(store.call("count", &json!({}))?, 1);
    assert_eq!(fs::read_dir(vault.join("files"))?.count(), 0);

    request["requestID"] = json!("repaired");
    request["items"] = json!([note, link, asset("red"), asset("blue")]);
    let (status, saved) = submit(&request, json!({"red":red,"blue":blue}))?;
    assert_eq!(status, 0, "{saved}");
    assert_eq!(saved["data"]["counts"], json!({"saved":4}));
    let items = saved["data"]["items"].as_array().unwrap();
    let read = |index: usize| store.call("read", &json!({"id":items[index]["captureID"]}));
    assert_eq!(read(1)?["url"], "https://example.invalid/");
    assert_ne!(items[2]["captureID"], items[3]["captureID"]);
    for (index, filename) in [(2, "red.png"), (3, "blue.png")] {
        let capture = read(index)?;
        assert_eq!(capture["kind"], "image");
        assert_eq!(capture["attachments"].as_array().unwrap().len(), 1);
        assert_eq!(capture["attachments"][0]["original_filename"], filename);
    }
    fs::write(&blue, b"changed attachment bytes")?;
    let (status, replay) = submit(&request, json!({"blue":blue}))?;
    assert_eq!(status, 0);
    assert_eq!(replay["data"]["items"], saved["data"]["items"]);

    request["requestID"] = json!("reuse");
    let mut link_in_space = link;
    link_in_space["organization"] = json!({"spaceIDs":["First Space"]});
    request["items"] = json!([asset("red"), link_in_space]);
    let (status, reused) = submit(&request, json!({"red":red}))?;
    assert_eq!(status, 0);
    assert_eq!(reused["data"]["counts"], json!({"reused":2}));
    assert_eq!(
        reused["data"]["items"][0]["captureID"],
        items[2]["captureID"]
    );
    assert_eq!(
        reused["data"]["items"][1]["captureID"],
        items[1]["captureID"]
    );
    assert_eq!(store.call("count", &json!({}))?, 5);
    assert_eq!(fs::read_dir(vault.join("files"))?.count(), 2);
    assert!(store.call("submit_local", &request).is_err());
    Ok(())
}

#[test]
fn overlapping_submitters_share_receipt_and_asset_and_recover_orphans() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault)?;
    let asset = root.path().join("asset.png");
    fs::write(&asset, b"synthetic asset bytes")?;
    let paths = root.path().join("paths.json");
    fs::write(&paths, serde_json::to_vec(&json!({"file":asset}))?)?;
    let files = vault.join("files");
    let orphan = files.join(".scrollable-submit-interrupted.png");
    let unrelated = files.join("unrelated.png");
    fs::write(&orphan, b"file staged before rollback")?;
    fs::write(&unrelated, b"outside submit ownership")?;

    let connection = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    connection.execute_batch("BEGIN IMMEDIATE")?;
    let mut children = Vec::new();
    for (index, id) in ["same", "same", "other"].into_iter().enumerate() {
        let request = root.path().join(format!("request-{index}.json"));
        fs::write(
            &request,
            serde_json::to_vec(&json!({"requestID":id,"items":[
                {"id":"file","content":{"kind":"asset","asset":{"attachmentID":"file","mimeType":"image/png"}}},
                {"id":"missing","content":{"kind":"asset","asset":{"attachmentID":"missing"}}}
            ]}))?,
        )?;
        children.push(
            Command::new(env!("CARGO_BIN_EXE_scrollable"))
                .args(["capture", "submit", "--vault"])
                .arg(&vault)
                .arg("--request")
                .arg(&request)
                .arg("--attachment-paths")
                .arg(&paths)
                .arg("--json")
                .stdout(std::process::Stdio::piped())
                .spawn()?,
        );
    }
    connection.execute_batch("COMMIT")?;

    let mut receipts = Vec::new();
    for child in children {
        let output = child.wait_with_output()?;
        assert_eq!(output.status.code(), Some(6));
        let receipt: Value = serde_json::from_slice(&output.stdout)?;
        assert_eq!(receipt["error"]["code"], "partial_failure");
        receipts.push(receipt["data"].clone());
    }
    assert_eq!(receipts[0]["items"], receipts[1]["items"]);
    let capture_id = &receipts[0]["items"][0]["captureID"];
    assert!(capture_id.is_string());
    assert_eq!(*capture_id, receipts[2]["items"][0]["captureID"]);
    assert_ne!(
        receipts[0]["items"][0]["state"],
        receipts[2]["items"][0]["state"]
    );
    assert_eq!(store.call("count", &json!({}))?, 1);
    assert!(!orphan.exists());
    assert!(unrelated.is_file());
    assert_eq!(fs::read_dir(files)?.count(), 2);
    let capture = store.call("read", &json!({"id":capture_id}))?;
    assert_eq!(
        fs::read(capture["attachments"][0]["path"].as_str().unwrap())?,
        b"synthetic asset bytes"
    );
    Ok(())
}
