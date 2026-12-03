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
        json!({"valid":1,"invalid":0,"skipped":0,"problems":[]})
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
    let valid = "note,Good,,note.md,,2024-03-01T09:30:00+01:00,";
    fs::write(&path, format!(
        "\u{feff}type,title,asset_path,note_path,asset_url,created_at,deleted_at\n{valid}\n{valid}\nfile,Escape,escape.txt,,,,\nfile,Traverse,../outside.txt,,,,\nfile,Remote,,,https://example.org/a,,\nnote,Bad utf8,,bad.md,,,\nnote,Deleted,,,,,2024-01-01T01:02:03Z\n"
    ))?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let preview = store.call("csv_preview", &json!({"path":path}))?;
    assert_eq!(preview["valid"], 1);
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
