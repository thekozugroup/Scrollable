use anyhow::Result;
use scrollable::Store;
use serde_json::json;

#[test]
fn bulk_organization_is_atomic_and_preserves_unrelated_fields() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let first = store.call(
        "save",
        &json!({"title":"First", "spaces":["Keep"], "tags":["old"], "preference":"like"}),
    )?;
    let second = store.call("save", &json!({"title":"Second"}))?;
    let ids = json!([first["id"], second["id"]]);
    assert!(store
        .call(
            "bulk_organize",
            &json!({"ids":[first["id"],"zz-missing"],"action":"trash"})
        )
        .is_err());
    assert_eq!(store.call("read", &json!({"id":first["id"]}))?, first);
    for (action, name) in [
        ("add_space", "Work"),
        ("add_tag", "new"),
        ("remove_tag", "old"),
        ("remove_space", "Keep"),
        ("star", ""),
        ("trash", ""),
        ("restore", ""),
    ] {
        store.call(
            "bulk_organize",
            &json!({"ids":ids,"action":action,"name":name}),
        )?;
    }
    drop(store);
    let store = Store::open(vault.path())?;
    for id in ids.as_array().unwrap() {
        let item = store.call("read", &json!({"id":id}))?;
        assert_eq!(item["spaces"], json!(["Work"]));
        assert_eq!(item["tags"], json!(["new"]));
        assert_eq!(item["triage"], "archive");
        assert_eq!(item["favorite"], true);
        assert_eq!(item["trashed"], false);
    }
    assert_eq!(
        store.call("read", &json!({"id":first["id"]}))?["preference"],
        "like"
    );
    Ok(())
}

#[test]
fn restore_all_trash_preserves_active_captures_and_organization() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let active = store.call("save", &json!({"title":"Active"}))?;
    let selected = store.call(
        "save",
        &json!({"title":"Draft","tags":["work"],"spaces":["Keep"],"favorite":true,
                "triage":"later","due_at":4102444800_i64,"trashed":true}),
    )?;
    let elsewhere = store.call("save", &json!({"title":"Elsewhere","trashed":true}))?;
    for _ in 0..2 {
        store.call("bulk_organize", &json!({"action":"restore_all_trash"}))?;
        assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    }
    assert_eq!(store.call("read", &json!({"id":active["id"]}))?, active);
    for mut expected in [selected, elsewhere] {
        let restored = store.call("read", &json!({"id":expected["id"]}))?;
        assert!(restored["updated_at"].as_i64() >= expected["updated_at"].as_i64());
        expected["trashed"] = json!(false);
        expected.as_object_mut().unwrap().remove("trash_expires_at");
        expected["updated_at"] = restored["updated_at"].clone();
        assert_eq!(restored, expected);
    }
    Ok(())
}

#[test]
fn permanent_deletion_is_atomic_retryable_and_removes_attachment() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let backup = root.path().join("backup");
    let source = root.path().join("original.txt");
    std::fs::write(&source, b"synthetic attachment")?;
    let store = Store::open(&vault)?;
    let discarded = store.call(
        "save",
        &json!({"title":"Retired original","file":source,"body":"unique deleted material","trashed":true}),
    )?;
    let id = discarded["id"].as_str().unwrap();
    let file = std::path::Path::new(discarded["file"].as_str().unwrap());
    let active = store.call("save", &json!({"title":"Active"}))?;
    assert!(store
        .call("delete_trashed", &json!({"ids":[id,active["id"]]}))
        .is_err());
    assert!(!store.call("read", &json!({"id":id}))?.is_null() && file.is_file());
    assert_eq!(
        store.call("delete_trashed", &json!({"ids":[id]}))?,
        json!({"deleted":1,"cleanup_pending":false})
    );
    assert_eq!(
        store.call("delete_trashed", &json!({"ids":[id]}))?,
        json!({"deleted":0,"cleanup_pending":false})
    );
    assert!(store.call("read", &json!({"id":id})).is_err() && !file.exists());
    assert_eq!(store.call("read", &json!({"id":active["id"]}))?, active);
    store.call("backup", &json!({"path":backup}))?;
    let backup = Store::open(&backup)?;
    assert!(backup.call("read", &json!({"id":id})).is_err());
    assert_eq!(
        backup.call("delete_trashed", &json!({"ids":[id]}))?["deleted"],
        0
    );
    Ok(())
}

#[test]
fn permanent_deletion_retries_managed_cleanup_on_reopen() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let source = root.path().join("original.txt");
    std::fs::write(&source, b"synthetic attachment")?;
    let store = Store::open(&vault)?;
    let capture = store.call(
        "save",
        &json!({"title":"Discard","file":source,"trashed":true}),
    )?;
    let file = std::path::Path::new(capture["file"].as_str().unwrap());
    std::fs::remove_file(file)?;
    std::fs::create_dir(file)?;
    assert_eq!(
        store.call("delete_trashed", &json!({"ids":[capture["id"]]}))?,
        json!({"deleted":1,"cleanup_pending":true})
    );
    assert!(store.call("read", &json!({"id":capture["id"]})).is_err());
    drop(store);
    std::fs::remove_dir(file)?;
    std::fs::copy(source, file)?;
    let _store = Store::open(&vault)?;
    assert!(!file.exists());
    Ok(())
}

#[test]
fn library_refresh_expires_trash_without_extending_retention_on_edits() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let row = store.call(
        "save",
        &json!({"title":"Retain until cutoff","trashed":true}),
    )?;
    let id = &row["id"];
    let first = row["trash_expires_at"].as_i64().unwrap();
    let db = rusqlite::Connection::open(root.path().join("scrollable.sqlite3"))?;
    let now: i64 = db.query_row("SELECT unixepoch()", [], |row| row.get(0))?;
    assert!((now + 2_591_998..=now + 2_592_000).contains(&first));
    let id_text = id.as_str().unwrap();
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() + 60 WHERE id = ?",
        [id_text],
    )?;
    let edited = store.call(
        "update",
        &json!({"id":id,"title":"Edited in Trash","trashed":true}),
    )?;
    assert!(edited["trash_expires_at"].as_i64().unwrap() < first);
    store.call("library_page", &json!({"scope":"trash"}))?;
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 1);
    store.call("bulk_organize", &json!({"action":"restore","ids":[id]}))?;
    assert!(store
        .call("read", &json!({"id":id}))?
        .get("trash_expires_at")
        .is_none());
    store.call("bulk_organize", &json!({"action":"trash","ids":[id]}))?;
    assert!(
        store.call("read", &json!({"id":id}))?["trash_expires_at"]
            .as_i64()
            .unwrap()
            >= first
    );
    db.execute(
        "UPDATE captures SET trash_expires_at = unixepoch() WHERE id = ?",
        [id_text],
    )?;
    let active = store.call("save", &json!({"title":"Active"}))?;
    for _ in 0..2 {
        store.call("library_page", &json!({"scope":"trash"}))?;
        assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    }
    assert!(store.call("read", &json!({"id":id})).is_err());
    assert_eq!(
        store.call("delete_trashed", &json!({"ids":[id]}))?["deleted"],
        0
    );
    assert_eq!(store.call("read", &json!({"id":active["id"]}))?, active);
    Ok(())
}

#[test]
fn schema_29_trash_gets_one_full_window_on_upgrade() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let row = store.call("save", &json!({"title":"Legacy Trash","trashed":true}))?;
    let id = &row["id"];
    drop(store);
    let db = rusqlite::Connection::open(root.path().join("scrollable.sqlite3"))?;
    db.execute_batch(
        "DROP TRIGGER archive_device_name_replica_update;
         ALTER TABLE captures DROP COLUMN device_name;
         DROP TRIGGER vault_intake_capture_insert;
         DROP TABLE vault_intake_sequence;
         DROP TABLE assistant_exchanges;
         DROP TABLE archive_smart_view_imports;
         DROP TRIGGER capture_trash_clock_insert;
         DROP TRIGGER capture_trash_clock_change;
         DROP INDEX captures_trash_expiry;
         ALTER TABLE captures DROP COLUMN trash_expires_at;
         PRAGMA user_version = 29;",
    )?;
    let before: i64 = db.query_row("SELECT unixepoch()", [], |row| row.get(0))?;
    let upgraded = Store::open(root.path())?;
    let deadline = upgraded.call("read", &json!({"id":id}))?["trash_expires_at"]
        .as_i64()
        .unwrap();
    let after: i64 = db.query_row("SELECT unixepoch()", [], |row| row.get(0))?;
    assert!((before + 2_592_000..=after + 2_592_000).contains(&deadline));
    drop(upgraded);
    let reopened = Store::open(root.path())?;
    assert_eq!(
        reopened.call("read", &json!({"id":id}))?["trash_expires_at"],
        deadline
    );
    Ok(())
}

#[test]
fn bulk_add_spaces_binds_existing_selectors_and_preserves_memberships() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let inbox = store.call(
        "save",
        &json!({"title":"Inbox","spaces":["Keep","First"],"due_at":4102444800_i64}),
    )?;
    let later = store.call(
        "save",
        &json!({"title":"Later","spaces":["Second"],"triage":"later","due_at":4102444800_i64}),
    )?;
    let trash = store.call("save", &json!({"title":"Trash","trashed":true}))?;
    let first_space = &inbox["space_ids"][1];
    let spaces = json!([first_space, " second ", "First"]);
    let organize = |ids, spaces| {
        store.call(
            "bulk_organize",
            &json!({"action":"add_spaces","ids":ids,"spaces":spaces}),
        )
    };
    let read = |item: &serde_json::Value| store.call("read", &json!({"id":item["id"]}));
    let ids = json!([inbox["id"], later["id"], inbox["id"]]);
    for (selection, selectors) in [
        (ids.clone(), json!([first_space, "Missing Space"])),
        (ids.clone(), json!([first_space, " "])),
        (ids.clone(), json!(["First", 1])),
        (ids.clone(), json!([])),
        (json!([inbox["id"], "zz-missing"]), spaces.clone()),
        (json!([inbox["id"], trash["id"]]), spaces.clone()),
    ] {
        assert!(organize(selection, selectors).is_err());
        assert_eq!(read(&inbox)?, inbox);
        assert_eq!(read(&later)?, later);
        assert_eq!(read(&trash)?, trash);
    }
    assert!(store
        .resolve_space_selector("Missing Space", false)
        .is_err());
    let create = |selection: serde_json::Value| store.call(
        "bulk_organize",
        &json!({"ids":selection, "action":"add_space", "name":"New collection"}),
    );
    assert!(create(json!([inbox["id"], trash["id"]])).is_err());
    assert!(create(json!([inbox["id"], "zz-missing"])).is_err());
    assert!(store.resolve_space_selector("New collection", false).is_err());
    assert_eq!(read(&inbox)?, inbox);
    assert!(organize(ids.clone(), spaces)?.is_null());
    let filed = read(&inbox)?;
    assert_eq!(filed["spaces"], json!(["Keep", "First", "Second"]));
    assert_eq!(filed["triage"], "archive");
    assert!(filed["due_at"].is_null());
    let delayed = read(&later)?;
    assert_eq!(delayed["spaces"], json!(["Second", "First"]));
    create(ids)?;
    assert_eq!(read(&inbox)?["spaces"], json!(["Keep", "First", "Second", "New collection"]));
    assert_eq!(read(&later)?["spaces"], json!(["Second", "First", "New collection"]));
    assert_eq!(delayed["triage"], "later");
    assert_eq!(delayed["due_at"], later["due_at"]);
    Ok(())
}

#[test]
fn bulk_schedule_sets_later_or_clears_to_inbox_atomically() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let inbox = store.call(
        "save",
        &json!({"title":"Inbox","spaces":["Keep"],"tags":["reference"]}),
    )?;
    let archive = store.call("save", &json!({"title":"Archive","triage":"archive"}))?;
    let trash = store.call("save", &json!({"title":"Trash","trashed":true}))?;
    let ids = json!([inbox["id"], archive["id"]]);
    let due = 4102444800_i64;
    let read = |item: &serde_json::Value| store.call("read", &json!({"id":item["id"]}));
    for args in [
        json!({"action":"schedule","ids":ids}),
        json!({"action":"schedule","ids":ids,"due_at":"4102444800"}),
        json!({"action":"schedule","ids":ids,"due_at":1.5}),
        json!({"action":"schedule","ids":ids,"due_at":u64::MAX}),
        json!({"action":"schedule","ids":[inbox["id"],"zz-missing"],"due_at":due}),
        json!({"action":"schedule","ids":[inbox["id"],trash["id"]],"due_at":due}),
    ] {
        assert!(store.call("bulk_organize", &args).is_err(), "{args}");
        assert_eq!(read(&inbox)?, inbox);
        assert_eq!(read(&archive)?, archive);
        assert_eq!(read(&trash)?, trash);
    }
    for (due_at, triage) in [(json!(due), "later"), (json!(null), "inbox")] {
        assert!(store
            .call(
                "bulk_organize",
                &json!({"action":"schedule","ids":ids,"due_at":due_at}),
            )?
            .is_null());
        for item in [&inbox, &archive] {
            let updated = read(item)?;
            assert_eq!(updated["triage"], triage);
            assert_eq!(updated["inbox"], triage == "inbox");
            assert_eq!(updated["due_at"], due_at);
            assert_eq!(updated["spaces"], item["spaces"]);
            assert_eq!(updated["tags"], item["tags"]);
        }
    }
    Ok(())
}

#[test]
fn stacks_survive_reopen_and_ungroup_keeps_captures() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let a = store.call("save", &json!({"title":"A"}))?;
    let b = store.call("save", &json!({"title":"B"}))?;
    assert_eq!(store.call("list_stacks", &json!({}))?, json!({}));
    assert!(store
        .call("create_stack", &json!({"ids":[a["id"],a["id"]]}))
        .is_err());
    store.call("create_stack", &json!({"ids":[a["id"],b["id"]]}))?;
    drop(store);
    let store = Store::open(vault.path())?;
    let stacks = store.call("list_stacks", &json!({}))?;
    assert!(stacks[a["id"].as_str().unwrap()].is_string());
    assert_eq!(
        stacks[a["id"].as_str().unwrap()],
        stacks[b["id"].as_str().unwrap()]
    );
    store.call("ungroup_stack", &json!({"ids":[a["id"]]}))?;
    assert_eq!(store.call("list_stacks", &json!({}))?, json!({}));
    assert_eq!(store.call("count", &json!({}))?, json!(2));
    Ok(())
}

#[test]
fn saved_date_applies_to_list_and_count() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let item = store.call("save", &json!({"title":"Saved now"}))?;
    let date = item["created_at"].as_i64().unwrap();
    for (start, expected) in [(date, 1), (date + 1, 0)] {
        let args = json!({"created_since":start});
        assert_eq!(store.call("count", &args)?, json!(expected));
        assert_eq!(
            store.call("list", &args)?.as_array().unwrap().len(),
            expected
        );
    }
    Ok(())
}

#[test]
fn selection_and_copy_reach_all_pages_with_real_capture_content() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let first = store.call(
        "save",
        &json!({
            "title":"First record", "space":"Research", "body":"A real source excerpt.",
            "url":"https://example.org/source", "preference":"like"
        }),
    )?;
    for index in 0..1001 {
        store.call(
            "save",
            &json!({
                "title":format!("Reference {index}"), "space":"Research",
                "body":format!("Unique reference excerpt {index}."), "tags":["reference"]
            }),
        )?;
    }
    let other = store.call(
        "save",
        &json!({"title":"Outside Research", "body":"Other content"}),
    )?;
    let args = json!({"space":"Research","limit":60,"created_since":first["created_at"]});
    let ids = store.call("list_ids", &args)?;
    let ids = ids.as_array().unwrap();
    assert_eq!(ids.len(), 1002);
    assert_eq!(ids.last(), Some(&first["id"]));
    assert!(ids.iter().all(|id| id.is_string()));
    assert_eq!(store.call("count", &args)?, json!(1002));
    let mut copied = 0;
    for batch in ids.chunks(16) {
        let captures = store.call("read_batch", &json!({"ids":batch}))?;
        for (capture, id) in captures.as_array().unwrap().iter().zip(batch) {
            assert_eq!(&capture["id"], id);
            assert!(!capture["body"].as_str().unwrap().is_empty());
            if id == &first["id"] {
                assert_eq!(capture["body"], first["body"]);
                assert_eq!(capture["url"], first["url"]);
                assert_eq!(capture["preference"], first["preference"]);
            }
            copied += 1;
        }
    }
    assert_eq!(copied, ids.len());
    store.call("bulk_organize", &json!({"ids":ids,"action":"star"}))?;
    assert_eq!(
        store.call("count", &json!({"space":"Research","scope":"favorites"}))?,
        json!(1002)
    );
    assert_eq!(
        store.call("read", &json!({"id":other["id"]}))?["favorite"],
        false
    );
    Ok(())
}

#[test]
fn concurrent_membership_deltas_merge_under_the_write_transaction() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let first = Store::open(vault.path())?;
    let second = Store::open(vault.path())?;
    let saved = first.call(
        "save",
        &json!({
            "title":"Keep title", "spaces":["Keep","Old Space"], "tags":["Old Tag","Keep"]
        }),
    )?;
    let id = &saved["id"];
    let barrier = std::sync::Barrier::new(2);
    std::thread::scope(|scope| -> Result<()> {
        let start = &barrier;
        let worker = scope.spawn(move || {
            start.wait();
            second.call(
                "update",
                &json!({
                    "id":id,"add_tags":["Beta","KEEP"],"add_spaces":["B","KEEP"],
                    "remove_tags":["old tag"],"remove_spaces":["old space"]
                }),
            )
        });
        barrier.wait();
        first.call(
            "update",
            &json!({"id":id,"add_tags":["Alpha"],"add_spaces":["A"]}),
        )?;
        worker.join().unwrap()?;
        Ok(())
    })?;
    let result = first.call("read", &json!({"id":id}))?;
    assert_eq!(result["title"], "Keep title");
    assert_eq!(result["space"], "Keep");
    for (field, expected) in [
        ("tags", ["Alpha", "Beta", "Keep"]),
        ("spaces", ["A", "B", "Keep"]),
    ] {
        let mut names: Vec<_> = result[field]
            .as_array()
            .unwrap()
            .iter()
            .map(|name| name.as_str().unwrap())
            .collect();
        names.sort_unstable();
        assert_eq!(names, expected);
    }
    assert!(first
        .call(
            "update",
            &json!({"id":id,"add_tags":["Rollback"],"remove_spaces":true})
        )
        .is_err());
    assert_eq!(first.call("read", &json!({"id":id}))?, result);
    Ok(())
}

#[test]
fn scope_badges_match_filtered_counts() -> anyhow::Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    for fields in [
        json!({"title":"one","favorite":true}),
        json!({"title":"two","triage":"archive"}),
        json!({"title":"three","triage":"later","due_at":4102444800_i64}),
        json!({"title":"four","favorite":true,"trashed":true}),
    ] {
        store.call("save", &fields)?;
    }
    let counts = store.call("scope_counts", &json!({}))?;
    for scope in ["all", "inbox", "later", "archive", "favorites", "trash"] {
        assert_eq!(counts[scope], store.call("count", &json!({"scope":scope}))?);
    }
    Ok(())
}

#[test]
fn command_filters_respect_scope_and_match_youtube_authorities() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let save = |url: &str, favorite, scope| {
        store.call(
            "save",
            &json!({
                "title":url, "body":"Clip", "kind":"link", "url":url,
                "favorite":favorite, "triage":scope, "space":"Research"
            }),
        )
    };
    let intended = save("https://WWW.YouTube.com/watch?v=abc", true, "inbox")?;
    let short = save("https://youtu.be?v=abc", false, "inbox")?;
    save("https://youtube.com@other.example/", true, "inbox")?;
    save("https://evil-youtube.com/watch", true, "inbox")?;
    save("https://youtube.com.evil.example/watch", true, "inbox")?;
    save("https://example.com/youtube.com", true, "inbox")?;
    save("https://youtube.com/watch", true, "archive")?;
    let args = json!({"scope":"inbox","space":"Research","source":"youtube","pinned":true,"kind":"link","query":"Clip"});
    assert_eq!(store.call("count", &args)?, json!(1));
    assert_eq!(store.call("list_ids", &args)?, json!([intended["id"]]));
    assert_eq!(store.call("list", &args)?, json!([intended]));
    let unpinned = json!({"scope":"inbox","source":"youtube"});
    assert_eq!(
        store.call("list_ids", &unpinned)?,
        json!([short["id"], intended["id"]])
    );
    Ok(())
}

#[test]
fn library_source_hosts_group_www_and_use_the_same_filters_as_saved_views() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let save = |url, space, favorite| {
        store.call("save", &json!({"title":"Fixture","url":url,"space":space,"favorite":favorite}))
    };
    let first = save("https://example.com/one", "Sources", true)?;
    let second = save("https://WWW.Example.COM:8443/two", "Sources", true)?;
    save("https://example.org/three", "Sources", true)?;
    save("https://example.com@elsewhere.invalid/four", "Sources", true)?;
    save("https://other.example.com/five", "Sources", false)?;
    save("https://elsewhere.invalid/six", "Other", true)?;
    let filters = json!({"scope":"favorites","space":"Sources"});
    assert_eq!(store.call("library_sources", &filters)?, json!([
        {"host":"example.com","count":2}, {"host":"example.org","count":1}
    ]));
    let mut filters = filters;
    filters["source"] = json!("example.com");
    let view = store.call("add_smart_view", &json!({"name":"Saved source","filters":filters}))?;
    let reopened = Store::open(vault.path())?;
    let views = reopened.call("smart_views", &json!({}))?;
    assert_eq!(views[0], view);
    assert_eq!(reopened.call("count", &views[0]["filters"])?, 2);
    assert_eq!(reopened.call("list_ids", &views[0]["filters"])?, json!([second["id"], first["id"]]));
    assert!(reopened.call("count", &json!({"source":"example.com/path"})).is_err());
    Ok(())
}

#[test]
fn space_counts_include_empty_spaces_and_follow_trash_restore() -> anyhow::Result<()> {
    let root = tempfile::tempdir()?;
    let store = scrollable::Store::open(root.path())?;
    let capture = store.call(
        "save",
        &serde_json::json!({"title":"Amber","spaces":["Layout","Type"]}),
    )?;
    store.call("add_space", &serde_json::json!({"name":"Empty"}))?;
    for (trashed, expected) in [(false, 1), (true, 0), (false, 1)] {
        store.call(
            "update",
            &serde_json::json!({"id":capture["id"],"trashed":trashed}),
        )?;
        let mut counts = store.call("space_counts", &serde_json::json!({}))?;
        for row in counts.as_array_mut().unwrap() {
            assert!(row
                .as_object_mut()
                .unwrap()
                .remove("id")
                .unwrap()
                .is_string());
        }
        assert_eq!(
            counts,
            serde_json::json!([
                {"name":"Empty","count":0},{"name":"Layout","count":expected},{"name":"Type","count":expected}
            ])
        );
    }
    Ok(())
}

#[test]
fn ordered_stacks_append_remove_and_trash_atomically() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let save = |title| -> Result<String> {
        Ok(
            store.call("save", &json!({"title": title, "preference":"like"}))?["id"]
                .as_str()
                .unwrap()
                .to_owned(),
        )
    };
    let (a, b, c, d) = (save("A")?, save("B")?, save("C")?, save("Other")?);
    store.call("create_stack", &json!({"ids":[b,a,b],"name":"  Study  "}))?;
    let read = || store.call("list_stack_details", &json!({}));
    let stack = read()?[0]["id"].clone();
    assert_eq!(
        read()?,
        json!([{"id":stack,"name":"Study","members":[b,a]}])
    );
    assert!(store
        .call("append_stack", &json!({"stack":stack,"ids":[c,"missing"]}))
        .is_err());
    assert_eq!(read()?[0]["members"], json!([b, a]));
    store.call("append_stack", &json!({"stack":stack,"ids":[a,c]}))?;
    store.call("append_stack", &json!({"stack":stack,"ids":[c,a]}))?;
    store.call("rename_stack", &json!({"stack":stack,"name":""}))?;
    assert_eq!(read()?, json!([{"id":stack,"name":null,"members":[b,a,c]}]));
    store.call("remove_stack_members", &json!({"ids":[b]}))?;
    assert_eq!(read()?[0]["members"], json!([a, c]));
    store.call("remove_stack_members", &json!({"ids":[c]}))?;
    assert_eq!(read()?, json!([]));
    for trash in [false, true] {
        store.call("create_stack", &json!({"ids":[c,b,a]}))?;
        let id = read()?[0]["id"].clone();
        assert!(store
            .call("delete_stack", &json!({"stack":id,"trash_items":"true"}))
            .is_err());
        store.call("delete_stack", &json!({"stack":id,"trash_items":trash}))?;
        assert_eq!(read()?, json!([]));
        for capture in [&a, &b, &c] {
            let row = store.call("read", &json!({"id":capture}))?;
            assert_eq!(row["trashed"], trash);
            assert_eq!(row["preference"], "like");
        }
        assert_eq!(store.call("read", &json!({"id":d}))?["trashed"], false);
    }
    Ok(())
}

#[test]
fn promote_stack_creates_a_space_for_named_and_unnamed_stacks() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    for (stack_name, explicit_name, destination) in [
        (Some("Named"), None, "Named"),
        (None, None, "New space"),
        (Some("Override me"), Some(" Explicit "), "Explicit"),
    ] {
        let a = store.call(
            "save",
            &json!({
                "title":"First", "body":"Saved context", "spaces":["Keep", "Also keep"],
                "tags":["tag"], "preference":"like", "triage":"inbox"
            }),
        )?;
        let b = store.call(
            "save",
            &json!({
                "title":"Second", "body":"More context", "preference":"dislike"
            }),
        )?;
        let ids = json!([b["id"], a["id"]]);
        store.call("create_stack", &json!({"ids":ids,"name":stack_name}))?;
        let stacks = store.call("list_stack_details", &json!({}))?;
        assert_eq!(stacks[0]["name"], json!(stack_name));
        let mut args = json!({"stack":stacks[0]["id"]});
        if let Some(name) = explicit_name {
            args["name"] = json!(name);
        }
        let promoted = store.call("promote_stack", &args)?;
        assert_eq!(promoted["name"], destination);
        assert_eq!(promoted["ids"], ids);
        assert_eq!(store.call("list_stack_details", &json!({}))?, json!([]));
        let spaces = store.call("library_page", &json!({}))?;
        assert!(spaces["spaces"]
            .as_array()
            .unwrap()
            .iter()
            .any(|space| space["id"] == promoted["id"] && space["name"] == destination));
        for (original, expected) in [
            (a, json!(["Keep", "Also keep", destination])),
            (b, json!([destination])),
        ] {
            let actual = store.call("read", &json!({"id": original["id"]}))?;
            assert_eq!(actual["spaces"], expected);
            for field in ["title", "body", "triage", "preference", "tags", "trashed"] {
                assert_eq!(actual[field], original[field]);
            }
        }
        let selected = store.call("list_ids", &json!({"space":destination}))?;
        assert_eq!(selected.as_array().unwrap().len(), 2);
        let link = store.call("create_handoff", &json!({"ids":selected}))?;
        let context = store.call("read_handoff", &json!({"id":link["id"]}))?;
        assert_eq!(context["items"].as_array().unwrap().len(), 2);
        assert_eq!(context["items"][0]["id"], selected[0]);
        assert_eq!(context["items"][1]["id"], selected[1]);
        let mut helper = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["mcp", "serve", "--vault"])
            .arg(vault.path())
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped())
            .spawn()?;
        use std::io::Write;
        writeln!(
            helper.stdin.take().unwrap(),
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":"resources/read","params":{"uri":link["uri"]}})
        )?;
        let output = helper.wait_with_output()?;
        assert!(output.status.success());
        let response: serde_json::Value = serde_json::from_slice(&output.stdout)?;
        let markdown = response["result"]["contents"][0]["text"].as_str().unwrap();
        assert!(markdown.contains("Saved context") && markdown.contains("More context"));
        let first = markdown.find(selected[0].as_str().unwrap()).unwrap();
        let second = markdown.find(selected[1].as_str().unwrap()).unwrap();
        assert!(first < second);
    }
    Ok(())
}

#[test]
fn promote_stack_rolls_back_on_collision_and_mid_transfer_failure() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let a = store.call("save", &json!({"title":"First","spaces":["Keep"]}))?;
    let b = store.call("save", &json!({"title":"Second","spaces":["Keep"]}))?;
    store.call("create_stack", &json!({"ids":[a["id"],b["id"]]}))?;
    let before = store.call("list_stack_details", &json!({}))?;
    let stack = &before[0]["id"];
    let collision = store
        .call("promote_stack", &json!({"stack":stack,"name":" keep "}))
        .unwrap_err();
    assert!(collision.to_string().contains("already exists"));

    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3"))?;
    db.execute_batch(
        "CREATE TRIGGER fail_second_membership BEFORE INSERT ON capture_spaces
         WHEN NEW.space IN (SELECT sync_id FROM spaces WHERE name = 'Destination')
           AND EXISTS(SELECT 1 FROM capture_spaces WHERE space = NEW.space)
         BEGIN SELECT RAISE(ABORT, 'injected second membership failure'); END;",
    )?;
    let failed = store
        .call(
            "promote_stack",
            &json!({"stack":stack,"name":"Destination"}),
        )
        .unwrap_err();
    assert!(failed
        .to_string()
        .contains("injected second membership failure"));
    assert_eq!(store.call("spaces", &json!({}))?, json!(["Keep"]));
    assert_eq!(store.call("list_stack_details", &json!({}))?, before);
    for capture in [a, b] {
        assert_eq!(store.call("read", &json!({"id":capture["id"]}))?, capture);
    }
    db.execute_batch("DROP TRIGGER fail_second_membership")?;
    assert_eq!(
        store.call(
            "promote_stack",
            &json!({"stack":stack,"name":"Destination"})
        )?["name"],
        "Destination"
    );
    Ok(())
}

#[test]
fn promote_stack_keeps_trashed_members_in_trash() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let a = store.call("save", &json!({"title":"Active","spaces":["Keep"]}))?;
    let b = store.call(
        "save",
        &json!({"title":"Trashed","body":"Keep body","preference":"dislike"}),
    )?;
    let ids = json!([a["id"], b["id"]]);
    store.call("create_stack", &json!({"ids":ids}))?;
    let stack = store.call("list_stack_details", &json!({}))?[0]["id"].clone();
    store.call("update", &json!({"id":b["id"],"trashed":true}))?;
    let promoted = store.call("promote_stack", &json!({"stack":stack}))?;
    assert_eq!(promoted["ids"], ids);
    assert_eq!(promoted["name"], "New space");
    assert_eq!(
        store.call("list_ids", &json!({"space":"New space"}))?,
        json!([a["id"]])
    );
    let trashed = store.call("read", &json!({"id":b["id"]}))?;
    assert_eq!(trashed["trashed"], true);
    assert_eq!(trashed["body"], "Keep body");
    assert_eq!(trashed["preference"], "dislike");
    assert_eq!(trashed["spaces"], json!(["New space"]));
    Ok(())
}

#[test]
fn status_presence_and_date_filters_apply_before_paging() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3"))?;
    let now: i64 = db.query_row("SELECT unixepoch()", [], |row| row.get(0))?;
    for (title, date) in [
        ("lower", 100),
        ("middle", 101),
        ("upper", 102),
        ("before", 99),
        ("tagged", 101),
        ("opened", 101),
        ("blank note", 101),
        ("highlight", 101),
        ("expired", 101),
        ("inbox", 101),
        ("no due date", 101),
    ] {
        let item = store.call("save", &json!({
            "title":title, "body":"body", "user_note":if title == "blank note" {" \t "} else {"annotation"},
            "tags":if title == "tagged" {vec!["tag"]} else {vec![]},
            "triage":if title == "inbox" {"inbox"} else {"later"},
            "due_at":match title {"expired" => Some(now), "no due date" => None, _ => Some(now + 3600)},
        }))?;
        let id = item["id"].as_str().unwrap();
        db.execute(
            "UPDATE captures SET created_at = ? WHERE id = ?",
            rusqlite::params![date, id],
        )?;
        store.call("add_annotation", &json!({
            "id":id, "kind":if title == "highlight" {"highlight"} else {"comment"}, "text":"annotation"
        }))?;
        if title == "opened" {
            store.call("record_open", &json!({"id":id}))?;
        }
    }
    let mut args = json!({
        "untagged":true,"unopened":true,"has_note":true,"has_comments":true,"has_reminder":true,
        "created_since":100,"created_before":102,"sort":"oldest","limit":1
    });
    assert_eq!(store.call("count", &args)?, 2);
    for (offset, title) in [(0, "lower"), (1, "middle")] {
        args["offset"] = json!(offset);
        let page = store.call("library_page", &args)?;
        assert_eq!(page["total"], 2);
        assert_eq!(page["items"].as_array().unwrap().len(), 1);
        assert_eq!(page["items"][0]["title"], title);
    }
    args["offset"] = json!(2);
    assert_eq!(store.call("list", &args)?, json!([]));
    for key in [
        "untagged",
        "unopened",
        "has_note",
        "has_comments",
        "has_reminder",
    ] {
        assert!(store.call("count", &json!({key:null})).is_err(), "{key}");
        assert_eq!(store.call("count", &json!({key:false}))?, 11, "{key}");
    }
    assert_eq!(store.call("count", &json!({"created_before":100}))?, 1);
    assert_eq!(
        store.call("count", &json!({"created_since":100,"created_before":100}))?,
        0
    );
    assert!(store
        .call("count", &json!({"created_since":101,"created_before":100}))
        .is_err());
    assert!(store
        .call("count", &json!({"created_before":100.5}))
        .is_err());
    Ok(())
}
