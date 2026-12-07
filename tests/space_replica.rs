//! Black-box Space sync expectations. No replica filenames or private schema are assumed.
use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::{fs, path::Path};

fn sync(store: &Store, shared: &Path) -> Result<Value> {
    store.call("sync", &json!({"path":shared}))
}

fn settle(a: &Store, b: &Store, shared: &Path) -> Result<()> {
    for _ in 0..4 {
        sync(a, shared)?;
        sync(b, shared)?;
    }
    Ok(())
}

fn detail(store: &Store, name: &str) -> Result<Option<Value>> {
    Ok(store
        .call("space_details", &json!({}))?
        .as_array()
        .unwrap()
        .iter()
        .find(|v| v["name"] == name)
        .cloned())
}

fn has_area(store: &Store, area: &str, space: &str) -> Result<bool> {
    Ok(store
        .call("areas", &json!({}))?
        .as_array()
        .unwrap()
        .iter()
        .any(|entry| {
            entry["name"] == area
                && entry["spaces"]
                    .as_array()
                    .unwrap()
                    .iter()
                    .any(|v| v == space)
        }))
}

#[test]
fn empty_space_appearance_area_and_idempotent_replay() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call("add_area", &json!({"name":"Research"}))?;
    a.call(
        "add_space",
        &json!({"name":"Empty","area":"Research","color":"#ABCDEF","icon":"🧪"}),
    )?;
    settle(&a, &b, &shared)?;
    assert_eq!(detail(&b, "Empty")?, detail(&a, "Empty")?);
    assert!(has_area(&b, "Research", "Empty")?);
    let before = b.call("space_details", &json!({}))?;
    settle(&a, &b, &shared)?;
    assert_eq!(b.call("space_details", &json!({}))?, before);
    assert!(has_area(&b, "Research", "Empty")?);
    Ok(())
}

#[test]
fn rename_and_offline_capture_edit_preserve_membership_and_content() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call(
        "add_space",
        &json!({"name":"Old","color":"blue","icon":"star"}),
    )?;
    let capture = a.call(
        "save",
        &json!({"title":"Original","body":"before","spaces":["Old"]}),
    )?;
    settle(&a, &b, &shared)?;
    a.call("rename_space", &json!({"name":"Old","new_name":"New"}))?;
    b.call("update", &json!({"id":capture["id"],"body":"offline edit"}))?;
    settle(&a, &b, &shared)?;
    for store in [&a, &b] {
        let record = store.call("read", &json!({"id":capture["id"]}))?;
        let all = store.call("list", &json!({"scope":"all"}))?;
        assert_eq!(
            all.as_array().unwrap().len(),
            1,
            "rename and body edit must not fork the capture"
        );
        assert_eq!(record["body"], "offline edit");
        assert!(record["spaces"].as_array().unwrap().contains(&json!("New")));
        assert!(detail(store, "Old")?.is_none());
        assert_eq!(detail(store, "New")?.unwrap()["color"], "blue");
    }
    Ok(())
}

#[test]
fn delete_then_recreate_same_name_does_not_restore_old_memberships_or_style() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call(
        "add_space",
        &json!({"name":"Studio","color":"red","icon":"star"}),
    )?;
    let old = a.call("save", &json!({"title":"Old member","spaces":["Studio"]}))?;
    settle(&a, &b, &shared)?;
    a.call("delete_space", &json!({"name":"Studio"}))?;
    a.call(
        "add_space",
        &json!({"name":"Studio","color":"green","icon":"heart"}),
    )?;
    settle(&a, &b, &shared)?;
    for store in [&a, &b] {
        assert_eq!(detail(store, "Studio")?, detail(&a, "Studio")?);
        assert!(store.call("read", &json!({"id":old["id"]}))?["spaces"]
            .as_array()
            .unwrap()
            .is_empty());
    }
    Ok(())
}

fn copy_tree(from: &Path, to: &Path) -> Result<()> {
    fs::create_dir_all(to)?;
    for entry in fs::read_dir(from)? {
        let entry = entry?;
        if entry.file_type()?.is_dir() {
            copy_tree(&entry.path(), &to.join(entry.file_name()))?;
        } else {
            fs::copy(entry.path(), to.join(entry.file_name()))?;
        }
    }
    Ok(())
}

#[test]
fn preview7_shared_capture_bootstraps_stable_space_identity() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    copy_tree(
        &Path::new(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/preview7-space-replica"),
        &shared,
    )?;
    assert!(!shared.join("scrollable-replica-v1/spaces-v1").exists());
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let id = "ee1a6e712c6be46327bb6d32647637aa";
    settle(&a, &b, &shared)?;
    let c = Store::open(&root.path().join("c"))?;
    sync(&c, &shared)?;
    for store in [&a, &b, &c] {
        let capture = store.call("read", &json!({"id":id}))?;
        assert_eq!(capture["body"], "Legacy content");
        assert_eq!(capture["spaces"], json!(["Legacy Space"]));
    }
    a.call(
        "rename_space",
        &json!({"name":"Legacy Space","new_name":"Migrated"}),
    )?;
    a.call(
        "update_space",
        &json!({"name":"Migrated","color":"blue","icon":"star"}),
    )?;
    settle(&a, &b, &shared)?;
    sync(&c, &shared)?;
    for store in [&a, &b, &c] {
        assert_eq!(
            store.call("read", &json!({"id":id}))?["spaces"],
            json!(["Migrated"])
        );
        let appearance = detail(store, "Migrated")?.unwrap();
        assert_eq!(appearance["color"], "blue");
        assert_eq!(appearance["icon"], "star");
        assert!(detail(store, "Legacy Space")?.is_none());
    }
    Ok(())
}

#[test]
fn concurrent_space_edits_and_name_collisions_converge_without_capture_loss() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call("add_space", &json!({"name":"Alpha","color":"red"}))?;
    a.call("add_space", &json!({"name":"Beta","icon":"star"}))?;
    let first = a.call(
        "save",
        &json!({"title":"First","body":"first body","spaces":["Alpha"]}),
    )?;
    let second = a.call(
        "save",
        &json!({"title":"Second","body":"second body","spaces":["Beta"]}),
    )?;
    settle(&a, &b, &shared)?;
    a.call("rename_space", &json!({"name":"Alpha","new_name":"Shared"}))?;
    b.call("rename_space", &json!({"name":"Beta","new_name":"Shared"}))?;
    settle(&a, &b, &shared)?;
    let details_a = a.call("space_details", &json!({}))?;
    let details_b = b.call("space_details", &json!({}))?;
    assert_eq!(
        details_a, details_b,
        "peers must converge after conflicting names"
    );
    let rows = details_a.as_array().unwrap();
    assert_eq!(rows.len(), 2);
    assert!(rows.iter().all(|row| row["name"] == "Shared"));
    assert_ne!(rows[0]["id"], rows[1]["id"]);
    assert!(a
        .call("list", &json!({"space":"Shared"}))
        .unwrap_err()
        .to_string()
        .contains("ambiguous"));
    for store in [&a, &b] {
        assert_eq!(
            store.call("read", &json!({"id":first["id"]}))?["body"],
            "first body"
        );
        assert_eq!(
            store.call("read", &json!({"id":second["id"]}))?["body"],
            "second body"
        );
        assert!(!store.call("read", &json!({"id":first["id"]}))?["spaces"]
            .as_array()
            .unwrap()
            .is_empty());
        assert!(!store.call("read", &json!({"id":second["id"]}))?["spaces"]
            .as_array()
            .unwrap()
            .is_empty());
    }
    Ok(())
}

#[test]
fn concurrent_appearance_edits_converge_and_explicit_clear_replays() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call(
        "add_space",
        &json!({"name":"Palette","color":"red","icon":"star"}),
    )?;
    settle(&a, &b, &shared)?;
    a.call("update_space", &json!({"name":"Palette","color":"blue"}))?;
    b.call("update_space", &json!({"name":"Palette","icon":"heart"}))?;
    settle(&a, &b, &shared)?;
    assert_eq!(detail(&a, "Palette")?, detail(&b, "Palette")?);
    let merged = detail(&a, "Palette")?.unwrap();
    assert_eq!(merged["color"], "blue");
    assert_eq!(merged["icon"], "heart");
    let before_retry = a.call("space_details", &json!({}))?;
    settle(&a, &b, &shared)?;
    assert_eq!(a.call("space_details", &json!({}))?, before_retry);
    assert_eq!(b.call("space_details", &json!({}))?, before_retry);
    a.call(
        "update_space",
        &json!({"name":"Palette","color":null,"icon":null}),
    )?;
    settle(&a, &b, &shared)?;
    for store in [&a, &b] {
        let value = detail(store, "Palette")?.unwrap();
        assert!(value["color"].is_null());
        assert!(value["icon"].is_null());
    }
    Ok(())
}

#[test]
fn capture_arrives_before_its_space_records() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let delayed = root.path().join("delayed");
    fs::create_dir(&source)?;
    fs::create_dir(&delayed)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call(
        "add_space",
        &json!({"name":"Late Space","color":"purple","icon":"heart"}),
    )?;
    let capture = a.call(
        "save",
        &json!({"title":"Late delivery","body":"preserve","spaces":["Late Space"]}),
    )?;
    sync(&a, &source)?;
    let source_replica = source.join("scrollable-replica-v1");
    let delayed_replica = delayed.join("scrollable-replica-v1");
    copy_tree(
        &source_replica.join("records"),
        &delayed_replica.join("records"),
    )?;
    if source_replica.join("blobs").exists() {
        copy_tree(
            &source_replica.join("blobs"),
            &delayed_replica.join("blobs"),
        )?;
    }
    assert!(!delayed_replica.join("spaces-v1").exists());
    let initial = sync(&b, &delayed)?;
    let early = b.call("read", &json!({"id":capture["id"]}));
    if let Ok(record) = early {
        assert_eq!(record["body"], "preserve");
    } else {
        assert!(
            initial["deferred"].as_u64().unwrap_or(0) > 0,
            "missing Space records must defer the capture"
        );
    }
    copy_tree(
        &source_replica.join("spaces-v1"),
        &delayed_replica.join("spaces-v1"),
    )?;
    for _ in 0..3 {
        sync(&b, &delayed)?;
    }
    let appearance = detail(&b, "Late Space")?.unwrap();
    assert_eq!(appearance["color"], "purple");
    assert_eq!(appearance["icon"], "heart");
    assert_eq!(
        b.call("read", &json!({"id":capture["id"]}))?["spaces"],
        json!(["Late Space"])
    );
    assert_eq!(b.call("list", &json!({}))?.as_array().unwrap().len(), 1);
    Ok(())
}
