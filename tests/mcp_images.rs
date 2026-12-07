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
fn read_tool_errors_and_size_follow_the_uri_type() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let note = Store::open(&vault)?.call("save", &json!({"title":"A note","body":"Saved text"}))?;
    let helper = Path::new(env!("CARGO_BIN_EXE_scrollable"));
    let open = format!("scrollable://open/{}", note["id"].as_str().unwrap());
    let file = format!("scrollable://file/{}/note", note["id"].as_str().unwrap());
    for arguments in [
        json!({}),
        json!({"uri":" "}),
        json!({"uri":null}),
        json!({"uri":open,"extra":true}),
        json!({"uri":file,"size":127}),
        json!({"uri":file,"size":4097}),
        json!({"uri":file,"size":"128"}),
    ] {
        let reply = call(helper, &vault, "scrollable_read", arguments)?;
        assert_eq!(reply["result"]["isError"], true, "{reply}");
        assert_eq!(reply["result"]["content"][0]["type"], "text");
        assert!(reply["result"].get("structuredContent").is_none());
    }
    for size in [json!(127), json!(4097), json!("128"), json!(-1)] {
        let reply = call(helper, &vault, "scrollable_read", json!({"uri":open,"size":size}))?;
        assert_eq!(reply["result"]["isError"], false, "{reply}");
        assert!(reply["result"]["content"][0]["text"].as_str().unwrap().contains("Saved text"));
    }
    Ok(())
}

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

#[test]
fn imported_archive_palette_and_ocr_are_readable_and_survive_replication() -> Result<()> {
    use sha2::{Digest, Sha256};

    let root = tempfile::tempdir()?;
    let source = root.path().join("archive");
    let directory = source.join("Library/2026/12/cap_Colors");
    let shared = source.join("System/shared");
    fs::create_dir_all(directory.join("files"))?;
    fs::create_dir_all(&shared)?;
    fs::write(
        shared.join("vault.json"),
        br#"{"schemaVersion":1,"vaultId":"vault_QA","app":{"minimumSupportedVersion":"2.0.0"}}"#,
    )?;
    let palette_path = directory.join("files/colors.json");
    let palette =
        br#"[{"red":142,"green":101,"blue":168,"coverage":0.5,"population":300,"kind":"muted"}]"#;
    fs::write(directory.join("files/original.png"), PNG)?;
    fs::write(&palette_path, palette)?;
    let ocr = "A periwinkle lantern";
    fs::write(directory.join("files/ocr.txt"), ocr)?;
    fs::write(
        directory.join("capture.json"),
        serde_json::to_vec(&json!({
            "schemaVersion":1,"id":"cap_Colors","type":"image","title":"Copper image",
            "createdAt":"2026-12-03T20:50:37.585Z","state":{},"organization":{},"content":{},
            "files":[
                {"id":"file_original","kind":"original","path":"files/original.png","sizeBytes":PNG.len(),"width":1,"height":2,
                 "checksum":format!("sha256:{:x}", Sha256::digest(PNG))},
                {"id":"file_colors","kind":"colors","path":"files/colors.json","sizeBytes":palette.len()},
                {"id":"file_ocr","kind":"ocr","path":"files/ocr.txt","sizeBytes":ocr.len()}
            ]
        }))?,
    )?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);

    let cli = |args: &[&str]| -> Result<Value> {
        let output = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(args)
            .args(["--format", "json", "--vault"])
            .arg(&vault)
            .output()?;
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stdout)
        );
        Ok(serde_json::from_slice(&output.stdout)?)
    };
    let listed = cli(&["capture", "list"])?;
    assert_eq!(listed["data"]["captures"][0]["fileCount"], 3);
    let get = cli(&["capture", "get", "cap_Colors", "--include", "content"])?;
    let capture = &get["data"]["items"][0]["capture"];
    assert_eq!(capture["fileCount"], 3);
    assert_eq!(capture["content"], json!({}));
    let files = capture["files"].as_array().unwrap();
    assert_eq!(files.len(), 3);
    for (file, role, mime) in [
        (&files[0], "original", "image/png"),
        (&files[1], "colors", "application/json"),
        (&files[2], "ocr", "text/plain"),
    ] {
        assert_eq!(file["kind"], role);
        assert_eq!(file["mimeType"], mime);
    }
    let get = cli(&[
        "capture",
        "get",
        "cap_Colors",
        "--include",
        "context",
        "--compact",
    ])?;
    let capture = &get["data"]["items"][0]["capture"];
    assert_eq!(capture["files"], json!(files));
    assert_eq!(capture["context"]["sections"][0]["text"], ocr);

    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let exchange = root.path().join("exchange");
    fs::create_dir(&exchange)?;
    let replica = root.path().join("replica");
    store.call("sync", &json!({"path":exchange}))?;
    Store::open(&replica)?.call("sync", &json!({"path":exchange}))?;
    let helper = Path::new(env!("CARGO_BIN_EXE_scrollable"));
    for copy in [&vault, &backup, &replica] {
        let response = call(
            helper,
            copy,
            "scrollable_get",
            json!({"ids":["cap_Colors"]}),
        )?;
        let capture = &response["result"]["structuredContent"]["data"]["items"][0]["capture"];
        assert_eq!(capture["fileCount"], 3);
        assert_eq!(capture["body"], ocr);
        assert_eq!(capture["files"][0]["kind"], "original");
        assert_eq!(capture["files"][0]["id"], "attachment_0");
        for (index, id) in ["file_original", "file_colors", "file_ocr"]
            .iter()
            .enumerate()
        {
            let file = &capture["files"][index];
            if copy == &replica {
                assert!(file.get("sourceId").is_none());
            } else {
                assert_eq!(file["sourceId"], *id);
            }
        }
        let recognized = &capture["files"][2];
        assert_eq!(recognized["kind"], "ocr");
        assert_eq!(recognized["mimeType"], "text/plain");
        assert_eq!(recognized["sizeBytes"], ocr.len());
        let read = call(
            helper,
            copy,
            "scrollable_read",
            json!({"uri":recognized["uri"],"size":0}),
        )?;
        assert_eq!(read["result"]["content"][0]["text"], ocr);
        let markdown = call(
            helper,
            copy,
            "scrollable_read",
            json!({"uri":"scrollable://open/cap_Colors"}),
        )?;
        let markdown = markdown["result"]["content"][0]["text"].as_str().unwrap();
        assert_eq!(markdown.matches(ocr).count(), 1);
        assert!(markdown.contains("#### ocr"));
        assert!(markdown.contains("muted: #8E65A8 (population 300)"));
        assert!(markdown.contains("colors.json") && markdown.contains("ocr.txt"));
        assert!(markdown.contains("scrollable://file/cap_Colors/attachment/2"));
        assert!(!markdown.contains(copy.to_str().unwrap()));
        let handoff = Store::open(copy)?.call("create_handoff", &json!({"ids":["cap_Colors"]}))?;
        let selected = call(
            helper,
            copy,
            "scrollable_read",
            json!({"uri":handoff["uri"]}),
        )?;
        assert!(selected["result"]["content"][0]["text"]
            .as_str()
            .unwrap()
            .contains(markdown));
        let find = call(
            helper,
            copy,
            "scrollable_find",
            json!({"query":"periwinkle","include":"context"}),
        )?;
        let found = &find["result"]["structuredContent"]["data"]["items"][0];
        let context = &found["detail"]["context"];
        assert_eq!(found["capture"]["fileCount"], 3);
        assert_eq!(context["complete"], true);
        assert_eq!(
            context["sections"],
            json!([{"kind":"ocr","available":true,
            "mimeType":"text/plain","sizeBytes":ocr.len(),"text":ocr,
            "truncated":false,"fileId":"2"}])
        );
        assert_eq!(found["detail"]["files"][2]["uri"], recognized["uri"]);
        assert_eq!(found["detail"]["files"][2]["kind"], "ocr");
        let colors = &capture["files"][1];
        assert_eq!(colors["kind"], "colors");
        assert_eq!(colors["mimeType"], "application/json");
        assert_eq!(colors["sizeBytes"], palette.len());
        assert_eq!(
            colors["checksum"],
            format!("sha256:{:x}", Sha256::digest(palette))
        );
        let read = call(
            helper,
            copy,
            "scrollable_read",
            json!({"uri":colors["uri"],"size":0}),
        )?;
        let resource = &read["result"]["content"][0]["resource"];
        assert_eq!(resource["mimeType"], "application/json");
        assert_eq!(
            resource["blob"],
            "W3sicmVkIjoxNDIsImdyZWVuIjoxMDEsImJsdWUiOjE2OCwiY292ZXJhZ2UiOjAuNSwicG9wdWxhdGlvbiI6MzAwLCJraW5kIjoibXV0ZWQifV0="
        );
    }

    let legacy_read = |vault: &Path, id: &str| {
        call(
            helper,
            vault,
            "scrollable_read",
            json!({"uri":format!("\u{72}esurf://file/cap_Colors/{id}"),"size":0}),
        )
    };
    let original = legacy_read(&vault, "file_original")?;
    let blocks = original["result"]["content"].as_array().unwrap();
    assert_eq!(blocks.len(), 2);
    assert_eq!(blocks[0], json!({"type":"text","text":"Original image (1 × 2): \u{72}esurf://file/cap_Colors/file_original"}));
    assert_eq!(blocks[1]["type"], "image");
    assert_eq!(blocks[1]["mimeType"], "image/png");
    assert_eq!(
        legacy_read(&backup, "file_ocr")?["result"]["content"][0]["text"],
        ocr
    );
    let uri = "\u{72}esurf://file/cap_Colors/file_ocr";
    let invalid = call(helper, &backup, "scrollable_read", json!({"uri":uri,"size":127}))?;
    assert_eq!(invalid["result"]["isError"], true);
    assert_eq!(invalid["result"]["content"][0]["type"], "text");
    assert!(invalid["result"].get("structuredContent").is_none());
    let valid = call(helper, &backup, "scrollable_read", json!({"uri":uri,"size":128}))?;
    assert_eq!(valid["result"]["content"][0]["text"], ocr);
    let open = call(
        helper,
        &backup,
        "scrollable_read",
        json!({"uri":"scrollable://open/cap_Colors","size":127}),
    )?;
    assert_ne!(open["result"]["isError"], true);
    assert_eq!(open["result"]["content"][0]["type"], "text");
    assert_eq!(
        legacy_read(&replica, "file_ocr")?["result"]["isError"],
        true
    );
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3"))?;
    db.execute(
        "UPDATE archive_imports SET source_dates = json_remove(source_dates, '$.fileDimensions')",
        [],
    )?;
    assert_eq!(legacy_read(&vault, "file_original")?["result"]["content"][0]["text"],
        "Original image (1 × 1): \u{72}esurf://file/cap_Colors/file_original");
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    assert_eq!(legacy_read(&vault, "file_original")?["result"]["content"][0], blocks[0]);
    db.execute(
        "UPDATE archive_imports SET source_dates = json_remove(source_dates, '$.fileAliases')",
        [],
    )?;
    assert_eq!(store.call("archive_preview", &args)?["skipped"], 1);
    assert_eq!(legacy_read(&vault, "file_ocr")?["result"]["isError"], true);
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    assert_eq!(
        legacy_read(&vault, "file_ocr")?["result"]["content"][0]["text"],
        ocr
    );
    let capture = store.call("read", &json!({"id":"cap_Colors"}))?;
    let original = Path::new(capture["attachments"][0]["path"].as_str().unwrap());
    fs::write(original, [PNG, b"different bytes"].concat())?;
    let changed = call(
        helper,
        &vault,
        "scrollable_get",
        json!({"ids":["cap_Colors"]}),
    )?;
    let file = &changed["result"]["structuredContent"]["data"]["items"][0]["capture"]["files"][0];
    assert_eq!(file["id"], "attachment_0");
    assert!(file.get("sourceId").is_none());
    assert_ne!(
        file["checksum"],
        format!("sha256:{:x}", Sha256::digest(PNG))
    );
    fs::write(original, PNG)?;
    let file = Path::new(capture["attachments"][2]["path"].as_str().unwrap());
    let outside = root.path().join("outside.txt");
    fs::write(&outside, "private sentinel")?;
    fs::remove_file(file)?;
    std::os::unix::fs::symlink(&outside, file)?;
    let find = call(
        helper,
        &vault,
        "scrollable_find",
        json!({"query":"periwinkle","include":"context"}),
    )?;
    let context = &find["result"]["structuredContent"]["data"]["items"][0]["detail"]["context"];
    let unavailable = context["sections"].as_array().unwrap().last().unwrap();
    assert_eq!(context["complete"], false);
    assert_eq!(unavailable["kind"], "ocr");
    assert_eq!(unavailable["available"], false);
    assert!(unavailable.get("text").is_none());
    assert!(!find.to_string().contains("private sentinel"));
    let refused = legacy_read(&vault, "file_ocr")?;
    assert_eq!(refused["result"]["isError"], true);
    assert!(!refused.to_string().contains("private sentinel"));
    let unavailable = call(
        helper,
        &vault,
        "scrollable_read",
        json!({"uri":"scrollable://open/cap_Colors"}),
    )?;
    let markdown = unavailable["result"]["content"][0]["text"]
        .as_str()
        .unwrap();
    assert!(markdown.contains("Saved text unavailable"));
    assert!(!markdown.contains("private sentinel"));
    fs::remove_file(file)?;
    fs::write(file, "A different local revision")?;
    assert_eq!(legacy_read(&vault, "file_ocr")?["result"]["isError"], true);
    fs::write(file, ocr)?;

    let csv = root.path().join("csv");
    assert_eq!(
        store.call("csv_export", &json!({"path":csv}))?["exported"],
        1
    );
    assert_eq!(fs::read(csv.join("assets/1.png"))?, PNG);
    let update = store.call("update", &json!({"id":"cap_Colors","title":"Edited"}))?;
    assert_eq!(update["attachments"].as_array().unwrap().len(), 3);
    let mut changed = palette.to_vec();
    let red = changed.iter_mut().find(|byte| **byte == b'4').unwrap();
    *red = b'5';
    fs::write(&palette_path, changed)?;
    assert_eq!(store.call("archive_import", &args)?["invalid"], 1);
    assert_eq!(store.call("read", &json!({"id":"cap_Colors"}))?, update);
    Ok(())
}

#[test]
fn link_covers_have_derived_labels_and_readable_indexed_uris() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let png = root.path().join("cover.png");
    let mut encoder = png::Encoder::new(fs::File::create(&png)?, 1, 1);
    encoder.set_color(png::ColorType::Grayscale);
    encoder.write_header()?.write_image_data(&[80])?;
    let url = "https://example.invalid/";
    let capture = store.call("save", &json!({"title":"Link","url":url}))?;
    let id = &capture["id"];
    store.call(
        "set_link_cover",
        &json!({"id":id,"source_url":url,"mode":"page","images":{"custom":png,"page":png}}),
    )?;
    use std::os::unix::fs::PermissionsExt;
    let dir = root.path().join("Scrollable.app/Contents/Helpers");
    fs::create_dir_all(&dir)?;
    let binary = dir.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &binary)?;
    let helper = binary.as_path();
    let renderer = dir.join("scrollable-preview");
    fs::write(&renderer, "#!/bin/sh\nexec /bin/cat\n")?;
    fs::set_permissions(&renderer, fs::Permissions::from_mode(0o700))?;
    let reply = call(helper, &vault, "scrollable_get", json!({"ids":[id]}))?;
    let capture = &reply["result"]["structuredContent"]["data"]["items"][0]["capture"];
    assert!(capture.get("attachment_uri").is_none());
    assert_eq!(capture["fileCount"], 2);
    assert_eq!(capture["files"][0]["kind"], "customCover");
    assert_eq!(capture["files"][1]["kind"], "ogImage");
    assert_eq!(capture["files"][1]["mimeType"], "image/png");
    assert_eq!(capture["files"][1]["width"], 1);
    let uri = &capture["files"][0]["uri"];
    let read = call(
        helper,
        &vault,
        "scrollable_read",
        json!({"uri":uri,"size":0}),
    )?;
    assert_eq!(read["result"]["content"][0]["mimeType"], "image/png");
    let previews = call(
        helper,
        &vault,
        "scrollable_get",
        json!({"ids":[id],"include_images":true}),
    )?;
    let links: Vec<_> = previews["result"]["content"]
        .as_array()
        .unwrap()
        .iter()
        .filter(|block| block["type"] == "resource_link")
        .collect();
    assert_eq!(links.len(), 1);
    assert_eq!(&links[0]["uri"], uri);
    assert_eq!(links[0]["name"], "Link cover");
    Ok(())
}
