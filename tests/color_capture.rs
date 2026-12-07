use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};

#[test]
fn repeat_color_samples_reuse_the_active_capture_without_overwriting_it() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let sample = |color| store.call("save_sampled_color", &json!({"color":color}));
    let first = sample("#a1734c")?;
    let id = &first["capture"]["id"];
    assert_eq!(first["outcome"], "saved");
    assert_eq!(first["capture"]["title"], "#A1734C");
    store.call("update", &json!({"id":id,"title":"Amber","favorite":true}))?;
    let original = store.call("read", &json!({"id":id}))?;
    assert_eq!(
        sample("#A1734C")?,
        json!({"outcome":"reused","capture":original})
    );
    assert!(sample("#123xyz").is_err());
    assert_eq!(store.call("count", &json!({}))?, 1);
    store.call("update", &json!({"id":id,"trashed":true}))?;
    let fresh = sample("#A1734C")?;
    assert_eq!(fresh["outcome"], "saved");
    assert_ne!(fresh["capture"]["id"], *id);
    Ok(())
}

#[test]
fn concurrent_color_samples_use_the_same_capture() -> Result<()> {
    let root = tempfile::tempdir()?;
    Store::open(root.path())?;
    let ready = std::sync::Barrier::new(2);
    let sample = || -> Result<Value> {
        let store = Store::open(root.path())?;
        ready.wait();
        store.call("save_sampled_color", &json!({"color":"#123456"}))
    };
    let (first, second) = std::thread::scope(|scope| {
        let first = scope.spawn(sample);
        let second = scope.spawn(sample);
        (first.join().unwrap(), second.join().unwrap())
    });
    let (first, second) = (first?, second?);
    assert_ne!(first["outcome"], second["outcome"]);
    assert_eq!(first["capture"]["id"], second["capture"]["id"]);
    assert_eq!(Store::open(root.path())?.call("count", &json!({}))?, 1);
    Ok(())
}

#[test]
fn library_color_search_filters_and_orders_sampled_and_imported_colors() -> Result<()> {
    use sha2::{Digest, Sha256};
    use std::fs;

    const PNG: &[u8] = &[
        137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 4,
        0, 0, 0, 181, 28, 12, 2, 0, 0, 0, 11, 73, 68, 65, 84, 120, 218, 99, 252, 255, 31, 0, 3, 3,
        2, 0, 239, 184, 233, 91, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130,
    ];
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let sample = |color| -> Result<Value> {
        Ok(store.call("save_sampled_color", &json!({"color":color}))?["capture"].clone())
    };
    let exact = sample("#FF7F50")?;
    let near = sample("#FF8051")?;
    let navy = sample("#001040")?;
    store.call(
        "update",
        &json!({"id":exact["id"],"title":"Coral exact","favorite":true}),
    )?;
    store.call("update", &json!({"id":near["id"],"title":"Coral near"}))?;
    let note = store.call("save", &json!({"title":"Coral note","body":"#FF7F50"}))?;

    let source = root.path().join("archive");
    let directory = source.join("Library/2026/12/cap_Colors");
    let shared = source.join("System/shared");
    fs::create_dir_all(directory.join("files"))?;
    fs::create_dir_all(&shared)?;
    fs::write(
        shared.join("vault.json"),
        br#"{"schemaVersion":1,"vaultId":"vault_QA","app":{"minimumSupportedVersion":"2.0.0"}}"#,
    )?;
    let palette =
        br#"[{"red":255,"green":129,"blue":82,"coverage":0.5,"population":300,"kind":"muted"}]"#;
    fs::write(directory.join("files/original.png"), PNG)?;
    fs::write(directory.join("files/colors.json"), palette)?;
    fs::write(
        directory.join("capture.json"),
        serde_json::to_vec(&json!({
            "schemaVersion":1,"id":"cap_Colors","type":"image","title":"Coral image",
            "createdAt":"2026-12-03T20:50:37.585Z","state":{},"organization":{},"content":{},
            "files":[
                {"kind":"original","path":"files/original.png","sizeBytes":PNG.len(),"checksum":format!("sha256:{:x}", Sha256::digest(PNG))},
                {"kind":"colors","path":"files/colors.json","sizeBytes":palette.len()}
            ]
        }))?,
    )?;
    assert_eq!(
        store.call("archive_import", &json!({"path":source}))?["imported"],
        1
    );

    let swatches = store.call("library_color_swatches", &json!({}))?;
    assert_eq!(swatches, json!([
        {"hex":"#001040","count":1}, {"hex":"#FF7F50","count":1},
        {"hex":"#FF8051","count":1}, {"hex":"#FF8152","count":1},
    ]));

    let expected = json!([exact["id"], near["id"], "cap_Colors"]);
    for sort in [None, Some("relevance")] {
        let mut args = json!({"color":"#FF7F50"});
        if let Some(sort) = sort {
            args["sort"] = json!(sort);
        }
        let list = store.call("list", &args)?;
        let ids: Vec<_> = list
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item["id"].clone())
            .collect();
        assert_eq!(json!(ids), expected);
        assert!(!ids.contains(&navy["id"]) && !ids.contains(&note["id"]));
        assert_eq!(store.call("count", &args)?, 3);
        args["offset"] = json!(1);
        args["limit"] = json!(1);
        let page = store.call("library_page", &args)?;
        assert_eq!(page["total"], 3);
        assert_eq!(page["items"].as_array().unwrap().len(), 1);
        assert_eq!(page["items"][0]["id"], near["id"]);
    }
    let combined = json!({"color":"#FF7F50","query":"Coral","scope":"favorites"});
    assert_eq!(store.call("count", &combined)?, 1);
    assert_eq!(store.call("list", &combined)?[0]["id"], exact["id"]);
    assert_eq!(
        store.call("count", &json!({"color":"#FF7F50","query":"note"}))?,
        0
    );
    for op in ["list", "count", "library_page"] {
        for invalid in ["FF7F50", "#123", "#123xyz"] {
            assert!(
                store.call(op, &json!({"color":invalid})).is_err(),
                "{op}: {invalid}"
            );
        }
    }
    let filters = json!({"color":"#FF7F50","query":"Coral","scope":"favorites"});
    let view = store.call("add_smart_view", &json!({"name":"Coral","filters":filters}))?;
    assert_eq!(view["filters"], filters);
    drop(store);
    let store = Store::open(&vault)?;
    assert_eq!(store.call("smart_views", &json!({}))?, json!([view]));
    assert_eq!(store.call("library_page", &filters)?["total"], 1);
    Ok(())
}

#[cfg(target_os = "macos")]
#[test]
fn library_color_search_decodes_existing_image_captures() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(&root.path().join("vault"))?;
    let write_capture = |name: &str, pixel: [u8; 3]| -> Result<Value> {
        let path = root.path().join(format!("{name}.png"));
        {
            let mut png = png::Encoder::new(std::fs::File::create(&path)?, 2, 1);
            png.set_color(png::ColorType::Rgb);
            png.set_depth(png::BitDepth::Eight);
            png.write_header()?.write_image_data(&pixel.repeat(2))?;
        }
        store.call("save", &json!({"title":name,"kind":"image","file":path}))
    };
    let coral = write_capture("Coral", [230, 61, 47])?;
    write_capture("Navy", [34, 68, 163])?;
    let page = store.call("library_page", &json!({"color":"#e63d2f","limit":1}))?;
    assert_eq!(page["total"], 1);
    assert_eq!(page["items"][0]["id"], coral["id"]);
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    let copy = Store::open(&backup)?;
    assert_eq!(copy.call("count", &json!({"color":"#2244A3"}))?, 1);
    Ok(())
}
#[test]
fn native_named_color_options_and_saved_filters_share_search_behavior() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let save = |color| store.call("save_sampled_color", &json!({"color":color}));
    let gold = save("#EAB308")?;
    let navy = save("#000080")?;
    let page = |args| store.call("library_page", &args);
    let options = |query| store.call("library_color_options", &json!({"query":query}));
    let suggestions = options("yel")?;
    assert_eq!(suggestions[0]["name"], "yellow");
    assert_eq!(suggestions[0]["is_prefix"], true);
    let alias = options("grey")?;
    assert_eq!(alias[0]["name"], "gray");
    assert_eq!(alias[0]["is_prefix"], false);
    for query in ["yellow swatch", "\"yellow\"", "#fd0"] {
        assert_eq!(options(query)?, json!([]));
    }
    assert_eq!(options("#ffdd00")?[0]["hex"], "#FFDD00");
    let view = store.call(
        "add_smart_view",
        &json!({"name":"Yellow Study","filters":{"named_color":"yellow"}}),
    )?;
    assert_eq!(view["filters"]["named_color"], "yellow");
    assert_eq!(
        page(view["filters"].clone())?["items"][0]["id"],
        gold["capture"]["id"]
    );
    assert_eq!(
        store.call("list_ids", &view["filters"])?,
        json!([gold["capture"]["id"]])
    );
    assert_eq!(store.call("count", &json!({"named_color":"yellow"}))?, 1);
    assert_eq!(
        page(json!({"named_color":"navy"}))?["items"][0]["id"],
        navy["capture"]["id"]
    );
    assert!(store
        .call("count", &json!({"named_color":"unsupported"}))
        .is_err());
    assert_eq!(page(json!({}))?["total"], 2);
    Ok(())
}

#[test]
fn color_swatches_count_active_records_and_keep_a_bounded_order() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    assert_eq!(store.call("library_color_swatches", &json!({}))?, json!([]));
    for _ in 0..2 {
        store.call("save", &json!({"title":"Sample","kind":"color","body":"#a1734c"}))?;
    }
    store.call("save", &json!({"title":"Trashed sample","kind":"color","body":"#010101","trashed":true}))?;
    for value in 2..11 {
        store.call("save", &json!({"title":"Other sample","kind":"color","body":format!("#0000{value:02X}")}))?;
    }
    let swatches = store.call("library_color_swatches", &json!({}))?;
    assert_eq!(swatches.as_array().unwrap().len(), 7);
    assert_eq!(swatches[0], json!({"hex":"#A1734C","count":2}));
    assert_eq!(swatches[1], json!({"hex":"#000002","count":1}));
    assert!(!swatches.to_string().contains("#010101"));
    Ok(())
}
