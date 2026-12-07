use anyhow::Result;
use rusqlite::Connection;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

#[test]
fn migration_keeps_order_identity_and_capture_clock() -> Result<()> {
    let root = tempfile::tempdir()?;
    let old = Connection::open(root.path().join("scrollable.sqlite3"))?;
    old.create_scalar_function(
        "legacy_space_id",
        1,
        rusqlite::functions::FunctionFlags::SQLITE_UTF8,
        |ctx| {
            Ok(format!(
                "{:x}",
                Sha256::digest(ctx.get::<String>(0)?.as_bytes())
            ))
        },
    )?;
    let dir = Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
    old.execute_batch(&fs::read_to_string(dir.join("store.sql"))?)?;
    for version in 2..=15 {
        old.execute_batch(&fs::read_to_string(
            dir.join(format!("store_v{version}.sql")),
        )?)?;
    }
    old.execute_batch("PRAGMA foreign_keys=ON;
        INSERT INTO spaces(name,sync_id,color) VALUES
            ('Label','11111111111111111111111111111111','red'),
            ('Label (Sync conflict 222222222222)','22222222222222222222222222222222','blue');
        UPDATE space_replica_properties SET value='Label'
            WHERE id='22222222222222222222222222222222' AND field='name';
        INSERT INTO captures(id,title,kind,body,created_at,tags,preference) VALUES ('fixture','Note','note','Kept',1,'[]','neutral');
        INSERT INTO capture_spaces SELECT seq,'Label (Sync conflict 222222222222)',0 FROM captures;
        INSERT INTO capture_spaces SELECT seq,'Label',1 FROM captures;")?;
    let clock = |db: &Connection| -> rusqlite::Result<(i64, i64)> {
        db.query_row(
        "SELECT revision,updated_at FROM replica_changes JOIN capture_history USING(capture_id) WHERE capture_id='fixture'",
        [], |r| Ok((r.get(0)?,r.get(1)?))
    )
    };
    let before = clock(&old)?;
    drop(old);
    let store = Store::open(root.path())?;
    let capture = store.call("read", &json!({"id":"fixture"}))?;
    assert_eq!(capture["body"], "Kept");
    assert_eq!(capture["spaces"], json!(["Label", "Label"]));
    assert_eq!(
        capture["space_ids"],
        json!([
            "22222222222222222222222222222222",
            "11111111111111111111111111111111"
        ])
    );
    let db = Connection::open(root.path().join("scrollable.sqlite3"))?;
    assert_eq!(before, clock(&db)?);
    assert!(!db.prepare("PRAGMA foreign_key_check")?.exists([])?);
    Ok(())
}

fn helper(vault: &Path, args: &[&str], request: Option<Value>) -> Result<Value> {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(args)
        .arg("--vault")
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    if let Some(request) = request {
        writeln!(child.stdin.take().unwrap(), "{request}")?;
    }
    let output = child.wait_with_output()?;
    Ok(serde_json::from_slice(&output.stdout)?)
}

#[test]
fn promotion_duplicate_labels_round_trip_by_id_via_cli_mcp_and_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let local = root.path().join("local");
    let store = Store::open(&local)?;
    let mut ids = Vec::new();
    let mut members = Vec::new();
    for index in 0..2 {
        let a = store.call("save", &json!({"title":format!("Subject {index}")}))?;
        let b = store.call("save", &json!({"title":format!("Peer {index}")}))?;
        store.call("create_stack", &json!({"ids":[a["id"],b["id"]]}))?;
        let detail = store.call("list_stack_details", &json!({}))?;
        let promoted = store.call("promote_stack", &json!({"stack":detail[0]["id"]}))?;
        assert_eq!(promoted["name"], "New space");
        ids.push(promoted["id"].as_str().unwrap().to_owned());
        members.push(a["id"].as_str().unwrap().to_owned());
    }
    assert_ne!(ids[0], ids[1]);
    let registry = helper(&local, &["space", "list", "--json"], None)?;
    assert_eq!(registry["data"]["spaces"].as_array().unwrap().len(), 2);
    assert!(registry["data"]["spaces"]
        .as_array()
        .unwrap()
        .iter()
        .all(|row| row["name"] == "New space"));
    let find = helper(
        &local,
        &["find", "Subject", "--space", &ids[1], "--json"],
        None,
    )?;
    assert_eq!(find["data"]["items"][0]["capture"]["id"], members[1]);
    assert_eq!(
        find["data"]["items"][0]["capture"]["spaceIds"],
        json!([ids[1]])
    );
    let ambiguous = helper(
        &local,
        &["find", "Subject", "--space", "New space", "--json"],
        None,
    )?;
    assert_eq!(ambiguous["error"]["code"], "ambiguous_selector");
    fs::write(
        local.join("agent-permissions.json"),
        br#"{"organize":true}"#,
    )?;
    let mcp = |name: &str, args: Value| {
        helper(
            &local,
            &["mcp", "serve", "--allow-write"],
            Some(
                json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":args}}),
            ),
        )
    };
    let update = mcp(
        "scrollable_update",
        json!({"id":members[0],"add_spaces":[ids[1]],"create_spaces":true}),
    )?;
    assert_ne!(update["result"]["isError"], true, "{update}");
    let refused = mcp(
        "scrollable_update",
        json!({"id":members[0],"add_spaces":["New space"],"create_spaces":true}),
    )?;
    assert_eq!(refused["result"]["isError"], true);
    let found = mcp(
        "scrollable_find",
        json!({"query":"Subject","spaces":ids,"space_match":"all","include":"summary"}),
    )?;
    let rows = found["result"]["structuredContent"]["data"]["items"]
        .as_array()
        .unwrap();
    assert_eq!(rows.len(), 1);
    assert_eq!(rows[0]["capture"]["spaceIds"], json!(ids));

    let exchange = root.path().join("exchange");
    fs::create_dir(&exchange)?;
    store.call("sync", &json!({"path":exchange}))?;
    let peer = Store::open(&root.path().join("peer"))?;
    assert_eq!(peer.call("sync", &json!({"path":exchange}))?["invalid"], 0);
    let capture = peer.call("read", &json!({"id":members[0]}))?;
    assert_eq!(capture["spaces"], json!(["New space", "New space"]));
    assert_eq!(capture["space_ids"], json!(ids));
    peer.call("rename_space", &json!({"name":ids[0],"new_name":"Renamed"}))?;
    peer.call("sync", &json!({"path":exchange}))?;
    store.call("sync", &json!({"path":exchange}))?;
    let capture = store.call("read", &json!({"id":members[0]}))?;
    assert_eq!(capture["spaces"], json!(["Renamed", "New space"]));
    assert_eq!(capture["space_ids"], json!(ids));
    Ok(())
}
