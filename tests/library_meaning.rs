use anyhow::Result;
use scrollable::Store;
use serde_json::{json, Value};

#[test]
fn pdf_passages_cover_later_text_in_both_semantic_projections() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let body = format!(
        "{}\nlate target\n{}",
        "opening 🪴 ".repeat(750),
        "ending 🪴 ".repeat(200)
    );
    let saved_note = "private introduction ".repeat(250);
    let late_rationale = format!("{saved_note}Design rationale at the end.");
    let pdf = store.call(
        "save",
        &json!({"title":"PDF","kind":"pdf","body":body,"user_note":late_rationale}),
    )?;
    let note = store.call("save", &json!({"title":"Note","body":body}))?;
    let short = store.call(
        "save",
        &json!({"title":"Short","kind":"pdf","body":"Short PDF text"}),
    )?;
    let long = store.call(
        "save",
        &json!({
            "title":"Long", "kind":"pdf",
            "body":format!("start marker {} end marker", "中".repeat(100_000))
        }),
    )?;
    let page = store.call("semantic_documents", &json!({"sort":"oldest"}))?;
    let documents = page.as_array().unwrap();
    let document = |capture: &Value| {
        documents
            .iter()
            .find(|doc| doc["id"] == capture["id"])
            .unwrap()
    };
    let projected = document(&pdf);
    assert_eq!(
        projected["body"],
        body.chars().take(3_840).collect::<String>()
    );
    assert_eq!(
        projected["user_note"],
        saved_note.chars().take(3_840).collect::<String>()
    );
    let passages = projected["pdf_passages"].as_array().unwrap();
    assert!(passages
        .iter()
        .any(|text| text.as_str().unwrap().contains("late target")));
    assert!(passages
        .iter()
        .all(|text| text.as_str().unwrap().chars().count() <= 480));
    assert!(document(&note)["pdf_passages"].is_null());
    assert!(document(&pdf)["body_passages"].is_null());
    assert!(document(&note)["body_passages"]
        .as_array()
        .unwrap()
        .iter()
        .any(|text| text.as_str().unwrap().contains("late target")));
    assert!(projected["user_note_passages"]
        .as_array()
        .unwrap()
        .last()
        .unwrap()
        .as_str()
        .unwrap()
        .ends_with("Design rationale at the end."));
    assert!(document(&short)["body_passages"].is_null());
    assert!(document(&note)["user_note_passages"].is_null());
    assert!(document(&short)["pdf_passages"].is_null());
    let long_passages = document(&long)["pdf_passages"].as_array().unwrap();
    assert_eq!(long_passages.len(), 24);
    assert!(long_passages
        .first()
        .unwrap()
        .as_str()
        .unwrap()
        .contains("start marker"));
    assert!(long_passages
        .last()
        .unwrap()
        .as_str()
        .unwrap()
        .contains("end marker"));

    let mut streamed = Vec::new();
    store.visit_semantic_documents(json!({"sort":"oldest"}).as_object().unwrap(), |input| {
        match input {
            scrollable::SemanticInput::Count(count) => assert_eq!(count, 4),
            scrollable::SemanticInput::Document(value) => streamed.push(value),
        }
        Ok(())
    })?;
    assert_eq!(streamed, *documents);
    Ok(())
}

#[test]
fn article_passages_preserve_late_paragraphs_and_require_the_current_url() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let url = "https://example.invalid/saved";
    let tail = "The glacier cracked overnight.\n\nThe research team recorded the tremor.";
    let link = store.call(
        "save",
        &json!({"title":"Cached link","kind":"link","url":url,"body":"Local note",
            "reader_article":{"source_url":url,"final_url":url,
                              "text":format!("{}{tail}", "開頭 🪴 ".repeat(2_000))}}),
    )?;
    let page = store.call("semantic_documents", &json!({}))?;
    let projected = &page[0];
    assert_eq!(projected["body"], "Local note");
    assert_eq!(
        projected["article"].as_str().unwrap().chars().count(),
        3_840
    );
    assert!(!projected["article"].as_str().unwrap().contains("glacier"));
    let passages = projected["article_passages"].as_array().unwrap();
    assert_eq!(passages.len(), 24);
    assert!(passages
        .iter()
        .all(|p| p.as_str().unwrap().chars().count() <= 480));
    assert!(passages.last().unwrap().as_str().unwrap().ends_with(tail));
    assert!(projected["pdf_passages"].is_null());
    store.visit_semantic_documents(json!({}).as_object().unwrap(), |input| {
        match input {
            scrollable::SemanticInput::Count(count) => assert_eq!(count, 1),
            scrollable::SemanticInput::Document(value) => assert_eq!(value, *projected),
        }
        Ok(())
    })?;

    store.call(
        "update",
        &json!({"id":link["id"],"url":"https://example.invalid/changed"}),
    )?;
    let changed = store.call("semantic_documents", &json!({}))?;
    assert!(changed[0]["article"].is_null());
    assert!(changed[0]["article_passages"].is_null());
    Ok(())
}

#[test]
fn related_results_keep_rank_order_and_active_filters() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let save = |title, trashed| {
        store.call(
            "save",
            &json!({"title":title,"kind":"note","trashed":trashed}),
        )
    };
    let first = save("First", false)?;
    let second = save("Second", false)?;
    let trashed = save("Trashed", true)?;
    save("Unrelated", false)?;
    let args = json!({"related_ids":[second["id"],trashed["id"],first["id"]],
                      "sort":"relevance","limit":1,"offset":1});
    let page = store.call("list", &args)?;
    assert_eq!(page[0]["id"], first["id"]);
    assert_eq!(store.call("count", &args)?, json!(2));
    assert_eq!(store.call("count", &json!({"related_ids":[]}))?, json!(0));
    assert!(store.call("list", &json!({"related_ids":[false]})).is_err());
    Ok(())
}

#[test]
fn meaning_ids_expand_word_results_with_strict_shared_filters_and_paging() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let save = |title, body, spaces: Value, tags: Value, kind, preference, trashed| {
        store.call(
            "save",
            &json!({"title":title,"body":body,"spaces":spaces,"tags":tags,
            "kind":kind,"preference":preference,"trashed":trashed}),
        )
    };
    let body = save(
        "Body match",
        "ocean",
        json!(["Research"]),
        json!(["blue"]),
        "note",
        "like",
        false,
    )?;
    let title = save(
        "Ocean",
        "Water",
        json!(["Research"]),
        json!(["blue"]),
        "note",
        "like",
        false,
    )?;
    let semantic = save(
        "Coast",
        "Sea and tide",
        json!(["Research"]),
        json!(["blue"]),
        "note",
        "like",
        false,
    )?;
    let excluded = [
        save(
            "Wrong space",
            "Sea",
            json!(["Elsewhere"]),
            json!(["blue"]),
            "note",
            "like",
            false,
        )?,
        save(
            "Wrong tag",
            "Sea",
            json!(["Research"]),
            json!(["other"]),
            "note",
            "like",
            false,
        )?,
        save(
            "Wrong kind",
            "Sea",
            json!(["Research"]),
            json!(["blue"]),
            "quote",
            "like",
            false,
        )?,
        save(
            "Wrong preference",
            "Sea",
            json!(["Research"]),
            json!(["blue"]),
            "note",
            "dislike",
            false,
        )?,
        save(
            "Trash",
            "Sea",
            json!(["Research"]),
            json!(["blue"]),
            "note",
            "like",
            true,
        )?,
    ];
    let space = &title["space_ids"][0];
    let mut args = json!({"query":"ocean","scope":"all","space":space,"tag":"blue","kind":"note","preference":"like","sort":"relevance","limit":1});
    let ids = |args: &Value| store.call("list_ids", args);
    assert_eq!(ids(&args)?, json!([title["id"], body["id"]]));
    args["meaning_ids"] = json!([]);
    assert_eq!(ids(&args)?, json!([title["id"], body["id"]]));
    let mut ranked = vec![
        semantic["id"].clone(),
        title["id"].clone(),
        semantic["id"].clone(),
    ];
    ranked.extend(excluded.iter().map(|capture| capture["id"].clone()));
    args["meaning_ids"] = json!(ranked);
    let ordered = ids(&args)?;
    assert_eq!(ordered, json!([title["id"], body["id"], semantic["id"]]));
    let page = store.call("library_page", &args)?;
    assert_eq!(page["total"], 3);
    assert_eq!(page["items"][0]["id"], title["id"]);
    let mut meaning = args.clone();
    meaning["meaning_only"] = json!(true);
    meaning["search_ranked_ids"] = args["meaning_ids"].clone();
    assert_eq!(ids(&meaning)?, json!([semantic["id"]]));
    let meaning_page = store.call("library_page", &meaning)?;
    assert_eq!(meaning_page["total"], 1);
    assert_eq!(
        meaning_page["search_counts"],
        json!({"words":2,"meaning":1})
    );
    meaning["meaning_ids"] = json!([]);
    assert_eq!(ids(&meaning)?, json!([]));
    for offset in [1, 2] {
        args["offset"] = json!(offset);
        assert_eq!(store.call("list", &args)?[0]["id"], ordered[offset]);
    }
    let handoff = store.call("create_handoff", &json!({"ids":ordered}))?;
    assert_eq!(
        store.call("read_handoff", &json!({"id":handoff["id"]}))?["items"][2]["id"],
        semantic["id"]
    );
    args["sort"] = json!("oldest");
    assert_eq!(
        ids(&args)?,
        json!([body["id"], title["id"], semantic["id"]])
    );
    args["scope"] = json!("trash");
    assert_eq!(ids(&args)?, json!([excluded[4]["id"]]));
    Ok(())
}

#[cfg(unix)]
#[test]
fn bundled_ranker_feeds_main_library_request_and_missing_helper_falls_back() -> Result<()> {
    use std::{
        fs,
        io::Write,
        os::unix::fs::PermissionsExt,
        process::{Command, Stdio},
    };
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let wanted = store.call(
        "save",
        &json!({"title":"Coast","body":"Sea and tide","preference":"like"}),
    )?;
    let ignored = store.call("save", &json!({"title":"Other","preference":"dislike"}))?;
    let folder = root.path().join("Test.app/Contents/Helpers");
    fs::create_dir_all(&folder)?;
    let helper = folder.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &helper)?;
    let request = |op, args: Value| -> Result<Value> {
        let mut child = Command::new(&helper)
            .args(["rpc", "--vault"])
            .arg(&vault)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()?;
        writeln!(
            child.stdin.take().unwrap(),
            "{}",
            json!({"op":op,"args":args})
        )?;
        let output = child.wait_with_output()?;
        assert!(output.status.success());
        Ok(serde_json::from_slice(&output.stdout)?)
    };
    let mut args = json!({"query":"ocean","preference":"like"});
    assert_eq!(request("library_meaning_ids", args.clone())?, json!([]));
    if cfg!(target_os = "macos") {
        let ranker = folder.join("scrollable-meaning");
        let expected = wanted["id"].as_str().unwrap();
        let excluded = ignored["id"].as_str().unwrap();
        fs::write(&ranker, format!(
            "#!/bin/sh\ninput=$(cat)\ncase \"$input\" in *{excluded}*) exit 1;; esac\ncase \"$input\" in *{expected}*) printf '%s' '{{\"ids\":[\"{expected}\"],\"total\":1,\"available\":true}}';; esac\n"
        ))?;
        fs::set_permissions(&ranker, fs::Permissions::from_mode(0o700))?;
        args["meaning_ids"] = request("library_meaning_ids", args.clone())?;
        assert_eq!(args["meaning_ids"], json!([expected]));
        assert_eq!(
            request("library_page", args)?["items"][0]["id"],
            wanted["id"]
        );
    }
    Ok(())
}

#[test]
fn explicit_meaning_filter_preserves_rank_and_intersects_words_and_type() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let first = store.call("save", &json!({"title":"Cobalt", "kind":"article"}))?;
    let second = store.call("save", &json!({"title":"Bicycle", "kind":"note"}))?;
    let outside = store.call("save", &json!({"title":"Cobalt outside", "kind":"article"}))?;
    let ranked = json!([second["id"], first["id"]]);
    let mut filters = json!({"meaning_filter_ids":ranked});
    let entries = store.call("list", &filters)?;
    assert_eq!(entries[0]["id"], second["id"]);
    assert_eq!(entries[1]["id"], first["id"]);
    assert_eq!(store.call("count", &filters)?, 2);
    filters["kind"] = json!("article");
    filters["query"] = json!("cobalt");
    let page = store.call("library_page", &filters)?;
    assert_eq!(page["total"], 1);
    assert_eq!(page["items"][0]["id"], first["id"]);
    assert_ne!(page["items"][0]["id"], outside["id"]);
    filters["meaning_filter_ids"] = json!([]);
    assert_eq!(store.call("count", &filters)?, 0);
    Ok(())
}
