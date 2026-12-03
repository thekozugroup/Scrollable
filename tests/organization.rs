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
