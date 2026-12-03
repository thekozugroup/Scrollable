use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{fs, path::Path};

fn write_json(path: &Path, json: &Value) -> Result<()> {
    fs::write(path, serde_json::to_vec_pretty(json)?)?;
    Ok(())
}

#[test]
fn imports_supported_fields_and_rejects_changed_identities_and_paths() -> Result<()> {
    let root = tempfile::tempdir()?;
    let fixture = root.path().join("resurf");
    let shared = fixture.join("System/shared");
    fs::create_dir_all(&shared)?;
    write_json(
        &shared.join("vault.json"),
        &json!({
            "schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}
        }),
    )?;
    write_json(
        &shared.join("spaces.json"),
        &json!([
            {"id":"space_A","name":"First"},{"id":"space_B","name":"Second"}
        ]),
    )?;
    let folder = fixture.join("Library/2026/12/cap_A");
    fs::create_dir_all(&folder)?;
    let body = b"# Original note\n";
    fs::write(folder.join("note.md"), body)?;
    let time = "2026-12-03T20:50:37.585Z";
    let row = json!({
        "schemaVersion":1,"id":"cap_A","type":"note","title":"Origin","createdAt":time,"updatedAt":time,
        "state":{"archivedAt":time,"pinnedAt":time,"deletedAt":time},
        "organization":{"spaceIds":["space_A","space_B"],"primarySpaceId":"space_B","tags":["qa"]},
        "content":{"notePath":"note.md"},
        "files":[{"kind":"note","path":"note.md","sizeBytes":body.len(),
                  "checksum":format!("sha256:{:x}",Sha256::digest(body))}],
        "comments":[{"id":"sample","text":"A comment","source":"user","createdAt":time}]
    });
    let path = folder.join("capture.json");
    write_json(&path, &row)?;
    let bad = fixture.join("Library/2026/12/cap_B");
    fs::create_dir_all(&bad)?;
    let mut unsafe_row = row.clone();
    unsafe_row["id"] = json!("cap_B");
    unsafe_row["files"][0]["path"] = json!("../cap_A/note.md");
    write_json(&bad.join("capture.json"), &unsafe_row)?;
    let collision = fixture.join("Library/2026/11/cap_C");
    fs::create_dir_all(&collision)?;
    let collision2 = fixture.join("Library/2026/12/cap_C");
    fs::create_dir_all(&collision2)?;

    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":fixture});
    let preview = store.call("resurf_preview", &args)?;
    assert_eq!(preview["valid"], 1);
    assert_eq!(preview["invalid"], 2);
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    assert_eq!(store.call("resurf_import", &args)?["imported"], 1);
    let imported = store.call("read", &json!({"id":"cap_A"}))?;
    assert_eq!(imported["body"], "# Original note\n");
    assert_eq!(imported["spaces"], json!(["Second", "First"]));
    assert_eq!(imported["tags"], json!(["qa"]));
    assert_eq!(imported["triage"], "archive");
    assert_eq!(imported["favorite"], true);
    assert_eq!(imported["trashed"], true);
    assert_eq!(imported["created_at"], 1796331037_i64);
    assert_eq!(
        store.call("annotations", &json!({"id":"cap_A"}))?[0]["text"],
        "A comment"
    );

    store.call("update", &json!({"id":"cap_A","title":"Keep edit"}))?;
    assert_eq!(store.call("resurf_import", &args)?["skipped"], 1);
    let mut changed = row.clone();
    changed["title"] = json!("Changed source");
    write_json(&path, &changed)?;
    assert_eq!(store.call("resurf_import", &args)?["invalid"], 3);
    assert_eq!(
        store.call("read", &json!({"id":"cap_A"}))?["title"],
        "Keep edit"
    );
    assert_eq!(
        store
            .call("annotations", &json!({"id":"cap_A"}))?
            .as_array()
            .unwrap()
            .len(),
        1
    );
    Ok(())
}
