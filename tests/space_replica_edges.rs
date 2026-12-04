use anyhow::Result;
use rusqlite::Connection;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{fs, path::Path};

fn sync(store: &Store, shared: &Path) -> Result<Value> {
    store.call("sync", &json!({"path": shared}))
}

fn digest(bytes: &[u8]) -> String {
    format!("{:x}", Sha256::digest(bytes))
}

#[test]
fn legacy_capture_stays_with_historical_space_through_name_collision() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    let records = shared.join("scrollable-replica-v1/records");
    fs::create_dir_all(&records)?;
    let fixture = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/preview7-space-replica/scrollable-replica-v1/records");
    let source = fs::read_dir(fixture)?.next().unwrap()?;
    let bytes = fs::read(source.path())?;
    fs::write(records.join(source.file_name()), &bytes)?;
    let record: Value = serde_json::from_slice(&bytes)?;
    let id = &record["id"];
    let name = record["payload"]["spaces"][0].as_str().unwrap();
    let historical_id = digest(name.as_bytes());

    let vault = root.path().join("local");
    let local = Store::open(&vault)?;
    local.call("add_space", &json!({"name":name,"color":"blue"}))?;
    let original = local.call("save", &json!({"title":"Local note","spaces":[name]}))?;
    let db = Connection::open(vault.join("scrollable.sqlite3"))?;
    let membership_ids = |capture: &Value| -> Result<Vec<String>> {
        let mut query = db.prepare(
            "SELECT s.sync_id FROM capture_spaces m JOIN spaces s ON s.name=m.space
             JOIN captures c ON c.seq=m.capture WHERE c.id=? ORDER BY m.position",
        )?;
        let ids = query.query_map([capture.as_str().unwrap()], |row| row.get(0))?;
        Ok(ids.collect::<rusqlite::Result<_>>()?)
    };
    let local_id = membership_ids(&original["id"])?[0].clone();
    assert_ne!(local_id, historical_id);
    let peer = Store::open(&root.path().join("peer"))?;
    for _ in 0..3 {
        assert_eq!(sync(&local, &shared)?["conflicts"], 0);
        assert_eq!(sync(&peer, &shared)?["conflicts"], 0);
        assert_eq!(membership_ids(id)?, std::slice::from_ref(&historical_id));
        assert_eq!(
            membership_ids(&original["id"])?,
            std::slice::from_ref(&local_id)
        );
    }

    let local_note = local.call("read", &json!({"id":original["id"]}))?;
    let local_name = local_note["spaces"][0].as_str().unwrap();
    local.call("update_space", &json!({"name":local_name,"color":"red"}))?;
    local.call(
        "rename_space",
        &json!({"name":local_name,"new_name":"Local renamed"}),
    )?;
    for _ in 0..2 {
        sync(&local, &shared)?;
        sync(&peer, &shared)?;
        assert_eq!(membership_ids(id)?, std::slice::from_ref(&historical_id));
        assert_eq!(
            membership_ids(&original["id"])?,
            std::slice::from_ref(&local_id)
        );
        for vault in [&local, &peer] {
            assert_eq!(
                vault.call("read", &json!({"id":id}))?["spaces"],
                json!([name])
            );
            assert_eq!(
                vault.call("read", &json!({"id":original["id"]}))?["spaces"],
                json!(["Local renamed"])
            );
        }
    }
    Ok(())
}

#[test]
fn rejects_overlong_remote_clock_without_poisoning_the_space() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let local = Store::open(&root.path().join("local"))?;
    let peer = Store::open(&root.path().join("peer"))?;
    local.call("add_space", &json!({"name":"Clock","color":"red"}))?;
    sync(&local, &shared)?;
    let folder = shared.join("scrollable-replica-v1/spaces-v1");
    let legitimate = fs::read_dir(&folder)?.next().unwrap()?;
    let mut invalid: Value = serde_json::from_slice(&fs::read(legitimate.path())?)?;
    invalid["fields"]["color"] = json!({"clock":9_007_199_254_740_992_i64,"value":"poisoned"});
    let bytes = serde_json::to_vec(&invalid)?;
    fs::write(folder.join(format!("{}.json", digest(&bytes))), bytes)?;

    assert_eq!(sync(&local, &shared)?["invalid"], 1);
    assert_eq!(local.call("space_details", &json!({}))?[0]["color"], "red");
    local.call("update_space", &json!({"name":"Clock","color":"blue"}))?;
    let result = sync(&local, &shared)?;
    assert_eq!(result["invalid"], 1);
    assert_eq!(result["spaces_published"], 1);
    assert_eq!(sync(&peer, &shared)?["invalid"], 1);
    assert_eq!(peer.call("space_details", &json!({}))?[0]["color"], "blue");
    Ok(())
}

#[test]
fn invalid_pre_v13_spaces_stay_local_while_healthy_captures_sync() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("legacy");
    fs::create_dir(&vault)?;
    let legacy = Connection::open(vault.join("scrollable.sqlite3"))?;
    let source = Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
    legacy.execute_batch(&fs::read_to_string(source.join("store.sql"))?)?;
    for version in 2..=12 {
        legacy.execute_batch(&fs::read_to_string(
            source.join(format!("store_v{version}.sql")),
        )?)?;
    }
    let invalid = ["Interior\0Nul".to_owned(), "x".repeat(16_385)];
    for name in &invalid {
        legacy.execute("INSERT INTO spaces(name) VALUES (?)", [name])?;
    }
    drop(legacy);

    let local = Store::open(&vault)?;
    let peer = Store::open(&root.path().join("peer"))?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let manifest = local.call("save", &json!({"title":"Healthy","spaces":["Healthy"]}))?;
    let capture = json!({"id":manifest["id"]});
    assert_eq!(sync(&local, &shared)?["invalid"], 2);
    assert_eq!(sync(&peer, &shared)?["applied"], 1);
    assert_eq!(peer.call("read", &capture)?["spaces"], json!(["Healthy"]));
    assert_eq!(peer.call("spaces", &json!({}))?, json!(["Healthy"]));
    let names = local.call("spaces", &json!({}))?;
    for name in invalid {
        assert!(names.as_array().unwrap().contains(&json!(name)));
    }
    Ok(())
}
