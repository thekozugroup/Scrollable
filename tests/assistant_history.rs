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

#[test]
fn assistant_history_groups_followups_and_migrates_standalone_exchanges() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path();
    drop(Store::open(vault)?);
    let database = Connection::open(vault.join("scrollable.sqlite3"))?;
    database.execute_batch(
        "DROP TRIGGER archive_device_name_replica_update;
         ALTER TABLE captures DROP COLUMN device_name;
         DROP TRIGGER vault_intake_capture_insert;
         DROP TABLE vault_intake_sequence;
         DROP INDEX assistant_exchange_conversation;
         ALTER TABLE assistant_exchanges DROP COLUMN conversation_id;
         PRAGMA user_version = 32;",
    )?;
    let first = "00000000-0000-0000-0000-000000000001";
    let original = json!({"id": first, "provider": "Ollama", "modelId": "fixture",
        "question": "First question", "text": "First answer", "sources": []});
    database.execute(
        "INSERT INTO assistant_exchanges(id,question,payload) VALUES(?,?,?)",
        [first, "First question", &original.to_string()],
    )?;
    drop(database);

    let store = Store::open(vault)?;
    let identity = vault_id(vault)?;
    for index in 2..=8 {
        let id = format!("00000000-0000-0000-0000-{index:012x}");
        let mut args = json!({"vault_id": identity, "exchange": {
            "id": id, "conversationId": first, "provider": "Ollama", "modelId": "fixture",
            "question": format!("Follow-up {index}"), "text": "Follow-up answer", "sources": [],
        }});
        store.call("save_assistant_exchange", &args)?;
        store.call("save_assistant_exchange", &args)?;
        args["exchange"]["conversationId"] = json!("FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF");
        assert!(store.call("save_assistant_exchange", &args).is_err());
    }
    let page = store.call("assistant_history", &json!({}))?;
    assert_eq!(page["items"].as_array().unwrap().len(), 1);
    assert_eq!(page["items"][0]["question"], "First question");
    let recent = store.call("read_assistant_conversation", &json!({"id": first}))?;
    assert_eq!(recent["items"].as_array().unwrap().len(), 6);
    assert_eq!(recent["items"][0]["question"], "Follow-up 3");
    assert_eq!(recent["items"][5]["question"], "Follow-up 8");
    let earlier = store.call(
        "read_assistant_conversation",
        &json!({"id": first, "before": recent["next"]}),
    )?;
    assert_eq!(earlier["items"].as_array().unwrap().len(), 2);
    assert_eq!(earlier["items"][0], original);
    assert!(earlier["next"].is_null());
    Ok(())
}
