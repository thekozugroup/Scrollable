use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn csv_preserving_ids_cannot_restore_permanently_deleted_captures() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let capture = store.call(
        "save",
        &json!({"title":"Original","body":"Saved reference"}),
    )?;
    let id = &capture["id"];
    let path = root.path().join("export");
    store.call("csv_export", &json!({"path":path}))?;
    store.call("update", &json!({"id":id,"trashed":true}))?;
    store.call("delete_trashed", &json!({"ids":[id]}))?;
    for mode in ["skip", "update", "copy"] {
        let args = json!({"path":path,"duplicates":mode,"preserve_ids":true});
        assert_eq!(store.call("csv_preview", &args)?["skipped"], 1);
        assert_eq!(store.call("csv_import", &args)?["skipped"], 1);
    }
    let args = json!({"path":path,"preserve_ids":false});
    assert_eq!(store.call("csv_import", &args)?["imported"], 1);
    assert!(store.call("read", &json!({"id":id})).is_err());
    assert_eq!(store.call("count", &json!({}))?, 1);
    Ok(())
}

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
            "url":"https://example.org", "file":attachment,"kind":"custom", "file_picker_source":true,
            "spaces":["one","two;three"],"tags":["a;b","c"],"preference":"like",
            "triage":"later","due_at":4102444800_i64,"favorite":true
        }),
    )?;
    assert_eq!(saved["source_file_name"], "example.txt");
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

#[test]
fn hosted_csv_preview_is_opt_in_and_lists_only_eligible_downloads() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let existing = store.call("save", &json!({"title":"Existing"}))?;
    let id = existing["id"].as_str().unwrap();
    let path = root.path().join("captures.csv");
    fs::write(root.path().join("local.txt"), "local")?;
    fs::write(
        &path,
        format!(
            "type,capture_id,note_url,asset_path,asset_url,spaces\n\
             note,first,https://example.org/shared,,https://example.org/shared,New space\n\
             note,first,https://example.org/duplicate,,,\n\
             note,{id},https://example.org/existing,,,\n\
             file,second,,,https://example.org/shared,\n\
             file,local,,local.txt,file:///ignored,\n\
             file,invalid,,,https:///missing-host,\n"
        ),
    )?;
    let args = json!({"path":path});
    let disabled = store.call("csv_preview", &args)?;
    assert_eq!(disabled["valid"], 1);
    assert_eq!(disabled["invalid"], 5);
    assert!(disabled.get("hosted_assets").is_none());
    let enabled = json!({
        "path":path,"download_hosted":true,
        "hosted_files":{"https://example.org/shared":"/never-staged"}
    });
    let preview = store.call("csv_preview", &enabled)?;
    assert_eq!(preview["valid"], 3);
    assert_eq!(preview["valid_rows"], 5);
    assert_eq!(preview["skipped"], 2);
    assert_eq!(preview["invalid"], 1);
    assert_eq!(
        preview["hosted_assets"],
        json!([
            {"url":"https://example.org/shared","kind":"note"},
            {"url":"https://example.org/shared","kind":"asset"}
        ])
    );
    assert_eq!(store.call("count", &json!({}))?, 1);
    assert_eq!(store.call("spaces", &json!({}))?, json!([]));
    assert_eq!(fs::read_dir(vault.join("files"))?.count(), 0);
    Ok(())
}

#[test]
fn hosted_csv_import_uses_staged_files_and_reports_missing_downloads() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let note = root.path().join("remote.md");
    let asset = root.path().join("remote.txt");
    fs::write(&note, "# Hosted body\n")?;
    fs::write(&asset, "Hosted attachment")?;
    let path = root.path().join("captures.csv");
    fs::write(
        &path,
        "type,capture_id,note_url,asset_url,original_filename\n\
         note,note,https://example.org/note,,\n\
         file,asset,,https://example.org/asset,original.txt\n\
         file,basename,,https://example.org/asset,\n\
         file,asset,,https://example.org/duplicate,\n\
         file,missing-asset,,https://example.org/missing-asset,\n\
         note,missing-note,https://example.org/missing-note,,\n",
    )?;
    let files = json!({"https://example.org/note":note,"https://example.org/asset":asset});
    assert_eq!(
        store.call("csv_import", &json!({"path":path,"hosted_files":files}))?,
        json!({"imported":0,"invalid":6,"skipped":0})
    );
    let result = store.call(
        "csv_import",
        &json!({"path":path,"download_hosted":true,"hosted_files":files}),
    )?;
    assert_eq!(result["imported"], 3);
    assert_eq!(result["skipped"], 1);
    assert_eq!(result["invalid"], 2);
    assert!(result["problems"][0]
        .as_str()
        .unwrap()
        .contains("missing hosted asset download"));
    assert!(result["problems"][1]
        .as_str()
        .unwrap()
        .contains("missing hosted note download"));
    for (id, name) in [("asset", "original.txt"), ("basename", "remote.txt")] {
        let loaded = store.call("read", &json!({"id":id}))?;
        assert_eq!(loaded["attachments"][0]["original_filename"], name);
        assert_eq!(
            fs::read(loaded["file"].as_str().unwrap())?,
            b"Hosted attachment"
        );
    }
    let key = json!({"id":"note"});
    assert_eq!(store.call("read", &key)?["body"], "# Hosted body\n");
    fs::write(&note, "# Updated hosted body\n")?;
    fs::write(
        &path,
        "type,capture_id,note_url\nnote,note,https://example.org/note\n",
    )?;
    let update =
        json!({"path":path,"download_hosted":true,"duplicates":"update","hosted_files":files});
    assert_eq!(store.call("csv_import", &update)?["imported"], 1);
    assert_eq!(store.call("read", &key)?["body"], "# Updated hosted body\n");
    Ok(())
}

#[test]
fn hosted_csv_preview_rejects_more_than_one_hundred_unique_downloads() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let path = root.path().join("captures.csv");
    let mut csv = String::from("type,asset_url\n");
    for i in 0..100 {
        csv.push_str(&format!("file,https://example.org/{i}\n"));
    }
    fs::write(&path, &csv)?;
    let args = json!({"path":path,"download_hosted":true});
    let preview = store.call("csv_preview", &args)?;
    assert_eq!(preview["hosted_assets"].as_array().unwrap().len(), 100);
    csv.push_str("file,https://example.org/overflow\n");
    fs::write(&path, csv)?;
    let error = store.call("csv_preview", &args).unwrap_err();
    assert!(error.to_string().contains("exceeds 100 hosted assets"));
    Ok(())
}
