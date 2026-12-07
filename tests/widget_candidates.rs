use anyhow::Result;
use rusqlite::Connection;
use scrollable::Store;
use serde_json::{json, Value};
use std::{collections::HashSet, fs, path::Path};

fn candidates(store: &Store) -> Result<Value> {
    store.call("widget_candidates", &json!({}))
}

#[test]
fn samples_old_unopened_captures_across_the_vault_without_duplicates() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let mut later_insertion_ids = HashSet::new();
    for index in 0..240 {
        let saved = store.call(
            "save",
            &json!({"title": format!("Eligible {index}"), "triage":"archive"}),
        )?;
        if index >= 100 {
            later_insertion_ids.insert(saved["id"].as_str().unwrap().to_owned());
        }
    }
    let db = Connection::open(root.path().join("scrollable.sqlite3"))?;
    db.execute("UPDATE captures SET created_at=unixepoch()-20*86400", [])?;
    db.execute("UPDATE capture_history SET opened_at=unixepoch()*1000 WHERE capture_id IN (SELECT id FROM captures ORDER BY seq LIMIT 100)", [])?;
    let recent = store.call("save", &json!({"title":"Recent"}))?;
    let opened = store.call("save", &json!({"title":"Opened"}))?;
    db.execute(
        "UPDATE captures SET created_at=unixepoch()-20*86400 WHERE id=?1",
        [opened["id"].as_str().unwrap()],
    )?;
    store.call("record_open", &json!({"id":opened["id"]}))?;
    let trash = store.call("save", &json!({"title":"Trash","trashed":true}))?;
    db.execute(
        "UPDATE captures SET created_at=unixepoch()-30*86400 WHERE id=?1",
        [trash["id"].as_str().unwrap()],
    )?;

    let first = candidates(&store)?;
    assert_eq!(first, candidates(&store)?);
    let rows = first["captures"].as_array().unwrap();
    assert_eq!(rows.len(), 16);
    let ids: HashSet<_> = rows.iter().map(|row| row["id"].as_str().unwrap()).collect();
    assert_eq!(ids.len(), 16);
    assert!(ids.iter().all(|id| later_insertion_ids.contains(*id)));
    for excluded in [recent, opened, trash] {
        assert!(!ids.contains(excluded["id"].as_str().unwrap()));
    }
    assert!(rows.iter().all(|r| r.as_object().unwrap().len() == 4));
    Ok(())
}

#[test]
fn small_vault_fills_candidates_and_counts_due_later_in_inbox() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    assert_eq!(candidates(&store)?, json!({"captures":[],"inbox_count":0}));
    for (title, triage, due_at, trashed) in [
        ("Inbox", "inbox", None, false),
        ("Expired", "later", Some(1), false),
        ("Pending", "later", Some(4_000_000_000_i64), false),
        ("Archive", "archive", None, false),
        ("Trash", "inbox", None, true),
    ] {
        store.call(
            "save",
            &json!({"title":title,"triage":triage,"due_at":due_at,"trashed":trashed}),
        )?;
    }
    let widget = candidates(&store)?;
    assert_eq!(widget["inbox_count"], 2);
    assert_eq!(widget["captures"].as_array().unwrap().len(), 4);
    assert_eq!(
        widget["inbox_count"],
        store.call("count", &json!({"scope":"inbox"}))?
    );
    Ok(())
}

#[test]
fn covers_are_ordered_managed_images_and_never_paths() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let image = root.path().join("first.PNG");
    let second = root.path().join("second.jpg");
    let pdf = root.path().join("original.pdf");
    for p in [&image, &second, &pdf] {
        fs::write(p, b"fixture")?;
    }
    let original = store.call(
        "save",
        &json!({"title":"Original","kind":"file","file":image}),
    )?;
    let post = store.call(
        "save",
        &json!({"title":"Post","kind":"post","attachments":[
            {"kind":"pdf","path":pdf},{"kind":"image","path":image},{"kind":"image","path":second}
        ]}),
    )?;
    let db = Connection::open(vault.join("scrollable.sqlite3"))?;
    let pdf_capture = store.call("save", &json!({"title":"PDF","kind":"pdf","file":pdf}))?;
    fs::write(vault.join("files/thumb.png"), b"fixture thumbnail")?;
    db.execute(
        "INSERT INTO capture_attachments(capture,position,file,kind) SELECT seq,1,'thumb.png','pdf_thumbnail' FROM captures WHERE id=?1",
        [pdf_capture["id"].as_str().unwrap()],
    )?;
    let bad = store.call(
        "save",
        &json!({"title":"Unsafe","kind":"image","file":image}),
    )?;
    db.execute(
        "UPDATE captures SET file='../first.PNG' WHERE id=?1",
        [bad["id"].as_str().unwrap()],
    )?;
    let widget = candidates(&store)?;
    let rows = widget["captures"].as_array().unwrap();
    let cover = |capture: &Value| {
        &rows.iter().find(|row| row["id"] == capture["id"]).unwrap()["cover_file"]
    };
    let basename = |value: &Value| -> String {
        Path::new(value.as_str().unwrap())
            .file_name()
            .unwrap()
            .to_str()
            .unwrap()
            .to_owned()
    };
    assert_eq!(cover(&original), &json!(basename(&original["file"])));
    assert_eq!(
        cover(&post),
        &json!(basename(&post["attachments"][1]["path"]))
    );
    assert_eq!(cover(&pdf_capture), "thumb.png");
    assert!(cover(&bad).is_null());
    Ok(())
}
