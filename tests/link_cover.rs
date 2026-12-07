use anyhow::Result;
use scrollable::{preferred_link_cover, Store};
use serde_json::{json, Value};
use std::{fs, path::Path};

fn png(path: &Path, pixel: u8) -> Result<()> {
    let mut encoder = png::Encoder::new(fs::File::create(path)?, 1, 1);
    encoder.set_color(png::ColorType::Grayscale);
    encoder.write_header()?.write_image_data(&[pixel])?;
    Ok(())
}

fn selected(capture: &Value) -> Option<&Value> {
    let attachments = capture["attachments"].as_array().unwrap();
    preferred_link_cover(capture["link_cover"].as_str(), attachments)
        .map(|index| &attachments[index]["kind"])
}

#[test]
fn cover_slots_selection_and_url_changes_are_atomic() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let page = root.path().join("page.png");
    let custom = root.path().join("custom.png");
    let invalid = root.path().join("invalid.png");
    png(&page, 45)?;
    png(&custom, 90)?;
    fs::write(&invalid, b"not a PNG")?;
    let url = "https://example.invalid/";
    let article = json!({"source_url":url,"final_url":url,"text":"Offline"});
    let initial = store.call(
        "save_or_organize_link",
        &json!({"url":url,"reader_article":article}),
    )?;
    let id = &initial["capture"]["id"];
    let set = |mut args: Value| {
        args["id"] = id.clone();
        args["source_url"] = json!(url);
        store.call("set_link_cover", &args)
    };
    let covered = set(json!({"images":{"page":page,"custom":custom,"screenshot":page}}))?;
    assert!(covered["file"].is_null());
    assert!(covered.get("link_cover").is_none());
    assert_eq!(selected(&covered), Some(&json!("link_cover_custom")));
    let selected_page = set(json!({"mode":"page"}))?;
    assert_eq!(selected_page["link_cover"], "page");
    assert_eq!(selected(&selected_page), Some(&json!("link_cover_custom")));
    assert!(selected_page["updated_at"].as_i64() > covered["updated_at"].as_i64());
    let default = set(json!({"mode":null}))?;
    assert_eq!(selected(&default), Some(&json!("link_cover_custom")));
    let read = || store.call("read", &json!({"id":id}));
    let managed = root.path().join("vault/files");
    let count = fs::read_dir(&managed)?.count();
    assert!(set(json!({"mode":"screenshot","images":{"custom":page,"page":invalid}})).is_err());
    assert_eq!(fs::read_dir(&managed)?.count(), count);
    assert_eq!(read()?, default);
    assert!(store
        .call(
            "set_link_cover",
            &json!({"id":id,"source_url":"https://example.invalid","mode":"page"})
        )
        .is_err());
    assert_eq!(read()?, default);
    assert_eq!(store.call("reader_article", &json!({"id":id}))?, article);
    let duplicate = store.call("save_or_organize_link", &json!({"url":url}))?;
    assert_eq!(duplicate["capture"], default);

    let removed = set(json!({"images":{"custom":null,"page":null}}))?;
    assert_eq!(selected(&removed), Some(&json!("link_cover_screenshot")));
    store.call("update", &json!({"id":id,"trashed":true}))?;
    assert!(set(json!({"mode":"page"})).is_err());
    assert_eq!(selected(&read()?), Some(&json!("link_cover_screenshot")));
    store.call("update", &json!({"id":id,"trashed":false}))?;
    set(json!({"mode":"screenshot"}))?;
    let changed = store.call(
        "update",
        &json!({"id":id,"url":"https://example.invalid/new"}),
    )?;
    assert!(changed.get("link_cover").is_none());
    assert_eq!(changed["attachments"], json!([]));
    assert!(set(json!({"images":{"page":page}})).is_err());
    Ok(())
}

#[test]
fn cover_only_and_legacy_original_survive_backup_and_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let peer = Store::open(&root.path().join("peer"))?;
    let replica = root.path().join("replica");
    fs::create_dir(&replica)?;
    let cover = root.path().join("page.png");
    let original = root.path().join("original.txt");
    png(&cover, 80)?;
    fs::write(&original, b"legacy")?;
    let url = "https://example.invalid/";
    let plain = store.call("save", &json!({"url":url,"title":"Plain"}))?;
    let legacy = store.call(
        "save",
        &json!({"url":url,"kind":"link","title":"Legacy","file":original}),
    )?;
    let untouched = store.call("save", &json!({"url":url,"title":"Untouched"}))?;
    for capture in [&plain, &legacy] {
        store.call(
            "set_link_cover",
            &json!({"id":capture["id"],"source_url":url,"images":{"page":cover}}),
        )?;
    }
    let preference = store.call(
        "set_link_cover",
        &json!({"id":untouched["id"],"source_url":url,"mode":"screenshot"}),
    )?;
    assert_eq!(preference["link_cover"], "screenshot");
    let backup = root.path().join("backup");
    assert_eq!(
        store.call("backup", &json!({"path":backup}))?["attachments"],
        3
    );
    assert_eq!(
        store.call("sync", &json!({"path":replica}))?["published"],
        3
    );
    let mut wire = std::collections::HashMap::new();
    for entry in fs::read_dir(replica.join("scrollable-replica-v1/records"))? {
        let record: Value = serde_json::from_slice(&fs::read(entry?.path())?)?;
        wire.insert(record["id"].as_str().unwrap().to_owned(), record);
    }
    assert_eq!(
        wire[plain["id"].as_str().unwrap()]["payload"]["link_cover"],
        "default"
    );
    assert!(wire[untouched["id"].as_str().unwrap()]["payload"]
        .get("link_cover")
        .is_none());
    assert_eq!(peer.call("sync", &json!({"path":replica}))?["applied"], 3);

    for target in [&Store::open(&backup)?, &peer] {
        let cover_only = target.call("read", &json!({"id":plain["id"]}))?;
        assert!(cover_only["file"].is_null());
        assert_eq!(selected(&cover_only), Some(&json!("link_cover_page")));
        assert_eq!(
            fs::read(cover_only["attachments"][0]["path"].as_str().unwrap())?,
            fs::read(&cover)?
        );
        let legacy = target.call("read", &json!({"id":legacy["id"]}))?;
        assert_eq!(legacy["file"], legacy["attachments"][0]["path"]);
        assert_eq!(
            legacy["attachments"][0]["original_filename"],
            "original.txt"
        );
        assert_eq!(fs::read(legacy["file"].as_str().unwrap())?, b"legacy");
        assert_eq!(selected(&legacy), Some(&json!("link_cover_page")));
    }
    let id = &legacy["id"];
    peer.call(
        "set_link_cover",
        &json!({"id":id,"source_url":url,"mode":"page"}),
    )?;
    peer.call("sync", &json!({"path":replica}))?;
    store.call("sync", &json!({"path":replica}))?;
    assert_eq!(store.call("read", &json!({"id":id}))?["link_cover"], "page");
    store.call(
        "set_link_cover",
        &json!({"id":id,"source_url":url,"mode":null,"images":{"page":null}}),
    )?;
    store.call("sync", &json!({"path":replica}))?;
    peer.call("sync", &json!({"path":replica}))?;
    let cleared = peer.call("read", &json!({"id":id}))?;
    assert!(cleared.get("link_cover").is_none());
    assert_eq!(cleared["attachments"].as_array().unwrap().len(), 1);
    assert_eq!(fs::read(cleared["file"].as_str().unwrap())?, b"legacy");
    Ok(())
}
