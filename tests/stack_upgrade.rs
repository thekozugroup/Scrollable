use anyhow::{ensure, Context, Result};
use rusqlite::Connection;
use serde_json::{json, Value};
use std::{
    path::Path,
    process::{Command, Stdio},
};

fn rpc(helper: &Path, vault: &Path, op: &str, args: Value) -> Result<Value> {
    let mut child = Command::new(helper)
        .args(["rpc", "--vault"])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()?;
    serde_json::to_writer(
        child.stdin.take().context("missing RPC input pipe")?,
        &json!({"op":op,"args":args}),
    )?;
    let output = child.wait_with_output()?;
    ensure!(
        output.status.success(),
        "{op}: {}",
        String::from_utf8_lossy(&output.stderr)
    );
    Ok(serde_json::from_slice(&output.stdout)?)
}

fn schema(vault: &Path) -> Result<i64> {
    Ok(
        Connection::open(vault.join("scrollable.sqlite3"))?.query_row(
            "PRAGMA user_version",
            [],
            |row| row.get(0),
        )?,
    )
}

fn v13(vault: &Path, old: Option<&Path>) -> Result<()> {
    if let Some(helper) = old {
        rpc(helper, vault, "count", json!({}))?;
    } else {
        std::fs::create_dir_all(vault)?;
        let db = Connection::open(vault.join("scrollable.sqlite3"))?;
        db.create_scalar_function(
            "legacy_space_id",
            1,
            rusqlite::functions::FunctionFlags::SQLITE_UTF8,
            |ctx| {
                use sha2::{Digest, Sha256};
                Ok(format!(
                    "{:x}",
                    Sha256::digest(ctx.get::<String>(0)?.as_bytes())
                ))
            },
        )?;
        let source = Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
        db.execute_batch(&std::fs::read_to_string(source.join("store.sql"))?)?;
        for version in 2..=13 {
            db.execute_batch(&std::fs::read_to_string(
                source.join(format!("store_v{version}.sql")),
            )?)?;
        }
    }
    assert_eq!(schema(vault)?, 13);
    Ok(())
}

#[test]
fn upgrades_populated_and_no_stack_vaults() -> Result<()> {
    let root = tempfile::tempdir()?;
    let old = std::env::var_os("SCROLLABLE_PREVIEW8_HELPER").map(std::path::PathBuf::from);
    let packaged = std::env::var_os("SCROLLABLE_STACK_TEST_HELPER").map(std::path::PathBuf::from);
    let new = packaged
        .as_deref()
        .unwrap_or_else(|| Path::new(env!("CARGO_BIN_EXE_scrollable")));
    let vault = root.path().join("populated");
    let empty = root.path().join("no-stack");
    v13(&vault, old.as_deref())?;
    v13(&empty, old.as_deref())?;

    let mut ids = Vec::new();
    let mut baseline = None;
    if let Some(helper) = &old {
        for n in 0..7 {
            let saved = rpc(
                helper,
                &vault,
                "save",
                json!({
                    "title":format!("Fixture {n}"),"body":"Personal note",
                    "spaces":["QA Space"],"tags":["synthetic"],"preference":"like"
                }),
            )?;
            ids.push(saved["id"].as_str().unwrap().to_owned());
        }
        for pair in [&ids[..2], &ids[2..4]] {
            rpc(helper, &vault, "create_stack", json!({"ids":pair}))?;
        }
        baseline = Some(rpc(helper, &vault, "list_stacks", json!({}))?);
        rpc(
            helper,
            &empty,
            "save",
            json!({"title":"Unstacked","preference":"dislike"}),
        )?;
    } else {
        // Only seed v13-format rows. The product must perform the upgrade itself.
        let db = Connection::open(vault.join("scrollable.sqlite3"))?;
        db.execute_batch(
            "CREATE TABLE library_stack_members (
                capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
                stack TEXT NOT NULL
             ) WITHOUT ROWID;
             CREATE INDEX library_stack_members_stack ON library_stack_members(stack);",
        )?;
        for n in 0..7 {
            let id = format!("{n:032x}");
            db.execute("INSERT INTO captures(id,title,kind,body,tags,preference) VALUES (?,?,'note','Personal note','[\"synthetic\"]','like')",
                (&id, format!("Fixture {n}")))?;
            if n < 4 {
                db.execute(
                    "INSERT INTO library_stack_members VALUES (?,?)",
                    (&id, format!("stack-{}", n / 2)),
                )?;
            }
            ids.push(id);
        }
        db.execute("INSERT INTO spaces(name) VALUES ('QA Space')", [])?;
        db.execute(
            "INSERT INTO capture_spaces SELECT seq, 'QA Space', 0 FROM captures",
            [],
        )?;
        Connection::open(empty.join("scrollable.sqlite3"))?.execute(
            "INSERT INTO captures(title,kind,body,tags,preference) VALUES ('Unstacked','note','','[]','dislike')", [],
        )?;
    }
    let call = |op, args| rpc(new, &vault, op, args);
    let details = || call("list_stack_details", json!({}));
    let membership = call("list_stacks", json!({}))?;
    assert_eq!(schema(&vault)?, 37);
    if let Some(baseline) = baseline {
        assert_eq!(membership, baseline);
    }
    assert_eq!(membership.as_object().unwrap().len(), 4);
    let target = membership[&ids[0]].as_str().unwrap();
    let kept = membership[&ids[2]].as_str().unwrap();
    assert_ne!(target, kept);
    let state = |items: Value, id: &str| {
        items
            .as_array()
            .unwrap()
            .iter()
            .find(|row| row["id"] == id)
            .unwrap()
            .clone()
    };
    let opened = details()?;
    let mut first = ids[..2].to_vec();
    first.sort();
    let mut second = ids[2..4].to_vec();
    second.sort();
    assert_eq!(
        state(opened.clone(), target),
        json!({"id":target,"name":null,"members":first})
    );
    assert_eq!(
        state(opened.clone(), kept),
        json!({"id":kept,"name":null,"members":second})
    );
    assert!(call(
        "append_stack",
        json!({"stack":target,"ids":[ids[4], "unknown"]})
    )
    .is_err());
    assert_eq!(details()?, opened);

    let other_before = call("read", json!({"id":ids[6]}))?;
    for _ in 0..2 {
        call(
            "append_stack",
            json!({"stack":target,"ids":[ids[5],ids[1],ids[4],ids[5]]}),
        )?;
    }
    first.extend([ids[5].clone(), ids[4].clone()]);
    call("rename_stack", json!({"stack":target,"name":"Study"}))?;
    let renamed = details()?;
    assert_eq!(
        state(renamed.clone(), target),
        json!({"id":target,"name":"Study","members":first})
    );
    assert_eq!(state(renamed.clone(), kept), state(opened, kept));
    assert_eq!(call("read", json!({"id":ids[6]}))?, other_before);
    let member = call("read", json!({"id":ids[5]}))?;
    assert_eq!(member["body"], "Personal note");
    assert_eq!(member["spaces"], json!(["QA Space"]));
    assert_eq!(member["tags"], json!(["synthetic"]));
    assert_eq!(member["preference"], "like");

    let backup = root.path().join("restore");
    call("backup", json!({"path":backup}))?;
    assert_eq!(rpc(new, &backup, "list_stack_details", json!({}))?, renamed);
    assert_eq!(rpc(new, &backup, "read", json!({"id":ids[5]}))?, member);

    assert_eq!(
        rpc(new, &empty, "list_stack_details", json!({}))?,
        json!([])
    );
    assert_eq!(schema(&empty)?, 37);
    let rows = rpc(new, &empty, "list", json!({}))?;
    assert_eq!(rows.as_array().unwrap().len(), 1);
    assert_eq!(rows[0]["title"], "Unstacked");
    assert_eq!(rows[0]["preference"], "dislike");
    assert!(rows[0].get("device_name").is_none());
    assert!(rows[0]["id"].is_string());
    Ok(())
}
