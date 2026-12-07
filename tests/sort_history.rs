use scrollable::Store;
use serde_json::{json, Value};
use std::{
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn cli(vault: &Path, args: &[&str], input: &str) -> Value {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(args)
        .arg("--vault")
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(input.as_bytes())
        .unwrap();
    let output = child.wait_with_output().unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

#[test]
fn history_records_changes_and_native_opens_but_not_reads_or_duplicate_updates() {
    let scratch = tempfile::tempdir().unwrap();
    let vault = scratch.path();
    let store = Store::open(vault).unwrap();
    let call = |op, args| store.call(op, &args).unwrap();
    let a = call(
        "save",
        json!({"title":"History A","body":"sortprobe","spaces":["Research"]}),
    );
    let b = call("save", json!({"title":"History B","body":"sortprobe"}));
    let aid = &a["id"];
    let bid = &b["id"];
    let read = |id| call("read", json!({"id":id}));
    assert!(a["opened_at"].is_null() && b["opened_at"].is_null());
    assert_eq!(read(aid), a);
    let duplicate = call(
        "update",
        json!({"id":aid,"title":"History A","spaces":["Research"]}),
    );
    assert_eq!(duplicate, a);
    let edited = call(
        "update",
        json!({"id":aid,"title":"History A edited","favorite":true}),
    );
    assert!(edited["updated_at"].as_i64() > a["updated_at"].as_i64());
    assert_eq!(edited["created_at"], a["created_at"]);
    assert_eq!(call("update", json!({"id":aid,"favorite":true})), edited);

    call("record_open", json!({"id":bid}));
    call("record_open", json!({"id":aid}));
    let opened = read(aid);
    call("record_open", json!({"id":aid}));
    let reopened = read(aid);
    assert!(reopened["opened_at"].as_i64() > opened["opened_at"].as_i64());
    assert_eq!(opened["updated_at"], edited["updated_at"]);
    assert_eq!(read(bid)["updated_at"], b["updated_at"]);
    assert_eq!(
        Store::open(vault)
            .unwrap()
            .call("read", &json!({"id":aid}))
            .unwrap(),
        reopened
    );

    for (sort, first) in [
        ("updated", "History A edited"),
        ("opened", "History A edited"),
    ] {
        let result = cli(
            vault,
            &[
                "find",
                "sortprobe",
                "--sort",
                sort,
                "--order",
                "desc",
                "--limit",
                "1",
                "--json",
            ],
            "",
        );
        assert_eq!(result["data"]["items"][0]["capture"]["title"], first);
        assert!(result["data"]["items"][0]["capture"]["updatedAt"].is_string());
        assert!(result["data"]["items"][0]["capture"]["openedAt"].is_string());
        let cursor = result["page"]["nextCursor"].as_str().unwrap();
        let next = cli(
            vault,
            &[
                "find",
                "sortprobe",
                "--sort",
                sort,
                "--order",
                "desc",
                "--limit",
                "1",
                "--cursor",
                cursor,
                "--json",
            ],
            "",
        );
        assert_eq!(next["data"]["items"][0]["capture"]["title"], "History B");
    }

    call("update", json!({"id":bid,"trashed":true}));
    let request = |args| {
        cli(
            vault,
            &["mcp"],
            &json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":{"name":"scrollable_find","arguments":args}})
            .to_string(),
        )["result"]["structuredContent"]
            .clone()
    };
    let all = request(json!({"state":"all","sort":"updated","order":"desc","limit":1}));
    assert_eq!(all["data"]["items"][0]["id"], *bid);
    assert_eq!(all["page"]["total"], 2);
    let active = request(json!({"query":"sortprobe","sort":"opened","order":"asc","limit":1}));
    assert_eq!(active["data"]["items"][0]["id"], *aid);
    assert_eq!(active["page"]["total"], 1);
    assert_eq!(read(aid), reopened);
}

#[test]
fn v11_migration_backfills_created_dates_and_keeps_unopened_order() {
    let scratch = tempfile::tempdir().unwrap();
    let vault = scratch.path();
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3")).unwrap();
    db.execute_batch("PRAGMA foreign_keys=ON;").unwrap();
    for migration in [
        include_str!("../src/store.sql"),
        include_str!("../src/store_v2.sql"),
        include_str!("../src/store_v3.sql"),
        include_str!("../src/store_v4.sql"),
        include_str!("../src/store_v5.sql"),
        include_str!("../src/store_v6.sql"),
        include_str!("../src/store_v7.sql"),
        include_str!("../src/store_v8.sql"),
        include_str!("../src/store_v9.sql"),
        include_str!("../src/store_v10.sql"),
        include_str!("../src/store_v11.sql"),
    ] {
        db.execute_batch(migration).unwrap();
    }
    db.execute_batch(
        "INSERT INTO captures(id,title,kind,body,tags,preference,created_at) VALUES
        ('a','A','note','fixture','[]','neutral',100),
        ('b','B','note','fixture','[]','neutral',200),
        ('c','C','note','fixture','[]','neutral',300);",
    )
    .unwrap();
    drop(db);

    let store = Store::open(vault).unwrap();
    let ids = |sort| {
        store
            .call("list", &json!({"sort":sort}))
            .unwrap()
            .as_array()
            .unwrap()
            .iter()
            .map(|item| item["id"].as_str().unwrap().to_owned())
            .collect::<Vec<_>>()
    };
    assert_eq!(ids("updated"), ["c", "b", "a"]);
    assert_eq!(ids("updated_asc"), ["a", "b", "c"]);
    assert_eq!(ids("opened"), ["a", "b", "c"]);
    assert_eq!(ids("opened_asc"), ["a", "b", "c"]);
    let migrated = store.call("read", &json!({"id":"a"})).unwrap();
    assert_eq!(migrated["updated_at"], 100_000);
    assert!(migrated["opened_at"].is_null());

    store.call("record_open", &json!({"id":"b"})).unwrap();
    store.call("record_open", &json!({"id":"a"})).unwrap();
    store.call("record_open", &json!({"id":"a"})).unwrap();
    assert_eq!(ids("opened"), ["a", "b", "c"]);
    assert_eq!(ids("opened_asc"), ["b", "a", "c"]);
}

#[test]
fn grouped_history_sorts_nulls_and_ties_before_paging() {
    let scratch = tempfile::tempdir().unwrap();
    let vault = scratch.path();
    let store = Store::open(vault).unwrap();
    for title in ["Tie A", "Unopened", "Tie Z", "Outside"] {
        store.call("save", &json!({"title":title,"body":"historyprobe","tags": if title == "Outside" {vec![]} else {vec!["qa"]}})).unwrap();
    }
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3")).unwrap();
    db.execute_batch(
        "UPDATE captures SET trashed = 1 WHERE title = 'Tie Z';
         UPDATE capture_history SET updated_at = 800, opened_at = 900;
         UPDATE capture_history SET updated_at = 700, opened_at = NULL
         WHERE capture_id = (SELECT id FROM captures WHERE title = 'Unopened');",
    )
    .unwrap();
    let captures = store.call("list", &json!({"scope":"any_state"})).unwrap();
    let mut ties: Vec<_> = captures
        .as_array()
        .unwrap()
        .iter()
        .filter(|row| row["title"].as_str().unwrap().starts_with("Tie"))
        .map(|row| {
            (
                row["id"].as_str().unwrap().to_owned(),
                row["title"].as_str().unwrap().to_owned(),
            )
        })
        .collect();
    ties.sort();
    for command in [vec!["capture", "list"], vec!["capture", "find"]] {
        for sort in ["opened", "updated"] {
            for order in ["asc", "desc"] {
                let mut args = command.clone();
                args.extend([
                    "--json",
                    "--tag",
                    "qa",
                    "--all-states",
                    "--sort",
                    sort,
                    "--order",
                    order,
                    "--limit",
                    "2",
                ]);
                let first = cli(vault, &args, "");
                assert_eq!(first["page"]["total"], 3);
                args.extend(["--cursor", first["page"]["nextCursor"].as_str().unwrap()]);
                let next = cli(vault, &args, "");
                let rows = |result: Value| {
                    let data = &result["data"];
                    data.get("items")
                        .unwrap_or(&data["captures"])
                        .as_array()
                        .unwrap()
                        .iter()
                        .map(|row| {
                            row.get("capture").unwrap_or(row)["title"]
                                .as_str()
                                .unwrap()
                                .to_owned()
                        })
                        .collect::<Vec<_>>()
                };
                let mut expected = vec![ties[0].1.as_str(), ties[1].1.as_str()];
                expected.insert(if order == "asc" { 0 } else { 2 }, "Unopened");
                assert_eq!(
                    rows(first)
                        .into_iter()
                        .chain(rows(next))
                        .collect::<Vec<_>>(),
                    expected
                );
            }
        }
    }
    let unopened = captures
        .as_array()
        .unwrap()
        .iter()
        .find(|row| row["title"] == "Unopened")
        .unwrap()["id"]
        .as_str()
        .unwrap();
    for sort in ["opened", "updated"] {
        for order in ["asc", "desc"] {
            let mut arguments =
                json!({"state":"all","sort":sort,"order":order,"limit":1,"tags":["qa"]});
            let mut expected = vec![ties[0].0.as_str(), ties[1].0.as_str()];
            expected.insert(if order == "asc" { 0 } else { 2 }, unopened);
            for id in expected {
                let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
                    "params":{"name":"scrollable_find","arguments":arguments}});
                let response = cli(vault, &["mcp"], &request.to_string());
                let response = &response["result"]["structuredContent"];
                assert_eq!(response["page"]["total"], 3, "{sort} {order}");
                assert_eq!(response["data"]["items"][0]["id"], id, "{sort} {order}");
                arguments["cursor"] = response["page"]["nextCursor"].clone();
            }
            assert!(arguments["cursor"].is_null());
        }
    }
    let legacy = cli(
        vault,
        &[
            "find",
            "historyprobe",
            "--scope",
            "trash",
            "--sort",
            "opened",
        ],
        "",
    );
    assert_eq!(legacy[0]["title"], "Tie Z");
}
