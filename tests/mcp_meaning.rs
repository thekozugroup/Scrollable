use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Stdio},
};

fn call(binary: &Path, vault: &Path, mode: &str, request: Value) -> Value {
    let mut child = Command::new(binary)
        .arg(mode)
        .arg("--vault")
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    writeln!(child.stdin.take().unwrap(), "{request}").unwrap();
    let output = child.wait_with_output().unwrap();
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

#[cfg(target_os = "macos")]
#[test]
fn combined_search_preserves_word_priority_filters_and_cursor_conflicts() {
    use std::os::unix::fs::PermissionsExt;

    let scratch = tempfile::tempdir().unwrap();
    let vault = scratch.path().join("Vault");
    let helpers = scratch.path().join("Fixture.app/Contents/Helpers");
    fs::create_dir_all(&helpers).unwrap();
    let binary = helpers.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &binary).unwrap();
    let store = scrollable::Store::open(&vault).unwrap();
    let saved = |title, kind, space| {
        store
            .call(
                "save",
                &json!({"title":title,"kind":kind,"space":space,"body":"Saved context"}),
            )
            .unwrap()
    };
    let words = saved("Bicycle saddle", "note", "Studio");
    let meaning = saved("Chain repair", "note", "Studio");
    let wrong_space = saved("London train", "note", "Archive");
    let wrong_kind = saved("Paint sample", "quote", "Studio");
    let trashed = saved("Vintage cycle", "note", "Studio");
    store
        .call("update", &json!({"id":trashed["id"],"trashed":true}))
        .unwrap();
    let ranker = helpers.join("scrollable-meaning");
    fs::write(
        &ranker,
        format!(
            r#"#!/bin/sh
input=$(cat)
case "$input" in *{trashed}*) exit 1;; esac
case "$input" in
    *{meaning}*) printf '%s' '{{"ids":[{meaning},{words}],"total":2,"available":true}}';;
    *) printf '%s' '{{"ids":[],"total":0,"available":true}}';;
esac
"#,
            trashed = trashed["id"],
            meaning = meaning["id"],
            words = words["id"]
        ),
    )
    .unwrap();
    fs::set_permissions(&ranker, fs::Permissions::from_mode(0o700)).unwrap();
    let permissions = vault.join("agent-permissions.json");
    let cli = |args: &[&str]| {
        let out = Command::new(&binary)
            .args(args)
            .arg("--vault")
            .arg(&vault)
            .output()
            .unwrap();
        serde_json::from_slice::<Value>(&out.stdout).unwrap()
    };
    let mcp = |arguments: Value| {
        call(
            &binary,
            &vault,
            "mcp",
            json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":{"name":"scrollable_find","arguments":arguments}}),
        )["result"]["structuredContent"]
            .clone()
    };
    let first = [
        "capture", "search", "bicycle", "--limit", "1", "--offset", "0", "--json",
    ];
    let disabled = cli(&first);
    assert_eq!(disabled["data"]["meaning"]["status"], "not_ready");
    assert_eq!(disabled["page"]["total"], 1);
    fs::write(&permissions, r#"{"meaning":true}"#).unwrap();
    let enabled = cli(&first);
    assert_eq!(
        enabled["data"]["meaning"],
        json!({"status":"ready","found":1})
    );
    assert_eq!(enabled["data"]["results"][0]["capture"]["id"], words["id"]);
    assert_eq!(enabled["data"]["results"][0]["matchedBy"], "words");
    let descending = cli(&[
        "capture", "search", "bicycle", "--order", "desc", "--limit", "1", "--json",
    ]);
    assert_eq!(
        descending["data"]["results"][0]["capture"]["id"],
        words["id"]
    );
    let cursor = enabled["page"]["nextCursor"].as_str().unwrap();
    let mut next = vec!["capture", "search", "bicycle", "--limit", "1", "--json"];
    next.extend(["--cursor", cursor]);
    let second = cli(&next);
    assert_eq!(second["data"]["results"][0]["capture"]["id"], meaning["id"]);
    assert_eq!(second["data"]["results"][0]["matchedBy"], "meaning");
    assert_eq!(second["data"]["results"][0]["snippet"], "Saved context");
    let marked = cli(&[
        "capture", "find", "bicycle", "--type", "note", "--space", "Studio", "--order", "desc",
        "--json",
    ]);
    assert_eq!(marked["data"]["items"][0]["capture"]["id"], words["id"]);
    assert_eq!(marked["data"]["items"][1]["capture"]["id"], meaning["id"]);
    assert_eq!(
        marked["data"]["interpretation"]["meaning"],
        enabled["data"]["meaning"]
    );
    let picked =
        mcp(json!({"query":"bicycle","spaces":["Studio"],"types":["note"],"include":"summary"}));
    assert_eq!(picked["data"]["items"][1]["capture"]["id"], meaning["id"]);
    assert_eq!(picked["data"]["items"][1]["matchedBy"], "meaning");
    assert_eq!(
        picked["data"]["interpretation"]["meaning"],
        enabled["data"]["meaning"]
    );
    for control in [wrong_space, wrong_kind, trashed] {
        assert!(picked["data"]["items"]
            .as_array()
            .unwrap()
            .iter()
            .all(|item| item["capture"]["id"] != control["id"]));
    }
    let only = cli(&["search", "bicycle", "--words-only", "--json"]);
    assert_eq!(only["data"]["meaning"]["status"], "words_only");
    assert_eq!(only["page"]["total"], 1);
    let empty = mcp(json!({"query":"bicycle","types":["pdf"]}));
    assert_eq!(
        empty["data"]["interpretation"]["meaning"],
        json!({"status":"ready","found":0})
    );
    assert_eq!(empty["page"]["total"], 0);
    let only = mcp(json!({"query":"bicycle","words_only":true}));
    assert_eq!(
        only["data"]["interpretation"]["meaning"]["status"],
        "words_only"
    );
    assert_eq!(only["page"]["total"], 1);
    fs::write(&permissions, "{}").unwrap();
    assert_eq!(cli(&next)["error"]["code"], "conflict");
}

#[test]
fn local_meaning_opt_in_and_filtered_paging() {
    let scratch = tempfile::tempdir().unwrap();
    let vault = scratch.path().join("Vault");
    let binary = Path::new(env!("CARGO_BIN_EXE_scrollable"));
    let find = |binary: &Path, arguments| {
        call(
            binary,
            &vault,
            "mcp",
            json!({"jsonrpc":"2.0","id":1,"method":"tools/call",
            "params":{"name":"scrollable_find_meaning","arguments":arguments}}),
        )["result"]["structuredContent"]
            .clone()
    };
    let tools = |binary: &Path| {
        call(
            binary,
            &vault,
            "mcp",
            json!({"jsonrpc":"2.0","id":1,"method":"tools/list"}),
        )["result"]["tools"]
            .clone()
    };
    let advertised = |tools: Value| {
        tools
            .as_array()
            .unwrap()
            .iter()
            .any(|tool| tool["name"] == "scrollable_find_meaning")
    };
    assert!(!advertised(tools(binary)));
    assert_eq!(
        find(binary, json!({"query":"bike"}))["error"]["code"],
        "scope_denied"
    );
    fs::write(vault.join("agent-permissions.json"), r#"{"meaning":true}"#).unwrap();
    assert!(advertised(tools(binary)));

    let corpus: Value =
        serde_json::from_str(include_str!("fixtures/semantic-corpus.json")).unwrap();
    let mut repair_space = Value::Null;
    for note in corpus["notes"].as_array().unwrap() {
        let preference = if note["title"] == "Careful repair" {
            "like"
        } else {
            "dislike"
        };
        let saved = call(
            binary,
            &vault,
            "rpc",
            json!({"op":"save","args":{
            "title":note["title"],"body":note["body"],"kind":"note","preference":preference,
            "space": if preference == "like" { "Studio" } else { "Archive" }}}),
        );
        if preference == "like" {
            repair_space = saved["space_ids"][0].clone();
        }
    }
    assert!(repair_space.is_string());
    let lexical = find(
        binary,
        json!({"query":"bicycle","preference":"like","space":"Studio","limit":1}),
    );
    assert_eq!(lexical["data"]["mode"], "keyword");
    assert_eq!(lexical["data"]["items"][0]["title"], "Careful repair");
    let other_space = find(
        binary,
        json!({"query":"bicycle","preference":"like","space":"Archive"}),
    );
    assert_eq!(other_space["data"]["items"], json!([]));
    let blank_space = find(binary, json!({"query":"bicycle","space":" "}));
    assert_eq!(blank_space["error"]["code"], "invalid_input");
    assert_eq!(
        find(binary, json!({"query":"bike","limit":0}))["error"]["code"],
        "invalid_input"
    );

    let link = call(
        binary,
        &vault,
        "rpc",
        json!({"op":"save","args":{
            "title":"Cached link","kind":"link","url":"https://example.invalid/",
            "body":"Personal note stays separate","preference":"neutral",
            "reader_article":{"source_url":"https://example.invalid/","final_url":"https://example.invalid/",
                             "text":"A penguin walks on the ice."}
        }}),
    );
    let document = call(
        binary,
        &vault,
        "rpc",
        json!({"op":"semantic_documents","args":{
            "preference":"neutral","limit":1,"offset":0,"sort":"oldest"
        }}),
    );
    assert_eq!(document[0]["id"], link["id"]);
    assert_eq!(document[0]["article"], "A penguin walks on the ice.");
    assert_eq!(document[0]["body"], "Personal note stays separate");
    let keyword = find(
        binary,
        json!({"query":"penguin","preference":"neutral","limit":1}),
    );
    assert_eq!(keyword["data"]["items"][0]["id"], link["id"]);

    let Some(helper) = std::env::var_os("SCROLLABLE_TEST_MEANING_HELPER") else {
        return;
    };
    let helpers = scratch.path().join("Fixture.app/Contents/Helpers");
    fs::create_dir_all(&helpers).unwrap();
    let bundled = helpers.join("scrollable");
    fs::copy(binary, &bundled).unwrap();
    fs::copy(helper, helpers.join("scrollable-meaning")).unwrap();
    let article_match = find(
        &bundled,
        json!({"query":"penguin","preference":"neutral","limit":1}),
    );
    if std::env::var_os("SCROLLABLE_TEST_REQUIRE_SEMANTIC").is_some() {
        assert_eq!(article_match["data"]["mode"], "semantic", "{article_match}");
    }
    #[cfg(target_os = "macos")]
    {
        let installed = scratch.path().join("scrollable");
        std::os::unix::fs::symlink(&bundled, &installed).unwrap();
        assert_eq!(
            find(
                &installed,
                json!({"query":"penguin","preference":"neutral","limit":1})
            ),
            article_match
        );
    }
    assert_eq!(article_match["data"]["items"][0]["id"], link["id"]);
    assert_eq!(
        article_match["data"]["items"][0]["snippet"],
        "Personal note stays separate"
    );
    // Remove the extra capture from the shared benchmark queries.
    call(
        binary,
        &vault,
        "rpc",
        json!({"op":"update","args":{"id":link["id"],"trashed":true}}),
    );
    for fixture in corpus["queries"].as_array().unwrap() {
        let result = find(&bundled, json!({"query":fixture["query"]}));
        if std::env::var_os("SCROLLABLE_TEST_REQUIRE_SEMANTIC").is_some() {
            assert_eq!(result["data"]["mode"], "semantic", "{result}");
        }
        if result["data"]["mode"] == "semantic" {
            if fixture["related_title"].is_null() || fixture["query"] == "sea" {
                assert_eq!(result["data"]["items"], json!([]));
            } else {
                assert_eq!(
                    result["data"]["items"][0]["title"],
                    fixture["related_title"]
                );
            }
        }
    }
    for i in 0..66 {
        call(
            binary,
            &vault,
            "rpc",
            json!({"op":"save","args":{
                "title":format!("Synthetic astronomy {i}"),"body":"A telescope reveals distant galaxies.",
                "kind":"note","preference":"like"
            }}),
        );
    }
    call(
        binary,
        &vault,
        "rpc",
        json!({"op":"save","args":{
            "title":"Beyond the first storage page","body":"A bicycle is ready for repair.",
            "kind":"note","preference":"like"
        }}),
    );
    let result = find(
        &bundled,
        json!({"query":"bike","preference":"like","scope":"inbox","limit":1}),
    );
    if std::env::var_os("SCROLLABLE_TEST_REQUIRE_SEMANTIC").is_some() {
        assert_eq!(result["data"]["mode"], "semantic");
    }
    if result["data"]["mode"] == "semantic" {
        let studio = find(
            &bundled,
            json!({"query":"bike","preference":"like","space":repair_space}),
        );
        assert_eq!(studio["data"]["mode"], "semantic");
        assert_eq!(studio["page"]["total"], 1);
        assert_eq!(studio["data"]["items"][0]["title"], "Careful repair");
        assert_eq!(result["page"]["total"], 2);
        let beyond = find(
            &bundled,
            json!({"query":"bike","preference":"like","scope":"inbox","limit":1,"offset":1}),
        );
        let mut titles = [
            result["data"]["items"][0]["title"].as_str().unwrap(),
            beyond["data"]["items"][0]["title"].as_str().unwrap(),
        ];
        titles.sort_unstable();
        assert_eq!(titles, ["Beyond the first storage page", "Careful repair"]);
        let empty = find(
            &bundled,
            json!({"query":"bike","preference":"like","scope":"trash","limit":1}),
        );
        assert_eq!(empty["data"]["items"], json!([]));
        assert_eq!(empty["data"]["mode"], "semantic");
        let first = find(&bundled, json!({"query":"bike","limit":1}));
        assert_eq!(first["page"]["nextOffset"], 1);
        let second = find(&bundled, json!({"query":"bike","limit":1,"offset":1}));
        assert_ne!(
            second["data"]["items"][0]["id"],
            first["data"]["items"][0]["id"]
        );
        assert_eq!(second["page"]["hasMore"], false);
    }
    fs::write(vault.join("agent-permissions.json"), "{}").unwrap();
    assert!(!advertised(tools(&bundled)));
}
