use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};

#[test]
fn receipt_fills_blank_description_with_version_and_preserves_source_and_note() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let capture = store.call(
        "agent_create_receipt",
        &json!({"title":"Synthetic", "source_app":"Fixture", "user_note":"Original note"}),
    )?;
    let id = &capture["id"];
    let version = &capture["version"];
    let fill = |version: &Value, description: Value| {
        store.call(
            "receipt_update",
            &json!({"id":id, "if_version":version, "fill_description":description}),
        )
    };
    for invalid in [
        json!(null),
        json!(42),
        json!(" \t"),
        json!("Two\nlines"),
        json!("é".repeat(251)),
    ] {
        assert!(fill(version, invalid).is_err());
    }
    assert!(store
        .call(
            "receipt_update",
            &json!({"id":id, "if_version":version, "description":"Direct write"}),
        )
        .is_err());
    let patches = json!({"patches":[
        {"id":id, "if_version":version, "fill_description":"Rolled back"},
        {"id":id, "if_version":version, "add_tags":["Stale"]}
    ]});
    assert!(store.call("receipt_update_batch", &patches).is_err());
    let saved = fill(version, json!("  Muted colors  "))?;
    assert_eq!(saved["description"], "Muted colors");
    assert_eq!(saved["source_app"], "Fixture");
    assert_eq!(saved["user_note"], "Original note");
    assert_eq!(saved["tags"], json!([]));
    assert_ne!(saved["version"], *version);
    assert!(fill(version, json!("Stale description")).is_err());

    let protected = fill(&saved["version"], json!("Replacement"))?;
    assert_eq!(protected["description"], "Muted colors");
    assert_eq!(protected["version"], saved["version"]);
    let tagged = store.call(
        "receipt_update",
        &json!({"id":id, "if_version":saved["version"], "fill_description":"Replacement", "add_tags":["Muted"]}),
    )?;
    assert_eq!(tagged["description"], "Muted colors");
    assert_eq!(tagged["tags"], json!(["Muted"]));
    assert_eq!(tagged["user_note"], "Original note");
    Ok(())
}
