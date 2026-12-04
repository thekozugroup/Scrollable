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

fn helper_call(helper: &Path, vault: &Path, op: &str, args: Value) -> Result<Value> {
    let mut child = Command::new(helper)
        .arg("rpc")
        .arg("--vault")
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .with_context(|| format!("start {}", helper.display()))?;
    writeln!(
        child.stdin.take().unwrap(),
        "{}",
        json!({"op":op,"args":args})
    )?;
    let output = child.wait_with_output()?;
    ensure!(
        output.status.success(),
        "{} {op}: {} {}",
        helper.display(),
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

enum CurrentPeer<'a> {
    Store(Store),
    Helper {
        executable: &'a Path,
        vault: &'a Path,
    },
}

impl<'a> CurrentPeer<'a> {
    fn open(vault: &'a Path, executable: Option<&'a Path>) -> Result<Self> {
        if let Some(executable) = executable {
            let peer = Self::Helper { executable, vault };
            peer.call("areas", json!({}))?;
            Ok(peer)
        } else {
            Ok(Self::Store(Store::open(vault)?))
        }
    }

    fn call(&self, op: &str, args: Value) -> Result<Value> {
        match self {
            Self::Store(store) => store.call(op, &args),
            Self::Helper { executable, vault } => helper_call(executable, vault, op, args),
        }
    }
}

#[test]
#[ignore = "requires the separately published Preview 9 helper"]
fn receives_preview9_history_before_its_publisher_upgrades() -> Result<()> {
    let helper = PathBuf::from(
        std::env::var_os("SCROLLABLE_PREVIEW9_HELPER").context("Set SCROLLABLE_PREVIEW9_HELPER")?,
    );
    let current = std::env::var_os("SCROLLABLE_AREA_TEST_HELPER").map(PathBuf::from);
    let root = tempfile::tempdir()?;
    let publisher_path = root.path().join("preview9");
    let peer_path = root.path().join("current-peer");
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let legacy = |op, args| helper_call(&helper, &publisher_path, op, args);
    legacy("add_area", json!({"name":"Assigned"}))?;
    legacy("add_area", json!({"name":"Empty"}))?;
    legacy("add_space", json!({"name":"Fieldwork","area":"Assigned"}))?;
    let mut original = legacy(
        "save",
        json!({"title":"Synthetic field notes","body":"Keep this body","spaces":["Fieldwork"]}),
    )?;
    let legacy_space_id: String = Connection::open(publisher_path.join("scrollable.sqlite3"))?
        .query_row(
            "SELECT sync_id FROM spaces WHERE name='Fieldwork'",
            [],
            |row| row.get(0),
        )?;
    original["space_ids"] = json!([legacy_space_id]);
    original["user_note"] = Value::Null;
    legacy("sync", json!({"path":shared}))?;
    assert_eq!(schema(&publisher_path)?, 14);
    let replica = shared.join("scrollable-replica-v1");
    assert!(!replica.join("areas-v1").exists());
    assert!(fs::read_dir(replica.join("spaces-v1"))?.next().is_some());

    let peer = CurrentPeer::open(&peer_path, current.as_deref())?;
    assert_eq!(schema(&peer_path)?, 20);
    let sync = |store: &CurrentPeer| store.call("sync", json!({"path":shared}));
    let areas = |store: &CurrentPeer| store.call("areas", json!({}));
    let assert_capture = |store: &CurrentPeer| -> Result<()> {
        assert_eq!(store.call("read", json!({"id":original["id"]}))?, original);
        Ok(())
    };

    sync(&peer)?;
    assert_eq!(schema(&publisher_path)?, 14);
    assert_eq!(
        areas(&peer)?,
        json!([{"name":"Assigned","spaces":["Fieldwork"]}])
    );
    assert_capture(&peer)?;

    let publisher = CurrentPeer::open(&publisher_path, current.as_deref())?;
    assert_eq!(schema(&publisher_path)?, 20);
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

    publisher.call("delete_area", json!({"name":"Assigned"}))?;
    publisher.call("add_area", json!({"name":"Assigned"}))?;
    sync(&publisher)?;
    sync(&peer)?;
    sync(&publisher)?;
    let replacement = json!([{"name":"Assigned","spaces":[]},{"name":"Empty","spaces":[]}]);
    for store in [&publisher, &peer] {
        assert_eq!(areas(store)?, replacement);
        assert_eq!(store.call("spaces", json!({}))?, json!(["Fieldwork"]));
        assert_capture(store)?;
    }

    let late_peer_path = root.path().join("late-peer");
    let late_peer = CurrentPeer::open(&late_peer_path, current.as_deref())?;
    sync(&late_peer)?;
    assert_eq!(areas(&late_peer)?, replacement);
    assert_capture(&late_peer)?;
    Ok(())
}
