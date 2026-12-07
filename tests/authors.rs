use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn author_registry_aliases_quote_attribution_and_filter() -> Result<()> {
    let vault = tempfile::tempdir()?;
    let store = Store::open(vault.path())?;
    assert_eq!(
        store.call("add_author", &json!({"name":"Seneca","aliases":["Lucius"]}))?,
        json!({"name":"Seneca","aliases":["Lucius"]})
    );
    assert!(store
        .call("add_author", &json!({"name":"Other","aliases":["LuciUS"]}))
        .is_err());
    assert_eq!(
        store.call("authors", &json!({"query":"luci"}))?,
        json!([{"name":"Seneca","aliases":["Lucius"]}])
    );
    let quote = store.call(
        "save",
        &json!({"title":"A quote","kind":"quote","attribution":"seneca"}),
    )?;
    let id = &quote["id"];
    assert_eq!(quote["attribution"], "seneca");
    assert_eq!(quote["authors"][0]["name"], "Seneca");
    assert_eq!(
        store.call("count", &json!({"author":"LUCIUS","query":"quote"}))?,
        1
    );
    assert_eq!(
        store.call("list", &json!({"author":"Lucius"}))?,
        json!([quote])
    );

    assert_eq!(
        store.call("list", &json!({"query":"LUCI"}))?,
        json!([quote])
    );
    let listed = store.call("link_author", &json!({"id":id,"name":"Marcus Aurelius"}))?;
    assert_eq!(listed["authors"].as_array().unwrap().len(), 2);
    let listed = store.call("unlink_author", &json!({"id":id,"name":"Lucius"}))?;
    assert_eq!(listed["attribution"], "seneca");
    assert_eq!(
        listed["authors"],
        json!([{"name":"Marcus Aurelius","aliases":[]}])
    );
    assert_eq!(store.call("count", &json!({"author":"Seneca"}))?, 0);
    Ok(())
}

#[test]
fn author_metadata_survives_csv_and_replica_updates() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = Store::open(&root.path().join("source"))?;
    let destination = Store::open(&root.path().join("destination"))?;
    let saved = source.call(
        "save",
        &json!({
            "title":"A quote","kind":"quote","attribution":"M. Aurelius",
            "authors":[{"name":"Marcus Aurelius","aliases":["M. Aurelius"]}]
        }),
    )?;
    let id = &saved["id"];
    let folder = root.path().join("export");
    source.call("csv_export", &json!({"path":folder}))?;
    let restored = Store::open(&root.path().join("restored"))?;
    assert_eq!(
        restored.call("csv_import", &json!({"path":folder}))?["imported"],
        1
    );
    assert_eq!(restored.call("read", &json!({"id":id}))?, saved);

    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    source.call("sync", &json!({"path":shared}))?;
    destination.call("sync", &json!({"path":shared}))?;
    assert_eq!(destination.call("read", &json!({"id":id}))?, saved);
    destination.call(
        "add_author",
        &json!({"name":"Marcus Aurelius","aliases":["Antoninus"]}),
    )?;
    destination.call("sync", &json!({"path":shared}))?;
    source.call("sync", &json!({"path":shared}))?;
    assert_eq!(source.call("count", &json!({"author":"Antoninus"}))?, 1);
    destination.call("unlink_author", &json!({"id":id,"name":"Antoninus"}))?;
    destination.call("sync", &json!({"path":shared}))?;
    source.call("sync", &json!({"path":shared}))?;
    let after = source.call("read", &json!({"id":id}))?;
    assert_eq!(after["authors"], json!([]));
    assert_eq!(after["attribution"], "M. Aurelius");
    Ok(())
}

#[test]
fn existing_vault_migrates_without_changing_capture_content() -> Result<()> {
    let directory = tempfile::tempdir()?;
    let db = rusqlite::Connection::open(directory.path().join("scrollable.sqlite3"))?;
    for schema in [
        include_str!("../src/store.sql"),
        include_str!("../src/store_v2.sql"),
        include_str!("../src/store_v3.sql"),
        include_str!("../src/store_v4.sql"),
    ] {
        db.execute_batch(schema)?;
    }
    db.execute_batch(
        "INSERT INTO captures(id,title,kind,body,tags,preference)
        VALUES ('existing','Title','quote','Text','[]','neutral')",
    )?;
    drop(db);
    let store = Store::open(directory.path())?;
    let capture = store.call("read", &json!({"id":"existing"}))?;
    assert_eq!(capture["body"], "Text");
    assert_eq!(capture["authors"], json!([]));
    assert!(capture["attribution"].is_null());
    Ok(())
}

#[test]
fn saved_author_alias_filters_library_pages_and_selection() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let vault = scratch.path().join("vault");
    let store = Store::open(&vault)?;
    store.call(
        "add_author",
        &json!({"name":"Avery Clay","aliases":["A. Clay"]}),
    )?;
    let mut expected = Vec::new();
    for (title, author) in [
        ("Glaze control", None),
        ("Glaze first", Some("Avery Clay")),
        ("Glaze second", Some("A. Clay")),
        ("Glaze outside", Some("Jamie Stone")),
    ] {
        let capture = store.call("save", &json!({"title":title,"body":"Glaze test"}))?;
        if let Some(name) = author {
            store.call("link_author", &json!({"id":capture["id"],"name":name}))?;
        }
        if matches!(title, "Glaze first" | "Glaze second") {
            expected.push(capture["id"].clone());
        }
    }
    let filters = json!({"query":"glaze","author":"A. CLAY","sort":"oldest"});
    let persisted = json!({"query":"glaze","author":"A. CLAY"});
    let view = store.call(
        "add_smart_view",
        &json!({"name":"Avery references","filters":persisted}),
    )?;
    for invalid in [json!(" "), json!("bad\nname"), json!(false)] {
        assert!(store
            .call(
                "update_smart_view",
                &json!({"id":view["id"],"filters":{"author":invalid}})
            )
            .is_err());
    }
    let mut page = filters.clone();
    page["limit"] = json!(1);
    let first = store.call("library_page", &page)?;
    assert_eq!(first["total"], 2);
    assert_eq!(first["items"][0]["id"], expected[0]);
    page["offset"] = json!(1);
    assert_eq!(
        store.call("library_page", &page)?["items"][0]["id"],
        expected[1]
    );
    assert_eq!(store.call("list_ids", &filters)?, json!(expected));

    let backup = scratch.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let copy = Store::open(&backup)?;
    assert_eq!(copy.call("smart_views", &json!({}))?, json!([view]));
    assert_eq!(copy.call("list_ids", &filters)?, json!(expected));
    Ok(())
}
