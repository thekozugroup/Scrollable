use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};
use std::{fs, path::Path};

const ROLE: &str = "note_inline_image";
const MARKER: &str = "![Pasted image](scrollable-inline:note-image)";
const WIDE: &str = "![Pasted image](scrollable-inline:note-image-full)";

fn png(path: &Path, width: u32, height: u32, pixels: &[u8]) -> Result<()> {
    let mut writer = png::Encoder::new(fs::File::create(path)?, width, height).write_header()?;
    writer.write_image_data(pixels)?;
    writer.finish()?;
    Ok(())
}

fn inline(capture: &Value) -> Option<&Value> {
    capture["attachments"]
        .as_array()?
        .iter()
        .find(|item| item["kind"] == ROLE)
}

#[test]
fn inline_image_is_atomic_and_survives_backup_and_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("source");
    let store = Store::open(&vault)?;
    let first = root.path().join("paste.png");
    let second = root.path().join("replacement.png");
    png(&first, 1, 1, &[15])?;
    png(&second, 1, 1, &[200])?;
    let capture = store.call(
        "save",
        &json!({"title":"Note","kind":"md","body":MARKER,ROLE:first}),
    )?;
    let id = &capture["id"];
    assert!(capture["file"].is_null());
    let first_managed = inline(&capture).unwrap()["path"].as_str().unwrap();
    assert_eq!(fs::read(first_managed)?, fs::read(&first)?);
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let peer = Store::open(&root.path().join("peer"))?;
    let sync = || -> Result<()> {
        store.call("sync", &json!({"path":shared}))?;
        peer.call("sync", &json!({"path":shared}))?;
        Ok(())
    };
    sync()?;
    let peer_read = || peer.call("read", &json!({"id":id}));
    assert!(peer_read()?["file"].is_null());

    let replaced = store.call("update", &json!({"id":id, ROLE:second}))?;
    assert_eq!(replaced["body"], MARKER);
    assert!(replaced["updated_at"].as_i64() > capture["updated_at"].as_i64());
    sync()?;
    let replacement = fs::read(&second)?;
    assert_eq!(
        fs::read(inline(&peer_read()?).unwrap()["path"].as_str().unwrap())?,
        replacement
    );

    let invalid = root.path().join("invalid.png");
    fs::write(&invalid, &replacement[..replacement.len() - 12])?;
    assert!(store
        .call("update", &json!({"id":id,"body":WIDE,ROLE:invalid}))
        .is_err());
    assert_eq!(store.call("read", &json!({"id":id}))?, replaced);
    let resized = store.call(
        "update",
        &json!({"id":id,"body":format!("text\n\n{WIDE}\r\n")}),
    )?;
    assert_eq!(inline(&resized), inline(&replaced));
    let csv = root.path().join("csv");
    store.call(
        "save",
        &json!({"title":"Plain note","body":"Original text"}),
    )?;
    assert_eq!(
        store.call("csv_export", &json!({"path":csv}))?["exported"],
        2
    );
    let imported = Store::open(&root.path().join("imported"))?;
    assert_eq!(
        imported.call("csv_preview", &json!({"path":csv}))?["valid"],
        2
    );
    assert_eq!(
        imported.call("csv_import", &json!({"path":csv}))?["imported"],
        2
    );
    let from_csv = imported.call("read", &json!({"id":id}))?;
    assert_eq!(from_csv["body"], resized["body"]);
    assert_eq!(
        fs::read(inline(&from_csv).unwrap()["path"].as_str().unwrap())?,
        replacement
    );
    fs::remove_file(first)?;
    fs::remove_file(second)?;
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    for directory in [&vault, &backup] {
        let copy = Store::open(directory)?.call("read", &json!({"id":id}))?;
        assert_eq!(copy["body"], resized["body"]);
        assert_eq!(
            fs::read(inline(&copy).unwrap()["path"].as_str().unwrap())?,
            replacement
        );
    }

    let removed = store.call("update", &json!({"id":id,"body":"no marker"}))?;
    assert!(inline(&removed).is_none());
    sync()?;
    assert!(inline(&peer_read()?).is_none());
    Ok(())
}

#[test]
fn inline_slot_preserves_primary_and_unrelated_attachments() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let image = root.path().join("image.png");
    png(&image, 1, 1, &[0])?;
    let text = root.path().join("document.txt");
    fs::write(&text, b"keep me")?;
    for files in [
        json!({"file":text,"original_filename":"primary.txt"}),
        json!({"attachments":[{"path":text,"kind":"file"},{"path":text,"kind":"secondary"}]}),
    ] {
        let mut args = json!({"title":"Existing","kind":"note","body":"original"});
        args.as_object_mut()
            .unwrap()
            .extend(files.as_object().unwrap().clone());
        let original = store.call("save", &args)?;
        let id = &original["id"];
        let with_image = store.call("update", &json!({"id":id,"body":MARKER,ROLE:image}))?;
        assert_eq!(with_image["file"], original["file"]);
        assert_eq!(
            with_image["attachments"][0]["original_filename"],
            original["attachments"][0]["original_filename"]
        );
        let entries = with_image["attachments"].as_array().unwrap();
        assert_eq!(
            &entries[..entries.len() - 1],
            original["attachments"].as_array().unwrap()
        );
        let removed = store.call("update", &json!({"id":id,"body":"regular text"}))?;
        assert_eq!(removed["attachments"], original["attachments"]);
        assert_eq!(removed["file"], original["file"]);
    }
    Ok(())
}

#[test]
fn inline_image_requires_a_standalone_marker_supported_kind_and_bounded_png() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let image = root.path().join("image.png");
    png(&image, 1, 1, &[1])?;
    for (kind, body) in [
        ("link", MARKER.to_owned()),
        ("note", format!("prefix {MARKER}")),
        ("note", format!("    {MARKER}")),
        (
            "markdown",
            "![Pasted image](scrollable-inline:note-image-extra)".to_owned(),
        ),
    ] {
        assert!(store
            .call(
                "save",
                &json!({"title":"Reject","kind":kind,"body":body,ROLE:image})
            )
            .is_err());
    }
    let too_large = root.path().join("large.png");
    fs::File::create(&too_large)?.set_len(20 * 1024 * 1024 + 1)?;
    let too_wide = root.path().join("wide.png");
    {
        let mut encoder = png::Encoder::new(fs::File::create(&too_wide)?, 8192, 2049);
        encoder.set_depth(png::BitDepth::One);
        encoder.write_header()?;
    }
    for path in [&too_large, &too_wide] {
        assert!(store
            .call("save", &json!({"title":"Reject","body":MARKER,ROLE:path}))
            .is_err());
    }
    assert!(store
        .call(
            "save",
            &json!({"title":"Reject","body":MARKER,
        "attachments":[{"path":image,"kind":ROLE}]})
        )
        .is_err());
    assert_eq!(store.call("count", &json!({}))?, 0);
    assert_eq!(fs::read_dir(root.path().join("vault/files"))?.count(), 0);
    Ok(())
}

#[test]
fn shared_markdown_keeps_primary_through_inline_and_replica_updates() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let peer = Store::open(&root.path().join("peer"))?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let markdown = root.path().join("shared.md");
    let image = root.path().join("image.png");
    fs::write(&markdown, b"original Markdown file")?;
    png(&image, 1, 1, &[25])?;
    let draft = store.call(
        "save",
        &json!({
            "title":"Shared","kind":"markdown","body":MARKER,"file":markdown,ROLE:image
        }),
    )?;
    let id = &draft["id"];
    assert_eq!(draft["attachments"][0]["original_filename"], "shared.md");
    assert_eq!(
        fs::read(draft["file"].as_str().unwrap())?,
        b"original Markdown file"
    );
    assert!(inline(&draft).is_some());

    let changed = store.call(
        "update",
        &json!({"id":id,
            "attachments":[{"kind":"markdown","path":markdown},{"kind":"secondary","path":markdown}]
        }),
    )?;
    assert_eq!(inline(&changed), inline(&draft));
    let sync = || -> Result<Value> {
        store.call("sync", &json!({"path":shared}))?;
        peer.call("sync", &json!({"path":shared}))?;
        peer.call("read", &json!({"id":id}))
    };
    let received = sync()?;
    assert_eq!(received["attachments"][0]["original_filename"], "shared.md");
    assert!(inline(&received).is_some());

    store.call("update", &json!({"id":id,"body":"no marker"}))?;
    let received = sync()?;
    assert!(inline(&received).is_none());
    assert_eq!(received["attachments"].as_array().unwrap().len(), 2);
    assert_eq!(received["attachments"][0]["original_filename"], "shared.md");
    assert_eq!(
        fs::read(received["file"].as_str().unwrap())?,
        b"original Markdown file"
    );
    Ok(())
}
