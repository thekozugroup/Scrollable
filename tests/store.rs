use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::{fs, path::Path};

#[test]
fn explicit_tag_exists_without_captures_and_survives_reopen() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    assert!(store.call("create_tag", &json!({"name":" "})).is_err());
    for name in ["  Alder  ", "Alder"] {
        assert_eq!(store.call("create_tag", &json!({"name":name}))?, "Alder");
    }
    let capture = store.call("save", &json!({"title":"Fixture","tags":["Alder","Birch"]}))?;
    assert_eq!(store.call("tags", &json!({}))?, json!(["Alder", "Birch"]));
    store.call("update", &json!({"id":capture["id"],"tags":[]}))?;
    drop(store);
    let reopened = Store::open(vault.path())?;
    let page = reopened.call("library_page", &json!({"scope":"favorites","tag":"Alder"}))?;
    assert_eq!(page["total"], 0);
    assert_eq!(page["tags"], json!(["Alder"]));
    Ok(())
}

#[test]
fn search_filters_pagination_and_restore_survive_reopen() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    assert_eq!(
        store.call("add_space", &json!({"name":"Empty"}))?,
        json!(["Empty"])
    );
    let first = store.call(
        "save",
        &json!({
            "title":"Café recipe", "body":"Espresso and milk", "url":"https://example.org",
            "space":"Recipes", "tags":[" Coffee ", "Coffee", "Drinks"], "preference":"like"
        }),
    )?;
    let second = store.call("save", &json!({"title":"Cafe review", "kind":"note"}))?;
    let id = &first["id"];
    assert_eq!(first["tags"], json!(["Coffee", "Drinks"]));
    assert_eq!(first["kind"], "link");
    assert_eq!(first["inbox"], true);
    assert!(first["created_at"].is_i64());
    assert_eq!(store.call("tags", &json!({}))?, json!(["Coffee", "Drinks"]));
    assert_eq!(
        store.call("list", &json!({"query":"caf", "limit":1}))?,
        json!([second])
    );
    assert_eq!(
        store.call("list", &json!({"query":"caf", "limit":1, "offset":1}))?,
        json!([first])
    );
    assert_eq!(
        store.call(
            "list",
            &json!({
                "query":"CAF espr", "scope":"inbox", "space":"Recipes", "kind":"link",
                "tag":"Coffee", "preference":"like"
            })
        )?,
        json!([first])
    );
    assert_eq!(store.call("count", &json!({"query":"cafe"}))?, 1);
    assert_eq!(store.call("count", &json!({"query":"\""}))?, 2);

    let trashed = store.call(
        "update",
        &json!({
            "id":id, "body":"Cold brew", "trashed":true, "favorite":true, "inbox":false,
            "tags":["Updated"], "preference":"dislike"
        }),
    )?;
    assert_eq!(
        store.call("list", &json!({"query":"espresso", "scope":"trash"}))?,
        json!([])
    );
    assert_eq!(
        store.call("list", &json!({"query":"brew", "scope":"trash"}))?,
        json!([trashed])
    );
    assert_eq!(
        store.call("list", &json!({"query":"brew", "scope":"favorites"}))?,
        json!([])
    );
    assert_eq!(store.call("tags", &json!({}))?, json!(["Updated"]));
    drop(store);

    let store = Store::open(vault.path())?;
    assert_eq!(store.call("read", &json!({"id":id}))?, trashed);
    let restored = store.call("update", &json!({"id":id, "trashed":false}))?;
    assert_eq!(
        store.call("list", &json!({"scope":"favorites", "tag":"Updated"}))?,
        json!([restored])
    );
    assert_eq!(
        store.call("list", &json!({"scope":"inbox"}))?,
        json!([second])
    );

    assert_eq!(
        store.call(
            "rename_space",
            &json!({"name":"Recipes", "new_name":"Drinks"})
        )?,
        json!(["Drinks", "Empty"])
    );
    assert_eq!(store.call("read", &json!({"id":id}))?["space"], "Drinks");
    assert_eq!(store.call("read", &json!({"id":id}))?["space"], "Drinks");
    assert_eq!(
        store.call("delete_space", &json!({"name":"Drinks"}))?,
        json!(["Empty"])
    );
    assert!(store.call("read", &json!({"id":id}))?["space"].is_null());
    Ok(())
}

#[test]
fn attachments_are_managed_and_failed_updates_roll_back() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let source = vault.path().join("example.txt");
    fs::write(&source, b"first file")?;
    let store = Store::open(vault.path())?;
    let saved = store.call("save", &json!({"title":"File", "file":source}))?;
    let id = &saved["id"];
    let managed = Path::new(saved["file"].as_str().unwrap());
    assert!(managed.is_absolute());
    assert!(managed.starts_with(vault.path().canonicalize()?.join("files")));
    assert_eq!(managed.extension().unwrap(), "txt");
    assert_eq!(saved["kind"], "file");
    fs::write(&source, b"second file")?;

    assert!(store
        .call(
            "update",
            &json!({
                "id":id, "file":source, "space":"Rollback", "preference":"wrong"
            })
        )
        .is_err());
    assert_eq!(store.call("spaces", &json!({}))?, json!([]));
    assert_eq!(store.call("read", &json!({"id":id}))?, saved);
    assert_eq!(fs::read(managed)?, b"first file");
    assert_eq!(fs::read_dir(managed.parent().unwrap())?.count(), 1);

    let updated = store.call("update", &json!({"id":id, "file":source}))?;
    fs::remove_file(source)?;
    drop(store);
    let store = Store::open(vault.path())?;
    assert_eq!(store.call("read", &json!({"id":id}))?, updated);
    assert_eq!(fs::read(updated["file"].as_str().unwrap())?, b"second file");
    assert!(store.call("update", &json!({"id":id,"file":null}))?["file"].is_null());
    assert!(store.call("list", &json!({"limit":-1})).is_err());
    Ok(())
}

#[test]
fn managed_images_keep_a_durable_name() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let source = vault.path().join(".tmp-photo.jpg");
    fs::write(&source, b"not a decoded jpeg")?;
    let saved = Store::open(vault.path())?.call(
        "save",
        &json!({"title":"Photo","kind":"image","file":&source}),
    )?;
    let managed = Path::new(saved["file"].as_str().unwrap());
    let name = managed.file_name().unwrap().to_str().unwrap();
    assert!(name.starts_with("file-") && name.ends_with(".jpg"), "{name}");
    assert!(!name.contains(".tmp"), "{name}");
    assert_eq!(saved["attachments"][0]["original_filename"], ".tmp-photo.jpg");
    assert_eq!(fs::read(managed)?, b"not a decoded jpeg");
    Ok(())
}

#[test]
fn simultaneous_patches_keep_both_changes() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let capture = store.call("save", &json!({"title":"Concurrent"}))?;
    let id = &capture["id"];
    let barrier = std::sync::Barrier::new(2);
    std::thread::scope(|threads| {
        let worker = threads.spawn(|| {
            let other = Store::open(vault.path()).unwrap();
            barrier.wait();
            other
                .call("update", &json!({"id":id,"favorite":true}))
                .unwrap();
        });
        barrier.wait();
        store
            .call("update", &json!({"id":id,"preference":"like"}))
            .unwrap();
        worker.join().unwrap();
    });
    let updated = store.call("read", &json!({"id":id}))?;
    assert_eq!(updated["favorite"], true);
    assert_eq!(updated["preference"], "like");
    Ok(())
}

#[test]
fn migrates_existing_capture_membership_and_triage() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3"))?;
    db.execute_batch(include_str!("../src/store.sql"))?;
    db.execute_batch(
        "INSERT INTO spaces(name) VALUES ('Original');
         INSERT INTO captures(id, title, kind, body, space, tags, preference, inbox, trashed)
         VALUES ('old', 'Migration title', 'note', 'original body', 'Original', '[\"old tag\"]',
                 'like', 0, 1);",
    )?;
    drop(db);
    let store = Store::open(vault.path())?;
    let capture = store.call("read", &json!({"id":"old"}))?;
    assert_eq!(capture["space"], "Original");
    assert_eq!(capture["spaces"], json!(["Original"]));
    assert_eq!(capture["triage"], "archive");
    assert_eq!(capture["inbox"], false);
    assert_eq!(capture["due_at"], serde_json::Value::Null);
    assert_eq!(
        store.call(
            "list",
            &json!({"query":"Migration","tag":"old tag","space":"Original","scope":"trash"})
        )?,
        json!([capture])
    );
    Ok(())
}

#[test]
fn memberships_areas_and_triage_merge_transactionally() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    assert_eq!(
        store.call("add_area", &json!({"name":"Work"}))?,
        json!([{"name":"Work","spaces":[]}])
    );
    assert!(store
        .call("add_space", &json!({"name":"Rollback","area":"Missing"}))
        .is_err());
    assert_eq!(store.call("spaces", &json!({}))?, json!([]));
    for name in ["Primary", "Secondary"] {
        store.call("add_space", &json!({"name":name,"area":"Work"}))?;
    }
    let saved = store.call(
        "save",
        &json!({
            "title":"Scheduled task","spaces":["Primary","Secondary","Primary"],
            "triage":"later","due_at":4102444800_i64
        }),
    )?;
    let id = &saved["id"];
    assert_eq!(saved["space"], "Primary");
    assert_eq!(saved["spaces"], json!(["Primary", "Secondary"]));
    assert_eq!(saved["inbox"], false);
    assert_eq!(store.call("list", &json!({
        "scope":"later","query":"scheduled","area":"Work","space":"Secondary","due_before":4102444800_i64
    }))?, json!([saved]));
    assert_eq!(
        store.call(
            "list",
            &json!({"triage":"later","due_before":4102444799_i64})
        )?,
        json!([])
    );
    assert!(store
        .call(
            "update",
            &json!({
                "id":id,"spaces":["Rollback"],"triage":"never","due_at":42
            })
        )
        .is_err());
    assert_eq!(store.call("read", &json!({"id":id}))?, saved);

    let updated = store.call(
        "update",
        &json!({"id":id,"space":"Replacement","inbox":false}),
    )?;
    assert_eq!(updated["spaces"], json!(["Replacement", "Secondary"]));
    assert_eq!(updated["triage"], "later");
    store.call(
        "rename_space",
        &json!({"name":"Secondary","new_name":"Renamed"}),
    )?;
    store.call("delete_space", &json!({"name":"Replacement"}))?;
    let updated = store.call("update", &json!({"id":id,"triage":"archive","due_at":null}))?;
    assert_eq!(updated["space"], "Renamed");
    assert_eq!(updated["spaces"], json!(["Renamed"]));
    assert!(updated["due_at"].is_null());
    assert_eq!(updated["created_at"], saved["created_at"]);
    assert_eq!(
        store.call("list", &json!({"scope":"archive","area":"Work"}))?,
        json!([updated])
    );
    assert_eq!(
        store.call("list_areas", &json!({}))?,
        json!([{"name":"Work","spaces":["Primary","Renamed"]}])
    );
    let updated = store.call("update", &json!({"id":id,"spaces":[],"inbox":true}))?;
    assert_eq!(updated["triage"], "inbox");
    assert!(updated["space"].is_null());
    assert_eq!(updated["spaces"], json!([]));
    Ok(())
}

#[test]
fn annotations_migrate_and_concurrent_adds_preserve_capture() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3"))?;
    db.execute_batch(include_str!("../src/store.sql"))?;
    db.execute_batch(include_str!("../src/store_v2.sql"))?;
    db.execute_batch(
        "INSERT INTO captures(id,title,kind,body,tags,preference)
         VALUES ('existing','Title','note','Body','[]','like')",
    )?;
    drop(db);

    let store = Store::open(vault.path())?;
    let before = store.call("read", &json!({"id":"existing"}))?;
    let barrier = std::sync::Barrier::new(2);
    let comment = std::thread::scope(|threads| -> Result<_> {
        let other = Store::open(vault.path())?;
        let worker_barrier = &barrier;
        let worker = threads.spawn(move || {
            worker_barrier.wait();
            other.call(
                "add_annotation",
                &json!({"id":"existing","kind":"comment","text":"Comment"}),
            )
        });
        barrier.wait();
        store.call("add_annotation", &json!({
            "id":"existing","kind":"highlight","text":"","quote":"Body","page":0,"start":0,"length":4
        }))?;
        worker.join().unwrap()
    })?;
    assert!(store
        .call(
            "add_annotation",
            &json!({
                "id":"existing","kind":"comment","text":"Bad range","start":0
            })
        )
        .is_err());
    assert!(store
        .call(
            "add_annotation",
            &json!({
                "id":"missing","kind":"comment","text":"Missing capture"
            })
        )
        .is_err());
    drop(store);

    let store = Store::open(vault.path())?;
    let annotations = store.call("annotations", &json!({"id":"existing"}))?;
    assert_eq!(annotations.as_array().unwrap().len(), 2);
    let after = store.call("read", &json!({"id":"existing"}))?;
    assert!(after["updated_at"].as_i64() > before["updated_at"].as_i64());
    let mut expected = before;
    expected["updated_at"] = after["updated_at"].clone();
    assert_eq!(after, expected);
    assert!(store
        .call(
            "delete_annotation",
            &json!({"id":"other","key":comment["key"]})
        )
        .is_err());
    assert!(store
        .call(
            "delete_annotation",
            &json!({"id":"existing","key":comment["key"]})
        )?
        .is_null());
    let remaining = store.call("annotations", &json!({"id":"existing"}))?;
    assert_eq!(remaining[0]["quote"], "Body");
    assert_eq!(remaining.as_array().unwrap().len(), 1);
    Ok(())
}

#[test]
fn backup_restores_snapshot_with_attachments_and_annotations() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source.txt");
    fs::write(&source, b"original")?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let capture = store.call("save", &json!({"title":"Backup search","file":source}))?;
    let id = &capture["id"];
    let annotation = store.call(
        "add_annotation",
        &json!({"id":id,"kind":"comment","text":"Saved"}),
    )?;
    let destination = root.path().join("backup");
    assert_eq!(
        store.call("backup", &json!({"path":destination}))?["attachments"],
        1
    );
    assert!(store.call("backup", &json!({"path":destination})).is_err());
    assert!(store
        .call("backup", &json!({"path":vault.join("nested")}))
        .is_err());
    store.call("update", &json!({"id":id,"title":"Changed","file":null}))?;
    store.call(
        "delete_annotation",
        &json!({"id":id,"key":annotation["key"]}),
    )?;

    let restored = Store::open(&destination)?;
    let matches = restored.call("list", &json!({"query":"backup"}))?;
    assert_eq!(matches[0]["id"], *id);
    assert_eq!(matches[0]["title"], "Backup search");
    let file = Path::new(matches[0]["file"].as_str().unwrap());
    assert!(file.starts_with(destination.canonicalize()?));
    assert_eq!(fs::read(file)?, b"original");
    assert_eq!(
        restored.call("annotations", &json!({"id":id}))?,
        json!([annotation])
    );

    let second = store.call("save", &json!({"title":"Missing attachment","file":source}))?;
    fs::remove_file(second["file"].as_str().unwrap())?;
    let failed = root.path().join("failed");
    assert!(store.call("backup", &json!({"path":failed})).is_err());
    assert!(!failed.exists());
    assert!(fs::read_dir(root.path())?.all(|entry| !entry
        .unwrap()
        .file_name()
        .to_string_lossy()
        .starts_with(".scrollable-backup-")));
    Ok(())
}

#[test]
fn backup_attachment_matches_concurrent_capture_version() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let source = root.path().join("data.txt");
    fs::write(&source, "before")?;
    let store = Store::open(&vault)?;
    let saved = store.call("save", &json!({"title":"before","file":source}))?;
    let id = &saved["id"];
    fs::write(&source, "after")?;
    let destination = root.path().join("backup");
    let barrier = std::sync::Barrier::new(2);
    std::thread::scope(|threads| -> Result<()> {
        let writer = Store::open(&vault)?;
        let worker_barrier = &barrier;
        let source = &source;
        let worker = threads.spawn(move || {
            worker_barrier.wait();
            writer.call("update", &json!({"id":id,"title":"after","file":source}))
        });
        barrier.wait();
        store.call("backup", &json!({"path":destination}))?;
        worker.join().unwrap()?;
        Ok(())
    })?;
    let copy = Store::open(&destination)?.call("read", &json!({"id":id}))?;
    assert_eq!(
        fs::read_to_string(copy["file"].as_str().unwrap())?,
        copy["title"].as_str().unwrap()
    );
    Ok(())
}

#[test]
fn vault_sort_count_and_page_limits() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let mut saved = Vec::new();
    for index in 0..105 {
        let capture = store.call(
            "save",
            &json!({
                "title":format!("Title {:03}", 104 - index),
                "tags":[if index % 2 == 0 { "even" } else { "odd" }]
            }),
        )?;
        saved.push(capture);
    }
    let newest = store.call("list", &json!({}))?;
    assert_eq!(newest.as_array().unwrap().len(), 100);
    assert_eq!(newest[0], saved[104]);
    assert_eq!(
        store.call("list", &json!({"sort":"oldest","limit":2}))?,
        json!([saved[0], saved[1]])
    );
    assert_eq!(
        store.call("list", &json!({"sort":"title","limit":2}))?,
        json!([saved[104], saved[103]])
    );
    assert_eq!(
        store.call(
            "count",
            &json!({"query":"title","tag":"even","limit":1,"offset":99})
        )?,
        53
    );
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    assert!(store.call("list", &json!({"limit":1001})).is_err());

    let shuffled = store.call("list", &json!({"sort":"shuffle","seed":-19,"limit":105}))?;
    drop(store);
    let store = Store::open(vault.path())?;
    let mut paged = Vec::new();
    for offset in (0..105).step_by(17) {
        let page = store.call(
            "list",
            &json!({"sort":"shuffle","seed":-19,"limit":17,"offset":offset}),
        )?;
        paged.extend(page.as_array().unwrap().iter().cloned());
    }
    assert_eq!(shuffled, json!(paged));
    assert_ne!(
        shuffled,
        store.call("list", &json!({"sort":"shuffle","seed":20,"limit":105}))?
    );
    assert_eq!(
        store.call("list", &json!({"sort":"shuffle","limit":2}))?,
        store.call("list", &json!({"sort":"shuffle","seed":0,"limit":2}))?
    );
    Ok(())
}

#[test]
fn search_relevance_is_stable_for_pages_and_select_all() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let title = store.call("save", &json!({"title":"Celadon ceramic","body":"pottery"}))?;
    let older = store.call(
        "save",
        &json!({"title":"Glaze study","body":"celadon glaze"}),
    )?;
    let newer = store.call(
        "save",
        &json!({"title":"Surface finish","body":"celadon finish"}),
    )?;
    for query in ["celad", "celadon"] {
        let expected = json!([title["id"], newer["id"], older["id"]]);
        assert_eq!(store.call("list_ids", &json!({"query":query}))?, expected);
        let first = store.call("list", &json!({"query":query,"limit":1}))?;
        let rest = store.call("list", &json!({"query":query,"limit":2,"offset":1}))?;
        assert_eq!(first[0]["id"], title["id"]);
        assert_eq!(rest[0]["id"], newer["id"]);
        assert_eq!(rest[1]["id"], older["id"]);
        assert_eq!(
            store.call("list_ids", &json!({"query":query,"sort":"newest"}))?,
            json!([newer["id"], older["id"], title["id"]])
        );
        assert_eq!(
            store.call("list_ids", &json!({"query":query,"sort":"oldest"}))?,
            json!([title["id"], older["id"], newer["id"]])
        );
    }
    Ok(())
}

#[test]
fn quick_search_matches_ordinary_and_smart_spaces_and_limits_collection_results() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    store.call("add_space", &json!({"name":"Indigo Studio","color":"#385833"}))?;
    store.call("add_space", &json!({"name":"Indigo Empty"}))?;
    let spaces = store.call("space_details", &json!({}))?;
    let space = &spaces[1]["id"];
    let member = store.call("save", &json!({"title":"Paper","body":"folded sketch","spaces":[space]}))?;
    store.call("save", &json!({"title":"Outside","body":"folded sketch"}))?;
    let smart = store.call("add_smart_view", &json!({"name":"Indigo Study","filters":{"query":"folded","spaces":[space]}}))?;

    let matches = store.call("quick_search", &json!({"query":"indigo"}))?;
    let destinations: Vec<_> = matches["destinations"].as_array().unwrap().iter()
        .filter(|destination| matches!(destination["kind"].as_str(), Some("space" | "smart")))
        .collect();
    assert_eq!(destinations.len(), 3);
    assert_eq!(destinations[0]["name"], "Indigo Empty");
    assert_eq!(destinations[1]["id"], space.clone());
    assert_eq!(destinations[1]["color"], "#385833");
    assert_eq!(destinations[2]["id"], smart["id"]);
    assert_eq!(destinations[2]["filters"]["query"], "folded");
    assert_eq!(matches["captures"][0]["id"], member["id"]);
    assert!(store.call("list", &json!({"query":"indigo"}))?.as_array().unwrap().is_empty());

    for query in ["in", "indigo sketch"] {
        let matched = store.call("quick_search", &json!({"query":query}))?;
        assert_eq!(matched["captures"][0]["id"], member["id"]);
    }
    let scoped = store.call("quick_search", &json!({"query":"paper","filters":smart["filters"]}))?;
    assert_eq!(scoped["captures"].as_array().unwrap().len(), 1);
    assert_eq!(scoped["captures"][0]["id"], member["id"]);
    assert_eq!(scoped["destinations"], json!([]));
    let chips = json!([{"space":space}, smart["filters"], {"query":"sketch"}]);
    let intersected = store.call("quick_search", &json!({"query":"in","chips":chips}))?;
    assert_eq!(intersected["captures"].as_array().unwrap().len(), 1);
    assert_eq!(intersected["captures"][0]["id"], member["id"]);
    assert_eq!(intersected["destinations"].as_array().unwrap().iter()
        .filter(|destination| matches!(destination["kind"].as_str(), Some("space" | "smart")))
        .count(), 3);
    let disjoint = store.call("quick_search", &json!({"chips":[{"space":space},{"space":spaces[0]["id"]}]}))?;
    assert_eq!(disjoint["captures"], json!([]));
    assert!(store.call("quick_search", &json!({"chips":[{"quick_search_filters":[]}]})).is_err());
    assert_eq!(store.call("quick_search", &json!({"query":"outside","space":space}))?["captures"], json!([]));
    store.call("rename_space", &json!({"name":space,"new_name":"Celadon Studio"}))?;
    assert_eq!(store.call("quick_search", &json!({"query":"indigo sketch"}))?["captures"], json!([]));
    assert_eq!(store.call("quick_search", &json!({"query":"celadon"}))?["captures"][0]["id"], member["id"]);
    store.call("update", &json!({"id":member["id"],"spaces":[]}))?;
    assert_eq!(store.call("quick_search", &json!({"query":"celadon"}))?["captures"], json!([]));
    Ok(())
}

#[test]
fn quick_search_suggests_and_applies_builtin_and_tag_filters() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let red = store.call("save_sampled_color", &json!({"color":"#FF0000"}))?;
    let blue = store.call("save_sampled_color", &json!({"color":"#007AFF"}))?;
    let text = store.call("save", &json!({
        "title":"Red field notes","body":"Red text","tags":["QA field"],"favorite":true,
    }))?;
    let search = |query| store.call("quick_search", &json!({"query":query}));
    let find_filter = |result: &serde_json::Value, id: &str| {
        result["destinations"].as_array().unwrap().iter()
            .find(|item| item["id"] == id).unwrap()["filters"].clone()
    };

    let color = search("red")?;
    assert_eq!(color["destinations"][0]["name"], "Red");
    assert_eq!(color["destinations"][1]["name"], "Reddit");
    assert_eq!(color["captures"][0]["id"], red["capture"]["id"]);
    assert_eq!(color["captures"][1]["id"], text["id"]);
    assert_eq!(search("color:red")?["captures"].as_array().unwrap().len(), 1);
    assert_eq!(search("\"red\"")?["captures"][0]["id"], text["id"]);
    assert_eq!(search("#f00")?["destinations"][0]["name"], "#FF0000");
    assert_eq!(find_filter(&search("mag")?, "color:pink"), json!({"named_color":"pink"}));
    assert_eq!(find_filter(&search("day")?, "date:today"), json!({"created_period":"today"}));
    assert_eq!(find_filter(&search("ndo")?, "sort:shuffle"), json!({"sort":"shuffle"}));

    let kind = find_filter(&search("col")?, "type:color");
    let swatch = find_filter(&search("#007aff")?, "color:#007AFF");
    let pinned = find_filter(&search("pin")?, "filter:pinned");
    let tag = find_filter(&search("field")?, "tag:QA field");
    let filtered = |chips| store.call("quick_search", &json!({"chips":chips}));
    assert_eq!(filtered(vec![kind, swatch])?["captures"][0]["id"], blue["capture"]["id"]);
    assert_eq!(filtered(vec![tag, pinned])?["captures"][0]["id"], text["id"]);
    assert_eq!(search("type:image")?["destinations"], json!([]));
    Ok(())
}

#[test]
fn quick_search_screenshot_and_reading_facets_use_existing_capture_data() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let image = store.call("save", &json!({"title":"Imported PNG","kind":"image"}))?;
    let remote = store.call("save", &json!({
        "title":"URL-based image","kind":"image","url":"https://example.com/image.png"
    }))?;
    let pdf = store.call("save", &json!({"title":"Readable PDF","kind":"pdf"}))?;
    let article = store.call("save", &json!({
        "title":"Offline reader","kind":"link","url":"https://example.com/article",
        "reader_article":{"source_url":"https://example.com/article","final_url":"https://example.com/article",
                          "text":"Stored article text"}
    }))?;
    store.call("save", &json!({"title":"Plain bookmark","kind":"link","url":"https://example.com/"}))?;

    let search = |query| store.call("quick_search", &json!({"query":query}));
    let screenshot = search("scree")?;
    assert_eq!(screenshot["destinations"][0]["id"], "type:screenshot");
    assert_eq!(screenshot["destinations"][0]["name"], "Screenshot");
    let image_filters = &screenshot["destinations"][0]["filters"];
    assert_eq!(image_filters, &json!({"kind":"image"}));
    let screenshots = store.call("quick_search", &json!({"chips":[image_filters]}))?;
    let images: Vec<_> = screenshots["captures"].as_array().unwrap()
        .iter().map(|capture| &capture["id"]).collect();
    assert_eq!(images, vec![&remote["id"], &image["id"]]);
    assert!(!images.contains(&&pdf["id"]));

    let reading = search("read")?;
    assert_eq!(reading["destinations"][0]["id"], "filter:reading");
    let filters = &reading["destinations"][0]["filters"];
    let reads = store.call("quick_search", &json!({"chips":[filters]}))?;
    assert_eq!(reads["captures"].as_array().unwrap().len(), 1);
    assert_eq!(reads["captures"][0]["id"], article["id"]);
    store.call("update", &json!({"id":article["id"],"url":"https://example.com/replaced"}))?;
    assert_eq!(store.call("quick_search", &json!({"chips":[filters]}))?["captures"], json!([]));
    Ok(())
}

#[test]
fn quick_search_groups_standalone_types_and_facets_before_limiting() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let image = store.call("save", &json!({"title":"Amber image","kind":"image","tags":["study"]}))?;
    let note = store.call("save", &json!({"title":"Amber note","kind":"note","tags":["study"]}))?;
    let reader = store.call("save", &json!({
        "title":"Amber reader","kind":"link","url":"https://example.invalid/reader",
        "reader_article":{"source_url":"https://example.invalid/reader",
                          "final_url":"https://example.invalid/reader","text":"Saved text"},
    }))?;
    store.call("save", &json!({"title":"Amber bookmark","kind":"link","url":"https://example.invalid/"}))?;
    let image_type = json!({"kind":"image","quick_search_group":"type"});
    let note_type = json!({"kind":"note","quick_search_group":"type"});
    let link_type = json!({"kind":"link","quick_search_group":"type"});
    let screenshot = json!({"kind":"image","quick_search_group":"facet"});
    let reading = json!({"has_reader":true,"quick_search_group":"facet"});
    let youtube = json!({"source":"youtube","quick_search_group":"facet"});
    let ids = |chips: &[&serde_json::Value], query: &str| -> Result<Vec<serde_json::Value>> {
        let results = store.call("quick_search", &json!({"chips":chips,"query":query}))?;
        Ok(results["captures"].as_array().unwrap().iter()
            .map(|item| item["id"].clone()).collect())
    };
    assert_eq!(ids(&[&note_type,&image_type], "")?, [note["id"].clone(),image["id"].clone()]);
    assert_eq!(ids(&[&screenshot,&reading], "")?, [reader["id"].clone(),image["id"].clone()]);
    assert_eq!(ids(&[&reading,&link_type], "")?, [reader["id"].clone()]);
    assert_eq!(ids(&[&reading,&youtube], "")?, [reader["id"].clone()]);
    assert!(ids(&[&note_type,&youtube], "")?.is_empty());
    assert!(ids(&[&image_type,&reading], "")?.is_empty());
    assert_eq!(ids(&[&image_type,&reading,&screenshot], "image")?, [image["id"].clone()]);
    assert!(ids(&[&reading,&json!({"kind":"image"}),&link_type], "")?.is_empty());
    assert_eq!(ids(&[&reading,&screenshot,&json!({"tag":"study"})], "")?, [image["id"].clone()]);

    let selected = store.call("quick_search", &json!({
        "query":"image","chips":[image_type],"selected_suggestions":["type:image"],
    }))?;
    assert!(selected["destinations"].as_array().unwrap().iter().all(|item| item["id"] != "type:image"));
    assert!(ids(&[&json!({"quick_search_group":"unknown"})], "").is_err());
    for index in 0..26 {
        store.call("save", &json!({"title":format!("Amber PDF {index}"),"kind":"pdf"}))?;
    }
    assert_eq!(ids(&[&screenshot,&reading], "")?, [reader["id"].clone(),image["id"].clone()]);
    Ok(())
}

#[test]
fn quick_search_uses_ranked_chip_order_before_limiting_results() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let mut ranked = Vec::new();
    for index in 0..26 {
        let capture = store.call("save", &json!({
            "title": format!("Capture {index:02}"),
            "body": if index == 1 { "lunar" } else { "ceramic" }
        }))?;
        ranked.push(capture["id"].clone());
    }
    let ids = |response: &serde_json::Value| {
        response["captures"].as_array().unwrap().iter()
            .map(|capture| capture["id"].clone()).collect::<Vec<_>>()
    };
    for key in ["related_ids", "meaning_filter_ids"] {
        let filter = json!({(key):ranked});
        let legacy = store.call("quick_search", &json!({"filters":filter}))?;
        assert_eq!(ids(&legacy), ranked[..24]);
        let narrowed = store.call("quick_search", &json!({
            "query":"ceramic","chips":[{"query":"capture"},filter]
        }))?;
        assert_eq!(ids(&narrowed), [&ranked[..1], &ranked[2..25]].concat());
        assert_eq!(store.call("quick_search", &json!({
            "chips":[{(key):[]}]
        }))?["captures"], json!([]));
    }

    let intersected = store.call("quick_search", &json!({
        "chips":[{"related_ids":[ranked[2],ranked[0],ranked[1]]},{"meaning_filter_ids":[ranked[0],ranked[2]]}]
    }))?;
    assert_eq!(ids(&intersected), [ranked[2].clone(), ranked[0].clone()]);
    let explicitly_sorted = store.call("quick_search", &json!({
        "chips":[{"sort":"title_desc","related_ids":[ranked[0],ranked[1]]}]
    }))?;
    assert_eq!(ids(&explicitly_sorted), [ranked[1].clone(), ranked[0].clone()]);
    let shuffled = store.call("quick_search", &json!({"chips":[{"sort":"shuffle","seed":17}]}))?;
    let library_shuffle = store.call("list_ids", &json!({"sort":"shuffle","seed":17}))?;
    assert_eq!(ids(&shuffled), library_shuffle.as_array().unwrap()[..24]);
    Ok(())
}

#[test]
fn quick_search_orders_matching_titles_by_update_time_before_limiting() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let mut captures = Vec::new();
    for index in 0..26 {
        captures.push(store.call("save", &json!({"title":format!("Chromatic {index:02}"),"body":"Sample"}))?);
    }
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3"))?;
    for (index, capture) in captures.iter().enumerate() {
        let id = capture["id"].as_str().unwrap();
        db.execute("UPDATE captures SET created_at = ? WHERE id = ?", rusqlite::params![100 + index as i64, id])?;
        db.execute("UPDATE capture_history SET updated_at = ? WHERE capture_id = ?", rusqlite::params![200_000 + index as i64, id])?;
    }
    db.execute(
        "UPDATE capture_history SET updated_at = 300000 WHERE capture_id = ?",
        [captures[0]["id"].as_str().unwrap()],
    )?;
    let results = store.call("quick_search", &json!({"query":"chromatic"}))?;
    let matched = results["captures"].as_array().unwrap();
    assert_eq!(matched.len(), 24);
    assert_eq!(matched[0]["id"], captures[0]["id"]);
    assert_eq!(matched[1]["id"], captures[25]["id"]);
    assert_eq!(matched[23]["id"], captures[3]["id"]);
    let recent = store.call("quick_search", &json!({}))?;
    assert_eq!(recent["captures"][0]["id"], captures[25]["id"]);
    let oldest = store.call("quick_search", &json!({"query":"chromatic","chips":[{"sort":"oldest"}]}))?;
    assert_eq!(oldest["captures"][1]["id"], captures[1]["id"]);
    Ok(())
}

#[test]
fn literal_search_matches_punctuation_phrases_and_terms_across_sources() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let first = store.call(
        "save",
        &json!({"title":"Sepiolite plate","body":"Swatch.Core and cafe\u{301}.","kind":"link",
            "url":"https://example.com/item",
            "reader_article":{"source_url":"https://example.com/item","final_url":"https://example.com/item",
            "text":"The rear label reads platinum foil."}}),
    )?;
    let id = &first["id"];
    store.call(
        "save",
        &json!({"title":"Other plate","body":"Swatch core and café."}),
    )?;
    for query in [
        "atch.c",
        "sepi platinu",
        "sepi; fo",
        "sepi, \"platinum foil\"",
        "cafe\u{301}",
    ] {
        assert_eq!(
            store.call("list_ids", &json!({"query":query}))?,
            json!([id]),
            "{query}"
        );
    }
    assert_eq!(store.call("count", &json!({"query":"\"swatch core\""}))?, 1);
    assert_eq!(store.call("count", &json!({"query":"sepi café"}))?, 0);
    store.call("update", &json!({"id":id,"body":"Different specimen."}))?;
    assert_eq!(store.call("count", &json!({"query":"atch.c"}))?, 0);
    store.rebuild_search_index()?;
    assert_eq!(
        store.call("list_ids", &json!({"query":"sepi latinum"}))?,
        json!([id])
    );
    Ok(())
}
