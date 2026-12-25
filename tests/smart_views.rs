use anyhow::Result;
use scrollable::Store;
use serde_json::json;

fn remove_later_storage(db: &rusqlite::Connection) -> Result<()> {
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
         DROP TRIGGER capture_deletion_invalidates_replica;
         DROP TRIGGER capture_id_is_not_retired;
         DROP TABLE capture_deletions;
         DROP TABLE deleted_capture_files;
         ALTER TABLE captures DROP COLUMN source_file_name;",
    )?;
    Ok(())
}

#[test]
fn smart_views_migrate_persist_and_stay_local() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let empty = json!({});
    let store = Store::open(&vault)?;
    let capture = store.call(
        "save",
        &json!({"title":"Original","body":"saved before migration"}),
    )?;
    store.call(
        "add_annotation",
        &json!({"id":capture["id"],"kind":"comment","text":"Retain malachite details."}),
    )?;
    store.call(
        "add_annotation",
        &json!({"id":capture["id"],"kind":"highlight","text":"","quote":"Azurite details."}),
    )?;
    drop(store);

    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    remove_later_storage(&db)?;
    db.execute_batch("DROP TABLE vault_identity; DROP TABLE capture_ai_attempts; DROP TABLE capture_ai_reviews; DROP TABLE smart_views; ALTER TABLE captures DROP COLUMN link_cover; DROP TRIGGER capture_search_metadata_update; DROP TRIGGER capture_search_annotation_insert; DROP TRIGGER capture_search_annotation_update; DROP TRIGGER capture_search_annotation_delete; DROP VIEW capture_literal_search_fields; DROP VIEW capture_search_fields; PRAGMA user_version = 17;")?;
    drop(db);
    let store = Store::open(&vault)?;
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    assert_eq!(
        db.query_row("PRAGMA user_version", [], |row| row.get::<_, i64>(0))?,
        38
    );
    assert_eq!(
        store.call("read", &json!({"id":capture["id"]}))?["title"],
        "Original"
    );
    let filters = json!({"query":"igina achit zurit"});
    assert_eq!(store.call("count", &filters)?, 1);
    store.rebuild_search_index()?;
    assert_eq!(store.call("count", &filters)?, 1);
    assert_eq!(store.call("smart_views", &empty)?, json!([]));

    let filters = json!({"scope":"all","query":"probe title","text_criteria":["probe","title"],"meaning":"spare geometric forms","like_this":capture["id"],"kind":"note","space":"missing-space",
        "tag":"test","area":"Research","preference":"like","source":"youtube","pinned":false,
        "created_today":true,"created_days":7,"created_since":100,"created_before":200,"created_period":"last_week",
        "untagged":false,"unopened":true,"has_note":true,"has_comments":true,"has_reminder":false});
    let view = store.call(
        "add_smart_view",
        &json!({"name":"  Saved Search  ","filters":filters}),
    )?;
    let id = view["id"].as_str().unwrap();
    assert_eq!(
        view,
        json!({"id":id,"name":"Saved Search","filters":filters})
    );
    assert_eq!(id.len(), 36);
    assert_eq!(&id[14..15], "4");
    assert!(matches!(&id[19..20], "8" | "9" | "a" | "b"));
    store.call("update", &json!({"id":capture["id"],"trashed":true}))?;
    let renamed = store.call("update_smart_view", &json!({"id":id,"name":"Renamed"}))?;
    assert_eq!(renamed, json!({"id":id,"name":"Renamed","filters":filters}));
    store.call("update", &json!({"id":capture["id"],"trashed":false}))?;
    let composition_filters = json!({
        "like_this":capture["id"],"like_this_mode":"composition","tags":["test","reference"],
        "like_this_references":["ref-a","ref-b"],"like_this_exclude_space":"board","like_this_limit":200
    });
    let composition = store.call(
        "add_smart_view",
        &json!({"name":"Composition","filters":composition_filters}),
    )?;
    assert_eq!(composition["filters"], composition_filters);
    drop(store);

    let store = Store::open(&vault)?;
    assert_eq!(
        store.call("library_page", &json!({"query":"no matches"}))?["smart_views"],
        json!([composition, renamed])
    );
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(
        Store::open(&backup)?.call("smart_views", &empty)?,
        json!([composition, renamed])
    );
    let shared = root.path().join("shared");
    std::fs::create_dir(&shared)?;
    store.call("sync", &json!({"path":shared}))?;
    let peer = Store::open(&root.path().join("peer"))?;
    peer.call("sync", &json!({"path":shared}))?;
    assert_eq!(peer.call("count", &empty)?, 1);
    assert_eq!(peer.call("smart_views", &empty)?, json!([]));
    let cleared = store.call("update_smart_view", &json!({"id":id,"filters":{}}))?;
    assert_eq!(cleared, json!({"id":id,"name":"Renamed","filters":{}}));
    assert_eq!(store.call("delete_smart_view", &json!({"id":id}))?, cleared);
    store.call("delete_smart_view", &json!({"id":composition["id"]}))?;
    assert_eq!(store.call("smart_views", &empty)?, json!([]));
    Ok(())
}

#[test]
fn smart_view_validation_rejects_invalid_filters_and_updates_atomically() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let view = store.call("add_smart_view", &json!({"name":"Original","filters":{}}))?;
    for filters in [
        json!([]),
        json!({"created_since":2,"created_before":1}),
        json!({"created_since":null}),
        json!({"created_before":"100"}),
        json!({"has_note":null}),
        json!({"has_reminder":1}),
        json!({"limit":10}),
        json!({"scope":"unknown"}),
        json!({"preference":"unknown"}),
        json!({"source":"unknown"}),
        json!({"kind":1}),
        json!({"like_this":null}),
        json!({"like_this":" \n "}),
        json!({"like_this":"x".repeat(257)}),
        json!({"like_this_mode":"composition"}),
        json!({"like_this_references":["id"]}),
        json!({"like_this":"id","like_this_references":["id"]}),
        json!({"like_this":"id","like_this_references":["second","second"]}),
        json!({"like_this":"id","like_this_references":[null]}),
        json!({"like_this":"id","like_this_references":["bad\nref"]}),
        json!({"like_this":"id","like_this_exclude_space":" "}),
        json!({"like_this_exclude_space":"board"}),
        json!({"like_this_limit":10}),
        json!({"like_this":"id","like_this_limit":0}),
        json!({"like_this":"id","like_this_limit":201}),
        json!({"like_this":null,"like_this_mode":"composition"}),
        json!({"like_this":"id\n","like_this_mode":"composition"}),
        json!({"like_this":"anchor","like_this_mode":"visual"}),
        json!({"like_this":"anchor","like_this_mode":null}),
        json!({"related_ids":[]}),
        json!({"pinned":"yes"}),
        json!({"tag":null}),
        json!({"tags":null}),
        json!({"tags":"test"}),
        json!({"tags":["test",1]}),
        json!({"tags":["test",""]}),
        json!({"tags":[" \t "]}),
        json!({"tag":"test","tags":[]}),
        json!({"tag":"test","tags":["other"]}),
        json!({"tag":"test","tags":["test","other"]}),
        json!({"query":"\0"}),
        json!({"query":"x".repeat(4097)}),
        json!({"query":"original text","text_criteria":["original","other"]}),
        json!({"query":"original","text_criteria":["original",""]}),
        json!({"query":"original","text_criteria":[]}),
        json!({"meaning":" "}),
        json!({"meaning":"a".repeat(513)}),
        json!({"created_today":"true"}),
        json!({"created_period":"last_week"}),
        json!({"created_since":0,"created_before":100,"created_period":"rolling_week"}),
        json!({"created_days":0}),
        json!({"created_days":1.5}),
        json!({"created_days":i64::MAX}),
    ] {
        assert!(
            store
                .call(
                    "update_smart_view",
                    &json!({"id":view["id"],"name":"Changed","filters":filters})
                )
                .is_err(),
            "{filters}"
        );
    }
    for args in [
        json!({"name":" \t ","filters":{}}),
        json!({"name":"No filters"}),
    ] {
        assert!(store.call("add_smart_view", &args).is_err());
    }
    assert!(store
        .call("update_smart_view", &json!({"name":"Missing ID"}))
        .is_err());
    assert!(store
        .call("delete_smart_view", &json!({"id":"missing"}))
        .is_err());
    assert_eq!(store.call("smart_views", &json!({}))?, json!([view]));
    Ok(())
}

#[test]
fn smart_view_tags_match_all_by_default() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    for tags in [
        json!(["test", "reference"]),
        json!(["test"]),
        json!(["reference"]),
    ] {
        store.call("save", &json!({"title":"Example","tags":tags}))?;
    }
    for (filters, expected) in [
        (json!({"tags":["test","reference"]}), 1),
        (json!({"tag":"test","tags":["test"]}), 2),
        (json!({"tags":[]}), 3),
    ] {
        let view = store.call(
            "add_smart_view",
            &json!({"name":"Tagged","filters":filters}),
        )?;
        assert_eq!(view["filters"], filters);
        assert_eq!(store.call("count", &view["filters"])?, expected);
    }
    Ok(())
}

#[test]
fn sidebar_color_keeps_capture_filters_and_survives_backup() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    drop(Store::open(&vault)?);
    let database = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    remove_later_storage(&database)?;
    database.execute_batch(
        r##"ALTER TABLE smart_views DROP COLUMN sidebar_color;
         INSERT INTO smart_views(id, name, filters) VALUES ('legacy', 'Legacy', '{"color":"#AA5533"}');
         PRAGMA user_version = 26;"##,
    )?;
    drop(database);

    let store = Store::open(&vault)?;
    let filters = json!({"color":"#AA5533"});
    let expected = json!({"id":"legacy","name":"Legacy","filters":filters});
    assert_eq!(store.call("smart_views", &json!({}))?, json!([expected]));
    let tinted = store.call(
        "update_smart_view",
        &json!({"id":"legacy","sidebar_color":"#abcdef"}),
    )?;
    assert_eq!(tinted["sidebar_color"], "#ABCDEF");
    assert_eq!(tinted["filters"], filters);
    assert!(store
        .call(
            "update_smart_view",
            &json!({"id":"legacy","sidebar_color":"bad"})
        )
        .is_err());
    let renamed = store.call(
        "update_smart_view",
        &json!({"id":"legacy","name":"Renamed","filters":filters}),
    )?;
    assert_eq!(renamed["sidebar_color"], "#ABCDEF");

    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(
        Store::open(&backup)?.call("smart_views", &json!({}))?,
        json!([renamed])
    );
    let cleared = store.call(
        "update_smart_view",
        &json!({"id":"legacy","sidebar_color":null}),
    )?;
    assert!(cleared.get("sidebar_color").is_none());
    assert_eq!(cleared["filters"], filters);
    Ok(())
}

#[test]
fn smart_view_type_selection_matches_any_saved_kind() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    for kind in ["note", "quote", "image"] {
        store.call("save", &json!({"title":kind,"kind":kind}))?;
    }
    let filters = json!({"kinds":["note","quote"]});
    let view = store.call("add_smart_view", &json!({"name":"Writing","filters":filters}))?;
    assert_eq!(view["filters"], filters);
    let page = store.call("library_page", &json!({"kinds":["note","quote"],"include_search_kinds":true}))?;
    assert_eq!(page["total"], 2);
    assert_eq!(page["search_kinds"], json!(["image","note","quote"]));
    assert!(store.call("add_smart_view", &json!({"name":"Invalid","filters":{"kind":"note","kinds":["quote"]}})).is_err());
    drop(store);
    let store = Store::open(root.path())?;
    let views = store.call("smart_views", &json!({}))?;
    assert_eq!(views[0]["filters"], filters);
    assert_eq!(store.call("count", &views[0]["filters"])?, 2);
    Ok(())
}

#[test]
fn smart_view_space_choices_use_stable_ids_and_preserve_required_scope() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    for name in ["Indigo", "Saffron", "Studio"] {
        store.call("add_space", &json!({"name":name}))?;
    }
    let spaces = store.call("space_details", &json!({}))?;
    let first = &spaces[0]["id"];
    let second = &spaces[1]["id"];
    let required = &spaces[2]["id"];
    assert!(first.is_string() && second.is_string() && required.is_string());
    for (title, spaces, favorite) in [
        ("Indigo plus Studio", vec![first, required], true),
        ("Saffron plus Studio", vec![second, required], true),
        ("Indigo only", vec![first], true),
        ("Outside Starred", vec![second, required], false),
        ("Outside the filter", vec![required], true),
    ] {
        store.call("save", &json!({"title":title,"spaces":spaces,"favorite":favorite}))?;
    }
    let filters = json!({"scope":"favorites","space":required,"spaces":[first,second]});
    let view = store.call("add_smart_view", &json!({"name":"Research","filters":filters}))?;
    assert_eq!(view["filters"], filters);
    assert_eq!(store.call("count", &filters)?, 2);
    assert_eq!(store.call("count", &json!({"scope":"favorites","spaces":[first,second]}))?, 3);
    store.call("rename_space", &json!({"name":first,"new_name":"Renamed"}))?;
    assert_eq!(store.call("count", &filters)?, 2);
    assert!(store.call("update_smart_view", &json!({"id":view["id"],"filters":{"spaces":[" "]}})).is_err());
    drop(store);
    let store = Store::open(root.path())?;
    assert_eq!(store.call("smart_views", &json!({}))?[0]["filters"], filters);
    Ok(())
}
