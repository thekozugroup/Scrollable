use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};

fn save(store: &Store, args: Value) -> Result<Value> {
    store.call("save_or_organize_link", &args)
}

#[test]
fn duplicate_links_organize_without_overwriting_and_trash_creates_new() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let url = "http://localhost:1/Path?a=One&z=2";
    let first = save(
        &store,
        json!({"url":url,"title":"Original","body":"Keep","tags":["a"],"spaces":["One"]}),
    )?;
    assert_eq!(first["outcome"], "saved");
    let id = &first["capture"]["id"];
    store.call("update",&json!({"id":id,"preference":"like","favorite":true,"triage":"later","due_at":4_000_000_000_i64}))?;
    let before = store.call("read", &json!({"id":id}))?;
    let reused = save(
        &store,
        json!({"url":"HTTP://LOCALHOST:1/Path?z=2&UTM_SOURCE=test&a=One",
        "title":"Replace?", "body":"Replace?", "spaces":["Two","Three","One"], "tags":["a","b","c"]}),
    )?;
    assert_eq!(reused["outcome"], "reused");
    let capture = &reused["capture"];
    assert_eq!(capture["spaces"], json!(["One", "Two", "Three"]));
    assert_eq!(capture["tags"], json!(["a", "b", "c"]));
    for field in [
        "id",
        "url",
        "title",
        "body",
        "preference",
        "favorite",
        "triage",
        "due_at",
        "created_at",
    ] {
        assert_eq!(capture[field], before[field], "{field}");
    }
    let rollback = save(
        &store,
        json!({"url":url,"spaces":["Rolled back"],"tags":[false]}),
    );
    assert!(rollback.is_err());
    assert_eq!(
        store.call("spaces", &json!({}))?,
        json!(["One", "Three", "Two"])
    );
    assert_eq!(store.call("read", &json!({"id":id}))?, *capture);
    for distinct in [
        "http://localhost:1/Path?a=One&z=2#anchor",
        "http://localhost:1/path?a=One&z=2",
        "http://localhost:1/Path?a=one&z=2",
    ] {
        assert_eq!(save(&store, json!({"url":distinct}))?["outcome"], "saved");
    }
    store.call("update", &json!({"id":id,"trashed":true}))?;
    let fresh = save(&store, json!({"url":url}))?;
    assert_eq!(fresh["outcome"], "saved");
    assert_ne!(fresh["capture"]["id"], *id);
    assert_eq!(store.call("read", &json!({"id":id}))?["trashed"], true);
    Ok(())
}

#[test]
fn simultaneous_saves_share_one_capture_and_both_organizations() -> Result<()> {
    let root = tempfile::tempdir()?;
    Store::open(root.path())?;
    let path = root.path().to_owned();
    let start = std::sync::Barrier::new(2);
    let results = std::thread::scope(|scope| {
        let submit = |name| -> Result<Value> {
            let store = Store::open(&path)?;
            start.wait();
            save(
                &store,
                json!({"url":"https://example.invalid/item","spaces":[name],"tags":[name]}),
            )
        };
        let first = scope.spawn(move || submit("First"));
        let second = scope.spawn(move || submit("Second"));
        [
            first.join().unwrap().unwrap(),
            second.join().unwrap().unwrap(),
        ]
    });
    let id = &results[0]["capture"]["id"];
    assert_eq!(results[1]["capture"]["id"], *id);
    assert_ne!(results[0]["outcome"], results[1]["outcome"]);
    let store = Store::open(root.path())?;
    assert_eq!(store.call("count", &json!({}))?, 1);
    let saved = store.call("read", &json!({"id":id}))?;
    for field in ["spaces", "tags"] {
        let mut values = saved[field].as_array().unwrap().clone();
        values.sort_by_key(Value::to_string);
        assert_eq!(values, [json!("First"), json!("Second")]);
    }
    Ok(())
}

#[test]
fn receipt_keeps_offline_reader_data_transactional_and_source_bound() -> Result<()> {
    let root = tempfile::tempdir()?;
    let url = "https://example.invalid/item";
    let article = json!({"source_url":url,"final_url":url,"text":"Offline original"});
    let store = Store::open(root.path())?;
    let first = save(
        &store,
        json!({
            "url":url,"title":"Original","body":"Keep","space":" Filed ",
            "triage":"archive","reader_article":article
        }),
    )?;
    let id = &first["capture"]["id"];
    assert_eq!(first["capture"]["spaces"], json!(["Filed"]));
    assert_eq!(first["capture"]["triage"], "archive");
    let read = |store: &Store, id: &Value| store.call("reader_article", &json!({"id":id}));
    let store = Store::open(root.path())?;
    assert_eq!(read(&store, id)?, article);
    let reused = save(
        &store,
        json!({"url":url,"triage":"inbox","space":"Extra",
        "reader_article":{"source_url":url,"final_url":url,"text":"Overwrite?"}}),
    )?;
    assert_eq!(reused["capture"]["spaces"], json!(["Filed", "Extra"]));
    assert_eq!(reused["capture"]["triage"], "archive");
    assert_eq!(reused["capture"]["title"], "Original");
    assert_eq!(reused["capture"]["body"], "Keep");
    assert_eq!(read(&store, id)?, article);

    let old_url = "https://example.invalid/older";
    let old = save(&store, json!({"url":old_url}))?;
    let old_id = &old["capture"]["id"];
    let alternate = "https://example.invalid/older?utm_source=receipt";
    let reused = save(
        &store,
        json!({"url":alternate,"space":"Extra",
        "reader_article":{"source_url":alternate,"final_url":alternate,"text":"Alternate"}}),
    )?;
    assert_eq!(reused["capture"]["id"], *old_id);
    assert!(read(&store, old_id)?.is_null());
    let filling = json!({"source_url":old_url,"final_url":old_url,"text":"Backfill"});
    save(&store, json!({"url":old_url,"reader_article":filling}))?;
    assert_eq!(read(&store, old_id)?, filling);

    let rejected = save(
        &store,
        json!({"url":"https://example.invalid/new",
        "space":"Rollback","reader_article":article}),
    );
    assert!(rejected.is_err());
    assert_eq!(store.call("count", &json!({}))?, 2);
    assert_eq!(store.call("spaces", &json!({}))?, json!(["Extra", "Filed"]));
    Ok(())
}
