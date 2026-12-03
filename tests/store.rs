use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::{fs, path::Path};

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
        store.call("list", &json!({"query":"cafe", "limit":1}))?,
        json!([second])
    );
    assert_eq!(
        store.call("list", &json!({"query":"cafe", "limit":1, "offset":1}))?,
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
    assert_eq!(store.call("list", &json!({"query":"\""}))?, json!([]));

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
    assert!(store
        .call(
            "rename_space",
            &json!({"name":"Drinks", "new_name":"Empty"})
        )
        .is_err());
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
            "triage":"later","due_at":123
        }),
    )?;
    let id = &saved["id"];
    assert_eq!(saved["space"], "Primary");
    assert_eq!(saved["spaces"], json!(["Primary", "Secondary"]));
    assert_eq!(saved["inbox"], false);
    assert_eq!(store.call("list", &json!({
        "scope":"later","query":"scheduled","area":"Work","space":"Secondary","due_before":123
    }))?, json!([saved]));
    assert_eq!(
        store.call("list", &json!({"triage":"later","due_before":122}))?,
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
