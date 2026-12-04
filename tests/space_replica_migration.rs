use anyhow::Result;
use rusqlite::Connection;
use scrollable::Store;
use serde_json::json;
use sha2::{Digest, Sha256};

type Property = (String, i64, Option<String>);

fn properties(db: &Connection, id: &str) -> Result<Vec<Property>> {
    let mut query = db.prepare(
        "SELECT field, clock, value FROM space_replica_properties WHERE id = ? ORDER BY field",
    )?;
    let rows = query.query_map([id], |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)))?;
    Ok(rows.collect::<rusqlite::Result<_>>()?)
}

fn revision(db: &Connection) -> Result<i64> {
    Ok(
        db.query_row("SELECT revision FROM space_replica_control", [], |row| {
            row.get(0)
        })?,
    )
}

fn property(field: &str, clock: i64, value: Option<&str>) -> Property {
    (field.to_owned(), clock, value.map(str::to_owned))
}

#[test]
fn migrates_v12_spaces_and_tracks_local_property_changes() -> Result<()> {
    let root = tempfile::tempdir()?;
    let path = root.path().join("scrollable.sqlite3");
    let old = Connection::open(&path)?;
    old.execute_batch("PRAGMA foreign_keys = ON;")?;
    macro_rules! migrate {
        ($($file:literal),+ $(,)?) => { $(old.execute_batch(include_str!($file))?;)+ };
    }
    migrate!(
        "../src/store.sql",
        "../src/store_v2.sql",
        "../src/store_v3.sql",
        "../src/store_v4.sql",
        "../src/store_v5.sql",
        "../src/store_v6.sql",
        "../src/store_v7.sql",
        "../src/store_v8.sql",
        "../src/store_v9.sql",
        "../src/store_v10.sql",
        "../src/store_v11.sql",
        "../src/store_v12.sql",
    );
    old.execute_batch(
        "INSERT INTO areas(name) VALUES ('Archive');
         INSERT INTO spaces(name, color, area) VALUES ('Études', '#123456', 'Archive');",
    )?;
    let legacy_name = "Legacy\0Space";
    let legacy_area = "x".repeat(16385);
    old.execute("INSERT INTO areas(name) VALUES (?)", [&legacy_area])?;
    old.execute(
        "INSERT INTO spaces(name, area) VALUES (?, ?)",
        (legacy_name, &legacy_area),
    )?;
    drop(old);

    let store = Store::open(root.path())?;
    let db = Connection::open(path)?;
    db.execute_batch("PRAGMA foreign_keys = ON;")?;
    let legacy_id = format!("{:x}", Sha256::digest(legacy_name.as_bytes()));
    assert!(properties(&db, &legacy_id)?.contains(&property("name", 1, Some(legacy_name))));
    assert!(properties(&db, &legacy_id)?.contains(&property("area", 1, Some(&legacy_area))));
    db.execute(
        "UPDATE spaces SET name = 'Fixed Space' WHERE name = ?",
        [legacy_name],
    )?;
    db.execute(
        "UPDATE areas SET name = 'Fixed Area' WHERE name = ?",
        [&legacy_area],
    )?;
    db.execute("DELETE FROM spaces WHERE name = 'Fixed Space'", [])?;
    db.execute("DELETE FROM areas WHERE name = 'Fixed Area'", [])?;
    let id: String = db.query_row("SELECT sync_id FROM spaces", [], |row| row.get(0))?;
    assert_eq!(id, format!("{:x}", Sha256::digest("Études".as_bytes())));
    assert_eq!(
        properties(&db, &id)?,
        [
            property("area", 1, Some("Archive")),
            property(
                "area_id",
                1,
                Some(&format!("{:x}", Sha256::digest("Archive".as_bytes())))
            ),
            property("color", 1, Some("#123456")),
            property("icon", 1, None),
            property("name", 1, Some("Études")),
        ]
    );
    let before = revision(&db)?;
    db.execute_batch("UPDATE spaces SET color = color, icon = icon;")?;
    assert_eq!(revision(&db)?, before);
    db.execute_batch("UPDATE spaces SET color = NULL, icon = 'star'; DELETE FROM areas;")?;
    assert_eq!(revision(&db)?, before + 5);
    assert_eq!(
        properties(&db, &id)?,
        [
            property("area", 2, None),
            property("area_id", 2, None),
            property("color", 2, None),
            property("icon", 2, Some("star")),
            property("name", 1, Some("Études")),
        ]
    );

    store.call(
        "rename_space",
        &json!({"name":"Études","new_name":"Renamed"}),
    )?;
    store.call("delete_space", &json!({"name":"Renamed"}))?;
    assert_eq!(revision(&db)?, before + 7);
    assert_eq!(
        properties(&db, &id)?,
        [
            property("area", 2, None),
            property("area_id", 2, None),
            property("color", 2, None),
            property("deleted", 1, Some("1")),
            property("icon", 2, Some("star")),
            property("name", 2, Some("Renamed")),
        ]
    );
    store.call("add_space", &json!({"name":"Renamed"}))?;
    let new_id: String = db.query_row("SELECT sync_id FROM spaces", [], |row| row.get(0))?;
    assert_ne!(new_id, id);
    assert_eq!(new_id.len(), 32);
    assert!(new_id
        .bytes()
        .all(|byte| byte.is_ascii_digit() || (b'a'..=b'f').contains(&byte)));
    assert_eq!(
        properties(&db, &new_id)?,
        [
            property("area", 1, None),
            property("area_id", 1, None),
            property("color", 1, None),
            property("icon", 1, None),
            property("name", 1, Some("Renamed")),
        ]
    );
    assert_eq!(revision(&db)?, before + 12);
    Ok(())
}

#[test]
fn cascades_and_remote_materialization_do_not_publish_capture_edits() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let capture = store.call("save", &json!({"title":"Note","spaces":["Local","Other"]}))?;
    let id = capture["id"].as_str().unwrap();
    let db = Connection::open(root.path().join("scrollable.sqlite3"))?;
    db.execute_batch("PRAGMA foreign_keys = ON;")?;
    let capture_versions = || -> rusqlite::Result<(i64, i64)> {
        db.query_row(
            "SELECT r.revision, h.updated_at FROM replica_changes r
             JOIN capture_history h ON h.capture_id = r.capture_id WHERE r.capture_id = ?",
            [id],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )
    };
    let before = capture_versions()?;
    db.execute_batch("UPDATE spaces SET name = 'Renamed' WHERE name = 'Local';")?;
    assert_eq!(
        store.call("read", &json!({"id":id}))?["spaces"],
        json!(["Renamed", "Other"])
    );
    assert_eq!(capture_versions()?, before);
    db.execute_batch("DELETE FROM spaces WHERE name = 'Renamed';")?;
    assert_eq!(
        store.call("read", &json!({"id":id}))?["spaces"],
        json!(["Other"])
    );
    assert_eq!(capture_versions()?, before);
    db.execute_batch("UPDATE capture_spaces SET position = position + 5 WHERE space = 'Other';")?;
    let after_edit = capture_versions()?;
    assert_eq!(after_edit, (before.0 + 1, before.1));
    db.execute_batch("DELETE FROM capture_spaces WHERE space = 'Other';")?;
    let after_delete = capture_versions()?;
    assert_eq!(after_delete.0, after_edit.0 + 1);
    assert!(after_delete.1 > after_edit.1);

    db.execute_batch("INSERT INTO capture_spaces SELECT seq, 'Other', 0 FROM captures;")?;
    let before_apply = revision(&db)?;
    let before_remote_capture = capture_versions()?;
    db.execute_batch(
        "UPDATE space_replica_control SET applying = 1;
         INSERT INTO spaces(name, sync_id) VALUES ('Remote', 'explicit-remote-id');
         INSERT INTO space_replica_properties VALUES ('explicit-remote-id', 'name', 9, 'Remote');
         UPDATE spaces SET name = 'Materialized', color = '#012345' WHERE name = 'Remote';
         DELETE FROM spaces WHERE name = 'Materialized';
         UPDATE spaces SET name = 'Remote Rename' WHERE name = 'Other';
         DELETE FROM spaces WHERE name = 'Remote Rename';",
    )?;
    assert_eq!(
        properties(&db, "explicit-remote-id")?,
        [property("name", 9, Some("Remote"))]
    );
    assert_eq!(revision(&db)?, before_apply);
    assert_eq!(capture_versions()?, before_remote_capture);
    assert_eq!(store.call("read", &json!({"id":id}))?["spaces"], json!([]));
    db.execute_batch("UPDATE space_replica_control SET applying = 0;")?;
    Ok(())
}

#[test]
fn validates_utf8_name_limits_and_allows_legacy_name_repairs() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let db = Connection::open(root.path().join("scrollable.sqlite3"))?;
    db.execute_batch("PRAGMA foreign_keys = ON;")?;
    let max = "é".repeat(8192);
    let too_long = format!("{max}x");
    let nul = "Bad\0name";
    let capture = store.call("save", &json!({"title":"Note","space":max}))?;
    db.execute("INSERT INTO areas(name) VALUES (?)", [&max])?;
    db.execute("UPDATE spaces SET area = ?", [&max])?;

    for name in [&*too_long, nul] {
        for sql in [
            "INSERT INTO spaces(name) VALUES (?1)",
            "INSERT INTO areas(name) VALUES (?1)",
            "UPDATE spaces SET name = ?1",
            "UPDATE spaces SET area = ?1",
            "UPDATE areas SET name = ?1",
            "UPDATE capture_spaces SET space = ?1",
            "INSERT INTO capture_spaces SELECT seq, ?1, 1 FROM captures",
        ] {
            let error = db.execute(sql, [name]).unwrap_err();
            assert!(error.to_string().contains("16384 UTF-8 bytes"), "{error}");
        }
        assert!(store
            .call("save", &json!({"title":"Invalid","space":name}))
            .is_err());
    }
    assert_eq!(store.call("count", &json!({}))?, 1);
    assert_eq!(
        store.call("read", &json!({"id":capture["id"]}))?["space"],
        max
    );

    // Simulate internal replica moves and pre-existing invalid names.
    db.execute_batch("UPDATE space_replica_control SET applying = 1;")?;
    db.execute("UPDATE spaces SET name = ?", [nul])?;
    db.execute("UPDATE areas SET name = ?", [&too_long])?;
    db.execute_batch("UPDATE space_replica_control SET applying = 0;")?;
    db.execute(
        "UPDATE spaces SET name = 'Repaired Space' WHERE name = ?",
        [nul],
    )?;
    db.execute(
        "UPDATE areas SET name = 'Repaired Area' WHERE name = ?",
        [&too_long],
    )?;
    let result = store.call("read", &json!({"id":capture["id"]}))?;
    assert_eq!(result["space"], "Repaired Space");
    let area: String = db.query_row("SELECT area FROM spaces", [], |row| row.get(0))?;
    assert_eq!(area, "Repaired Area");
    Ok(())
}

#[test]
fn exhausted_property_clock_rolls_back_only_the_attempted_edit() -> Result<()> {
    const MAX_CLOCK: i64 = 9_007_199_254_740_991;
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    store.call("add_space", &json!({"name":"Studio"}))?;
    let db = Connection::open(root.path().join("scrollable.sqlite3"))?;
    let id: String = db.query_row("SELECT sync_id FROM spaces", [], |row| row.get(0))?;
    db.execute(
        "UPDATE space_replica_properties SET clock = ? WHERE field = 'icon'",
        [MAX_CLOCK - 1],
    )?;
    db.execute_batch("UPDATE spaces SET icon = 'star';")?;
    assert!(properties(&db, &id)?.contains(&property("icon", MAX_CLOCK, Some("star"))));

    let before = revision(&db)?;
    let saved = properties(&db, &id)?;
    let error = db
        .execute_batch("UPDATE spaces SET name = 'Changed', color = '#123456', icon = 'heart';")
        .unwrap_err();
    assert!(
        error.to_string().contains("Space sync clock exhausted"),
        "{error}"
    );
    assert_eq!(revision(&db)?, before);
    assert_eq!(properties(&db, &id)?, saved);
    let row: (String, Option<String>, String) =
        db.query_row("SELECT name, color, icon FROM spaces", [], |row| {
            Ok((row.get(0)?, row.get(1)?, row.get(2)?))
        })?;
    assert_eq!(row, ("Studio".into(), None, "star".into()));
    db.execute_batch("UPDATE spaces SET icon = icon, color = '#123456';")?;
    assert_eq!(revision(&db)?, before + 1);
    assert!(properties(&db, &id)?.contains(&property("color", 2, Some("#123456"))));
    Ok(())
}
