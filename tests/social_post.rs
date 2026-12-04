#![cfg(unix)]

use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::os::unix::fs::PermissionsExt;
use std::path::Path;

fn private_scratch() -> Result<tempfile::TempDir> {
    let root = tempfile::tempdir()?;
    std::fs::set_permissions(root.path(), std::fs::Permissions::from_mode(0o700))?;
    Ok(root)
}

// A 1×1 RGBA PNG. The optional text chunk makes a distinct valid original.
const PNG: &[u8] = &[
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0,
    0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 8, 215, 99, 248, 207, 192, 240, 31, 0, 5,
    0, 1, 255, 137, 153, 61, 29, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
];
fn image(root: &Path, name: &str, variant: u8) -> Result<Value> {
    let path = root.join(name);
    let end = PNG.len() - 12;
    let mut bytes = PNG[..end].to_vec();
    let payload = [b't', b'E', b'X', b't', b'k', 0, b'a' + variant];
    let mut crc = !0u32;
    for &byte in &payload {
        crc ^= u32::from(byte);
        for _ in 0..8 {
            crc = (crc >> 1) ^ (0xedb88320 & 0u32.wrapping_sub(crc & 1));
        }
    }
    bytes.extend(3u32.to_be_bytes());
    bytes.extend(payload);
    bytes.extend((!crc).to_be_bytes());
    bytes.extend(&PNG[end..]);
    std::fs::write(&path, bytes)?;
    Ok(json!({"path":path,"kind":"image"}))
}

fn save(store: &Store, source: &str, assets: &[Value]) -> Result<Value> {
    store.call(
        "save_social_post",
        &json!({"source_url":source,"handle":"@demo","assets":assets}),
    )
}

const SOURCE: &str = "https://twitter.com/demo/status/123?s=20#ref";

#[test]
fn draft_metadata_applies_only_to_new_assets_and_rolls_back_on_failure() -> Result<()> {
    let root = private_scratch()?;
    let vault = root.path().join("vault");
    let first = image(root.path(), "first.png", 0)?;
    let second = image(root.path(), "second.png", 1)?;
    let third = image(root.path(), "third.png", 2)?;
    let store = Store::open(&vault)?;
    let initial = store.call("save_social_post", &json!({"source_url":SOURCE,"assets":[first.clone()],"metadata":{"title":"Draft title","body":"Draft body","tags":["alpha"],"spaces":["Studio"],"triage":"archive"}}))?;
    let id = &initial["capture_ids"][0];
    let saved = store.call("read", &json!({"id":id}))?;
    assert_eq!(saved["title"], "Draft title");
    assert_eq!(saved["body"], "Draft body");
    assert_eq!(saved["tags"], json!(["alpha"]));
    assert_eq!(saved["spaces"], json!(["Studio"]));
    assert_eq!(saved["triage"], "archive");
    store.call("update", &json!({"id":id,"body":"User edit"}))?;
    let grouped = store.call("save_social_post", &json!({"source_url":SOURCE,"assets":[first.clone(),second],"metadata":{"title":"New title","body":"New body","tags":["beta"],"spaces":["New Space"],"triage":"inbox"}}))?;
    assert_eq!(grouped["reused"], 1);
    assert_eq!(grouped["first_added_id"], grouped["capture_ids"][1]);
    assert_eq!(grouped["added_ids"], json!([grouped["capture_ids"][1]]));
    assert_eq!(store.call("read", &json!({"id":id}))?["body"], "User edit");
    let new = store.call("read", &json!({"id":grouped["capture_ids"][1]}))?;
    assert_eq!(new["title"], "New title");
    assert_eq!(new["tags"], json!(["beta"]));
    assert_eq!(new["spaces"], json!(["New Space"]));
    let before = store.call("list_stack_details", &json!({}))?;
    let files = std::fs::read_dir(vault.join("files"))?.count();
    assert!(store.call("save_social_post", &json!({"source_url":SOURCE,"assets":[first,third],"metadata":{"tags":["pending"],"spaces":["Rollback"],"triage":"invalid"}})).is_err());
    assert_eq!(store.call("list_stack_details", &json!({}))?, before);
    assert_eq!(std::fs::read_dir(vault.join("files"))?.count(), files);
    assert_eq!(store.call("read", &json!({"id":id}))?["body"], "User edit");
    assert_eq!(store.call("count", &json!({}))?, 2);
    assert!(store.call("save_social_post", &json!({"source_url":SOURCE,"assets":[image(root.path(), "fourth.png", 3)?],"metadata":{"url":"https://example.invalid"}})).is_err());
    Ok(())
}

#[test]
fn post_reuses_original_bytes_and_appends_to_a_real_stack() -> Result<()> {
    let root = private_scratch()?;
    let vault = root.path().join("vault");
    let first = image(root.path(), "first.png", 0)?;
    let duplicate = image(root.path(), "copy.png", 0)?;
    let second = image(root.path(), "second.png", 1)?;
    let third = image(root.path(), "third.png", 2)?;
    let store = Store::open(&vault)?;
    let initial = save(&store, SOURCE, &[first.clone(), duplicate.clone()])?;
    assert_eq!(initial["post_id"], "x:123");
    assert_eq!(initial["added"], 1);
    assert!(initial["stack_id"].is_null());
    let a = &initial["capture_ids"][0];
    let capture = store.call("read", &json!({"id":a}))?;
    assert_eq!(capture["kind"], "image");
    assert_eq!(capture["url"], "https://x.com/demo/status/123");
    assert_eq!(capture["attachments"][0]["original_filename"], "first.png");
    let managed = Path::new(capture["file"].as_str().unwrap());
    assert!(managed.starts_with(vault.canonicalize()?));
    assert_eq!(
        std::fs::read(managed)?,
        std::fs::read(first["path"].as_str().unwrap())?
    );
    drop(store);

    let store = Store::open(&vault)?;
    let grouped = save(
        &store,
        "https://x.com/demo/status/123",
        &[second, duplicate.clone()],
    )?;
    let b = &grouped["capture_ids"][0];
    assert_eq!(&grouped["capture_ids"][1], a);
    assert_eq!(grouped["reused"], 1);
    let stack = &grouped["stack_id"];
    assert!(stack.is_string());
    assert_eq!(
        store.call("list_stack_details", &json!({}))?,
        json!([{"id":stack,"name":"@demo","members":[a,b]}])
    );

    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let restored = Store::open(&backup)?;
    assert_eq!(
        save(&restored, SOURCE, std::slice::from_ref(&duplicate))?["stack_id"],
        *stack
    );
    let appended = save(&store, SOURCE, std::slice::from_ref(&third))?;
    let c = &appended["capture_ids"][0];
    assert_eq!(
        store.call("stack_selection", &json!({"stack":stack}))?,
        json!([a, b, c])
    );
    assert_eq!(store.call("count", &json!({}))?, 3);
    store.call("update", &json!({"id":a,"trashed":true}))?;
    assert_eq!(
        save(&store, SOURCE, &[duplicate])?["capture_ids"],
        json!([a])
    );
    assert_eq!(
        store.call("stack_selection", &json!({"stack":stack}))?,
        json!([b, c])
    );
    store.call("delete_stack", &json!({"stack":stack,"trash_items":false}))?;
    assert!(save(&store, SOURCE, &[third])?["stack_id"].is_null());
    let fourth = image(root.path(), "fourth.png", 3)?;
    assert!(save(&store, SOURCE, &[fourth]).is_err());
    assert_eq!(store.call("count", &json!({}))?, 2);
    Ok(())
}

#[test]
fn invalid_batch_and_failed_sql_leave_no_capture_or_managed_file() -> Result<()> {
    let root = private_scratch()?;
    let vault = root.path().join("vault");
    let first = image(root.path(), "first.png", 0)?;
    let second = image(root.path(), "second.png", 1)?;
    let store = Store::open(&vault)?;
    for invalid in [
        "http://x.com/demo/status/123",
        "https://x.com.example.invalid/demo/status/123",
        "https://spoof@x.com/demo/status/123",
        "https://x.com/demo/status/%31",
        "https://x.com/../status/123",
        "https://x.com/demo/status/123/photo/1",
    ] {
        assert!(
            save(&store, invalid, std::slice::from_ref(&first)).is_err(),
            "{invalid}"
        );
    }
    assert!(save(
        &store,
        SOURCE,
        &[
            first.clone(),
            json!({
                "path":second["path"],"kind":"video"
            })
        ]
    )
    .is_err());
    assert!(save(
        &store,
        SOURCE,
        &[json!({"path":"first.png","kind":"image"})]
    )
    .is_err());
    #[cfg(unix)]
    {
        let link = root.path().join("alias.png");
        std::os::unix::fs::symlink(first["path"].as_str().unwrap(), &link)?;
        assert!(save(&store, SOURCE, &[json!({"path":link,"kind":"image"})]).is_err());
    }
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    db.execute_batch(
        "CREATE TRIGGER refuse_stack BEFORE INSERT ON library_stacks
      BEGIN SELECT RAISE(ABORT, 'simulated stack failure'); END;",
    )?;
    assert!(save(&store, SOURCE, &[first.clone(), second.clone()]).is_err());
    assert_eq!(store.call("count", &json!({}))?, 0);
    assert_eq!(std::fs::read_dir(vault.join("files"))?.count(), 0);
    db.execute_batch("DROP TRIGGER refuse_stack")?;
    assert_eq!(save(&store, SOURCE, &[first, second])?["added"], 2);
    Ok(())
}

#[test]
fn concurrent_review_batches_share_identity_and_append_once() -> Result<()> {
    let root = private_scratch()?;
    let vault = root.path().join("vault");
    Store::open(&vault)?;
    let first = image(root.path(), "first.png", 0)?;
    let second = image(root.path(), "second.png", 1)?;
    let third = image(root.path(), "third.png", 2)?;
    let start = std::sync::Barrier::new(2);
    let (left, right) = std::thread::scope(|scope| {
        let run = |asset| -> Result<Value> {
            let store = Store::open(&vault);
            start.wait();
            save(&store?, SOURCE, &[first.clone(), asset])
        };
        let a = scope.spawn(move || run(second));
        let b = scope.spawn(move || run(third));
        (a.join().unwrap(), b.join().unwrap())
    });
    let left = left?;
    let right = right?;
    assert_eq!(left["stack_id"], right["stack_id"]);
    assert_eq!(left["capture_ids"][0], right["capture_ids"][0]);
    assert_eq!(
        left["added"].as_u64().unwrap() + right["added"].as_u64().unwrap(),
        3
    );
    let store = Store::open(&vault)?;
    let stacks = store.call("list_stack_details", &json!({}))?;
    let members = stacks[0]["members"].as_array().unwrap();
    assert_eq!(members.len(), 3);
    assert_eq!(members[0], left["capture_ids"][0]);
    assert!(members.contains(&left["capture_ids"][1]));
    assert!(members.contains(&right["capture_ids"][1]));
    Ok(())
}

#[test]
fn fifo_and_escaping_symlink_are_rejected_without_blocking_rpc() -> Result<()> {
    use std::io::Write;
    use std::process::{Command, Stdio};
    use std::time::{Duration, Instant};

    let root = private_scratch()?;
    let vault = root.path().join("vault");
    let fifo = root.path().join("blocked.png");
    assert!(Command::new("mkfifo").arg(&fifo).status()?.success());
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["rpc", "--vault"])
        .arg(&vault)
        .stdin(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()?;
    child.stdin.take().unwrap().write_all(&serde_json::to_vec(&json!({
        "op":"save_social_post","args":{"source_url":SOURCE,"assets":[{"path":fifo,"kind":"image"}]}
    }))?)?;
    let deadline = Instant::now() + Duration::from_secs(5);
    while child.try_wait()?.is_none() {
        if Instant::now() >= deadline {
            child.kill()?;
            child.wait()?;
            anyhow::bail!("FIFO blocked the RPC");
        }
        std::thread::sleep(Duration::from_millis(10));
    }
    let result = child.wait_with_output()?;
    assert!(!result.status.success());
    assert!(String::from_utf8_lossy(&result.stderr).contains("regular file"));

    let store = Store::open(&vault)?;
    let other = private_scratch()?;
    let outside = image(other.path(), "outside.png", 0)?;
    let link = root.path().join("outside.png");
    std::os::unix::fs::symlink(outside["path"].as_str().unwrap(), &link)?;
    assert!(save(&store, SOURCE, &[json!({"path":link,"kind":"image"})]).is_err());
    let inside = image(root.path(), "inside.png", 1)?;
    assert!(save(&store, SOURCE, &[inside.clone(), outside]).is_err());
    std::fs::set_permissions(root.path(), std::fs::Permissions::from_mode(0o755))?;
    assert!(save(&store, SOURCE, &[inside]).is_err());
    assert_eq!(store.call("count", &json!({}))?, 0);
    assert_eq!(std::fs::read_dir(vault.join("files"))?.count(), 0);
    Ok(())
}
