use anyhow::Result;
use scrollable::Store;
use serde_json::json;

#[test]
fn not_enriched_tracks_pending_discarded_and_applied_reviews() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let capture = store.call("save", &json!({"title":"Original","body":"Synthetic note"}))?;
    let id = &capture["id"];
    let filters = json!({"unenriched":true});
    let current = || store.call("ai_review", &json!({"id":id}));
    let submit = || {
        store.call("save_ai_review", &json!({"id":id,"if_version":current()?["version"],
            "suggestions":{"title":"Suggested"}}))
    };
    assert_eq!(store.call("list_ids", &filters)?, json!([id]));
    let draft = submit()?;
    assert_eq!(store.call("count", &filters)?, 0);
    store.call("discard_ai_review", &json!({"id":id,"review_id":draft["id"]}))?;
    assert_eq!(store.call("count", &filters)?, 1);
    let draft = submit()?;
    store.call("apply_ai_review", &json!({"id":id,"review_id":draft["id"],"fields":["title"]}))?;
    assert!(current()?["review"].is_null());
    let reopened = Store::open(root.path())?;
    assert_eq!(reopened.call("count", &filters)?, 0);
    assert_eq!(reopened.call("read", &json!({"id":id}))?["title"], "Suggested");
    Ok(())
}

#[test]
fn automatic_claim_requires_current_capture_and_survives_restart() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let capture = store.call("save", &json!({"title":"Synthetic"}))?;
    let id = &capture["id"];
    let version = store.call("capture_version", &json!({"id":id}))?;
    let claim = json!({"id":id,"if_version":version});
    assert_eq!(
        store.call(
            "claim_automatic_ai",
            &json!({"id":id,"if_version":i64::MAX})
        )?,
        false
    );
    let barrier = std::sync::Barrier::new(2);
    let successes = std::thread::scope(|scope| -> Result<_> {
        let start = || -> Result<bool> {
            let connection = Store::open(root.path())?;
            barrier.wait();
            Ok(connection.call("claim_automatic_ai", &claim)? == true)
        };
        let first = scope.spawn(start);
        let second = scope.spawn(start);
        Ok([first.join().unwrap()?, second.join().unwrap()?])
    })?;
    assert_eq!(successes.into_iter().filter(|claimed| *claimed).count(), 1);
    drop(store);
    assert_eq!(
        Store::open(root.path())?.call("claim_automatic_ai", &claim)?,
        false
    );
    Ok(())
}

#[test]
fn review_survives_reopen_and_applies_fields_independently() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call("add_space", &json!({"name":"Design"}))?;
    let capture = store.call("save", &json!({"title":"Original","body":"Keep this."}))?;
    let id = capture["id"].as_str().unwrap();
    let snapshot = json!({"id":id,"title":"Original","body":"Keep this."});
    let state = store.call("ai_review", &snapshot)?;
    assert_eq!(state["same_source"], true);
    let save = json!({"id":id,"if_version":state["version"],"suggestions":{
        "title":"Adopted","summary":"A separate summary.","tags":["design","reference"],"space":"Design"
    }});
    let saved = store.call("save_ai_review", &save)?;
    assert!(store.call("save_ai_review", &save).is_err());
    drop(store);

    let store = Store::open(root.path())?;
    assert_eq!(store.call("ai_review", &snapshot)?["review"], saved);
    let apply = |review: &serde_json::Value, field| {
        store.call(
            "apply_ai_review",
            &json!({"id":id,"review_id":review["id"],"fields":[field]}),
        )
    };
    let read = || store.call("read", &json!({"id":id}));
    let tag = |keyword| {
        store.call(
            "apply_ai_review",
            &json!({"id":id,"review_id":saved["id"],"fields":["tags"],"keyword":keyword}),
        )
    };
    assert!(tag("invented").is_err());
    let tagged = tag("design")?;
    assert_eq!(tagged["suggestions"]["tags"], json!(["reference"]));
    assert!(apply(&saved, "title").is_err());
    assert_eq!(read()?["tags"], json!(["design"]));
    assert_eq!(read()?["title"], "Original");
    assert_eq!(read()?["spaces"], json!([]));
    let filed = apply(&tagged, "space")?;
    assert_eq!(read()?["spaces"], json!(["Design"]));
    assert_eq!(read()?["title"], "Original");
    let titled = apply(&filed, "title")?;
    assert_eq!(read()?["title"], "Adopted");
    assert_eq!(titled["suggestions"]["summary"], "A separate summary.");
    assert_eq!(read()?["body"], "Keep this.");
    assert!(apply(&titled, "summary").is_err());
    store.call(
        "discard_ai_review",
        &json!({"id":id,"review_id":titled["id"]}),
    )?;
    assert!(store.call("ai_review", &snapshot)?["review"].is_null());
    Ok(())
}

#[test]
fn stale_review_and_invalid_space_cannot_overwrite_capture() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let capture = store.call("save", &json!({"title":"Original","body":"Original body"}))?;
    let id = capture["id"].as_str().unwrap();
    let current = || store.call("ai_review", &json!({"id":id}));
    let review = store.call(
        "save_ai_review",
        &json!({"id":id,"if_version":current()?["version"],
        "suggestions":{"title":"Suggested","space":"Missing"}}),
    )?;
    let apply = json!({"id":id,"review_id":review["id"],"fields":["title","space"]});
    assert!(store.call("apply_ai_review", &apply).is_err());
    assert_eq!(store.call("read", &json!({"id":id}))?["title"], "Original");
    store.call("update", &json!({"id":id,"title":"User title"}))?;
    assert_eq!(current()?["review"]["stale"], true);
    assert!(store
        .call(
            "apply_ai_review",
            &json!({"id":id,"review_id":review["id"],"fields":["title"]})
        )
        .is_err());
    assert_eq!(
        store.call("read", &json!({"id":id}))?["title"],
        "User title"
    );
    Ok(())
}

#[test]
fn two_spaces_can_be_applied_individually_and_fail_atomically() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    for name in ["Design", "Research"] {
        store.call("add_space", &json!({"name":name}))?;
    }
    let capture = store.call("save", &json!({"title":"Original","body":"Keep"}))?;
    let id = &capture["id"];
    let state = || store.call("ai_review", &json!({"id":id}));
    let save = |suggestions| {
        store.call(
            "save_ai_review",
            &json!({"id":id,"if_version":state()?["version"],"suggestions":suggestions}),
        )
    };
    for spaces in [
        json!([]),
        json!(["Design", "design"]),
        json!(["Design", "Research", "Third"]),
        json!([" "]),
    ] {
        assert!(save(json!({"spaces":spaces})).is_err());
    }
    assert!(save(json!({"space":"Design","spaces":["Research"]})).is_err());
    let review = save(
        json!({"title":"Suggested","summary":"Summary","tags":["tag"],"spaces":["Design","Research"]}),
    )?;
    let apply = |review: &serde_json::Value, fields, spaces| {
        store.call(
            "apply_ai_review",
            &json!({"id":id,"review_id":review["id"],"fields":fields,"spaces":spaces}),
        )
    };
    assert!(apply(
        &review,
        json!(["title", "space"]),
        json!(["Design", "Unknown"])
    )
    .is_err());
    assert!(apply(&review, json!(["title"]), json!(["Design"])).is_err());
    assert_eq!(state()?["review"], review);
    assert_eq!(store.call("read", &json!({"id":id}))?["title"], "Original");
    let remaining = apply(&review, json!(["space"]), json!(["Design"]))?;
    assert_eq!(remaining["suggestions"]["space"], "Research");
    assert!(remaining["suggestions"].get("spaces").is_none());
    assert_eq!(remaining["suggestions"]["title"], "Suggested");
    assert_eq!(remaining["suggestions"]["summary"], "Summary");
    assert_eq!(remaining["suggestions"]["tags"], json!(["tag"]));
    assert!(apply(&review, json!(["space"]), json!(["Research"])).is_err());
    let after = apply(&remaining, json!(["space"]), json!(["Research"]))?;
    let result = store.call("read", &json!({"id":id}))?;
    assert_eq!(result["spaces"], json!(["Design", "Research"]));
    assert_eq!(result["body"], "Keep");
    assert_eq!(after["suggestions"]["title"], "Suggested");
    Ok(())
}

#[test]
fn two_spaces_apply_all_or_fail_together_when_one_is_missing() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call("add_space", &json!({"name":"Design"}))?;
    let capture = store.call("save", &json!({"title":"Original"}))?;
    let id = &capture["id"];
    let version = store.call("capture_version", &json!({"id":id}))?;
    let review = store.call("save_ai_review", &json!({"id":id,"if_version":version,"suggestions":{"title":"Suggested","spaces":["Design","Research"]}}))?;
    let apply = json!({"id":id,"review_id":review["id"],"fields":["title","space"]});
    assert!(store.call("apply_ai_review", &apply).is_err());
    assert_eq!(store.call("read", &json!({"id":id}))?["title"], "Original");
    assert_eq!(store.call("read", &json!({"id":id}))?["spaces"], json!([]));
    store.call("add_space", &json!({"name":"Research"}))?;
    store.call("apply_ai_review", &apply)?;
    assert_eq!(
        store.call("read", &json!({"id":id}))?["spaces"],
        json!(["Design", "Research"])
    );
    Ok(())
}
