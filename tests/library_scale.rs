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
}
