use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use sha2::{Digest, Sha256};
use std::{
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn mcp(vault: &Path, method: &str, params: Value) -> Result<Value> {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--vault"])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    writeln!(
        child.stdin.take().unwrap(),
        "{}",
        json!({"jsonrpc":"2.0","id":1,"method":method,"params":params})
    )?;
    let output = child.wait_with_output()?;
    assert!(output.status.success());
    Ok(serde_json::from_slice(&output.stdout)?)
}

#[test]
fn virtual_note_metadata_and_reads_preserve_current_utf8_bytes() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let note = store.call(
        "save",
        &json!({"title":"Note","body":"café 🌊\r\nsecond\r\n\r\n"}),
    )?;
    let id = &note["id"];
    let tool = |name, arguments| {
        mcp(
            root.path(),
            "tools/call",
            json!({"name":name,"arguments":arguments}),
        )
    };
    let get = || -> Result<Value> {
        Ok(
            tool("scrollable_get", json!({"ids":[id]}))?["result"]["structuredContent"]["data"]
                ["items"][0]["capture"]
                .clone(),
        )
    };
    let templates = mcp(root.path(), "resources/templates/list", json!({}))?;
    assert!(templates["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://file/{id}/note"
            && item["mimeType"] == "text/markdown"));
    let mut uri = Value::Null;
    for body in [
        "café 🌊\r\nsecond\r\n\r\n",
        "Edited\n\n",
        "No terminal newline",
    ] {
        store.call("update", &json!({"id":id,"body":body}))?;
        let capture = get()?;
        assert_eq!(capture["fileCount"], 1);
        assert_eq!(capture["attachments"], json!([]));
        let file = &capture["files"][0];
        if uri.is_null() {
            uri = file["uri"].clone();
        }
        assert_eq!(file["uri"], uri);
        assert_eq!(file["sizeBytes"], body.len());
        assert_eq!(
            file["checksum"],
            format!("sha256:{:x}", Sha256::digest(body.as_bytes()))
        );
        let resource = mcp(root.path(), "resources/read", json!({"uri":uri}))?;
        assert_eq!(
            resource["result"]["contents"][0]["mimeType"],
            "text/markdown"
        );
        assert_eq!(resource["result"]["contents"][0]["text"], body);
        assert_eq!(
            tool("scrollable_read", json!({"uri":uri}))?["result"]["content"][0]["text"],
            body
        );
    }
    store.call("update", &json!({"id":id,"body":"x".repeat(1024*1024+1)}))?;
    assert_eq!(
        mcp(root.path(), "resources/read", json!({"uri":uri}))?["error"]["code"],
        -32002
    );
    assert_eq!(
        tool("scrollable_read", json!({"uri":uri}))?["result"]["isError"],
        true
    );
    store.call("update", &json!({"id":id,"body":""}))?;
    assert_eq!(get()?["fileCount"], 0);
    for uri in [uri, json!("scrollable://file/unknown/note")] {
        assert_eq!(
            mcp(root.path(), "resources/read", json!({"uri":uri}))?["error"]["code"],
            -32002
        );
    }
    Ok(())
}

#[test]
fn actual_markdown_attachment_keeps_its_existing_resolution() -> Result<()> {
    let root = tempfile::tempdir()?;
    let original = root.path().join("original.md");
    std::fs::write(&original, "Original\n")?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let capture = store.call(
        "save",
        &json!({"kind":"note","title":"Existing","body":"A different body","file":original}),
    )?;
    let get = mcp(
        &vault,
        "tools/call",
        json!({"name":"scrollable_get","arguments":{"ids":[capture["id"]]}}),
    )?;
    let capture = &get["result"]["structuredContent"]["data"]["items"][0]["capture"];
    assert_eq!(capture["fileCount"], 1);
    assert_eq!(capture["files"][0]["kind"], "original");
    let uri = &capture["files"][0]["uri"];
    let result = mcp(&vault, "resources/read", json!({"uri":uri}))?;
    assert_eq!(result["result"]["contents"][0]["text"], "Original\n");
    Ok(())
}

#[test]
fn imported_note_link_reads_original_markdown_with_both_mcp_routes() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let backup = root.path().join("Extracted Library");
    let capture = backup.join("Library/2026/12/cap_A");
    let system = backup.join("System/shared");
    std::fs::create_dir_all(&capture)?;
    std::fs::create_dir_all(&system)?;
    std::fs::write(
        system.join("vault.json"),
        r#"{"schemaVersion":1,"vaultId":"vault_fixture","app":{"minimumSupportedVersion":"2.0.0"}}"#,
    )?;
    let body = "Note from a backup 🌊\r\n\r\n";
    std::fs::write(capture.join("note.md"), body)?;
    std::fs::write(
        capture.join("capture.json"),
        serde_json::to_vec(&json!({
            "schemaVersion":1,"id":"cap_A","type":"note","title":"Imported note",
            "createdAt":"2026-12-03T20:50:37.585Z", "content":{"notePath":"note.md"},
            "state":{}, "organization":{}, "files":[{
                "kind":"note", "path":"note.md", "sizeBytes":body.len(),
                "checksum":format!("sha256:{:x}", Sha256::digest(body))
            }]
        }))?,
    )?;
    let store = Store::open(&vault)?;
    assert_eq!(
        store.call("archive_import", &json!({"path":backup}))?["imported"],
        1
    );

    let uri = "scrollable://archive/file/cap_A/file_note";
    let resource = mcp(&vault, "resources/read", json!({"uri":uri}))?;
    assert_eq!(
        resource["result"]["contents"][0],
        json!({"uri":uri,"mimeType":"text/markdown","text":body})
    );
    let tool = mcp(
        &vault,
        "tools/call",
        json!({"name":"scrollable_read","arguments":{"uri":uri}}),
    )?;
    assert_eq!(tool["result"]["content"][0]["text"], body);
    let native = mcp(
        &vault,
        "resources/read",
        json!({"uri":"scrollable://open/cap_A"}),
    )?;
    let markdown = &native["result"]["contents"][0]["text"];
    assert!(markdown.as_str().unwrap().contains(body.trim_end()));
    let discovery = mcp(&vault, "resources/templates/list", json!({}))?;
    let template = discovery["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .find(|resource| resource["uriTemplate"] == "scrollable://archive/file/{captureId}/{fileId}")
        .expect("the imported file link is discoverable");
    assert_eq!(template["name"], "imported_attachment");
    for uri in ["\u{72}esurf://open/cap_A", "https://\u{72}esurf.so/open#cap_A"] {
        let result = mcp(&vault, "resources/read", json!({"uri":uri}))?;
        assert_eq!(result["result"]["contents"][0]["text"], *markdown);
        let tool = mcp(
            &vault,
            "tools/call",
            json!({"name":"scrollable_read","arguments":{"uri":uri}}),
        )?;
        assert_eq!(tool["result"]["content"][0]["text"], *markdown);
    }
    assert_eq!(
        mcp(
            &vault,
            "resources/read",
            json!({"uri":"scrollable://archive/file/cap_missing/file_note"})
        )?["error"]["code"],
        -32002
    );
    for uri in [
        "scrollable://archive/file/cap_A/file_note/preview",
        "scrollable://archive/file/cap_A/../file_note",
    ] {
        assert_eq!(
            mcp(&vault, "resources/read", json!({"uri":uri}))?["error"]["code"],
            -32602
        );
    }
    Ok(())
}
