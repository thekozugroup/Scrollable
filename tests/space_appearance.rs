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
    store.call("rename_space", &json!({"name":"Work","new_name":"Studio"}))?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"name":"Studio","color":"blue","icon":"star"}])
    );
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(
        Store::open(&backup)?.call("space_details", &json!({}))?,
        json!([{"name":"Studio","color":"blue","icon":"star"}])
    );
    drop(store);
    let store = Store::open(&vault)?;
    store.call(
        "update_space",
        &json!({"name":"Studio","color":null,"icon":"heart"}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"name":"Studio","color":null,"icon":"heart"}])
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
    store.call(
        "add_space",
        &json!({"name":" work ","color":"red","icon":"star"}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"name":"Work","color":" #00FfFa ","icon":"🧪"}])
    );
    store.call(
        "update_space",
        &json!({"name":"Work","color":"","icon":null}),
    )?;
    assert_eq!(
        store.call("space_details", &json!({}))?,
        json!([{"name":"Work","color":"","icon":null}])
    );
    Ok(())
}
