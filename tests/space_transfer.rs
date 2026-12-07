use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use sha2::{Digest, Sha256};
use std::fs;

#[test]
fn native_transfer_restores_a_registry_without_captures() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    fs::create_dir(source.join("Library"))?;
    fs::write(
        shared.join("vault.json"),
        serde_json::to_vec(&json!({"schemaVersion":1,"vaultId":"vault_Empty","app":{"minimumSupportedVersion":"2.0.0"}}))?,
    )?;
    let registry = serde_json::to_vec(&json!([
        {"id":"space_A","name":"Type","icon":"textformat","color":"#6644BB"},
        {"id":"space_B","name":"Motion","icon":"film"},
        {"id":"space_C","name":"Retired","deletedAt":"2026-12-03T20:50:37Z"},
        {"id":"space_D","name":"Unsupported","smartQuery":"{\"authorIDs\":[\"person\"]}"}
    ]))?;
    fs::write(shared.join("spaces.json"), &registry)?;
    let store = Store::open(&scratch.path().join("destination"))?;
    let args = json!({"path":source});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(preview["valid"], 0);
    assert_eq!(preview["spaces"], json!({"valid":2,"skipped":0,"invalid":1}));
    assert_eq!(store.call("space_details", &json!({}))?, json!([]));
    let result = store.call("archive_import", &args)?;
    assert_eq!(result["imported"], 0);
    assert_eq!(result["spaces"], json!({"imported":2,"skipped":0,"invalid":1}));
    let details = store.call("space_details", &json!({}))?;
    assert_eq!(details[0]["name"], "Motion");
    assert_eq!(details[0]["icon"], "film");
    assert_eq!(details[1]["name"], "Type");
    assert_eq!(details[1]["color"], "#6644BB");
    assert_eq!(details[1]["icon"], "textformat");
    store.call("delete_space", &json!({"name":details[0]["id"]}))?;
    store.call("rename_space", &json!({"name":details[1]["id"],"new_name":"Local Type"}))?;
    assert_eq!(store.call("archive_preview", &args)?["spaces"], json!({"valid":0,"skipped":2,"invalid":1}));
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":0,"skipped":2,"invalid":1}));
    assert_eq!(store.call("spaces", &json!({}))?, json!(["Local Type"]));
    let exchange = scratch.path().join("exchange");
    fs::create_dir(&exchange)?;
    store.call("sync", &json!({"path":exchange}))?;
    let peer = Store::open(&scratch.path().join("peer"))?;
    peer.call("sync", &json!({"path":exchange}))?;
    assert_eq!(peer.call("space_details", &json!({}))?, store.call("space_details", &json!({}))?);
    assert_eq!(fs::read(shared.join("spaces.json"))?, registry);
    Ok(())
}

#[test]
fn native_transfer_restores_smart_space_rules_and_preserves_local_deletion() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    fs::create_dir(source.join("Library"))?;
    let write = |path, value| fs::write(path, serde_json::to_vec(&value).unwrap());
    write(shared.join("vault.json"), json!({
        "schemaVersion":1,"vaultId":"vault_Smart","app":{"minimumSupportedVersion":"2.0.0"}
    }))?;
    let rule = json!({
        "authorIDs":[],"contentTypes":[],"dateRange":{
            "end":"2026-12-04T07:04:40Z","label":"Today","start":"2026-12-04T05:00:00Z"
        },"facets":[],"has":[],"randomSeed":0,"sort":"random","sources":[],"spaceIDs":[],
        "status":[],"tags":[],"terms":["synthetic qa nebula"],"text":""
    });
    write(shared.join("spaces.json"), json!([
        {"id":"space_View","name":"Nebula","color":"#abcdef","smartQuery":rule.to_string()}
    ]))?;
    let destination = scratch.path().join("destination");
    let store = Store::open(&destination)?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_preview", &args)?["spaces"]["valid"], 1);
    assert_eq!(store.call("smart_views", &json!({}))?, json!([]));
    assert_eq!(store.call("archive_import", &args)?["spaces"]["imported"], 1);
    assert_eq!(store.call("spaces", &json!({}))?, json!([]));
    let view = store.call("smart_views", &json!({}))?[0].clone();
    assert_eq!(view["name"], "Nebula");
    assert_eq!(view["sidebar_color"], "#ABCDEF");
    let timestamp = |time| chrono::DateTime::parse_from_rfc3339(time).unwrap().timestamp();
    let start = timestamp("2026-12-04T05:00:00Z");
    let end = timestamp("2026-12-04T07:04:40Z");
    assert_eq!(view["filters"], json!({
        "query":"synthetic qa nebula","text_criteria":["synthetic qa nebula"],
        "created_since":start,"created_before":end,"sort":"shuffle","seed":0
    }));
    let db = rusqlite::Connection::open(destination.join("scrollable.sqlite3"))?;
    for (title, date) in [
        ("synthetic qa nebula inside", start),
        ("synthetic qa nebula outside", end),
        ("unrelated", start),
    ] {
        let capture = store.call("save", &json!({"title":title,"kind":"note"}))?;
        db.execute("UPDATE captures SET created_at=?1 WHERE id=?2", (date, capture["id"].as_str().unwrap()))?;
    }
    let hits = store.call("list", &view["filters"])?;
    assert_eq!(hits.as_array().unwrap().len(), 1);
    assert_eq!(hits[0]["title"], "synthetic qa nebula inside");
    store.call("update_smart_view", &json!({"id":view["id"],"name":"Local name"}))?;
    assert_eq!(store.call("archive_import", &args)?["spaces"]["skipped"], 1);
    assert_eq!(store.call("smart_views", &json!({}))?[0]["name"], "Local name");
    store.call("delete_smart_view", &json!({"id":view["id"]}))?;
    let backup = scratch.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    for vault in [&store, &Store::open(&backup)?] {
        assert_eq!(vault.call("archive_import", &args)?["spaces"]["skipped"], 1);
        assert_eq!(vault.call("smart_views", &json!({}))?, json!([]));
    }
    Ok(())
}

#[test]
fn native_transfer_restores_tagged_smart_spaces_with_default_order() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    fs::create_dir(source.join("Library"))?;
    fs::write(shared.join("vault.json"), serde_json::to_vec(&json!({
        "schemaVersion":1,"vaultId":"vault_Tagged","app":{"minimumSupportedVersion":"2.0.0"}
    }))?)?;
    let rule = json!({"sort":"created","randomSeed":0,"tags":["Typography","Poster"]});
    fs::write(shared.join("spaces.json"), serde_json::to_vec(&json!([
        {"id":"space_Tagged","name":"Tagged","smartQuery":rule.to_string()},
        {"id":"space_Invalid","name":"Invalid","smartQuery":"{\"tags\":[\"Typography\",2]}"}
    ]))?)?;
    let store = Store::open(&scratch.path().join("destination"))?;
    let args = json!({"path":source});
    assert_eq!(store.call("archive_import", &args)?["spaces"], json!({"imported":1,"skipped":0,"invalid":1}));
    let view = store.call("smart_views", &json!({}))?[0].clone();
    assert_eq!(view["filters"], json!({"tags":["Typography","Poster"]}));
    store.call("save", &json!({"title":"Both","tags":["Typography","Poster"]}))?;
    store.call("save", &json!({"title":"One","tags":["Typography"]}))?;
    let results = store.call("list", &view["filters"])?;
    assert_eq!(results.as_array().unwrap().len(), 1);
    assert_eq!(results[0]["title"], "Both");
    assert_eq!(store.call("archive_import", &args)?["spaces"]["skipped"], 1);
    Ok(())
}


#[test]
fn native_transfer_restores_a_smart_space_author_and_tag() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    fs::create_dir(source.join("Library"))?;
    let write = |path, value| fs::write(path, serde_json::to_vec(&value).unwrap());
    write(
        shared.join("vault.json"),
        json!({"schemaVersion":1,"vaultId":"vault_Authored","app":{"minimumSupportedVersion":"2.0.0"}}),
    )?;
    write(
        shared.join("authors.json"),
        json!([
            {"id":"author_Avery","name":"Avery Clay"},
            {"id":"author_Morgan","name":"Morgan Reed"}
        ]),
    )?;
    let mut rule = json!({
        "authorIDs":["author_Avery"],"tags":["Typography"],"sort":"created","randomSeed":0
    });
    let supported = rule.to_string();
    rule["authorIDs"] = json!(["author_Missing"]);
    let missing = rule.to_string();
    rule["authorIDs"] = json!(["author_Avery", "author_Morgan"]);
    write(
        shared.join("spaces.json"),
        json!([
            {"id":"space_Authored","name":"Avery’s typography","smartQuery":supported},
            {"id":"space_Missing","name":"Missing author","smartQuery":missing},
            {"id":"space_Multiple","name":"Multiple authors","smartQuery":rule.to_string()}
        ]),
    )?;
    let store = Store::open(&scratch.path().join("destination"))?;
    let args = json!({"path":source});
    assert_eq!(
        store.call("archive_preview", &args)?["spaces"],
        json!({"valid":1,"skipped":0,"invalid":2})
    );
    assert_eq!(
        store.call("archive_import", &args)?["spaces"],
        json!({"imported":1,"skipped":0,"invalid":2})
    );
    let views = store.call("smart_views", &json!({}))?;
    assert_eq!(views.as_array().unwrap().len(), 1);
    let filters = &views[0]["filters"];
    assert_eq!(
        *filters,
        json!({"author":"Avery Clay","tags":["Typography"]})
    );

    for (title, author, tags) in [
        ("Both", "Avery Clay", json!(["Typography"])),
        ("Author only", "Avery Clay", json!([])),
        ("Tag only", "Morgan Reed", json!(["Typography"])),
    ] {
        store.call(
            "save",
            &json!({"title":title,"kind":"note","authors":[{"name":author}],"tags":tags}),
        )?;
    }
    let results = store.call("list", filters)?;
    assert_eq!(results.as_array().unwrap().len(), 1);
    assert_eq!(results[0]["title"], "Both");
    assert_eq!(
        store.call("archive_import", &args)?["spaces"],
        json!({"imported":0,"skipped":1,"invalid":2})
    );
    assert_eq!(store.call("smart_views", &json!({}))?, views);
    Ok(())
}

#[test]
fn native_transfer_restores_like_this_anchor_and_validates_its_rule() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared)?;
    let anchor = "cap_Anchor";
    let capture = source.join("Library/2026/12").join(anchor);
    fs::create_dir_all(&capture)?;
    let write = |path, value| fs::write(path, serde_json::to_vec(&value).unwrap());
    write(
        shared.join("vault.json"),
        json!({
            "schemaVersion":1,"vaultId":"vault_Related","app":{"minimumSupportedVersion":"2.0.0"}
        }),
    )?;
    let mut rule = json!({"similarTo":anchor,"sort":"relevance","randomSeed":0,
        "authorIDs":[],"contentTypes":[],"facets":[],"has":[],"sources":[],"spaceIDs":[],
        "status":[],"tags":[],"terms":[],"text":""});
    let supported = rule.to_string();
    rule["similarTo"] = json!("cap_../invalid");
    write(
        shared.join("spaces.json"),
        json!([
            {"id":"space_Related","name":"Like the anchor","smartQuery":supported},
            {"id":"space_Invalid","name":"Bad anchor","smartQuery":rule.to_string()}
        ]),
    )?;
    let body = b"Synthetic anchor";
    fs::write(capture.join("note.md"), body)?;
    write(
        capture.join("capture.json"),
        json!({
            "schemaVersion":1,"id":anchor,"type":"note","title":"Source",
            "createdAt":"2026-12-04T12:00:00Z","state":{"deletedAt":"2026-12-04T18:00:00Z"},
            "organization":{},"content":{"notePath":"note.md"},
            "files":[{"kind":"note","path":"note.md","sizeBytes":body.len(),
                      "checksum":format!("sha256:{:x}",Sha256::digest(body))}]
        }),
    )?;
    let store = Store::open(&scratch.path().join("destination"))?;
    let args = json!({"path":source});
    let preview = store.call("archive_preview", &args)?;
    assert_eq!(preview["valid"], 1);
    assert_eq!(
        preview["spaces"],
        json!({"valid":1,"skipped":0,"invalid":1})
    );
    assert_eq!(store.call("smart_views", &json!({}))?, json!([]));
    assert_eq!(store.call("archive_import", &args)?["imported"], 1);
    let views = store.call("smart_views", &json!({}))?;
    assert_eq!(views.as_array().unwrap().len(), 1);
    assert_eq!(views[0]["filters"], json!({"like_this":anchor}));
    assert_eq!(store.call("read", &json!({"id":anchor}))?["trashed"], true);
    store.call("update", &json!({"id":anchor,"trashed":false}))?;
    let retry = store.call("archive_import", &args)?;
    assert_eq!(retry["skipped"], 1);
    assert_eq!(retry["spaces"]["skipped"], 1);
    assert_eq!(store.call("smart_views", &json!({}))?, views);
    assert_eq!(store.call("read", &json!({"id":anchor}))?["trashed"], false);
    Ok(())
}

#[test]
fn csv_and_backup_preserve_ordered_duplicate_space_labels() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source_path = scratch.path().join("source");
    let source = Store::open(&source_path)?;
    let db = rusqlite::Connection::open(source_path.join("scrollable.sqlite3"))?;
    let a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
    let b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb";
    db.execute(
        "INSERT INTO spaces(sync_id,name) VALUES (?, 'Twin'), (?, 'Twin')",
        [a, b],
    )?;
    let capture = source.call("save", &json!({"title":"Fixture","spaces":[b,a]}))?;
    assert_eq!(capture["space_ids"], json!([b, a]));
    assert_eq!(capture["spaces"], json!(["Twin", "Twin"]));
    let csv = scratch.path().join("csv");
    source.call("csv_export", &json!({"path":csv}))?;
    let mut reader = csv::Reader::from_path(csv.join("captures.csv"))?;
    let headers = reader.headers()?.clone();
    let row = reader.records().next().unwrap()?;
    let field = |name| {
        row.get(headers.iter().position(|header| header == name).unwrap())
            .unwrap()
    };
    assert_eq!(field("space_ids"), format!("{b};{a}"));
    assert_eq!(field("primary_space_id"), b);
    assert_eq!(field("spaces"), "Twin;Twin");

    let imported_path = scratch.path().join("imported");
    let imported = Store::open(&imported_path)?;
    let args = json!({"path":csv});
    assert_eq!(imported.call("csv_preview", &args)?["valid"], 1);
    assert_eq!(imported.call("csv_import", &args)?["imported"], 1);
    assert_eq!(
        imported.call("read", &json!({"id":capture["id"]}))?,
        capture
    );
    assert_eq!(imported.call("csv_import", &args)?["skipped"], 1);

    let legacy = scratch.path().join("foreign.csv");
    fs::write(
        &legacy,
        "type,title,spaces,space_ids\nnote,Legacy,twin,foreign-key\n",
    )?;
    let args = json!({"path":legacy});
    let preview = imported.call("csv_preview", &args)?;
    assert_eq!(preview["invalid"], 1);
    assert!(preview["problems"][0]
        .as_str()
        .unwrap()
        .contains("ambiguous"));
    assert_eq!(imported.call("csv_import", &args)?["invalid"], 1);
    assert_eq!(imported.call("count", &json!({}))?, 1);

    let conflicting = Store::open(&scratch.path().join("conflicting"))?;
    let db = rusqlite::Connection::open(scratch.path().join("conflicting/scrollable.sqlite3"))?;
    db.execute("INSERT INTO spaces(sync_id,name) VALUES (?, 'Other')", [a])?;
    assert_eq!(
        conflicting.call("csv_import", &json!({"path":csv}))?["invalid"],
        1
    );
    assert_eq!(conflicting.call("count", &json!({}))?, 0);
    assert_eq!(conflicting.call("spaces", &json!({}))?, json!(["Other"]));

    let backup = scratch.path().join("backup");
    source.call("backup", &json!({"path":backup}))?;
    let restored = Store::open(&backup)?;
    assert_eq!(
        restored.call("read", &json!({"id":capture["id"]}))?,
        capture
    );
    Ok(())
}

#[test]
fn native_transfer_uses_source_ids_instead_of_duplicate_labels() -> Result<()> {
    let scratch = tempfile::tempdir()?;
    let source = scratch.path().join("archive");
    let metadata = source.join("System/shared");
    let folder = source.join("Library/2026/12/cap_Test");
    fs::create_dir_all(&metadata)?;
    fs::create_dir_all(&folder)?;
    let note = b"Synthetic note";
    fs::write(folder.join("note.md"), note)?;
    let write = |path, value| fs::write(path, serde_json::to_vec(&value).unwrap());
    write(
        metadata.join("vault.json"),
        json!({"schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}}),
    )?;
    write(
        metadata.join("spaces.json"),
        json!([{"id":"space_A","name":"Twin"},{"id":"space_B","name":"Twin"}]),
    )?;
    write(
        folder.join("capture.json"),
        json!({
            "schemaVersion":1,"id":"cap_Test","type":"note","title":"Fixture",
            "createdAt":"2026-12-03T20:50:37Z","state":{},"content":{"notePath":"note.md"},
        "files":[{"kind":"note","path":"note.md","sizeBytes":note.len(),"checksum":format!("sha256:{:x}", Sha256::digest(note))}],
            "organization":{"spaceIds":["space_A","space_B"],"primarySpaceId":"space_B"}
        }),
    )?;
    let args = json!({"path":source});
    let a = Store::open(&scratch.path().join("a"))?;
    let b = Store::open(&scratch.path().join("b"))?;
    for store in [&a, &b] {
        let preview = store.call("archive_preview", &args)?;
        assert_eq!(preview["valid"], 1, "{preview}");
        assert_eq!(store.call("archive_import", &args)?["imported"], 1);
        assert_eq!(store.call("archive_import", &args)?["skipped"], 1);
    }
    let key = json!({"id":"cap_Test"});
    let row = a.call("read", &key)?;
    assert_eq!(row["spaces"], json!(["Twin", "Twin"]));
    let expected = ["space_B", "space_A"].map(|id| {
        format!(
            "{:x}",
            Sha256::digest(format!("\u{72}esurf-space:vault_Test:{id}"))
        )
    });
    assert_eq!(row["space_ids"], json!(expected));
    assert_eq!(row, b.call("read", &key)?);
    Ok(())
}
