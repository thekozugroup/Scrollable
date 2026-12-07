use anyhow::Result;
use scrollable::Store;
use serde_json::json;

#[test]
fn appearance_survives_rename_reopen_and_backup() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    store.call(
        "add_space",
        &json!({"name":"Work","color":"blue","icon":"star"}),
    )?;
    assert_eq!(store.call("spaces", &json!({}))?, json!(["Work"]));
    let id = store.call("space_details", &json!({}))?[0]["id"].clone();
    store.call("rename_space", &json!({"name":"Work","new_name":"Studio"}))?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"id":id,"name":"Studio","color":"blue","icon":"star"}])
    );
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(
        Store::open(&backup)?.call("space_details", &json!({}))?,
        json!([{"id":id,"name":"Studio","color":"blue","icon":"star"}])
    );
    drop(store);
    let store = Store::open(&vault)?;
    store.call(
        "update_space",
        &json!({"name":"Studio","color":null,"icon":"heart"}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"id":id,"name":"Studio","color":null,"icon":"heart"}])
    );
    assert!(store
        .call("update_space", &json!({"name":"missing","color":"red"}))
        .is_err());
    Ok(())
}

#[test]
fn repeated_create_ignores_appearance_and_trims_name() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call(
        "add_space",
        &json!({"name":" Work ","color":" #00FfFa ","icon":"🧪"}),
    )?;
    let id = store.call("space_details", &json!({}))?[0]["id"].clone();
    store.call(
        "add_space",
        &json!({"name":" work ","color":"red","icon":"star"}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"id":id,"name":"Work","color":" #00FfFa ","icon":"🧪"}])
    );
    store.call(
        "update_space",
        &json!({"name":"Work","color":"","icon":null}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"id":id,"name":"Work","color":"","icon":null}])
    );
    Ok(())
}

#[test]
fn moving_by_identity_follows_a_rename_and_rejects_a_reused_name() -> anyhow::Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call("add_area", &json!({"name":"Editorial"}))?;
    store.call("add_space", &json!({"name":"Type"}))?;
    let id = store.call("library_page", &json!({}))?["spaces"][0]["id"].clone();
    assert_eq!(id.as_str().unwrap().len(), 32);
    store.call("rename_space", &json!({"name":"Type","new_name":"Fonts"}))?;
    store.call("move_space", &json!({"id":id,"area":"Editorial"}))?;
    assert!(store
        .call("move_space", &json!({"id":id,"area":"Missing"}))
        .is_err());
    assert!(store.call("move_space", &json!({"id":id})).is_err());
    assert_eq!(
        store.call("areas", &json!({}))?[0]["spaces"],
        json!(["Fonts"])
    );
    store.call("move_space", &json!({"id":id,"area":null}))?;
    assert_eq!(store.call("areas", &json!({}))?[0]["spaces"], json!([]));
    store.call("delete_space", &json!({"name":"Fonts"}))?;
    store.call("add_space", &json!({"name":"Fonts"}))?;
    assert!(store
        .call("move_space", &json!({"id":id,"area":"Editorial"}))
        .is_err());
    assert_eq!(store.call("areas", &json!({}))?[0]["spaces"], json!([]));
    Ok(())
}
