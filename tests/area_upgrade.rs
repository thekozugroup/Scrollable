use anyhow::{ensure, Context, Result};
use rusqlite::Connection;
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

fn legacy_call(helper: &Path, vault: &Path, op: &str, args: Value) -> Result<Value> {
    let mut child = Command::new(helper)
        .arg("rpc")
        .arg("--vault")
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .context("start the published Preview 9 helper")?;
    writeln!(
        child.stdin.take().unwrap(),
        "{}",
        json!({"op":op,"args":args})
    )?;
    let output = child.wait_with_output()?;
    ensure!(
        output.status.success(),
        "Preview 9 {op}: {} {}",
        String::from_utf8_lossy(&output.stderr),
        String::from_utf8_lossy(&output.stdout)
    );
    Ok(serde_json::from_slice(&output.stdout)?)
}

fn schema(vault: &Path) -> Result<u32> {
    Ok(
        Connection::open(vault.join("scrollable.sqlite3"))?.query_row(
            "PRAGMA user_version",
            [],
            |row| row.get(0),
        )?,
    )
}

#[test]
#[ignore = "requires the separately published Preview 9 helper"]
fn receives_preview9_history_before_its_publisher_upgrades() -> Result<()> {
    let helper = PathBuf::from(
        std::env::var_os("SCROLLABLE_PREVIEW9_HELPER").context("Set SCROLLABLE_PREVIEW9_HELPER")?,
    );
    let root = tempfile::tempdir()?;
    let publisher_path = root.path().join("preview9");
    let peer_path = root.path().join("current-peer");
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let legacy = |op, args| legacy_call(&helper, &publisher_path, op, args);
    legacy("add_area", json!({"name":"Assigned"}))?;
    legacy("add_area", json!({"name":"Empty"}))?;
    legacy("add_space", json!({"name":"Fieldwork","area":"Assigned"}))?;
    let original = legacy(
        "save",
        json!({"title":"Synthetic field notes","body":"Keep this body","spaces":["Fieldwork"]}),
    )?;
    legacy("sync", json!({"path":shared}))?;
    assert_eq!(schema(&publisher_path)?, 14);
    let replica = shared.join("scrollable-replica-v1");
    assert!(!replica.join("areas-v1").exists());
    assert!(fs::read_dir(replica.join("spaces-v1"))?.next().is_some());

    let peer = Store::open(&peer_path)?;
    assert_eq!(schema(&peer_path)?, 15);
    let sync = |store: &Store| store.call("sync", &json!({"path":shared}));
    let areas = |store: &Store| store.call("areas", &json!({}));
    let assert_capture = |store: &Store| -> Result<()> {
        assert_eq!(store.call("read", &json!({"id":original["id"]}))?, original);
        Ok(())
    };

    sync(&peer)?;
    assert_eq!(schema(&publisher_path)?, 14);
    assert_eq!(
        areas(&peer)?,
        json!([{"name":"Assigned","spaces":["Fieldwork"]}])
    );
    assert_capture(&peer)?;

    let publisher = Store::open(&publisher_path)?;
    assert_eq!(schema(&publisher_path)?, 15);
    let expected = json!([
        {"name":"Assigned","spaces":["Fieldwork"]},
        {"name":"Empty","spaces":[]}
    ]);
    sync(&publisher)?;
    sync(&peer)?;
    sync(&publisher)?;
    assert!(fs::read_dir(replica.join("areas-v1"))?.next().is_some());
    for store in [&publisher, &peer] {
        assert_eq!(areas(store)?, expected);
        assert_capture(store)?;
    }

    publisher.call("delete_area", &json!({"name":"Assigned"}))?;
    publisher.call("add_area", &json!({"name":"Assigned"}))?;
    sync(&publisher)?;
    sync(&peer)?;
    sync(&publisher)?;
    let replacement = json!([{"name":"Assigned","spaces":[]},{"name":"Empty","spaces":[]}]);
    for store in [&publisher, &peer] {
        assert_eq!(areas(store)?, replacement);
        assert_eq!(store.call("spaces", &json!({}))?, json!(["Fieldwork"]));
        assert_capture(store)?;
    }

    let late_peer = Store::open(&root.path().join("late-peer"))?;
    sync(&late_peer)?;
    assert_eq!(areas(&late_peer)?, replacement);
    assert_capture(&late_peer)?;
    Ok(())
}
