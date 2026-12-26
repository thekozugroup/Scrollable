use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn graph_pages_preserve_scope_and_older_captures_during_new_imports() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let source = root.path().join("original.jpg");
    fs::write(&source, b"fixture")?;
    let image = store.call(
        "save",
        &json!({"kind":"image","title":"Print","file":source,"spaces":["Poster"],"tags":["Serif"]}),
    )?;
    store.call(
        "save",
        &json!({"title":"Trash","trashed":true,"space":"Poster"}),
    )?;
    store.call("save", &json!({"title":"Other","space":"Other"}))?;
    for i in 0..512 {
        store.call(
            "save",
            &json!({"title":format!("Item {i}"),"space":"Poster","body":"é".repeat(540)}),
        )?;
    }
    let page = store.call("graph_inputs", &json!({"space":"Poster"}))?;
    let items = page.as_array().unwrap();
    assert_eq!(items.len(), 512);
    assert!(items
        .iter()
        .all(|v| v["title"].as_str().unwrap().starts_with("Item ")));
    assert_eq!(items[0]["excerpt"], "é".repeat(512));
    assert!(items[0].get("body").is_none());
    store.call("save", &json!({"title":"Inserted","space":"Poster"}))?;
    let next = store.call(
        "graph_inputs",
        &json!({"space":"Poster","before":page[511]["seq"]}),
    )?;
    assert_eq!(next.as_array().unwrap().len(), 1);
    assert_eq!(next[0]["id"], image["id"]);
    assert_eq!(next[0]["file"], image["file"]);
    assert_eq!(next[0]["tags"], json!(["Serif"]));
    assert_eq!(
        store.call("graph_inputs", &json!({"before":next[0]["seq"]}))?,
        json!([])
    );
    for invalid in [
        json!({"before":0}),
        json!({"before":"oops"}),
        json!({"space":"Missing"}),
    ] {
        assert!(store.call("graph_inputs", &invalid).is_err());
    }
    let path = next[0]["file"].as_str().unwrap();
    fs::remove_file(path)?;
    #[cfg(unix)]
    std::os::unix::fs::symlink(&source, path)?;
    let last = store.call(
        "graph_inputs",
        &json!({"space":"Poster","before":page[511]["seq"]}),
    )?;
    assert_eq!(last[0]["id"], image["id"]);
    assert!(last[0]["file"].is_null());
    Ok(())
}
