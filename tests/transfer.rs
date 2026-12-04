use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn csv_round_trip_preserves_capture_and_uses_public_header() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = Store::open(&root.path().join("source"))?;
    let attachment = root.path().join("example.txt");
    fs::write(&attachment, b"asset bytes")?;
    let saved = source.call(
        "save",
        &json!({
            "title":"  A \"quote\",\nsecond line  ", "body":"# café\n\ntext\n",
            "url":"https://example.org", "file":attachment,"kind":"custom",
            "spaces":["one","two;three"],"tags":["a;b","c"],"preference":"like",
            "triage":"later","due_at":4102444800_i64,"favorite":true
        }),
    )?;
    let key = json!({"id":saved["id"]});
    source.call("record_open", &key)?;
    let folder = root.path().join("export");
    assert_eq!(
        source.call("csv_export", &json!({"path":folder}))?,
        json!({"exported":1})
    );
    assert!(source.call("csv_export", &json!({"path":folder})).is_err());
    let mut csv = csv::Reader::from_path(folder.join("captures.csv"))?;
    assert_eq!(csv.headers()?.len(), 42);
    assert_eq!(csv.headers()?.get(0), Some("capture_id"));
    assert_eq!(
        csv.records().next().unwrap()?.get(4),
        saved["title"].as_str()
    );

    let target = Store::open(&root.path().join("target"))?;
    assert_eq!(
        target.call("csv_preview", &json!({"path":folder}))?,
        json!({"valid":1,"valid_rows":1,"invalid":0,"skipped":0,"problems":[]})
    );
    assert_eq!(target.call("count", &json!({}))?, 0);
    assert_eq!(
        target.call("csv_import", &json!({"path":folder.join("captures.csv")}))?,
        json!({"imported":1,"invalid":0,"skipped":0})
    );
    let loaded = target.call("read", &json!({"id":saved["id"]}))?;
    assert_eq!(fs::read(loaded["file"].as_str().unwrap())?, b"asset bytes");
    let mut expected = saved.clone();
    expected["file"] = loaded["file"].clone();
    expected["attachments"][0]["path"] = loaded["file"].clone();
    assert_eq!(loaded, expected);
    target.call("update", &json!({"id":saved["id"],"title":"Keep my edit"}))?;
    assert_eq!(
        target.call("csv_import", &json!({"path":folder}))?,
        json!({"imported":0,"invalid":0,"skipped":1})
    );
    assert_eq!(
        target.call("read", &json!({"id":saved["id"]}))?["title"],
        "Keep my edit"
    );
    target.call("record_open", &key)?;
    let opened = target.call("read", &key)?["opened_at"].clone();
    let update = json!({"path":folder,"duplicates":"update"});
    assert_eq!(target.call("csv_import", &update)?["imported"], 1);
    expected["opened_at"] = opened;
    assert_eq!(
        target.call("read", &key)?["updated_at"],
        expected["updated_at"]
    );
    assert_eq!(
        target.call("read", &key)?["opened_at"],
        expected["opened_at"]
    );
    assert_eq!(target.call("csv_import", &update)?["imported"], 1);
    assert_eq!(
        target.call("read", &key)?["updated_at"],
        expected["updated_at"]
    );
    Ok(())
}

#[test]
fn preview_reports_invalid_rows_and_retry_is_transactional() -> Result<()> {
    let root = tempfile::tempdir()?;
    let folder = root.path().join("input");
    fs::create_dir(&folder)?;
    let secret = root.path().join("outside.txt");
    fs::write(&secret, "outside")?;
    #[cfg(unix)]
    std::os::unix::fs::symlink(&secret, folder.join("escape.txt"))?;
    fs::write(folder.join("note.md"), "# UTF-8 note\n")?;
    fs::write(folder.join("bad.md"), [0xFF])?;
    let path = folder.join("captures.csv");
    let valid = "note,Good,,note.md,,2024-03-01T09:30:00+01:00,,cap_fixture";
    fs::write(&path, format!(
        "\u{feff}type,title,asset_path,note_path,asset_url,created_at,deleted_at,capture_id\n{valid}\n{valid}\nfile,Escape,escape.txt,,,,,\nfile,Traverse,../outside.txt,,,,,\nfile,Remote,,,https://example.org/a,,,\nnote,Bad utf8,,bad.md,,,,\nnote,Deleted,,,,,2024-01-01T01:02:03Z,\n"
    ))?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let preview = store.call("csv_preview", &json!({"path":path}))?;
    assert_eq!(preview["valid"], 1);
    assert_eq!(preview["valid_rows"], 2);
    assert_eq!(preview["invalid"], 4);
    assert_eq!(preview["skipped"], 2);
    assert_eq!(preview["problems"].as_array().unwrap().len(), 3);

    let other = Store::open(&vault)?;
    let barrier = std::sync::Barrier::new(2);
    let (first, second) = std::thread::scope(|scope| -> Result<_> {
        let start = &barrier;
        let args = json!({"path":path});
        let worker_args = args.clone();
        let worker = scope.spawn(move || {
            start.wait();
            other.call("csv_import", &worker_args)
        });
        barrier.wait();
        Ok((store.call("csv_import", &args)?, worker.join().unwrap()?))
    })?;
    assert_eq!(
        first["imported"].as_u64().unwrap() + second["imported"].as_u64().unwrap(),
        1
    );
    assert_eq!(store.call("count", &json!({}))?, 1);
    let result = store.call("list", &json!({}))?;
    assert_eq!(result[0]["body"], "# UTF-8 note\n");
    assert_eq!(result[0]["created_at"], 1709281800);
    Ok(())
}

#[test]
fn csv_identity_duplicate_modes_and_missing_spaces() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let path = root.path().join("captures.csv");
    let args = json!({"path":path});
    fs::write(&path, "type,title\nnote,Anonymous\nnote,Anonymous\n")?;
    assert_eq!(store.call("csv_preview", &args)?["valid"], 2);
    for _ in 0..2 {
        assert_eq!(store.call("csv_import", &args)?["imported"], 2);
    }
    let old = store.call("save", &json!({"title":"Original","body":"Keep body","preference":"dislike","tags":["detail"],"spaces":["Research"]}))?;
    let id = old["id"].as_str().unwrap();
    fs::write(
        &path,
        format!("type,capture_id,title,spaces\nnote,{id},Edited,research;Unknown\n"),
    )?;
    assert_eq!(store.call("csv_preview", &args)?["skipped"], 1);
    let update = json!({"path":path,"duplicates":"update","create_spaces":false});
    assert_eq!(store.call("csv_preview", &update)?["valid"], 1);
    assert_eq!(store.call("csv_import", &update)?["imported"], 1);
    let edited = store.call("read", &json!({"id":id}))?;
    assert_eq!(edited["body"], "Keep body");
    assert_eq!(edited["preference"], "dislike");
    assert_eq!(edited["tags"], json!(["detail"]));
    assert_eq!(edited["title"], "Edited");
    assert_eq!(edited["spaces"], json!(["Research"]));
    for options in [
        json!({"path":path,"duplicates":"copy"}),
        json!({"path":path,"preserve_ids":false}),
    ] {
        assert_eq!(store.call("csv_import", &options)?["imported"], 1);
    }
    assert_eq!(store.call("count", &json!({}))?, 7);
    assert!(store
        .call("csv_import", &json!({"path":path,"duplicates":"unknown"}))
        .is_err());
    Ok(())
}

#[test]
fn csv_preserves_source_metadata_and_retains_it_on_older_updates() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = Store::open(&root.path().join("source"))?;
    let capture = source.call("save", &json!({"title":"Original","body":"Original body"}))?;
    let id = capture["id"].as_str().unwrap();
    let description = "Description, with \"quotes\"\nand a new line";
    source.call(
        "agent_update",
        &json!({"id":id,"description":description,"source_app":"Example App"}),
    )?;
    let export = root.path().join("export");
    source.call("csv_export", &json!({"path":export}))?;
    let mut reader = csv::Reader::from_path(export.join("captures.csv"))?;
    let headers = reader.headers()?.clone();
    let row = reader.records().next().unwrap()?;
    let at = |name| row.get(headers.iter().position(|header| header == name).unwrap());
    assert_eq!(at("description"), Some(description));
    assert_eq!(at("source_app"), Some("Example App"));

    let target = Store::open(&root.path().join("target"))?;
    target.call("csv_import", &json!({"path":export}))?;
    let imported = target.call("read", &json!({"id":id}))?;
    assert_eq!(imported["description"], description);
    assert_eq!(imported["source_app"], "Example App");
    assert_eq!(imported["body"], "Original body");

    let update = root.path().join("update.csv");
    for (header, values, expected_title) in [
        ("capture_id,type,title", "note,Older CSV", "Older CSV"),
        (
            "capture_id,type,title,description,source_app",
            "note,Older export,,",
            "Older export",
        ),
    ] {
        fs::write(&update, format!("{header}\n{id},{values}\n"))?;
        assert_eq!(
            target.call("csv_import", &json!({"path":update,"duplicates":"update"}))?["imported"],
            1
        );
        let capture = target.call("read", &json!({"id":id}))?;
        assert_eq!(capture["title"], expected_title);
        assert_eq!(capture["description"], description);
        assert_eq!(capture["source_app"], "Example App");
        assert_eq!(capture["body"], "Original body");
    }
    Ok(())
}

#[test]
fn legacy_csv_defaults_update_time_to_creation_on_first_import() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let input = root.path().join("captures.csv");
    fs::write(
        &input,
        "capture_id,type,title,created_at,spaces\noriginal,note,First,2024-01-01T00:00:00Z,Fixture\n",
    )?;
    let key = json!({"id":"original"});
    assert_eq!(
        store.call("csv_import", &json!({"path":input}))?["imported"],
        1
    );
    let original = store.call("read", &key)?;
    assert_eq!(original["updated_at"], 1_704_067_200_000_i64);

    fs::write(&input, "capture_id,type,title\noriginal,note,Edited\n")?;
    let args = json!({"path":input,"duplicates":"update"});
    assert_eq!(store.call("csv_import", &args)?["imported"], 1);
    let edited = store.call("read", &key)?;
    assert!(edited["updated_at"].as_i64() > original["updated_at"].as_i64());
    assert_eq!(store.call("csv_import", &args)?["imported"], 1);
    assert_eq!(store.call("read", &key)?, edited);
    Ok(())
}
