use anyhow::Result;
use scrollable::Store;
use serde_json::json;

#[test]
fn overdue_returns_once_without_touching_archived_or_trashed() -> Result<()> {
    let temp = tempfile::tempdir()?;
    let store = Store::open(temp.path())?;
    let overdue = store.call(
        "save",
        &json!({"title":"overdue","spaces":["Work"],"triage":"later","due_at":1}),
    )?;
    let future = store.call(
        "save",
        &json!({"title":"future","triage":"later","due_at":4102444800_i64}),
    )?;
    let archived = store.call(
        "save",
        &json!({"title":"archived","triage":"archive","due_at":1}),
    )?;
    let trashed = store.call(
        "save",
        &json!({"title":"trashed","triage":"later","due_at":1,"trashed":true}),
    )?;
    let ordinary = store.call("save", &json!({"title":"ordinary"}))?;
    let inbox = store.call("list", &json!({"scope":"inbox"}))?;
    assert_eq!(inbox[0]["id"], overdue["id"]);
    assert_eq!(inbox[0]["spaces"], json!(["Work"]));
    assert_eq!(inbox[1]["id"], ordinary["id"]);
    assert_eq!(
        store.call("read", &json!({"id":future["id"]}))?["triage"],
        "later"
    );
    assert_eq!(
        store.call("read", &json!({"id":archived["id"]}))?["triage"],
        "archive"
    );
    assert_eq!(
        store.call("read", &json!({"id":trashed["id"]}))?["triage"],
        "later"
    );
    drop(store);
    let reopened = Store::open(temp.path())?;
    assert_eq!(
        reopened.call("read", &json!({"id":overdue["id"]}))?["triage"],
        "inbox"
    );
    Ok(())
}

#[test]
fn pending_reminders_are_bounded_ordered_and_exclude_ineligible() -> Result<()> {
    let temp = tempfile::tempdir()?;
    let store = Store::open(temp.path())?;
    for i in (0..70).rev() {
        store.call("save", &json!({"title":format!("reminder-{i}"),"body":"large body omitted from projection","triage":"later","due_at":4102444800_i64 + i}))?;
    }
    store.call("save", &json!({"title":"past","triage":"later","due_at":1}))?;
    store.call(
        "save",
        &json!({"title":"trash","triage":"later","due_at":4102444700_i64,"trashed":true}),
    )?;
    store.call(
        "save",
        &json!({"title":"archive","triage":"archive","due_at":4102444700_i64}),
    )?;
    let rows = store.call("pending_reminders", &json!({}))?;
    let rows = rows.as_array().unwrap();
    assert_eq!(rows.len(), 65);
    assert_eq!(rows[0]["title"], "reminder-0");
    assert_eq!(rows[64]["title"], "reminder-64");
    assert_eq!(rows[0].as_object().unwrap().len(), 3);
    Ok(())
}
