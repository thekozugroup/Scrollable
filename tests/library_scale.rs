use rusqlite::Connection;
use scrollable::Store;
use serde_json::json;
use tempfile::tempdir;

#[test]
fn opened_sort_page_keeps_its_order_as_reader_history_changes() -> anyhow::Result<()> {
    let root = tempdir()?;
    let store = Store::open(root.path())?;
    let mut ids = Vec::new();
    for title in ["First", "Second", "Third", "Fourth"] {
        let capture = store.call("save", &json!({"title":title,"kind":"note"}))?;
        ids.push(capture["id"].clone());
    }
    for sort in ["opened", "opened_asc"] {
        let page = store.call(
            "library_page",
            &json!({"limit":2,"sort":sort,"include_ordered_ids":true}),
        )?;
        let order = page["ordered_ids"].as_array().unwrap();
        assert_eq!(order.len(), 4);
        assert_eq!(page["items"][1]["id"], order[1]);
        store.call("record_open", &json!({"id":order[0]}))?;
        store.call("record_open", &json!({"id":order[1]}))?;
        let next = store.call("list", &json!({"sort":sort,"page_ids":order[2..]}))?;
        assert_eq!(next[0]["id"], order[2]);
        assert_eq!(next[1]["id"], order[3]);
    }
    store.call("update", &json!({"id":ids[1],"trashed":true}))?;
    let next = store.call("list", &json!({"page_ids":[ids[2],ids[1],ids[0]]}))?;
    assert_eq!(next.as_array().unwrap().len(), 2);
    assert_eq!(next[0]["id"], ids[2]);
    assert_eq!(next[1]["id"], ids[0]);
    Ok(())
}

#[test]
fn ordered_library_page_preserves_filters_and_explicit_page_ids() -> anyhow::Result<()> {
    let root = tempdir()?;
    let store = Store::open(root.path())?;
    let mut ids = Vec::new();
    for (title, kind) in [
        ("Reference C", "note"),
        ("Reference A", "note"),
        ("Reference B", "note"),
        ("Reference D", "image"),
        ("Unrelated", "note"),
    ] {
        let capture = store.call("save", &json!({"title":title,"kind":kind}))?;
        ids.push(capture["id"].clone());
    }
    let mut args = json!({
        "query":"Reference", "kind":"note", "sort":"title", "include_ordered_ids":true,
        "limit":1, "offset":1, "include_search_kinds":true
    });
    let page = store.call("library_page", &args)?;
    assert_eq!(page["items"], store.call("list", &args)?);
    assert_eq!(page["items"][0]["id"], ids[2]);
    assert_eq!(page["ordered_ids"], json!([ids[1], ids[2], ids[0]]));
    assert_eq!(page["total"], 3);
    assert_eq!(page["counts"]["all"], 5);
    assert_eq!(page["search_kinds"], json!(["note", "image"]));

    for (limit, offset) in [(0, 0), (60, i64::MAX)] {
        args["limit"] = json!(limit);
        args["offset"] = json!(offset);
        let empty = store.call("library_page", &args)?;
        assert_eq!(empty["items"], json!([]));
        assert_eq!(empty["ordered_ids"], page["ordered_ids"]);
        assert_eq!(empty["total"], page["total"]);
    }
    args["limit"] = json!(1001);
    assert!(store.call("library_page", &args).is_err());

    args["limit"] = json!(60);
    args["offset"] = json!(0);
    args["page_ids"] = json!([ids[0], ids[3], ids[0], ids[1]]);
    let explicit = store.call("library_page", &args)?;
    assert_eq!(explicit["items"], store.call("list", &args)?);
    assert_eq!(explicit["items"].as_array().unwrap().len(), 2);
    assert_eq!(explicit["items"][0]["id"], ids[0]);
    assert_eq!(explicit["items"][1]["id"], ids[1]);
    assert_eq!(explicit["ordered_ids"], page["ordered_ids"]);
    assert_eq!(explicit["total"], page["total"]);
    Ok(())
}

#[test]
fn overview_file_size_uses_the_full_filtered_view() -> anyhow::Result<()> {
    let root = tempdir()?;
    let store = Store::open(root.path())?;
    let source = root.path().join("fixture.png");
    std::fs::write(&source, [37; 81])?;
    let fields = json!({"title":"Overview fixture", "kind":"image", "file":source});
    store.call("save", &fields)?;
    let trashed = store.call("save", &fields)?;
    store.call("update", &json!({"id":trashed["id"], "trashed":true}))?;
    for (filter, expected) in [
        (json!({"limit":0, "offset":60}), 81),
        (json!({"query":"missing"}), 0),
        (json!({"scope":"trash"}), 81),
    ] {
        assert_eq!(store.call("library_file_bytes", &filter)?, expected);
    }
    Ok(())
}

#[test]
fn search_kind_chips_count_the_scope_before_search_and_kind_filters() {
    let root = tempdir().unwrap();
    let store = Store::open(root.path()).unwrap();
    for kind in ["image", "note", "note", "pdf", "outside"] {
        let space = if kind == "outside" { "Other" } else { "Design" };
        store
            .call("save", &json!({"title":"Sample","kind":kind,"space":space}))
            .unwrap();
    }
    let page = store
        .call(
            "library_page",
            &json!({
                "query":"absent", "kind":"image", "space":"Design", "limit":1,
                "include_search_kinds":true
            }),
        )
        .unwrap();
    assert_eq!(page["total"], 0);
    assert_eq!(page["search_kinds"], json!(["note", "image", "pdf"]));
}

#[test]
fn sparse_reference_is_retrievable_beyond_the_first_page() {
    let root = tempdir().unwrap();
    let store = Store::open(root.path()).unwrap();
    let db = Connection::open(root.path().join("scrollable.sqlite3")).unwrap();
    // Generate the same indexed capture rows in one transaction to keep the fixture fast.
    db.execute_batch(
        "WITH RECURSIVE n(value) AS (
             SELECT 1 UNION ALL SELECT value + 1 FROM n WHERE value < 12000
         ) INSERT INTO captures(title, kind, body, tags, preference, created_at)
           SELECT printf('Reference %05d', value), 'note',
                  CASE WHEN value=2317 THEN 'serif sample' ELSE 'assorted references' END,
                  '[]', CASE WHEN value=2317 THEN 'dislike' ELSE 'neutral' END,
                  value FROM n;",
    )
    .unwrap();
    let filter = json!({"query":"serif","preference":"dislike"});
    assert_eq!(store.call("count", &json!({})).unwrap(), 12000);
    store.call("add_area", &json!({"name":"Design"})).unwrap();
    store
        .call(
            "add_space",
            &json!({"name":"Print","color":"blue","area":"Design"}),
        )
        .unwrap();
    let page = store.call("library_page", &filter).unwrap();
    assert_eq!(page["total"], 1);
    assert_eq!(page["counts"]["all"], 12000);
    assert_eq!(page["areas"], json!(["Design"]));
    assert_eq!(
        page["spaces"],
        json!([{"id":page["spaces"][0]["id"],"name":"Print","color":"blue","area":"Design","icon":null,"count":0}])
    );
    let result = store.call("list", &filter).unwrap();
    assert_eq!(page["items"], result);
    assert_eq!(result.as_array().unwrap().len(), 1);
    assert_eq!(result[0]["title"], "Reference 02317");
    let page = store
        .call("list", &json!({"sort":"oldest","offset":11980,"limit":20}))
        .unwrap();
    assert_eq!(page[19]["title"], "Reference 12000");
    let descending = store
        .call(
            "list",
            &json!({"sort":"title_desc","offset":11980,"limit":20}),
        )
        .unwrap();
    assert_eq!(descending[0]["title"], "Reference 00020");
    assert_eq!(descending[19]["title"], "Reference 00001");

    let args =
        json!({"sort":"opened_asc", "offset":11760, "limit":240, "include_ordered_ids":true});
    let opened = store.call("library_page", &args).unwrap();
    let order = opened["ordered_ids"].as_array().unwrap();
    assert_eq!(opened["total"], 12000);
    assert_eq!(order.len(), 12000);
    assert_eq!(opened["items"], store.call("list", &args).unwrap());
    assert_eq!(opened["items"].as_array().unwrap().len(), 240);
    assert_eq!(opened["items"][0]["id"], order[11760]);
    assert_eq!(opened["items"][239]["id"], order[11999]);
}
