use anyhow::Result;
use rusqlite::Connection;
use scrollable::Store;
use serde_json::json;
use std::path::Path;

fn vault_id(path: &Path) -> Result<String> {
    Ok(
        Connection::open(path.join("scrollable.sqlite3"))?.query_row(
            "SELECT 'vault_' || id FROM vault_identity WHERE singleton = 1",
            [],
            |row| row.get(0),
        )?,
    )
}

#[test]
fn assistant_history_persists_pages_and_requires_the_same_vault() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let alternate = root.path().join("alternate");
    let backup = root.path().join("backup");
    let store = Store::open(&vault)?;
    let other = Store::open(&alternate)?;
    let vault_id = vault_id(&vault)?;
    for index in 0..42 {
        let id = format!("00000000-0000-0000-0000-{index:012x}");
        let mut args = json!({"vault_id": vault_id, "exchange": {
            "id": id, "provider": "Ollama", "modelId": "fixture",
            "question": format!("Question {index}"), "text": "Answer",
            "sources": [{"id": 1, "title": "Source", "excerpt": "Review α", "captureID": "test-capture"}],
        }});
        store.call("save_assistant_exchange", &args)?;
        store.call("save_assistant_exchange", &args)?;
        assert!(other.call("save_assistant_exchange", &args).is_err());
        args["exchange"]["text"] = json!("Changed");
        assert!(store.call("save_assistant_exchange", &args).is_err());
    }
    store.call("backup", &json!({"path": backup}))?;
    drop(store);
    let store = Store::open(&vault)?;
    let page = store.call("assistant_history", &json!({}))?;
    let items = page["items"].as_array().unwrap();
    assert_eq!(items.len(), 40);
    assert_eq!(items[0]["question"], "Question 41");
    assert!(items[0].get("text").is_none());
    let older = store.call("assistant_history", &json!({"before": page["next"]}))?;
    assert_eq!(older["items"].as_array().unwrap().len(), 2);
    assert!(older["next"].is_null());
    let detail = store.call("read_assistant_exchange", &json!({"id": items[0]["id"]}))?;
    assert_eq!(detail["text"], "Answer");
    assert_eq!(detail["sources"][0]["excerpt"], "Review α");
    assert_eq!(detail["sources"][0]["captureID"], "test-capture");
    assert_eq!(
        Store::open(&backup)?.call("read_assistant_exchange", &json!({"id": items[0]["id"]}))?,
        detail,
    );
    assert!(other
        .call("read_assistant_exchange", &json!({"id": items[0]["id"]}))
        .is_err());
    assert_eq!(
        other.call("assistant_history", &json!({}))?["items"],
        json!([])
    );
    Ok(())
}
