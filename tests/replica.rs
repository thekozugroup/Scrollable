use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{fs, path::Path};

fn sync(store: &Store, folder: &Path) -> Result<Value> {
    store.call("sync", &json!({"path":folder}))
}

#[test]
fn exchanges_offline_edits_attachments_annotations_and_trash() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let file = root.path().join("clip.txt");
    fs::write(&file, b"immutable attachment")?;
    let original = a.call(
        "save",
        &json!({"title":"Captured","file":file,"body":"Original",
        "tags":["one","two"],"spaces":["A","B"],"preference":"like"}),
    )?;
    let id = &original["id"];
    let note = a.call(
        "add_annotation",
        &json!({"id":id,"kind":"comment","text":"Note"}),
    )?;
    assert_eq!(sync(&a, &shared)?["published"], 1);
    assert_eq!(sync(&b, &shared)?["applied"], 1);
    let received = b.call("read", &json!({"id":id}))?;
    let managed = Path::new(received["file"].as_str().unwrap());
    assert!(managed.starts_with(root.path().join("b").canonicalize()?));
    assert_eq!(fs::read(managed)?, b"immutable attachment");
    let mut expected = original.clone();
    expected["file"] = received["file"].clone();
    expected["attachments"][0]["path"] = received["file"].clone();
    assert_eq!(received, expected);
    assert_eq!(b.call("annotations", &json!({"id":id}))?, json!([note]));

    b.call(
        "update",
        &json!({"id":id,"body":"B","trashed":true,"preference":"dislike"}),
    )?;
    b.call("delete_annotation", &json!({"id":id,"key":note["key"]}))?;
    let unrelated = a.call("save", &json!({"title":"A offline"}))?;
    sync(&b, &shared)?;
    sync(&a, &shared)?;
    let saved = a.call("read", &json!({"id":id}))?;
    assert_eq!(saved["body"], "B");
    assert_eq!(saved["trashed"], true);
    assert_eq!(saved["preference"], "dislike");
    assert_eq!(a.call("annotations", &json!({"id":id}))?, json!([]));
    sync(&b, &shared)?;
    assert_eq!(b.call("read", &json!({"id":unrelated["id"]}))?, unrelated);
    assert_eq!(
        sync(&a, &shared)?,
        json!({"applied":0,"published":0,"conflicts":0,"invalid":0,"deferred":0})
    );
    Ok(())
}

#[test]
fn concurrent_publication_keeps_both_conflicting_heads() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let saved = a.call("save", &json!({"title":"Base"}))?;
    let id = &saved["id"];
    sync(&a, &shared)?;
    sync(&b, &shared)?;
    a.call("update", &json!({"id":id,"title":"From A","body":"A"}))?;
    b.call("update", &json!({"id":id,"title":"From B","body":"B"}))?;
    let barrier = std::sync::Barrier::new(2);
    let b = std::thread::scope(|scope| -> Result<_> {
        let destination = &shared;
        let start = &barrier;
        let worker = scope.spawn(move || {
            start.wait();
            sync(&b, destination)?;
            Ok::<_, anyhow::Error>(b)
        });
        barrier.wait();
        sync(&a, &shared)?;
        worker.join().unwrap()
    })?;
    let c = Store::open(&root.path().join("c"))?;
    for store in [&a, &b, &c] {
        sync(store, &shared)?;
        let rows = store.call("list", &json!({"sort":"title"}))?;
        let rows = rows.as_array().unwrap();
        assert_eq!(rows.len(), 2);
        assert!(rows.iter().any(|capture| capture["body"] == "A"));
        assert!(rows.iter().any(|capture| capture["body"] == "B"));
        assert_eq!(
            rows.iter()
                .filter(|capture| capture["title"].as_str().unwrap().contains("Sync conflict"))
                .count(),
            1
        );
        assert_eq!(sync(store, &shared)?["conflicts"], 0);
    }
    Ok(())
}

#[test]
fn validates_remote_entries_and_defers_missing_objects() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let file = root.path().join("document.txt");
    fs::write(&file, "original")?;
    let saved = a.call("save", &json!({"title":"Base","file":file}))?;
    let id = &saved["id"];
    sync(&a, &shared)?;
    let replica = shared.join("scrollable-replica-v1");
    let records = replica.join("records");
    let parent = fs::read_dir(&records)?.next().unwrap()?.path();
    a.call("update", &json!({"id":id,"title":"Second"}))?;
    sync(&a, &shared)?;
    let backup = root.path().join("held-parent");
    fs::rename(&parent, &backup)?;
    let blobs = replica.join("blobs");
    let blob = fs::read_dir(&blobs)?.next().unwrap()?.path();

    fs::write(records.join("unsafe.json"), "bad name")?;
    let malformed = br#"{"id":"unexpected"}"#;
    fs::write(
        records.join(format!("{:x}.json", Sha256::digest(malformed))),
        malformed,
    )?;
    #[cfg(unix)]
    std::os::unix::fs::symlink(&backup, records.join(format!("{}.json", "a".repeat(64))))?;
    let held = root.path().join("held-blob");
    fs::rename(&blob, &held)?;

    let unavailable = sync(&b, &shared)?;
    assert_eq!(unavailable["invalid"], 3);
    assert!(unavailable["deferred"].as_u64().unwrap() > 0);
    fs::rename(&backup, &parent)?;
    assert_eq!(sync(&b, &shared)?["deferred"], 1);
    assert_eq!(b.call("count", &json!({}))?, 0);
    fs::rename(held, blob)?;
    assert_eq!(sync(&b, &shared)?["applied"], 1);
    assert_eq!(b.call("read", &json!({"id":id}))?["title"], "Second");
    Ok(())
}

#[test]
fn cached_sync_detects_space_rename_and_annotation_mutations() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let saved = a.call("save", &json!({"title":"Capture","spaces":["Old","Other"]}))?;
    let id = &saved["id"];
    sync(&a, &shared)?;
    sync(&a, &shared)?;
    sync(&b, &shared)?;
    sync(&b, &shared)?;
    a.call("rename_space", &json!({"name":"Old","new_name":"Renamed"}))?;
    let note = a.call(
        "add_annotation",
        &json!({"id":id,"kind":"comment","text":"New"}),
    )?;
    assert_eq!(sync(&a, &shared)?["published"], 1);
    assert_eq!(sync(&b, &shared)?["applied"], 1);
    assert_eq!(
        b.call("read", &json!({"id":id}))?["spaces"],
        json!(["Renamed", "Other"])
    );
    assert_eq!(b.call("annotations", &json!({"id":id}))?, json!([note]));
    assert_eq!(sync(&b, &shared)?["published"], 0);
    Ok(())
}

#[test]
#[ignore = "local synthetic run for sync performance"]
fn unchanged_sync_at_library_scale() -> Result<()> {
    use std::time::Instant;

    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    db.execute_batch(
        "WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<12000)
         INSERT INTO captures(title,kind,body,tags,preference)
         SELECT 'Capture ' || i,'note',hex(zeroblob(512)),'[]','neutral' FROM n;",
    )?;
    let media = root.path().join("media.bin");
    fs::File::create(&media)?.set_len(64 * 1024 * 1024)?;
    store.call("save", &json!({"title":"Media","file":media}))?;
    let first = Instant::now();
    assert_eq!(sync(&store, &shared)?["published"], 12001);
    let first_elapsed = first.elapsed();
    sync(&store, &shared)?;
    let cached = Instant::now();
    for _ in 0..5 {
        assert_eq!(
            sync(&store, &shared)?,
            json!({"published":0,"applied":0,"conflicts":0,"invalid":0,"deferred":0})
        );
    }
    eprintln!("12,001 captures (one 64 MiB attachment): initial {first_elapsed:?}; five unchanged calls {:?}",
        cached.elapsed());
    Ok(())
}
