use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};

fn read(store: &Store, id: &Value) -> Result<Value> {
    store.call("read", &json!({"id":id}))
}

fn space_id(store: &Store, name: &str) -> Result<Value> {
    let page = store.call("library_page", &json!({}))?;
    Ok(page["spaces"]
        .as_array()
        .unwrap()
        .iter()
        .find(|space| space["name"] == name)
        .unwrap()["id"]
        .clone())
}

#[test]
fn assignment_preserves_order_and_triage_and_syncs_to_peer() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    std::fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let sync = |store: &Store| store.call("sync", &json!({"path":shared}));
    a.call("add_space", &json!({"name":"Drop target"}))?;
    let target = space_id(&a, "Drop target")?;
    let first = a.call(
        "save",
        &json!({"title":"Inbox","triage":"inbox","due_at":4000000000_i64,
        "spaces":["First","Second"],"body":"Note","tags":["keep"],"preference":"like"}),
    )?;
    let later = a.call(
        "save",
        &json!({"title":"Later","triage":"later",
        "due_at":4000000000_i64,"spaces":["Second","First"]}),
    )?;
    sync(&a)?;
    sync(&b)?;
    assert_eq!(space_id(&b, "Drop target")?, target);

    a.call(
        "rename_space",
        &json!({"name":"Drop target","new_name":"Renamed"}),
    )?;
    let ids = json!([first["id"], later["id"], first["id"]]);
    let additive = json!({"id":target,"ids":ids,"additive":true});
    assert!(a.call("assign_space", &additive)?.is_null());
    let filed = read(&a, &first["id"])?;
    let delayed = read(&a, &later["id"])?;
    assert_eq!(filed["spaces"], json!(["First", "Second", "Renamed"]));
    assert_eq!(filed["space"], "First");
    assert_eq!(filed["triage"], "archive");
    assert!(filed["due_at"].is_null());
    assert_eq!(filed["body"], "Note");
    assert_eq!(filed["tags"], json!(["keep"]));
    assert_eq!(filed["preference"], "like");
    assert_eq!(delayed["spaces"], json!(["Second", "First", "Renamed"]));
    assert_eq!(delayed["triage"], "later");
    assert_eq!(delayed["due_at"], 4000000000_i64);
    let version = a.call("capture_version", &json!({"id":first["id"]}))?;
    a.call("assign_space", &additive)?;
    assert_eq!(
        a.call("capture_version", &json!({"id":first["id"]}))?,
        version
    );

    a.call(
        "assign_space",
        &json!({"id":target,"ids":ids,"additive":false}),
    )?;
    sync(&a)?;
    let result = sync(&b)?;
    assert_eq!(result["conflicts"], 0);
    assert_eq!(space_id(&b, "Renamed")?, target);
    for store in [&a, &b] {
        for item in [&first, &later] {
            let item = read(store, &item["id"])?;
            assert_eq!(item["spaces"], json!(["Renamed"]));
            assert_eq!(item["space"], "Renamed");
        }
    }
    Ok(())
}

#[test]
fn missing_stale_and_trashed_inputs_fail_without_changing_the_batch() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let active = store.call(
        "save",
        &json!({"title":"Keep","triage":"inbox","spaces":["Keep"]}),
    )?;
    let trash = store.call("save", &json!({"title":"Trash","trashed":true}))?;
    store.call("add_space", &json!({"name":"Target"}))?;
    let stale = space_id(&store, "Target")?;
    store.call("delete_space", &json!({"name":"Target"}))?;
    store.call("add_space", &json!({"name":"Target"}))?;
    let current = space_id(&store, "Target")?;
    assert_ne!(stale, current);
    for payload in [
        json!({"id":stale,"ids":[active["id"]],"additive":false}),
        json!({"id":"Target","ids":[active["id"]],"additive":true}),
        json!({"id":current,"ids":[active["id"],"zz-missing"],"additive":false}),
        json!({"id":current,"ids":[active["id"],trash["id"]],"additive":true}),
        json!({"id":current,"ids":[],"additive":true}),
        json!({"id":current,"ids":[active["id"]],"additive":"true"}),
    ] {
        assert!(store.call("assign_space", &payload).is_err(), "{payload}");
        assert_eq!(read(&store, &active["id"])?, active);
        assert_eq!(read(&store, &trash["id"])?, trash);
    }
    Ok(())
}
