use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn maximum_escaped_names_round_trip_and_invalid_area_is_atomic() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let area = format!("A{}", "\u{1}".repeat(16383));
    let space = format!("S{}", "\u{2}".repeat(16383));
    for name in [" ".to_owned(), "x".repeat(16385), "bad\0name".to_owned()] {
        assert!(a.call("add_area", &json!({"name":name})).is_err());
    }
    assert_eq!(a.call("areas", &json!({}))?, json!([]));
    assert!(a
        .call("add_space", &json!({"name":"Rollback", "area":"missing"}))
        .is_err());
    assert_eq!(a.call("spaces", &json!({}))?, json!([]));
    a.call("add_area", &json!({"name":area}))?;
    a.call("add_space", &json!({"name":space,"area":area}))?;
    let result = a.call("sync", &json!({"path":shared}))?;
    assert_eq!(result["invalid"], 0, "publisher: {result}");
    let result = b.call("sync", &json!({"path":shared}))?;
    assert_eq!(result["invalid"], 0, "receiver: {result}");
    assert_eq!(
        b.call("areas", &json!({}))?,
        json!([{"name":area,"spaces":[space]}])
    );
    Ok(())
}

#[test]
fn deleted_area_does_not_reassign_space_to_recreated_area() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let sync = |store: &Store| store.call("sync", &json!({"path":shared}));
    a.call("add_area", &json!({"name":"Projects"}))?;
    a.call("add_space", &json!({"name":"Plans","area":"Projects"}))?;
    let capture = a.call(
        "save",
        &json!({"title":"Keep","body":"Do not lose","spaces":["Plans"]}),
    )?;
    sync(&a)?;
    sync(&b)?;
    a.call("delete_area", &json!({"name":"Projects"}))?;
    a.call("add_area", &json!({"name":"Projects"}))?;
    sync(&a)?;
    sync(&b)?;
    sync(&a)?;
    for store in [&a, &b] {
        let areas = store.call("areas", &json!({}))?;
        let recreated = areas
            .as_array()
            .unwrap()
            .iter()
            .find(|area| area["name"] == "Projects")
            .unwrap();
        assert!(recreated["spaces"].as_array().unwrap().is_empty());
        assert_eq!(
            store.call("read", &json!({"id":capture["id"]}))?["body"],
            "Do not lose"
        );
        assert_eq!(
            store.call("read", &json!({"id":capture["id"]}))?["spaces"],
            json!(["Plans"])
        );
    }
    Ok(())
}

#[test]
fn empty_area_replays_and_deletion_returns_spaces_to_root() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let sync = |store: &Store| store.call("sync", &json!({"path":shared}));
    a.call("add_area", &json!({"name":"Empty"}))?;
    assert_eq!(sync(&a)?["areas_published"], 1);
    assert_eq!(sync(&b)?["areas_applied"], 1);
    for store in [&a, &b] {
        let result = sync(store)?;
        assert!(result.get("areas_published").is_none());
        assert!(result.get("areas_applied").is_none());
    }
    assert_eq!(
        b.call("areas", &json!({}))?,
        json!([{"name":"Empty","spaces":[]}])
    );
    a.call("add_space", &json!({"name":"Work","area":"Empty"}))?;
    let capture = a.call("save", &json!({"title":"Keep","spaces":["Work"]}))?;
    sync(&a)?;
    sync(&b)?;
    b.call("delete_area", &json!({"name":"Empty"}))?;
    sync(&b)?;
    sync(&a)?;
    sync(&b)?;
    sync(&a)?;
    for peer in [&a, &b] {
        assert_eq!(peer.call("areas", &json!({}))?, json!([]));
        assert_eq!(peer.call("spaces", &json!({}))?, json!(["Work"]));
        assert_eq!(
            peer.call("read", &json!({"id":capture["id"]}))?["spaces"],
            json!(["Work"])
        );
    }
    Ok(())
}

#[test]
fn missing_area_metadata_arrives_later_and_replays() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    let delayed = root.path().join("delayed");
    fs::create_dir(&shared)?;
    fs::create_dir(&delayed)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    a.call("add_area", &json!({"name":"Later"}))?;
    a.call("add_space", &json!({"name":"Work","area":"Later"}))?;
    a.call("sync", &json!({"path":shared}))?;
    let from = shared.join("scrollable-replica-v1");
    let to = delayed.join("scrollable-replica-v1");
    fs::create_dir_all(&to)?;
    for name in ["spaces-v1", "records", "blobs"] {
        let src = from.join(name);
        if src.exists() {
            fs::create_dir_all(to.join(name))?;
            for entry in fs::read_dir(src)? {
                let entry = entry?;
                if entry.file_type()?.is_file() {
                    fs::copy(entry.path(), to.join(name).join(entry.file_name()))?;
                }
            }
        }
    }
    b.call("sync", &json!({"path":delayed}))?;
    assert_eq!(b.call("areas", &json!({}))?, json!([]));
    fs::create_dir_all(to.join("areas-v1"))?;
    for entry in fs::read_dir(from.join("areas-v1"))? {
        let entry = entry?;
        fs::copy(entry.path(), to.join("areas-v1").join(entry.file_name()))?;
    }
    b.call("sync", &json!({"path":delayed}))?;
    b.call("sync", &json!({"path":delayed}))?;
    assert_eq!(
        b.call("areas", &json!({}))?,
        json!([{"name":"Later","spaces":["Work"]}])
    );
    Ok(())
}

#[test]
fn legacy_space_record_without_area_catalog_recovers_assignment() -> Result<()> {
    use sha2::{Digest, Sha256};
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    let dir = shared.join("scrollable-replica-v1/spaces-v1");
    fs::create_dir_all(&dir)?;
    let record = json!({"id":"0123456789abcdef0123456789abcdef","fields":{"name":{"clock":1,"value":"Old Space"},"area":{"clock":1,"value":"Old Area"},"color":{"clock":1,"value":null},"icon":{"clock":1,"value":null}}});
    let bytes = serde_json::to_vec(&record)?;
    let hash = format!("{:x}", Sha256::digest(&bytes));
    fs::write(dir.join(format!("{hash}.json")), bytes)?;
    let peer = Store::open(&root.path().join("peer"))?;
    peer.call("sync", &json!({"path":shared}))?;
    assert_eq!(
        peer.call("areas", &json!({}))?,
        json!([{"name":"Old Area","spaces":["Old Space"]}])
    );
    Ok(())
}

#[test]
fn delayed_name_only_assignment_cannot_revive_deleted_area() -> Result<()> {
    use sha2::{Digest, Sha256};
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let peer = Store::open(&root.path().join("peer"))?;
    peer.call("add_area", &json!({"name":"Old Area"}))?;
    peer.call("delete_area", &json!({"name":"Old Area"}))?;
    peer.call("add_area", &json!({"name":"Old Area"}))?;
    peer.call("sync", &json!({"path":shared}))?;
    let record = json!({"id":"0123456789abcdef0123456789abcdef","fields":{"name":{"clock":1,"value":"Old Space"},"area":{"clock":1,"value":"Old Area"},"color":{"clock":1,"value":null},"icon":{"clock":1,"value":null}}});
    let bytes = serde_json::to_vec(&record)?;
    let hash = format!("{:x}", Sha256::digest(&bytes));
    fs::write(
        shared
            .join("scrollable-replica-v1/spaces-v1")
            .join(format!("{hash}.json")),
        bytes,
    )?;
    peer.call("sync", &json!({"path":shared}))?;
    assert_eq!(
        peer.call("areas", &json!({}))?,
        json!([{"name":"Old Area","spaces":[]}])
    );
    assert_eq!(peer.call("spaces", &json!({}))?, json!(["Old Space"]));
    Ok(())
}

#[test]
fn equal_clock_area_reassignments_keep_identity_and_name_together() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let sync = |s: &Store| s.call("sync", &json!({"path":shared}));
    for name in ["Alpha", "Beta"] {
        a.call("add_area", &json!({"name":name}))?;
    }
    a.call("add_space", &json!({"name":"Work"}))?;
    sync(&a)?;
    sync(&b)?;
    a.call("add_space", &json!({"name":"Work","area":"Alpha"}))?;
    b.call("add_space", &json!({"name":"Work","area":"Beta"}))?;
    for _ in 0..4 {
        sync(&a)?;
        sync(&b)?;
    }
    let left = a.call("areas", &json!({}))?;
    let right = b.call("areas", &json!({}))?;
    assert_eq!(left, right);
    assert_eq!(
        left.as_array()
            .unwrap()
            .iter()
            .filter(|area| area["spaces"].as_array().unwrap().contains(&json!("Work")))
            .count(),
        1
    );
    Ok(())
}

#[test]
fn delayed_old_assignment_does_not_attach_to_recreated_area() -> Result<()> {
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    let held = root.path().join("held");
    fs::create_dir(&shared)?;
    let a = Store::open(&root.path().join("a"))?;
    let b = Store::open(&root.path().join("b"))?;
    let sync = |s: &Store| s.call("sync", &json!({"path":shared}));
    a.call("add_area", &json!({"name":"Projects"}))?;
    a.call("add_space", &json!({"name":"Delayed","area":"Projects"}))?;
    sync(&a)?;
    let spaces = shared.join("scrollable-replica-v1/spaces-v1");
    fs::rename(&spaces, &held)?;
    a.call("delete_area", &json!({"name":"Projects"}))?;
    a.call("add_area", &json!({"name":"Projects"}))?;
    sync(&a)?;
    sync(&b)?;
    for entry in fs::read_dir(&held)? {
        let entry = entry?;
        fs::copy(entry.path(), spaces.join(entry.file_name()))?;
    }
    for _ in 0..3 {
        sync(&b)?;
        sync(&a)?;
    }
    for store in [&a, &b] {
        let areas = store.call("areas", &json!({}))?;
        assert_eq!(areas, json!([{"name":"Projects","spaces":[]}]));
        assert_eq!(store.call("spaces", &json!({}))?, json!(["Delayed"]));
    }
    Ok(())
}

#[test]
fn conflicting_area_identity_names_are_rejected_without_order_dependence() -> Result<()> {
    use sha2::{Digest, Sha256};
    let root = tempfile::tempdir()?;
    let shared = root.path().join("shared");
    let folder = shared.join("scrollable-replica-v1/areas-v1");
    fs::create_dir_all(&folder)?;
    for name in ["First", "Second"] {
        let bytes = serde_json::to_vec(
            &json!({"id":"0123456789abcdef0123456789abcdef","name":name,"deleted":false}),
        )?;
        let hash = format!("{:x}", Sha256::digest(&bytes));
        fs::write(folder.join(format!("{hash}.json")), bytes)?;
    }
    for name in ["a", "b"] {
        let peer = Store::open(&root.path().join(name))?;
        let result = peer.call("sync", &json!({"path":shared}))?;
        assert!(result["invalid"].as_u64().unwrap() > 0);
        assert_eq!(peer.call("areas", &json!({}))?, json!([]));
    }
    Ok(())
}
