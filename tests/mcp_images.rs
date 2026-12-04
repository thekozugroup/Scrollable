use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn call(helper: &Path, vault: &Path, name: &str, arguments: Value) -> Result<Value> {
    let mut child = Command::new(helper)
        .args(["mcp", "serve", "--vault"])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    writeln!(
        child.stdin.take().unwrap(),
        "{}",
        json!({
            "jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}
        })
    )?;
    let output = child.wait_with_output()?;
    assert!(output.status.success());
    Ok(serde_json::from_slice(&output.stdout)?)
}

const PNG: &[u8] = &[
    137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 4, 0,
    0, 0, 181, 28, 12, 2, 0, 0, 0, 11, 73, 68, 65, 84, 120, 218, 99, 252, 255, 31, 0, 3, 3, 2, 0,
    239, 184, 233, 91, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
];

#[test]
fn get_id_limit_uses_a_tool_error_without_previews() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let capture = Store::open(&vault)?.call("save", &json!({"title":"A note","body":"Context"}))?;
    let id = capture["id"].as_str().unwrap();
    let helper = Path::new(env!("CARGO_BIN_EXE_scrollable"));
    let get = |n| call(helper, &vault, "scrollable_get", json!({"ids":vec![id; n]}));
    for n in [0, 51] {
        let reply = get(n)?;
        assert!(reply.get("error").is_none());
        assert_eq!(reply["result"]["isError"], true);
        let envelope = &reply["result"]["structuredContent"];
        assert_eq!(envelope["command"], "capture.get");
        assert_eq!(envelope["error"]["code"], "invalid_input");
    }
    let reply = get(50)?;
    let items = reply["result"]["structuredContent"]["data"]["items"]
        .as_array()
        .unwrap();
    assert_eq!(items.len(), 50);
    assert!(items
        .iter()
        .all(|item| item["id"] == id && item["ok"] == true));
    Ok(())
}

#[test]
fn original_image_and_legacy_reads_preserve_boundaries() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let source = root.path().join("original.png");
    fs::write(&source, PNG)?;
    let capture = store.call(
        "save",
        &json!({"title":"Image","kind":"image","file":source}),
    )?;
    let id = capture["id"].as_str().unwrap();
    let uri = format!("scrollable://file/{id}/attachment");
    let helper = Path::new(env!("CARGO_BIN_EXE_scrollable"));
    let legacy = call(helper, &vault, "scrollable_read", json!({"uri":uri}))?;
    let original = call(
        helper,
        &vault,
        "scrollable_read",
        json!({"uri":uri,"size":0}),
    )?;
    assert_eq!(original["result"]["content"], legacy["result"]["content"]);
    assert_eq!(original["result"]["content"][0]["type"], "image");
    assert_eq!(original["result"]["content"][0]["mimeType"], "image/png");
    let xml = root.path().join("fixture.xml");
    fs::write(&xml, "<capture/>")?;
    let xml = store.call("save", &json!({"title":"XML","file":xml}))?;
    let xml_uri = format!(
        "scrollable://file/{}/attachment/0",
        xml["id"].as_str().unwrap()
    );
    let xml = call(
        helper,
        &vault,
        "scrollable_read",
        json!({"uri":xml_uri,"size":0}),
    )?;
    assert_eq!(
        xml["result"]["content"][0]["resource"]["mimeType"],
        "application/xml"
    );
    assert_eq!(
        xml["result"]["content"][0]["resource"]["blob"],
        "PGNhcHR1cmUvPg=="
    );
    let bad = call(
        helper,
        &vault,
        "scrollable_read",
        json!({"uri":uri,"size":127}),
    )?;
    assert_eq!(bad["result"]["isError"], true);
    let bad = call(
        helper,
        &vault,
        "scrollable_get",
        json!({"ids":[id],"include_images":true,"size":0}),
    )?;
    assert_eq!(
        bad["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    let plain = call(helper, &vault, "scrollable_get", json!({"ids":[id]}))?;
    assert_eq!(plain["result"]["content"].as_array().unwrap().len(), 1);
    let managed = capture["file"].as_str().unwrap();
    fs::remove_file(managed)?;
    std::os::unix::fs::symlink(&source, managed)?;
    assert_eq!(
        call(
            helper,
            &vault,
            "scrollable_read",
            json!({"uri":uri,"size":0})
        )?["result"]["isError"],
        true
    );
    Ok(())
}

#[test]
fn packaged_preview_protocol_handles_mixed_results_limits_and_confinement() -> Result<()> {
    use std::os::unix::fs::PermissionsExt;
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let dir = root.path().join("Scrollable.app/Contents/Helpers");
    fs::create_dir_all(&dir)?;
    let helper = dir.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &helper)?;
    let renderer = dir.join("scrollable-preview");
    // The native helper has its own decoding test. This fixture exercises Rust
    // subprocess wiring and the response budget without compiling Swift.
    fs::write(dir.join("preview.png"), PNG)?;
    fs::write(
        &renderer,
        "#!/bin/sh\nif [ \"$2\" = --png ]; then exec /bin/cat \"${0%/*}/preview.png\"; fi\ncase \"$1\" in 128|512|2048) exec /bin/cat;; *) exit 1;; esac\n",
    )?;
    fs::set_permissions(&renderer, fs::Permissions::from_mode(0o700))?;

    let image = root.path().join("fixture.png");
    fs::write(&image, PNG)?;
    let mut ids = Vec::new();
    for _ in 0..21 {
        let saved = store.call(
            "save",
            &json!({"title":"Image","kind":"image","file":image}),
        )?;
        ids.push(saved["id"].clone());
    }
    let note = store.call("save", &json!({"title":"Text","body":"A note"}))?;
    let pdf = root.path().join("fixture.pdf");
    fs::write(&pdf, b"%PDF-1.4")?;
    let pdf = store.call("save", &json!({"title":"PDF","kind":"pdf","file":pdf}))?;
    let pdf_get = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({"ids":[pdf["id"]]}),
    )?;
    let attachment =
        &pdf_get["result"]["structuredContent"]["data"]["items"][0]["capture"]["attachments"][0];
    let uri = attachment["preview_uri"].as_str().unwrap();
    let original = call(
        &helper,
        &vault,
        "scrollable_read",
        json!({"uri":attachment["uri"],"size":0}),
    )?;
    assert_eq!(
        original["result"]["content"][0]["resource"]["mimeType"],
        "application/pdf"
    );
    let preview = call(
        &helper,
        &vault,
        "scrollable_read",
        json!({"uri":uri,"size":0}),
    )?;
    assert_eq!(preview["result"]["isError"], true);
    let preview = call(
        &helper,
        &vault,
        "scrollable_read",
        json!({"uri":uri,"size":128}),
    )?;
    assert_eq!(preview["result"]["content"][0]["mimeType"], "image/png");
    let mixed = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({
            "ids":[ids[0],note["id"],"missing"],"include_images":true,"size":128
        }),
    )?;
    let images = |response: &Value| {
        response["result"]["content"]
            .as_array()
            .unwrap()
            .iter()
            .filter(|block| block["type"] == "image")
            .count()
    };
    assert_eq!(mixed["result"]["isError"], true);
    assert_eq!(
        mixed["result"]["structuredContent"]["data"]["items"]
            .as_array()
            .unwrap()
            .len(),
        3
    );
    assert_eq!(images(&mixed), 1);
    let required = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({
            "ids":[ids[0],"missing"],"include_images":true,"require_all":true
        }),
    )?;
    assert_eq!(images(&required), 0);
    let capped = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({"ids":ids,"include_images":true}),
    )?;
    assert_eq!(
        capped["result"]["structuredContent"]["error"]["code"],
        "invalid_input"
    );
    let duplicates = vec![ids[0].clone(); 20];
    let capped = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({"ids":duplicates,"include_images":true}),
    )?;
    assert_eq!(images(&capped), 20);

    let large = root.path().join("large.png");
    let mut padded = PNG.to_vec();
    padded.resize(3 * 1024 * 1024, 0);
    fs::write(&large, padded)?;
    let saved = store.call("save", &json!({"title":"Large fixture","file":large}))?;
    let limited = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({
            "ids":[saved["id"],saved["id"],saved["id"]],"include_images":true
        }),
    )?;
    assert_eq!(images(&limited), 2);
    assert_eq!(
        limited["result"]["structuredContent"]["warnings"][0]["code"],
        "image_budget_exceeded"
    );

    let invalid = root.path().join("invalid.png");
    fs::write(&invalid, b"not an image")?;
    let bad = store.call("save", &json!({"title":"Invalid","file":invalid}))?;
    let invalid = call(
        &helper,
        &vault,
        "scrollable_get",
        json!({"ids":[bad["id"]],"include_images":true}),
    )?;
    assert_eq!(images(&invalid), 0);
    assert_eq!(invalid["result"]["isError"], false);
    Ok(())
}
