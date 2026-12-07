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
fn imports_not_enriched_rule_and_replays_prior_capture_metadata() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("reference");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    write_json(&shared.join("vault.json"), &json!({"schemaVersion":1,"vaultId":"vault_Status",
        "app":{"minimumSupportedVersion":"2.0.0"}}))?;
    let saved = json!({"status":["unenriched"],"isPinned":true,"sort":"created","randomSeed":0});
    write_json(&shared.join("spaces.json"), &json!([
        {"id":"space_Review","name":"Review","smartQuery":saved.to_string()}
    ]))?;
    for (id, ai) in [
        ("cap_Plain", json!({"suggestedTags":[]})),
        ("cap_Enriched", json!({"generatedAt":"2026-12-04T13:00:00Z","suggestedTitle":"Title"})),
    ] {
        let folder = source.join("Library/2026/12").join(id);
        fs::create_dir_all(&folder)?;
        write_json(&folder.join("capture.json"), &json!({"schemaVersion":1,"id":id,"type":"link",
            "title":"Fixture","createdAt":"2026-12-04T12:00:00Z","source":{"url":"https://example.com/"},
            "state":{"pinnedAt":"2026-12-04T12:00:00Z"},"organization":{},"content":{"ai":ai},"files":[]}))?;
    }
    let destination = root.path().join("destination");
    let store = Store::open(&destination)?;
    let args = json!({"path":source});
    let imported = store.call("archive_import", &args)?;
    assert_eq!(imported["imported"], 2, "{imported}");
    assert_eq!(imported["spaces"]["imported"], 1, "{imported}");
    let rules = store.call("smart_views", &json!({}))?;
    assert_eq!(rules[0]["filters"], json!({"unenriched":true,"pinned":true}));
    let filters = json!({"unenriched":true});
    assert_eq!(store.call("list_ids", &filters)?, json!(["cap_Plain"]));
    assert_eq!(store.call("list_ids", &rules[0]["filters"])?, json!(["cap_Plain"]));
    let db = rusqlite::Connection::open(destination.join("scrollable.sqlite3"))?;
    db.execute("UPDATE archive_imports SET source_dates=json_remove(source_dates, '$.enriched')", [])?;
    assert_eq!(store.call("count", &filters)?, 2);
    assert_eq!(store.call("archive_preview", &args)?["skipped"], 2);
    assert_eq!(store.call("count", &filters)?, 2);
    assert_eq!(store.call("archive_import", &args)?["skipped"], 2);
    assert_eq!(store.call("list_ids", &filters)?, json!(["cap_Plain"]));
    Ok(())
}

#[test]
fn imports_a_source_rule_with_the_required_space_identity() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("reference");
    let shared = source.join("System/shared");
    fs::create_dir_all(source.join("Library"))?;
    fs::create_dir_all(&shared)?;
    write_json(&shared.join("vault.json"), &json!({"schemaVersion":1,"vaultId":"vault_Source",
        "app":{"minimumSupportedVersion":"2.0.0"}}))?;
    let rule = json!({"sources":["example.com"],"spaceIDs":["space_Regular"],"sort":"created","randomSeed":0});
    let bad = json!({"sources":["example.com"],"spaceIDs":["space_Missing"]});
    write_json(&shared.join("spaces.json"), &json!([
        {"id":"space_Regular","name":"Research"},
        {"id":"space_Filter","name":"Saved source","smartQuery":rule.to_string()},
        {"id":"space_Bad","name":"Missing target","smartQuery":bad.to_string()}
    ]))?;
    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["spaces"], json!({"valid":2,"skipped":0,"invalid":1}));
    assert_eq!(store.call("smart_views", &json!({}))?, json!([]));
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":2,"skipped":0,"invalid":1}));
    let rules = store.call("smart_views", &json!({}))?;
    let filters = &rules[0]["filters"];
    assert_eq!(filters["source"], "example.com");
    assert_eq!(filters["spaces"][0], format!("{:x}", Sha256::digest("\u{72}esurf-space:vault_Source:space_Regular")));
    let matching = store.call("save", &json!({"title":"Match","url":"https://www.example.com/a","space":"Research"}))?;
    store.call("save", &json!({"title":"Other host","url":"https://example.org/b","space":"Research"}))?;
    store.call("save", &json!({"title":"Outside Space","url":"https://example.com/c"}))?;
    assert_eq!(store.call("list_ids", filters)?, json!([matching["id"]]));
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":0,"skipped":2,"invalid":1}));
    Ok(())
}

#[test]
fn imports_starred_article_and_quote_smart_space() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("reference");
    let shared = source.join("System/shared");
    fs::create_dir_all(source.join("Library"))?;
    fs::create_dir_all(&shared)?;
    write_json(&shared.join("vault.json"), &json!({"schemaVersion":1,"vaultId":"vault_Types",
        "app":{"minimumSupportedVersion":"2.0.0"}}))?;
    let rule = json!({
        "contentTypes":["article","quote"], "isPinned":true, "sort":"created", "randomSeed":0,
        "terms":[], "tags":[], "authorIDs":[], "sources":[], "spaceIDs":[], "status":[],
        "facets":[], "has":[]
    });
    let mut bad = rule.clone();
    bad["contentTypes"][1] = json!("unknown");
    write_json(&shared.join("spaces.json"), &json!([
        {"id":"space_Types","name":"Starred articles and quotes","smartQuery":rule.to_string()},
        {"id":"space_Bad","name":"Unknown type","smartQuery":bad.to_string()}
    ]))?;

    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["spaces"], json!({"valid":1,"skipped":0,"invalid":1}));
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":1,"skipped":0,"invalid":1}));
    let rules = store.call("smart_views", &json!({}))?;
    let filters = &rules[0]["filters"];
    assert_eq!(filters, &json!({"kinds":["article","quote"],"pinned":true}));

    let article = store.call("save", &json!({"title":"Starred article","kind":"article","favorite":true}))?;
    let quote = store.call("save", &json!({"title":"Starred quote","kind":"quote","favorite":true}))?;
    store.call("save", &json!({"title":"Unstarred article","kind":"article"}))?;
    store.call("save", &json!({"title":"Starred note","kind":"note","favorite":true}))?;
    let matches = store.call("list_ids", filters)?;
    let ids = matches.as_array().unwrap();
    assert_eq!(ids.len(), 2);
    assert!(ids.contains(&article["id"]));
    assert!(ids.contains(&quote["id"]));
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":0,"skipped":1,"invalid":1}));
    assert_eq!(store.call("smart_views", &json!({}))?, rules);
    Ok(())
}

#[test]
fn imports_an_untitled_note_without_promoting_its_markdown() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    let folder = source.join("Library/2026/12/cap_Untitled");
    fs::create_dir_all(&shared)?;
    fs::create_dir_all(&folder)?;
    write_json(&shared.join("vault.json"), &json!({"schemaVersion":1,"vaultId":"vault_Untitled",
        "app":{"minimumSupportedVersion":"2.0.0"}}))?;
    let body = "# Aster lettering\r\n\r\nMatte ink.  \r\n";
    fs::write(folder.join("note.md"), body)?;
    write_json(&folder.join("capture.json"), &json!({"schemaVersion":1,"id":"cap_Untitled","type":"note",
        "createdAt":"2026-12-04T12:00:00Z","state":{},"organization":{},"content":{"notePath":"note.md"},
        "files":[{"kind":"note","id":"file_note","path":"note.md","sizeBytes":body.len(),
            "checksum":format!("sha256:{:x}",Sha256::digest(body))}]}))?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["valid"], 1);
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let id = json!({"id":"cap_Untitled"});
    let saved = store.call("read", &id)?;
    assert_eq!(saved["title"], "");
    assert_eq!(saved["body"], body);
    let output = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["capture", "search", "Aster", "--words-only", "--json", "--vault"])
        .arg(&vault)
        .output()?;
    assert!(output.status.success());
    let search: Value = serde_json::from_slice(&output.stdout)?;
    let hit = &search["data"]["results"][0];
    assert_eq!(hit["matchedField"], "Content");
    assert_eq!(hit["capture"]["id"], id["id"]);
    assert!(hit["capture"].get("title").is_none());
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let restored = Store::open(&backup)?.call("read", &id)?;
    assert_eq!(restored["title"], "");
    assert_eq!(restored["body"], body);
    store.call("update", &json!({"id":id["id"],"title":"Local title"}))?;
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    assert_eq!(store.call("read", &id)?["title"], "Local title");
    Ok(())
}

#[test]
fn recovers_a_complete_image_after_a_creation_date_move() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    let older = source.join("Library/2026/11/cap_DateMove");
    let newer = source.join("Library/2026/12/cap_DateMove");
    fs::create_dir_all(older.join("files"))?;
    fs::create_dir_all(newer.join("files"))?;
    fs::create_dir_all(&shared)?;
    write_json(&shared.join("vault.json"), &json!({"schemaVersion":1,"vaultId":"vault_DateMove",
        "app":{"minimumSupportedVersion":"2.0.0"}}))?;
    let original = b"synthetic original image";
    let mut complete = json!({"schemaVersion":1,"id":"cap_DateMove","type":"image",
        "title":"Date move fixture","createdAt":"2026-12-04T12:00:00Z",
        "updatedAt":"2026-12-05T12:00:00Z","state":{"deleteChangedAt":"2026-12-05T12:00:00Z"},
        "organization":{},"content":{},"files":[
            {"id":"file_original","kind":"original","path":"files/original.png",
             "sizeBytes":original.len(),"checksum":format!("sha256:{:x}",Sha256::digest(original))},
            {"id":"file_ocr","kind":"ocr","path":"files/ocr.txt","sizeBytes":0,
             "updatedAt":"2026-12-04T12:00:20Z",
             "checksum":format!("sha256:{:x}",Sha256::digest([]))}
        ]});
    let src_file = newer.join("files/original.png");
    fs::write(&src_file, original)?;
    fs::write(newer.join("files/ocr.txt"), [])?;
    write_json(&newer.join("capture.json"), &complete)?;
    let mut stale = complete.clone();
    stale["createdAt"] = json!("2026-11-04T12:00:00Z");
    stale["updatedAt"] = json!("2026-12-04T12:01:00Z");
    stale["state"] = json!({});
    stale["files"][1].as_object_mut().unwrap().remove("checksum");
    stale["files"][1]["updatedAt"] = json!("2026-12-04T12:00:00Z");
    write_json(&older.join("capture.json"), &stale)?;

    let args = json!({"path":source});
    let target = Store::open(&root.path().join("target"))?;
    assert_eq!(target.call("archive_preview", &args)?["valid"], 1);
    assert_eq!(target.call("count", &json!({}))?, 0);
    assert_eq!(target.call("archive_import", &args)?["imported"], 1);
    let id = json!({"id":"cap_DateMove"});
    let capture = target.call("read", &id)?;
    assert_eq!(capture["created_at"], 1_796_385_600_i64);
    assert_eq!(fs::read(capture["file"].as_str().unwrap())?, original);
    assert_eq!(target.call("archive_import", &args)?["skipped"], 1);

    let empty = Store::open(&root.path().join("empty"))?;
    fs::write(&src_file, b"damaged image")?;
    assert_eq!(empty.call("archive_preview", &args)?["invalid"], 1);
    fs::write(&src_file, original)?;
    fs::write(older.join("unexpected.bin"), b"unique data")?;
    assert_eq!(empty.call("archive_import", &args)?["invalid"], 1);
    fs::remove_file(older.join("unexpected.bin"))?;
    complete["title"] = json!("Conflicting title");
    write_json(&newer.join("capture.json"), &complete)?;
    assert_eq!(empty.call("archive_import", &args)?["invalid"], 1);
    assert_eq!(empty.call("count", &json!({}))?, 0);
    assert_eq!(target.call("read", &id)?, capture);
    Ok(())
}

#[test]
fn restores_author_links_and_preserves_agent_ids_until_unlinked() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    let capture = source.join("Library/2026/12/cap_Author");
    fs::create_dir_all(&shared)?;
    fs::create_dir_all(&capture)?;
    write_json(
        &shared.join("vault.json"),
        &json!({"schemaVersion":1,
        "vaultId":"vault_Author","app":{"minimumSupportedVersion":"2.0.0"}}),
    )?;
    let author_id = "author_fixture_a";
    let name = "Avery Clay";
    write_json(
        &shared.join("authors.json"),
        &json!([{"id":author_id,"name":name}]),
    )?;
    let body = "A matte glaze";
    fs::write(capture.join("note.md"), body)?;
    let path = capture.join("capture.json");
    let mut record = json!({"schemaVersion":1,"id":"cap_Author","type":"quote",
        "title":body,"createdAt":"2026-12-04T12:00:00Z","state":{},
        "organization":{"authorIds":["author_missing"]},
        "content":{"notePath":"note.md","quoteAttribution":name},
        "files":[{"kind":"note","path":"note.md","sizeBytes":body.len(),
            "checksum":format!("sha256:{:x}",Sha256::digest(body))}]});
    write_json(&path, &record)?;
    let vault = root.path().join("target");
    let store = Store::open(&vault)?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    record["organization"]["authorIds"] = json!([author_id]);
    write_json(&path, &record)?;
    assert_eq!(store.call("archive_preview", &args)?["valid"], 1);
    assert_eq!(store.call("authors", &json!({}))?, json!([]));
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let linked = json!({"id":"cap_Author","name":name});
    assert_eq!(
        store.call("capture_authors", &linked)?["authors"][0]["name"],
        name
    );
    assert_eq!(store.call("count", &json!({"author":name}))?, 1);
    let agent_ids = || -> Result<Value> {
        let result = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["get", "cap_Author", "--json", "--vault"])
            .arg(&vault)
            .output()?;
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
        let response: Value = serde_json::from_slice(&result.stdout)?;
        let capture = &response["data"]["items"][0]["capture"];
        assert_eq!(capture["quoteAttribution"], name);
        Ok(capture["authorIds"].clone())
    };
    assert_eq!(agent_ids()?, json!([author_id]));
    store.call("unlink_author", &linked)?;
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    assert_eq!(agent_ids()?, json!([]));
    write_json(
        &shared.join("authors.json"),
        &json!([{"id":author_id,"name":"Avery Clay Renamed"}]),
    )?;
    let changed = store.call("archive_import", &args)?;
    assert_eq!(changed["invalid"], 1);
    assert!(changed["problems"][0]
        .as_str()
        .unwrap()
        .contains("source record changed"));
    assert_eq!(agent_ids()?, json!([]));

    write_json(
        &shared.join("authors.json"),
        &json!([{"id":author_id,"name":name},{"id":"author_duplicate","name":"AVERY CLAY"}]),
    )?;
    record["id"] = json!("cap_Duplicate");
    record["organization"]["authorIds"] = json!([author_id, "author_duplicate"]);
    let duplicate = capture.with_file_name("cap_Duplicate");
    fs::create_dir(&duplicate)?;
    fs::write(duplicate.join("note.md"), body)?;
    write_json(&duplicate.join("capture.json"), &record)?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    assert_eq!(store.call("archive_import", &args)?["invalid"], 1);
    assert!(store
        .call("read", &json!({"id":"cap_Duplicate"}))
        .is_err());
    Ok(())
}

#[test]
fn imports_private_archive_screenshot_when_supplied() -> Result<()> {
    let Some(source) = std::env::var_os("SCROLLABLE_ARCHIVE_COVER_VAULT") else {
        return Ok(());
    };
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let source = std::path::PathBuf::from(source);
    let args = json!({"path":source});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(preview["valid"], 1, "{preview}");
    let result = store.call("archive_import", &args)?;
    assert_eq!(result["imported"], 1, "{result}");
    let item = store.call("read", &json!({"id":"cap_85A2EEC30A51429BB6EC"}))?;
    assert_eq!(item["link_cover"], "screenshot");
    assert!(item["file"].is_null());
    for kind in ["link_cover_screenshot", "link_favicon"] {
        assert!(item["attachments"]
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["kind"] == kind));
    }
    Ok(())
}

#[test]
fn imports_private_archive_custom_cover_when_supplied() -> Result<()> {
    let Some(source) = std::env::var_os("SCROLLABLE_ARCHIVE_CUSTOM_VAULT") else {
        return Ok(());
    };
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let source = std::path::PathBuf::from(source);
    let args = json!({"path":source});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(preview["valid"], 1, "{preview}");
    let result = store.call("archive_import", &args)?;
    assert_eq!(result["imported"], 1, "{result}");
    let item = store.call("read", &json!({"id":"cap_785DC25FC2BB49649C51"}))?;
    assert_eq!(item["link_cover"], "screenshot");
    assert!(item["file"].is_null());
    for kind in [
        "link_cover_screenshot",
        "link_cover_custom",
        "link_cover_page",
    ] {
        assert!(item["attachments"]
            .as_array()
            .unwrap()
            .iter()
            .any(|a| a["kind"] == kind));
    }
    let source_capture = source.join("Library/2026/12/cap_785DC25FC2BB49649C51");
    let metadata: Value = serde_json::from_slice(&fs::read(source_capture.join("capture.json"))?)?;
    for (source_kind, target_kind) in [
        ("ogImage", "link_cover_page"),
        ("heroImage", "link_cover_screenshot"),
        ("customCover", "link_cover_custom"),
    ] {
        let original = metadata["files"]
            .as_array()
            .unwrap()
            .iter()
            .find(|file| file["kind"] == source_kind)
            .unwrap();
        let target = item["attachments"]
            .as_array()
            .unwrap()
            .iter()
            .find(|file| file["kind"] == target_kind)
            .unwrap();
        assert_eq!(
            fs::read(source_capture.join(original["path"].as_str().unwrap()))?,
            fs::read(target["path"].as_str().unwrap())?
        );
        assert_eq!(target["original_filename"], original["originalFilename"]);
    }
    Ok(())
}

#[test]
fn imports_screenshot_and_favicon_as_separate_derived_images() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    let capture = source.join("Library/2026/12/cap_Link");
    fs::create_dir_all(&shared)?;
    fs::create_dir_all(capture.join("files"))?;
    write_json(
        &shared.join("vault.json"),
        &json!({"schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}}),
    )?;
    let png = |path: &Path, value| -> Result<Vec<u8>> {
        let mut bytes = Vec::new();
        {
            let mut encoder = png::Encoder::new(&mut bytes, 1, 1);
            encoder.set_color(png::ColorType::Grayscale);
            encoder.write_header()?.write_image_data(&[value])?;
        }
        fs::write(path, &bytes)?;
        Ok(bytes)
    };
    let hero = png(&capture.join("files/page-snapshot-123.png"), 45)?;
    let favicon = png(&capture.join("files/favicon.png"), 90)?;
    let leftover = capture.join("files/custom-cover.png");
    let leftover_bytes = png(&leftover, 140)?;
    let row = json!({"schemaVersion":1,"id":"cap_Link","type":"link","title":"Link","createdAt":"2026-12-03T20:50:37.585Z","source":{"url":"https://example.invalid/"},"state":{"deletedAt":"2026-12-03T20:50:37.585Z"},"organization":{},"content":{"coverSource":"screenshot","notePath":"note.md"},"files":[
        {"id":"file_favicon","kind":"favicon","mimeType":"image/png","path":"files/favicon.png","sizeBytes":favicon.len()},
        {"id":"file_page_snapshot","kind":"heroImage","mimeType":"image/png","path":"files/page-snapshot-123.png","originalFilename":"page-snapshot.png","width":1,"height":1,"sizeBytes":hero.len()}
    ]});
    write_json(&capture.join("capture.json"), &row)?;
    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["valid"], 1);
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let item = store.call("read", &json!({"id":"cap_Link"}))?;
    assert!(item["file"].is_null());
    assert_eq!(item["link_cover"], "screenshot");
    assert_eq!(item["attachments"].as_array().unwrap().len(), 2);
    let content = || -> Result<Value> {
        let output = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["capture", "get", "cap_Link", "--include", "context", "--json", "--vault"])
            .arg(root.path().join("destination"))
            .output()?;
        assert!(output.status.success(), "{}", String::from_utf8_lossy(&output.stdout));
        let response: Value = serde_json::from_slice(&output.stdout)?;
        let capture = &response["data"]["items"][0]["capture"];
        assert_eq!(capture["files"].as_array().unwrap().len(), 2);
        assert!(capture["files"].as_array().unwrap().iter().all(|file| file["kind"] != "note"));
        Ok(capture["metadata"]["content"].clone())
    };
    assert_eq!(content()?, json!({"coverSource":"screenshot","notePath":"note.md"}));
    for (kind, bytes) in [("link_cover_screenshot", &hero), ("link_favicon", &favicon)] {
        let attachment = item["attachments"]
            .as_array()
            .unwrap()
            .iter()
            .find(|a| a["kind"] == kind)
            .unwrap();
        assert_eq!(fs::read(attachment["path"].as_str().unwrap())?, *bytes);
        if kind == "link_favicon" {
            assert!(attachment["original_filename"].is_null());
        }
    }
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    let local = store.call(
        "update",
        &json!({"id":"cap_Link","title":"Keep local edit"}),
    )?;
    let old = format!(
        "{:x}",
        Sha256::digest(serde_json::to_vec(&(
            &row,
            Option::<String>::None,
            Option::<String>::None,
            Vec::<String>::new()
        ))?)
    );
    let db = rusqlite::Connection::open(root.path().join("destination/scrollable.sqlite3"))?;
    db.execute(
        "UPDATE archive_imports SET fingerprint = ?, source_dates = json_remove(source_dates, '$.sourceNotePath')
         WHERE source_id = 'cap_Link'",
        [&old],
    )?;
    assert_eq!(content()?, json!({"coverSource":"screenshot"}));
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    assert_eq!(store.call("read", &json!({"id":"cap_Link"}))?, local);
    assert_eq!(content()?, json!({"coverSource":"screenshot","notePath":"note.md"}));
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let exchange = root.path().join("exchange");
    fs::create_dir(&exchange)?;
    let replica = Store::open(&root.path().join("replica"))?;
    store.call("sync", &json!({"path":exchange}))?;
    replica.call("sync", &json!({"path":exchange}))?;
    for copy in [Store::open(&backup)?, replica] {
        let item = copy.call("read", &json!({"id":"cap_Link"}))?;
        assert!(item["file"].is_null());
        for (kind, bytes) in [("link_cover_screenshot", &hero), ("link_favicon", &favicon)] {
            let attachment = item["attachments"]
                .as_array()
                .unwrap()
                .iter()
                .find(|a| a["kind"] == kind)
                .unwrap();
            assert_eq!(fs::read(attachment["path"].as_str().unwrap())?, *bytes);
        }
    }
    assert_eq!(fs::read(capture.join("files/favicon.png"))?, favicon);
    assert_eq!(fs::read(&leftover)?, leftover_bytes);
    let unknown = capture.join("files/unregistered.png");
    fs::write(&unknown, &leftover_bytes)?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    fs::remove_file(unknown)?;
    fs::remove_file(&leftover)?;
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink("favicon.png", &leftover)?;
        assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
        fs::remove_file(&leftover)?;
    }
    fs::create_dir(&leftover)?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    fs::remove_dir(&leftover)?;
    let mut malformed = row.clone();
    malformed["files"][1]["width"] = json!(2);
    write_json(&capture.join("capture.json"), &malformed)?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    Ok(())
}

#[test]
fn imports_supported_fields_and_rejects_changed_identities_and_paths() -> Result<()> {
    let root = tempfile::tempdir()?;
    let fixture = root.path().join("archive");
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
            {"id":"space_A","name":"First","color":"#9151A0","icon":"folder"},
            {"id":"space_B","name":"Second"}
        ]),
    )?;
    let folder = fixture.join("Library/2026/12/cap_A");
    fs::create_dir_all(&folder)?;
    let body = b"# Original note\n";
    fs::write(folder.join("note.md"), body)?;
    let time = "2026-12-03T20:50:37.585Z";
    let origin = json!({"application":"Synthetic Studio","channel":"automation"});
    let source_metadata = json!({"origin":origin,"contexts":[{"url":"https://example.invalid/design","origin":origin}],
        "fields":{"description":{"value":"Separate summary","owner":"supplied"}},"attributions":[]});
    let row = json!({
        "schemaVersion":1,"id":"cap_A","type":"note","title":"Origin","description":"Separate summary","userNote":"QA receipt annotation","createdAt":time,"updatedAt":"2026-12-03T15:50:42.987-05:00",
        "lastOpenedAt":time,"deviceName":"Fixture Mac",
        "source":{"app":"Synthetic Studio","url":"https://example.invalid/design","kind":"url","metadata":source_metadata},
        "state":{"archivedAt":time,"pinnedAt":time,"deletedAt":time},
        "organization":{"spaceIds":["space_A","space_B"],"primarySpaceId":"space_B","tags":["qa"]},
        "content":{"notePath":"note.md"},
        "files":[{"kind":"note","path":"note.md","sizeBytes":body.len(),
                  "checksum":format!("sha256:{:x}",Sha256::digest(body))}],
        "comments":[{"id":"sample","text":"A comment","source":"user","createdAt":time,"updatedAt":time},
                    {"id":"highlight","text":"","quote":"Original note","textPrefix":"# ","textSuffix":"\n","source":"user","createdAt":time}]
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

    let destination = root.path().join("destination");
    let store = Store::open(&destination)?;
    let get = |vault: &Path| -> Result<Value> {
        let result = std::process::Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["capture", "get", "cap_A", "--json", "--vault"])
            .arg(vault)
            .output()?;
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
        let mut response: Value = serde_json::from_slice(&result.stdout)?;
        Ok(response["data"]["items"][0]["capture"].take())
    };
    let mcp_get = |id: &str| -> Result<Value> {
        use std::io::Write;
        use std::process::{Command, Stdio};

        let mut server = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["mcp", "serve", "--vault"])
            .arg(&destination)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()?;
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":{"name":"scrollable_get","arguments":{"ids":[id]}}});
        writeln!(server.stdin.take().unwrap(), "{request}")?;
        let output = server.wait_with_output()?;
        assert!(output.status.success());
        let mut response: Value = serde_json::from_slice(&output.stdout)?;
        assert_eq!(response["result"]["isError"], false);
        Ok(response["result"]["structuredContent"]["data"]["items"][0]["capture"].take())
    };
    let args = json!({"path":fixture});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(preview["valid"], 1);
    assert_eq!(preview["invalid"], 2);
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let imported = store.call("read", &json!({"id":"cap_A"}))?;
    assert_eq!(imported["opened_at"], 1796331037585_i64);
    assert_eq!(imported["body"], "# Original note\n");
    assert_eq!(imported["description"], "Separate summary");
    assert_eq!(imported["user_note"], "QA receipt annotation");
    assert_eq!(imported["source_app"], "Synthetic Studio");
    assert_eq!(imported["spaces"], json!(["Second", "First"]));
    let spaces = store.call("space_details", &json!({}))?;
    assert_eq!(spaces[0]["name"], "First");
    assert_eq!(spaces[0]["color"], "#9151A0");
    assert_eq!(spaces[0]["icon"], "folder");
    assert_eq!(spaces[1]["name"], "Second");
    assert!(spaces[1]["color"].is_null());
    assert!(spaces[1]["icon"].is_null());
    assert_eq!(imported["tags"], json!(["qa"]));
    assert_eq!(imported["triage"], "archive");
    assert_eq!(imported["favorite"], true);
    assert_eq!(imported["trashed"], true);
    assert_eq!(imported["trash_expires_at"], 1_798_923_037_i64);
    assert_eq!(imported["created_at"], 1_796_331_037_i64);
    assert_eq!(imported["updated_at"], 1_796_331_042_987_i64);
    assert_eq!(
        store.call("annotations", &json!({"id":"cap_A"}))?[0]["text"],
        "A comment"
    );
    let annotations = store.call("annotations", &json!({"id":"cap_A"}))?;
    assert_eq!(annotations[1]["kind"], "highlight");
    assert_eq!(annotations[1]["quote"], "Original note");
    assert!(annotations[1]["start"].is_null());

    let summary = get(&destination)?;
    assert_eq!(summary["source"]["domain"], "example.invalid");
    assert_eq!(summary["source"]["metadata"], source_metadata);
    assert_eq!(summary["deviceName"], "Fixture Mac");
    let agent = mcp_get("cap_A")?;
    for key in [
        "type",
        "pinned",
        "deleted",
        "uri",
        "createdAt",
        "updatedAt",
        "openedAt",
        "source",
        "commentCount",
    ] {
        assert_eq!(agent[key], summary[key], "{key}");
    }
    assert_eq!(agent["createdAt"], time);
    assert_eq!(agent["sourceUpdatedAt"], "2026-12-03T20:50:42.987Z");
    assert_eq!(agent["created_at"], imported["created_at"]);
    assert_eq!(agent["body"], imported["body"]);
    assert_eq!(agent["metadata"]["state"]["archivedAt"], time);
    assert_eq!(agent["metadata"]["state"]["pinnedAt"], time);
    assert_eq!(agent["metadata"]["state"]["deletedAt"], time);
    assert_eq!(agent["metadata"]["content"]["notePath"], "note.md");
    assert_eq!(agent["metadata"]["sync"]["version"], agent["version"]);
    assert_eq!(agent["authorIds"], json!([]));
    assert_eq!(agent["commentCount"], 2);
    assert_eq!(agent["comments"][0]["isHighlight"], false);
    assert_eq!(agent["comments"][1]["isHighlight"], true);
    assert_eq!(agent["comments"][1]["quote"], "Original note");
    assert_eq!(agent["comments"][1]["id"], agent["annotations"][1]["key"]);
    assert_eq!(agent["comments"][0]["sourceId"], "sample");
    assert_eq!(agent["comments"][0]["updatedAt"], time);
    assert_eq!(agent["comments"][1]["sourceId"], "highlight");
    assert_eq!(agent["comments"][1]["createdAt"], time);
    assert_eq!(agent["comments"][1]["source"], "user");
    assert_eq!(agent["comments"][1]["textPrefix"], "# ");
    assert_eq!(agent["comments"][1]["textSuffix"], "\n");
    assert_eq!(summary["comments"][1]["sourceId"], "highlight");
    let native = store.call(
        "save",
        &json!({"title":"Local only","body":"A synthetic local note"}),
    )?;
    assert!(mcp_get(native["id"].as_str().unwrap())?
        .get("sourceUpdatedAt")
        .is_none());
    let local = store.call("agent_update",
        &json!({"id":"cap_A","title":"Keep edit","url":"https://NEW.invalid:9443/a","source_app":"Edited Studio"}))?;
    assert!(local["updated_at"].as_i64() > imported["updated_at"].as_i64());
    let overwritten = get(&destination)?;
    let agent = mcp_get("cap_A")?;
    assert_eq!(agent["updatedAt"], overwritten["updatedAt"]);
    assert_eq!(agent["updated_at"], local["updated_at"]);
    assert_eq!(agent["sourceUpdatedAt"], "2026-12-03T20:50:42.987Z");
    assert!(agent["metadata"]["state"].get("pinnedAt").is_none());
    assert_eq!(overwritten["source"]["domain"], "NEW.invalid");
    assert_eq!(overwritten["source"]["app"], "Edited Studio");
    assert_eq!(overwritten["source"]["metadata"], source_metadata);
    store.call(
        "agent_update",
        &json!({"id":"cap_A","url":null,"source_app":null}),
    )?;
    let cleared = get(&destination)?;
    let receipt = rusqlite::Connection::open(destination.join("scrollable.sqlite3"))?;
    receipt.execute("UPDATE archive_imports SET source_dates = json_remove(source_dates, '$.sourceSnapshot') WHERE capture_id = 'cap_A'", [])?;
    assert_eq!(store.call("archive_preview", &args)?["skipped"], 1);
    let missing = get(&destination)?;
    assert!(missing["deviceName"].is_null());
    assert_eq!(
        missing["version"].as_i64(),
        cleared["version"].as_i64().map(|version| version + 1)
    );
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    let current = get(&destination)?;
    assert_eq!(
        current["version"].as_i64(),
        missing["version"].as_i64().map(|version| version + 1)
    );
    assert_eq!(current["updatedAt"], cleared["updatedAt"]);
    assert_eq!(current["source"]["kind"], "manual");
    assert!(current["source"]["url"].is_null());
    assert!(current["source"]["app"].is_null());
    assert!(current["source"]["domain"].is_null());
    assert_eq!(current["source"]["metadata"], source_metadata);
    assert_eq!(current["deviceName"], "Fixture Mac");
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(get(&backup)?["deviceName"], "Fixture Mac");
    assert_eq!(get(&backup)?["source"], current["source"]);
    assert_eq!(get(&backup)?["comments"], current["comments"]);
    store.call("update", &json!({"id":"cap_A","favorite":false}))?;
    let unpinned = mcp_get("cap_A")?;
    assert_eq!(unpinned["metadata"]["state"]["pinned"], false);
    assert!(unpinned["metadata"]["state"].get("pinnedAt").is_none());
    assert_eq!(unpinned["metadata"]["state"]["deleted"], true);
    let local = store.call("read", &json!({"id":"cap_A"}))?;
    let mut changed = row.clone();
    changed["title"] = json!("Changed source");
    write_json(&path, &changed)?;
    assert_eq!(store.call("archive_import", &args)?["invalid"], 3);
    assert_eq!(store.call("read", &json!({"id":"cap_A"}))?, local);
    assert_eq!(
        store
            .call("annotations", &json!({"id":"cap_A"}))?
            .as_array()
            .unwrap()
            .len(),
        2
    );
    for text in ["Revised comment", "A comment"] {
        store.call(
            "agent_update",
            &json!({"id":"cap_A","update_comments":[{"id":annotations[0]["key"],"text":text}]}),
        )?;
        let current = mcp_get("cap_A")?;
        assert_eq!(current["comments"][0]["text"], text);
        assert_eq!(current["comments"][0]["sourceUpdatedAt"], time);
        assert!(current["comments"][0].get("updatedAt").is_none());
    }
    store.call(
        "delete_annotation",
        &json!({"id":"cap_A","key":annotations[1]["key"]}),
    )?;
    let remaining = mcp_get("cap_A")?;
    assert_eq!(remaining["commentCount"], 1);
    assert_eq!(remaining["comments"][0]["sourceId"], "sample");
    let older = fixture.join("Library/2026/12/cap_D");
    fs::create_dir_all(&older)?;
    fs::write(older.join("note.md"), body)?;
    let mut legacy = row;
    legacy["id"] = json!("cap_D");
    let legacy_path = older.join("capture.json");
    legacy["updatedAt"] = json!("invalid timestamp");
    write_json(&legacy_path, &legacy)?;
    assert_eq!(store.call("archive_import", &args)?["invalid"], 4);
    legacy.as_object_mut().unwrap().remove("updatedAt");
    write_json(&legacy_path, &legacy)?;
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let fallback = store.call("read", &json!({"id":"cap_D"}))?;
    assert_eq!(fallback["updated_at"], 1_796_331_037_585_i64);
    Ok(())
}

#[test]
fn identifies_legacy_vault_without_importing_unverified_records() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("legacy");
    fs::create_dir_all(source.join("captures"))?;
    fs::create_dir_all(source.join(".config"))?;
    fs::write(source.join(".config/vault.json"), b"{}")?;
    let store = Store::open(&root.path().join("destination"))?;
    let error = store
        .call("archive_preview", &json!({"path":source}))
        .unwrap_err();
    assert!(error.to_string().contains("This is an older library format"));
    assert_eq!(store.call("count", &json!({}))?, 0);
    Ok(())
}

#[test]
fn imports_video_and_preserves_its_verified_preview_files() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    write_json(
        &shared.join("vault.json"),
        &json!({
            "schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}
        }),
    )?;
    let capture = source.join("Library/2026/12/cap_Video");
    fs::create_dir_all(capture.join("files"))?;
    let mut thumb = Vec::new();
    {
        let mut encoder = png::Encoder::new(&mut thumb, 1, 1);
        encoder.set_color(png::ColorType::Rgb);
        encoder.write_header()?.write_image_data(&[0, 0, 0])?;
    }
    // The preview parser only needs the JPEG dimensions in the frame header.
    let strip = b"\xff\xd8\xff\xc0\x00\x0b\x08\x00\x01\x00\x01\x01\x01\x11\x00\xff\xd9";
    let video = b"synthetic managed original";
    let meta = br#"{"durationSeconds":1,"frameCount":1}"#;
    let files = [
        ("original", "files/clip.mp4", "video", video.as_slice()),
        (
            "thumbnail",
            "files/thumb.png",
            "video_thumbnail",
            thumb.as_slice(),
        ),
        (
            "previewStrip",
            "files/preview-strip.jpg",
            "video_preview_strip",
            strip.as_slice(),
        ),
        (
            "previewStripMeta",
            "files/preview-strip-640.json",
            "video_preview_metadata",
            meta.as_slice(),
        ),
    ];
    let manifest = files
        .iter()
        .map(|(role, path, _, bytes)| {
            fs::write(capture.join(path), bytes)?;
            Ok(json!({"kind":role,"path":path,"sizeBytes":bytes.len(),
                  "checksum":format!("sha256:{:x}",Sha256::digest(bytes))}))
        })
        .collect::<Result<Vec<_>>>()?;
    write_json(
        &capture.join("capture.json"),
        &json!({
            "schemaVersion":1,"id":"cap_Video","type":"video","title":"Video fixture",
            "createdAt":"2026-12-03T20:50:37.585Z","state":{},"organization":{},"content":{},"files":manifest
        }),
    )?;
    let args = json!({"path":source});
    let store = Store::open(&root.path().join("destination"))?;
    assert_eq!(store.call("archive_preview", &args)?["valid"], 1);
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let record = store.call("read", &json!({"id":"cap_Video"}))?;
    assert_eq!(record["file"], record["attachments"][0]["path"]);
    let attachments = record["attachments"].as_array().unwrap();
    assert_eq!(attachments.len(), files.len());
    for (attachment, (_, _, kind, bytes)) in attachments.iter().zip(files) {
        assert_eq!(attachment["kind"], kind);
        assert_eq!(fs::read(attachment["path"].as_str().unwrap())?, bytes);
    }
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let restored = Store::open(&backup)?.call("read", &json!({"id":"cap_Video"}))?;
    let exchange = root.path().join("exchange");
    fs::create_dir(&exchange)?;
    let replica = Store::open(&root.path().join("replica"))?;
    store.call("sync", &json!({"path":exchange}))?;
    replica.call("sync", &json!({"path":exchange}))?;
    let replicated = replica.call("read", &json!({"id":"cap_Video"}))?;
    for capture in [restored, replicated] {
        let attachments = capture["attachments"].as_array().unwrap();
        assert_eq!(attachments.len(), files.len());
        for (attachment, (_, _, kind, bytes)) in attachments.iter().zip(files) {
            assert_eq!(attachment["kind"], kind);
            assert_eq!(fs::read(attachment["path"].as_str().unwrap())?, bytes);
        }
    }
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    fs::write(capture.join("files/preview-strip-640.json"), b"{}")?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    Ok(())
}

#[test]
fn imported_offline_reader_text_survives_trash_restore_and_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let source = root.path().join("source");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    write_json(
        &shared.join("vault.json"),
        &json!({
            "schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}
        }),
    )?;
    let capture = source.join("Library/2026/12/cap_Link");
    fs::create_dir_all(capture.join("files"))?;
    let text = "Offline article contains lupine.\n";
    let html = "<article>Offline article contains lupine.</article>";
    let time = "2026-12-03T20:50:37.585Z";
    let url = "https://example.invalid/article";
    fs::write(capture.join("files/reader.txt"), text)?;
    fs::write(capture.join("files/reader.html"), html)?;
    write_json(
        &capture.join("capture.json"),
        &json!({
            "schemaVersion":1,"id":"cap_Link","type":"link","title":"Synthetic saved link",
            "createdAt":time,"source":{"url":url},"organization":{},"state":{"deletedAt":time},
            "content":{"notePath":"note.md","productPrice":{"source":"pageMetadata"}},
            "files":[{"kind":"readerText","path":"files/reader.txt","sizeBytes":text.len()},
                     {"kind":"readerHtml","path":"files/reader.html","sizeBytes":html.len()}]
        }),
    )?;
    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":source});
    let imported = store.call("archive_import", &args)?;
    assert_eq!(imported["imported"], 1, "{imported}");
    let id = json!({"id":"cap_Link"});
    assert!(store.call("reader_article", &id).is_err());
    let replica = Store::open(&root.path().join("replica"))?;
    let shared = root.path().join("exchange");
    fs::create_dir(&shared)?;
    store.call("sync", &json!({"path":shared}))?;
    replica.call("sync", &json!({"path":shared}))?;
    replica.call("update", &json!({"id":"cap_Link","trashed":false}))?;
    assert_eq!(
        replica.call("reader_article", &id)?,
        json!({"source_url":url,"final_url":url,"text":text})
    );
    assert_eq!(
        replica.call("list", &json!({"query":"lupine"}))?[0]["id"],
        "cap_Link"
    );
    let restored = replica.call("read", &id)?;
    assert!(restored["file"].is_null());
    let sidecars = restored["attachments"].as_array().unwrap();
    assert_eq!(sidecars.len(), 2);
    assert_eq!(
        fs::read(sidecars[0]["path"].as_str().unwrap())?,
        text.as_bytes()
    );
    assert_eq!(
        fs::read(sidecars[1]["path"].as_str().unwrap())?,
        html.as_bytes()
    );
    assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    let altered = text.replace("lupine", "orchid");
    assert_eq!(altered.len(), text.len());
    fs::write(capture.join("files/reader.txt"), altered)?;
    assert_eq!(store.call("archive_preview", &args)?["invalid"], 1);
    Ok(())
}

#[test]
fn imports_private_archive_mixed_backup_when_supplied() -> Result<()> {
    let Some(path) = std::env::var_os("SCROLLABLE_ARCHIVE_MIXED_VAULT") else {
        eprintln!("Set SCROLLABLE_ARCHIVE_MIXED_VAULT to run the private archive fixture");
        return Ok(());
    };
    let source = std::path::PathBuf::from(path);
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("destination"))?;
    let args = json!({"path":source});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(
        preview,
        json!({"valid":9,"skipped":0,"invalid":0,"problems":[],
               "spaces":{"valid":2,"skipped":0,"invalid":0}})
    );
    assert_eq!(store.call("count", &json!({}))?, 0);
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 0);
    assert_eq!(
        store.call("archive_import", &args)?,
        json!({"imported":9,"skipped":0,"invalid":0,"problems":[],
               "spaces":{"imported":2,"skipped":0,"invalid":0}})
    );
    assert_eq!(store.call("count", &json!({}))?, 3);
    assert_eq!(store.call("count", &json!({"scope":"trash"}))?, 6);

    for directory in fs::read_dir(source.join("Library/2026/12"))? {
        let directory = directory?.path();
        let metadata: Value = serde_json::from_slice(&fs::read(directory.join("capture.json"))?)?;
        let id = &metadata["id"];
        let capture = store.call("read", &json!({"id":id}))?;
        assert_eq!(metadata["type"], capture["kind"]);
        assert_eq!(
            !metadata["state"]["deletedAt"].is_null(),
            capture["trashed"].as_bool().unwrap()
        );
        for file in metadata["files"].as_array().unwrap() {
            let original = fs::read(directory.join(file["path"].as_str().unwrap()))?;
            match file["kind"].as_str().unwrap() {
                "original" => {
                    let copied = capture["file"].as_str().unwrap();
                    assert_eq!(fs::read(copied)?, original);
                    assert_eq!(
                        format!("sha256:{:x}", Sha256::digest(original)),
                        file["checksum"]
                    );
                }
                "thumbnail" if capture["kind"] == "pdf" => {
                    let thumbnail = &capture["attachments"][1];
                    assert_eq!(thumbnail["kind"], "pdf_thumbnail");
                    assert_eq!(fs::read(thumbnail["path"].as_str().unwrap())?, original);
                }
                "extractedText" | "ocr" => {
                    let kind = if file["kind"] == "ocr" {
                        "image_ocr"
                    } else {
                        "pdf_extracted_text"
                    };
                    let derived = capture["attachments"]
                        .as_array()
                        .unwrap()
                        .iter()
                        .find(|item| item["kind"] == kind)
                        .unwrap();
                    assert_eq!(fs::read(derived["path"].as_str().unwrap())?, original);
                    assert_eq!(capture["body"], String::from_utf8(original)?);
                }
                "note" => assert_eq!(capture["body"], String::from_utf8(original)?),
                _ => {}
            }
        }
    }
    let image = store.call("read", &json!({"id":"cap_20AF35C894FF471BBC72"}))?;
    assert_eq!(image["spaces"], json!(["QA Layout", "QA Type"]));
    let imported_spaces = store.call("space_details", &json!({}))?;
    assert_eq!(imported_spaces.as_array().unwrap().len(), 2);
    for space in imported_spaces.as_array().unwrap() {
        assert_eq!(space["icon"], "folder");
    }
    let id = &imported_spaces[0]["id"];
    store.call("update_space", &json!({"name":id,"icon":"star"}))?;
    let edited_spaces = store.call("space_details", &json!({}))?;
    let note = store.call("read", &json!({"id":"cap_39FEC59734734A49BB61"}))?;
    assert_eq!(note["title"], "");
    assert_eq!(store.call("archive_import", &args)?["skipped"], 9);
    assert_eq!(store.call("space_details", &json!({}))?, edited_spaces);
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let exchange = root.path().join("exchange");
    fs::create_dir(&exchange)?;
    let replica = Store::open(&root.path().join("replica"))?;
    store.call("sync", &json!({"path":exchange}))?;
    replica.call("sync", &json!({"path":exchange}))?;
    let pdf = json!({"id":"cap_1D1083DB10C34EF8A020"});
    let original = store.call("read", &pdf)?;
    let csv = root.path().join("csv");
    assert_eq!(
        store.call("csv_export", &json!({"path":csv}))?["exported"],
        3
    );
    let assets = fs::read_dir(csv.join("assets"))?.collect::<std::io::Result<Vec<_>>>()?;
    let pdfs: Vec<_> = assets
        .iter()
        .map(|entry| entry.path())
        .filter(|path| path.extension().is_some_and(|ext| ext == "pdf"))
        .collect();
    assert_eq!(pdfs.len(), 1);
    assert_eq!(
        fs::read(&pdfs[0])?,
        fs::read(original["file"].as_str().unwrap())?
    );
    assert_eq!(assets.len(), 2); // Amber and the original PDF.
    let csv_vault = Store::open(&root.path().join("csv-vault"))?;
    assert_eq!(
        csv_vault.call("csv_import", &json!({"path":csv}))?["imported"],
        3
    );
    let csv_pdf = csv_vault.call("read", &pdf)?;
    assert_eq!(csv_pdf["attachments"].as_array().unwrap().len(), 1);
    assert_eq!(
        fs::read(csv_pdf["file"].as_str().unwrap())?,
        fs::read(&pdfs[0])?
    );
    for copy in [Store::open(&backup)?, replica] {
        assert_eq!(copy.call("space_details", &json!({}))?, edited_spaces);
        let capture = copy.call("read", &pdf)?;
        for index in [0, 1, 2] {
            assert_eq!(
                capture["attachments"][index]["kind"],
                original["attachments"][index]["kind"]
            );
            assert_eq!(
                fs::read(capture["attachments"][index]["path"].as_str().unwrap())?,
                fs::read(original["attachments"][index]["path"].as_str().unwrap())?
            );
        }
    }

    Ok(())
}
