use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{fs, path::Path};

fn sync(store: &Store, folder: &Path) -> Result<Value> {
    store.call("sync", &json!({"path":folder}))
}

#[test]
fn explicit_tags_sync_into_an_empty_vault_and_replay() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let source = Store::open(&root.path().join("source"))?;
    let target = Store::open(&root.path().join("target"))?;
    let idle = sync(&target, &shared)?;
    assert_eq!(target.call("tags", &json!({}))?, json!([]));

    for name in ["Alder", "alder"] {
        source.call("create_tag", &json!({"name": name}))?;
    }
    assert_eq!(sync(&source, &shared)?["tags_published"], 2);

    let folder = shared.join("scrollable-replica-v1/tags-v1");
    for tag in ["Alder", "alder"] {
        let hash = format!("{:x}", Sha256::digest(tag.as_bytes()));
        assert_eq!(
            fs::read(folder.join(format!("{hash}.tag")))?,
            tag.as_bytes()
        );
    }
    let oversized = "x".repeat(501);
    source.call("create_tag", &json!({"name": "Pending"}))?;
    let invalid = [
        ("Trim ", "Trim "),
        ("Pending", "other"),
        (oversized.as_str(), oversized.as_str()),
    ];
    for (address, body) in invalid {
        let hash = format!("{:x}", Sha256::digest(address.as_bytes()));
        fs::write(folder.join(format!("{hash}.tag")), body)?;
    }

    assert_eq!(sync(&source, &shared)?["tags_published"], Value::Null);
    let received = sync(&target, &shared)?;
    assert_eq!(received["tags_applied"], 2);
    assert_eq!(received["applied"], 0);
    assert_eq!(received["invalid"], invalid.len());
    assert_eq!(target.call("tags", &json!({}))?, json!(["Alder", "alder"]));
    for (address, _) in invalid {
        let hash = format!("{:x}", Sha256::digest(address.as_bytes()));
        fs::remove_file(folder.join(format!("{hash}.tag")))?;
    }
    assert_eq!(sync(&source, &shared)?["tags_published"], 1);
    assert_eq!(sync(&target, &shared)?["tags_applied"], 1);
    assert_eq!(sync(&target, &shared)?, idle);
    Ok(())
}

#[cfg(target_os = "macos")]
#[test]
fn guarded_rpc_rejects_replacement_before_creating_replica() -> Result<()> {
    use std::os::macos::fs::MetadataExt;
    use std::os::unix::fs::MetadataExt as UnixMetadataExt;
    let root = tempfile::tempdir()?;
    let folder = root.path().join("shared");
    fs::create_dir(&folder)?;
    let metadata = fs::metadata(&folder)?;
    let identity = json!({"device":metadata.dev(),"inode":metadata.ino(),"birth_sec":metadata.st_birthtime(),"birth_nsec":metadata.st_birthtime_nsec()});
    let vault = Store::open(&root.path().join("vault"))?;
    vault.call("save", &json!({"title":"Synthetic"}))?;
    fs::rename(&folder, root.path().join("old"))?;
    fs::create_dir(&folder)?;
    assert!(vault
        .call("sync_guarded", &json!({"path":folder,"identity":identity}))
        .is_err());
    assert_eq!(fs::read_dir(&folder)?.count(), 0);
    Ok(())
}

#[cfg(target_os = "macos")]
#[test]
fn guarded_peer_reads_catalogs_revisions_and_managed_files() -> Result<()> {
    use std::os::macos::fs::MetadataExt;
    use std::os::unix::fs::MetadataExt as UnixMetadataExt;

    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call("create_tag", &json!({"name":"Design"}))?;
    a.call("add_area", &json!({"name":"Design"}))?;
    a.call("add_space", &json!({"name":"Clips","area":"Design"}))?;
    let file = root.path().join("clip.txt");
    fs::write(&file, b"managed bytes")?;
    let capture = a.call(
        "save",
        &json!({"title":"Synthetic clip","file":file,"space":"Clips","file_picker_source":true}),
    )?;
    let metadata = fs::metadata(&shared)?;
    let identity = json!({"device":metadata.dev(),"inode":metadata.ino(),"birth_sec":metadata.st_birthtime(),"birth_nsec":metadata.st_birthtime_nsec()});
    let exchange =
        |store: &Store| store.call("sync_guarded", &json!({"path":shared,"identity":identity}));
    assert_eq!(exchange(&a)?["tags_published"], 1);
    let received = exchange(&b)?;
    for key in ["areas_applied", "spaces_applied", "tags_applied", "applied"] {
        assert_eq!(received[key], 1, "{key}");
    }
    let row = b.call("read", &json!({"id":capture["id"]}))?;
    assert_eq!(row["source_file_name"], "clip.txt");
    assert_eq!(row["spaces"], json!(["Clips"]));
    assert_eq!(fs::read(row["file"].as_str().unwrap())?, b"managed bytes");
    assert_eq!(
        exchange(&b)?,
        json!({"published":0,"applied":0,"conflicts":0,"invalid":0,"deferred":0})
    );
    Ok(())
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
    let exported = a.call("read", &json!({"id":id}))?;
    assert!(exported["updated_at"].as_i64() > original["updated_at"].as_i64());
    assert_eq!(sync(&a, &shared)?["published"], 1);
    assert_eq!(sync(&b, &shared)?["applied"], 1);
    let received = b.call("read", &json!({"id":id}))?;
    let managed = Path::new(received["file"].as_str().unwrap());
    assert!(managed.starts_with(root.path().join("b").canonicalize()?));
    assert_eq!(fs::read(managed)?, b"immutable attachment");
    let mut expected = exported;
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
fn sync_publishes_automatic_expiry_even_on_a_cached_channel() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let vault = root.path().join("publisher");
    let store = Store::open(&vault)?;
    let row = store.call("save", &json!({"title":"Expired upstream","trashed":true}))?;
    let id = row["id"].as_str().unwrap();
    sync(&store, &shared)?;
    sync(&store, &shared)?;
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    assert_eq!(
        db.query_row("SELECT count(*) FROM replica_inventory", [], |row| row
            .get::<_, i64>(0))?,
        1
    );
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() WHERE id = ?",
        [id],
    )?;
    assert_eq!(sync(&store, &shared)?["deletions_published"], 1);
    let peer = Store::open(&root.path().join("peer"))?;
    assert_eq!(sync(&peer, &shared)?["deletions_applied"], 1);
    assert!(peer.call("read", &json!({"id":id})).is_err());
    Ok(())
}

#[test]
fn sync_applies_an_available_restore_before_expiring_trash() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let vault = root.path().join("publisher");
    let store = Store::open(&vault)?;
    let peer = Store::open(&root.path().join("peer"))?;
    let row = store.call(
        "save",
        &json!({"title":"Restored before deadline","trashed":true}),
    )?;
    let id = row["id"].as_str().unwrap();
    sync(&store, &shared)?;
    sync(&peer, &shared)?;
    peer.call("update", &json!({"id":id,"trashed":false}))?;
    sync(&peer, &shared)?;
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    let revision: i64 = db.query_row(
        "SELECT revision FROM replica_changes WHERE capture_id = ?",
        [id],
        |row| row.get(0),
    )?;
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() WHERE id = ?",
        [id],
    )?;
    // Move only the fixture clock. A real deadline becoming due does not edit the row.
    db.execute(
        "UPDATE replica_changes SET revision = ? WHERE capture_id = ?",
        rusqlite::params![revision, id],
    )?;
    let result = sync(&store, &shared)?;
    assert_eq!(result["applied"], 1);
    assert!(result.get("deletions_published").is_none());
    assert_eq!(store.call("read", &json!({"id":id}))?["trashed"], false);
    Ok(())
}

#[test]
fn permanent_deletion_wins_over_offline_restore_and_old_revisions() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let discarded = a.call(
        "save",
        &json!({"title":"Purge","trashed":true,"body":"old"}),
    )?;
    let id = &discarded["id"];
    let deadline = discarded["trash_expires_at"].as_i64().unwrap() - 86_400;
    let db = rusqlite::Connection::open(root.path().join("a/scrollable.sqlite3"))?;
    db.execute(
        "UPDATE captures SET trash_expires_at = ? WHERE id = ?",
        rusqlite::params![deadline, id.as_str().unwrap()],
    )?;
    drop(db);
    sync(&a, &shared)?;
    sync(&b, &shared)?;
    assert_eq!(
        b.call("read", &json!({"id":id}))?["trash_expires_at"],
        deadline
    );
    b.call(
        "update",
        &json!({"id":id,"title":"Offline restore","trashed":false}),
    )?;
    a.call("delete_trashed", &json!({"ids":[id]}))?;
    assert_eq!(sync(&a, &shared)?["deletions_published"], 1);
    assert_eq!(sync(&b, &shared)?["deletions_applied"], 1);
    let c = Store::open(&root.path().join("c"))?;
    assert_eq!(sync(&c, &shared)?["deletions_applied"], 1);
    for vault in [&a, &b, &c] {
        assert!(vault.call("read", &json!({"id":id})).is_err());
        assert_eq!(vault.call("count", &json!({"scope":"all"}))?, 0);
        assert_eq!(vault.call("count", &json!({"scope":"trash"}))?, 0);
        assert_eq!(sync(vault, &shared)?["conflicts"], 0);
    }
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

#[cfg(target_os = "macos")]
#[test]
#[ignore = "local synthetic run for guarded sync performance"]
fn guarded_sync_at_library_scale() -> Result<()> {
    use std::os::macos::fs::MetadataExt;
    use std::os::unix::fs::MetadataExt as UnixMetadataExt;
    use std::time::Instant;
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    db.execute_batch("WITH RECURSIVE n(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM n WHERE i<12000) INSERT INTO captures(title,kind,body,tags,preference) SELECT 'Capture ' || i,'note',hex(zeroblob(512)),'[]','neutral' FROM n;")?;
    let media = root.path().join("media.bin");
    fs::File::create(&media)?.set_len(64 * 1024 * 1024)?;
    store.call("save", &json!({"title":"Media","file":media}))?;
    let metadata = fs::metadata(&shared)?;
    let identity = json!({"device":metadata.dev(),"inode":metadata.ino(),"birth_sec":metadata.st_birthtime(),"birth_nsec":metadata.st_birthtime_nsec()});
    let sync = || store.call("sync_guarded", &json!({"path":shared,"identity":identity}));
    let first = Instant::now();
    assert_eq!(sync()?["published"], 12001);
    let elapsed = first.elapsed();
    sync()?;
    let cached = Instant::now();
    for _ in 0..5 {
        assert_eq!(
            sync()?,
            json!({"published":0,"applied":0,"conflicts":0,"invalid":0,"deferred":0})
        );
    }
    eprintln!("guarded 12,001 captures (one 64 MiB attachment): initial {elapsed:?}; five unchanged calls {:?}", cached.elapsed());
    Ok(())
}

#[test]
fn sync_preserves_legacy_records_source_metadata_and_reader_article() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let source = Store::open(&root.path().join("source"))?;
    let target = Store::open(&root.path().join("target"))?;
    let url = "https://example.invalid/article";
    let article = json!({"source_url":url,"final_url":url,"text":"Synthetic article"});
    let capture = source.call(
        "save",
        &json!({
            "title":"Original","kind":"link","url":url,"body":"Personal note"
        }),
    )?;
    let id = &capture["id"];

    assert_eq!(sync(&source, &shared)?["published"], 1);
    let records = shared.join("scrollable-replica-v1/records");
    let old_path = fs::read_dir(&records)?.next().unwrap()?.path();
    let old: Value = serde_json::from_slice(&fs::read(old_path)?)?;
    assert!(old["payload"].get("source_metadata").is_none());
    assert_eq!(old["payload"].get("device_name"), capture.get("device_name"));
    assert_eq!(sync(&target, &shared)?["invalid"], 0);
    assert_eq!(target.call("read", &json!({"id":id}))?, capture);
    assert_eq!(sync(&target, &shared)?["published"], 0);

    let csv = root.path().join("origin.csv");
    let expected_origin = capture["device_name"].as_str().unwrap_or("Fixture Mac");
    let capture_id = id.as_str().unwrap();
    for origin in ["Fixture Mac", "Other Mac"] {
        fs::write(
            &csv,
            format!("capture_id,type,device_name\n{capture_id},link,{origin}\n"),
        )?;
        let update = json!({"path":csv,"duplicates":"update"});
        assert_eq!(source.call("csv_import", &update)?["imported"], 1);
        assert_eq!(
            source.call("read", &json!({"id":id}))?["device_name"],
            expected_origin
        );
    }

    source.call(
        "agent_update",
        &json!({"id":id,"description":"Summary","source_app":"Synthetic browser"}),
    )?;
    source.call(
        "save_reader_article",
        &json!({
            "id":id,"source_url":url,"final_url":url,"text":"Synthetic article"
        }),
    )?;
    assert_eq!(sync(&source, &shared)?["published"], 1);
    assert_eq!(sync(&target, &shared)?["applied"], 1);
    let imported = target.call("read", &json!({"id":id}))?;
    assert_eq!(imported["description"], "Summary");
    assert_eq!(imported["source_app"], "Synthetic browser");
    assert_eq!(imported["device_name"], expected_origin);
    assert_eq!(imported["body"], "Personal note");
    assert_eq!(target.call("reader_article", &json!({"id":id}))?, article);

    let path = root.path().join("backup");
    target.call("backup", &json!({"path":path}))?;
    let backup = Store::open(&path)?;
    assert_eq!(backup.call("read", &json!({"id":id}))?, imported);
    assert_eq!(backup.call("reader_article", &json!({"id":id}))?, article);

    // An older client can publish an edit without knowing about the metadata field.
    let (head_path, mut legacy_edit) = fs::read_dir(&records)?
        .map(|entry| -> Result<_> {
            let path = entry?.path();
            let revision: Value = serde_json::from_slice(&fs::read(&path)?)?;
            Ok((path, revision))
        })
        .collect::<Result<Vec<_>>>()?
        .into_iter()
        .find(|(_, revision)| revision["generation"] == 1)
        .unwrap();
    legacy_edit["parent"] = json!(head_path.file_stem().unwrap().to_str().unwrap());
    legacy_edit["generation"] = json!(2);
    legacy_edit["payload"]["title"] = json!("Legacy edit");
    legacy_edit["payload"]
        .as_object_mut()
        .unwrap()
        .remove("source_metadata");
    assert_eq!(
        legacy_edit["payload"]
            .as_object_mut()
            .unwrap()
            .remove("device_name"),
        Some(json!(expected_origin))
    );
    legacy_edit["payload"]
        .as_object_mut()
        .unwrap()
        .remove("updated_at");
    let bytes = serde_json::to_vec(&legacy_edit)?;
    fs::write(
        records.join(format!("{:x}.json", Sha256::digest(&bytes))),
        bytes,
    )?;
    for store in [&source, &target] {
        assert_eq!(sync(store, &shared)?["applied"], 1);
        let received = store.call("read", &json!({"id":id}))?;
        assert_eq!(received["title"], "Legacy edit");
        assert_eq!(received["description"], "Summary");
        assert_eq!(received["source_app"], "Synthetic browser");
        assert_eq!(received["device_name"], expected_origin);
        assert_eq!(store.call("reader_article", &json!({"id":id}))?, article);
        assert_eq!(sync(store, &shared)?["published"], 0);
    }

    target.call(
        "agent_update",
        &json!({"id":id,"description":null,"source_app":null}),
    )?;
    assert_eq!(sync(&target, &shared)?["published"], 1);
    assert_eq!(sync(&source, &shared)?["applied"], 1);
    let cleared = source.call("read", &json!({"id":id}))?;
    assert!(cleared["source_app"].is_null() && cleared["description"].is_null());
    assert_eq!(source.call("reader_article", &json!({"id":id}))?, article);
    assert_eq!(sync(&source, &shared)?["published"], 0);
    Ok(())
}

#[test]
fn capture_update_time_syncs_but_open_time_stays_local() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let source = Store::open(&root.path().join("source"))?;
    let target = Store::open(&root.path().join("target"))?;
    let saved = source.call("save", &json!({"title":"Timestamp fixture"}))?;
    let key = json!({"id":saved["id"]});
    source.call("record_open", &key)?;
    assert_eq!(sync(&source, &shared)?["published"], 1);
    assert_eq!(sync(&target, &shared)?["applied"], 1);
    assert_eq!(target.call("read", &key)?, saved);

    target.call("record_open", &key)?;
    let local_open = target.call("read", &key)?["opened_at"].clone();
    assert!(local_open.is_i64());
    assert_eq!(sync(&target, &shared)?["published"], 0);
    let changed = source.call("update", &json!({"id":saved["id"],"title":"Edited"}))?;
    assert!(changed["updated_at"].as_i64() > saved["updated_at"].as_i64());
    assert_eq!(sync(&source, &shared)?["published"], 1);
    assert_eq!(sync(&target, &shared)?["applied"], 1);
    let mut expected = changed;
    expected["opened_at"] = local_open;
    assert_eq!(target.call("read", &key)?, expected);
    assert_eq!(sync(&target, &shared)?["published"], 0);
    assert_eq!(sync(&target, &shared)?["applied"], 0);
    Ok(())
}
