use serde_json::{json, Value};
use std::{
    fs,
    io::Write,
    path::Path,
    process::{Command, Output, Stdio},
};

fn run(binary: &Path, args: &[&str], input: Option<Value>) -> Output {
    let mut child = Command::new(binary)
        .args(args)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    if let Some(input) = input {
        writeln!(child.stdin.take().unwrap(), "{input}").unwrap();
    } else {
        drop(child.stdin.take());
    }
    child.wait_with_output().unwrap()
}

fn mcp(binary: &Path, vault: &str, method: &str, params: Value) -> Value {
    let output = run(
        binary,
        &["mcp", "serve", "--vault", vault],
        Some(json!({"jsonrpc":"2.0","id":1,"method":method,"params":params})),
    );
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

#[test]
fn image_candidates_keep_one_view_across_writes() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let reader = scrollable::Store::open(&vault).unwrap();
    let writer = scrollable::Store::open(&vault).unwrap();
    let source = root.path().join("image.png");
    fs::write(&source, b"synthetic image").unwrap();
    let save = |preference| {
        writer
            .call(
                "save",
                &json!({"title":"Image","kind":"image","file":source,"preference":preference}),
            )
            .unwrap()
    };
    let anchor = save("like");
    let anchor_id = anchor["id"].as_str().unwrap();
    let expected: Vec<_> = (0..67)
        .map(|_| {
            let row = save("like");
            let id = row["id"].as_str().unwrap().to_owned();
            let name = Path::new(row["file"].as_str().unwrap())
                .file_name()
                .unwrap()
                .to_str()
                .unwrap()
                .to_owned();
            scrollable::ImageCandidate { id, name }
        })
        .collect();
    save("dislike");
    let trashed = save("like");
    writer
        .call("update", &json!({"id":trashed["id"],"trashed":true}))
        .unwrap();

    let candidates = reader.image_candidates(anchor_id, Some("like")).unwrap();
    let native_args = json!({"anchor":anchor_id,"preference":"like"});
    let native = reader.call("image_candidates", &native_args).unwrap();
    writer
        .call("update", &json!({"id":expected[0].id,"trashed":true}))
        .unwrap();
    assert_eq!(candidates, expected);
    assert_eq!(native, json!(expected));
    assert_eq!(
        reader.image_candidates(anchor_id, Some("like")).unwrap(),
        expected[1..]
    );
    assert_eq!(
        reader.call("image_candidates", &native_args).unwrap(),
        json!(expected[1..])
    );
}

#[cfg(target_os = "macos")]
#[test]
fn similarity_revalidates_images_after_scoring() {
    use std::os::unix::fs::PermissionsExt;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let source = root.path().join("image.png");
    let replacement = root.path().join("replacement.png");
    fs::write(&source, b"original image").unwrap();
    fs::write(&replacement, b"replacement image").unwrap();
    let save = |title: &str| {
        store
            .call("save", &json!({"title":title,"kind":"image","file":source}))
            .unwrap()["id"]
            .as_str()
            .unwrap()
            .to_owned()
    };
    let anchor = save("Anchor");
    let replaced = save("Replaced");
    let kept = save("Kept");
    let moved = save("Moved");
    let candidates = store.image_candidates(&anchor, None).unwrap();
    let ranks: Vec<_> = candidates
        .iter()
        .map(|item| json!({"id":item.id,"name":item.name,"distance":0.5}))
        .collect();

    let helpers = root.path().join("Scrollable.app/Contents/Helpers");
    fs::create_dir_all(&helpers).unwrap();
    let binary = helpers.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &binary).unwrap();
    fs::write(helpers.join("vault-path"), vault.to_str().unwrap()).unwrap();
    fs::write(helpers.join("ranks.json"), json!(ranks).to_string()).unwrap();
    fs::write(
        helpers.join("replace.json"),
        json!({"op":"update","args":{"id":replaced,"file":replacement}}).to_string() + "\n",
    )
    .unwrap();
    let ranker = helpers.join("scrollable-meaning");
    fs::write(
        &ranker,
        r#"#!/bin/sh
set -eu
dir=$(dirname "$0")
cat >/dev/null
"$dir/scrollable" rpc --vault "$(cat "$dir/vault-path")" < "$dir/replace.json" >/dev/null
cat "$dir/ranks.json"
"#,
    )
    .unwrap();
    fs::set_permissions(&ranker, fs::Permissions::from_mode(0o700)).unwrap();

    let output = run(
        &binary,
        &[
            "capture",
            "similar",
            &anchor,
            "--vault",
            vault.to_str().unwrap(),
            "--json",
        ],
        None,
    );
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let response: Value = serde_json::from_slice(&output.stdout).unwrap();
    let items = response["data"]["items"].as_array().unwrap();
    assert_eq!(items.len(), 2, "{response}");
    assert_eq!(items[0]["id"], kept);
    assert_eq!(items[1]["id"], moved);
    let current = store.image_candidates(&anchor, None).unwrap();
    assert_ne!(
        current
            .iter()
            .find(|item| item.id == replaced)
            .unwrap()
            .name,
        candidates
            .iter()
            .find(|item| item.id == replaced)
            .unwrap()
            .name
    );

    for id in [&kept, &moved] {
        store
            .call("update", &json!({"id":id,"add_spaces":["Project"]}))
            .unwrap();
    }
    fs::write(
        helpers.join("replace.json"),
        json!({"op":"update","args":{"id":moved,"remove_spaces":["Project"]}}).to_string() + "\n",
    )
    .unwrap();
    let scoped = mcp(
        &binary,
        vault.to_str().unwrap(),
        "tools/call",
        json!({
            "name":"scrollable_find_similar_images","arguments":{"id":anchor,"space":"Project"}
        }),
    );
    assert_ne!(scoped["result"]["isError"], true, "{scoped}");
    let items = scoped["result"]["structuredContent"]["data"]["items"]
        .as_array()
        .unwrap();
    assert_eq!(items.len(), 1, "{scoped}");
    assert_eq!(items[0]["id"], kept);

    fs::write(
        helpers.join("replace.json"),
        json!({"op":"update","args":{"id":anchor,"file":replacement}}).to_string() + "\n",
    )
    .unwrap();
    let changed = mcp(
        &binary,
        vault.to_str().unwrap(),
        "tools/call",
        json!({"name":"scrollable_find_similar_images","arguments":{"id":anchor}}),
    );
    assert_eq!(changed["result"]["isError"], true, "{changed}");
    assert_eq!(
        changed["result"]["structuredContent"]["error"]["code"],
        "conflict"
    );

    fs::write(
        helpers.join("replace.json"),
        json!({"op":"update","args":{"id":anchor,"trashed":true}}).to_string() + "\n",
    )
    .unwrap();
    let output = run(
        &binary,
        &[
            "capture",
            "similar",
            &anchor,
            "--vault",
            vault.to_str().unwrap(),
            "--json",
        ],
        None,
    );
    assert_eq!(output.status.code(), Some(3));
    let response: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(response["error"]["code"], "not_found", "{response}");
}

#[test]
fn similar_images_discovery_and_failure_paths() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let source = root.path().join("image.png");
    fs::write(&source, b"synthetic image").unwrap();
    let image = store
        .call(
            "save",
            &json!({"title":"Anchor","kind":"image","file":source}),
        )
        .unwrap();
    let note = store
        .call("save", &json!({"title":"Note","body":"Not an image"}))
        .unwrap();
    let trashed = store
        .call(
            "save",
            &json!({"title":"Trash","kind":"image","file":source}),
        )
        .unwrap();
    store
        .call("update", &json!({"id":trashed["id"],"trashed":true}))
        .unwrap();
    drop(store);

    // A packaged layout without a ranker makes helper availability deterministic.
    let helpers = root.path().join("Scrollable.app/Contents/Helpers");
    fs::create_dir_all(&helpers).unwrap();
    let binary = helpers.join("scrollable");
    fs::copy(env!("CARGO_BIN_EXE_scrollable"), &binary).unwrap();
    let vault = vault.to_str().unwrap();
    let tools = mcp(&binary, vault, "tools/list", json!({}));
    let tool = tools["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .find(|tool| tool["name"] == "scrollable_find_similar_images")
        .expect("similar images tool must be discoverable");
    assert_eq!(tool["annotations"]["readOnlyHint"], true);
    assert!(tool["inputSchema"]["required"]
        .as_array()
        .unwrap()
        .contains(&json!("id")));
    for name in ["id", "space", "preference", "limit", "mode"] {
        assert!(
            tool["inputSchema"]["properties"].get(name).is_some(),
            "missing {name}"
        );
    }

    let id = image["id"].as_str().unwrap();
    let note_id = note["id"].as_str().unwrap();
    let trash_id = trashed["id"].as_str().unwrap();
    let find = |arguments| {
        mcp(
            &binary,
            vault,
            "tools/call",
            json!({
                "name":"scrollable_find_similar_images", "arguments":arguments
            }),
        )
    };
    for (arguments, code) in [
        (json!({}), "invalid_input"),
        (json!({"id":""}), "invalid_input"),
        (json!({"id":"absent-capture-id"}), "not_found"),
        (json!({"id":trash_id}), "not_found"),
        (json!({"id":note_id}), "invalid_input"),
        (json!({"id":id,"preference":"unknown"}), "invalid_input"),
        (json!({"id":id,"space":" "}), "invalid_input"),
        (json!({"id":id,"space":"Unknown project"}), "not_found"),
        (json!({"id":id,"limit":0}), "invalid_input"),
        (json!({"id":id,"limit":21}), "invalid_input"),
        (json!({"id":id,"mode":"unrecognized"}), "invalid_input"),
        (json!({"id":id,"mode":"composition"}), "unavailable"),
        (json!({"id":id,"unexpected":true}), "invalid_input"),
        (json!({"id":id}), "unavailable"),
    ] {
        let reply = find(arguments.clone());
        assert_eq!(reply["result"]["isError"], true, "{arguments}: {reply}");
        let envelope = &reply["result"]["structuredContent"];
        assert_eq!(
            envelope["command"], "capture.similar",
            "{arguments}: {reply}"
        );
        assert_eq!(envelope["error"]["code"], code, "{arguments}: {reply}");
    }

    for (args, exit, code) in [
        (
            vec!["capture", "similar", "--vault", vault, "--json"],
            2,
            "invalid_input",
        ),
        (
            vec![
                "capture",
                "similar",
                "absent-capture-id",
                "--vault",
                vault,
                "--json",
            ],
            3,
            "not_found",
        ),
        (
            vec!["capture", "similar", trash_id, "--vault", vault, "--json"],
            3,
            "not_found",
        ),
        (
            vec!["capture", "similar", note_id, "--vault", vault, "--json"],
            2,
            "invalid_input",
        ),
        (
            vec![
                "capture",
                "similar",
                id,
                "--vault",
                vault,
                "--preference",
                "unknown",
                "--json",
            ],
            2,
            "invalid_input",
        ),
        (
            vec![
                "capture", "similar", id, "--vault", vault, "--limit", "0", "--json",
            ],
            2,
            "invalid_input",
        ),
        (
            vec![
                "capture", "similar", id, "--vault", vault, "--limit", "21", "--json",
            ],
            2,
            "invalid_input",
        ),
        (
            vec![
                "capture",
                "similar",
                id,
                "--vault",
                vault,
                "--unexpected",
                "--json",
            ],
            2,
            "invalid_input",
        ),
        (
            vec!["capture", "similar", id, "--vault", vault, "--json"],
            1,
            "unavailable",
        ),
    ] {
        let output = run(&binary, &args, None);
        assert_eq!(
            output.status.code(),
            Some(exit),
            "{args:?}: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        let envelope: Value = serde_json::from_slice(&output.stdout).unwrap();
        assert_eq!(
            envelope["command"], "capture.similar",
            "{args:?}: {envelope}"
        );
        assert_eq!(envelope["error"]["code"], code, "{args:?}: {envelope}");
    }
}
