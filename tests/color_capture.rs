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
