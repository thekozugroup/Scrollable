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
