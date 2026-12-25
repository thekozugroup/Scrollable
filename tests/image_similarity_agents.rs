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

#[test]
fn image_similarity_inputs_filter_candidates_and_keep_ordered_references() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let source = root.path().join("image.png");
    fs::write(&source, b"synthetic image").unwrap();
    let save = |preference| {
        store
            .call(
                "save",
                &json!({
                    "title":"Landscape", "kind":"image", "file":source, "preference":preference
                }),
            )
            .unwrap()
    };
    let anchor = save("dislike");
    let reference = save("like");
    let other_reference = save("like");
    let hidden: Vec<_> = (0..5).map(|_| save("like")["id"].clone()).collect();
    for id in hidden.iter().chain([&anchor["id"], &reference["id"]]) {
        store
            .call("update", &json!({"id":id,"add_spaces":["Project"]}))
            .unwrap();
    }
    let visible = save("like");
    let tags: Vec<_> = (0..36)
        .map(|i| format!("{i:02}{}", "é".repeat(120)))
        .collect();
    for id in [&anchor["id"], &visible["id"]] {
        store
            .call(
                "agent_update",
                &json!({"id":id,"tags":tags,
            "user_note":"猫".repeat(1050),"description":"界".repeat(540)}),
            )
            .unwrap();
    }
    let trashed = save("like");
    store
        .call("update", &json!({"id":trashed["id"],"trashed":true}))
        .unwrap();
    let missing_file = save("like");
    fs::remove_file(missing_file["file"].as_str().unwrap()).unwrap();
    let unsafe_name = save("like");
    let basename = Path::new(anchor["file"].as_str().unwrap())
        .file_name()
        .unwrap()
        .to_str()
        .unwrap();
    let db = rusqlite::Connection::open(vault.join("scrollable.sqlite3")).unwrap();
    db.execute(
        "UPDATE captures SET file = ? WHERE id = ?",
        rusqlite::params![format!("./{basename}"), unsafe_name["id"].as_str().unwrap()],
    )
    .unwrap();
    let mut absent_references = vec![trashed["id"].clone(), missing_file["id"].clone()];
    #[cfg(unix)]
    {
        let symlink = save("like");
        let path = symlink["file"].as_str().unwrap();
        fs::remove_file(path).unwrap();
        std::os::unix::fs::symlink(&source, path).unwrap();
        absent_references.push(symlink["id"].clone());
    }
    store
        .call(
            "save",
            &json!({"title":"Landscape note","body":"Not an image","preference":"like"}),
        )
        .unwrap();
    let ids = |rows: &Value| {
        rows.as_array()
            .unwrap()
            .iter()
            .map(|row| row["id"].clone())
            .collect::<Vec<_>>()
    };
    let unavailable = store
        .call(
            "image_similarity_inputs",
            &json!({
                "anchor":unsafe_name["id"],"reference_ids":absent_references,"related_ids":[]
            }),
        )
        .unwrap();
    assert_eq!(unavailable, json!({"anchors":[],"candidates":[]}));

    let mut references: Vec<_> = (0..4997).map(|i| json!(format!("missing-{i}"))).collect();
    references.extend([
        json!("x') OR 1=1 --"),
        other_reference["id"].clone(),
        reference["id"].clone(),
    ]);
    let mut args = json!({"anchor":anchor["id"],"reference_ids":references,
        "quick_search_rank_query":"Landscape","preference":"like"});
    let original = store.call("image_similarity_inputs", &args).unwrap();
    let ordered_refs = vec![
        anchor["id"].clone(),
        other_reference["id"].clone(),
        reference["id"].clone(),
    ];
    assert_eq!(ids(&original["anchors"]), ordered_refs);
    assert_eq!(
        ids(&original["candidates"]),
        [hidden, vec![visible["id"].clone()]].concat()
    );
    assert_eq!(original["anchors"][0]["name"], basename);
    assert_eq!(original["anchors"][0]["preference"], "dislike");
    assert_eq!(original["anchors"][0]["note"], "猫".repeat(1024));
    assert_eq!(original["anchors"][0]["description"], "界".repeat(512));
    let bounded_tags = json!(tags
        .iter()
        .take(32)
        .map(|tag| tag.chars().take(100).collect::<String>())
        .collect::<Vec<_>>());
    assert_eq!(original["anchors"][0]["tags"], bounded_tags);
    assert_eq!(original["candidates"][5]["tags"], bounded_tags);
    assert_eq!(original["candidates"][5]["note"], "猫".repeat(1024));
    assert_eq!(original["candidates"][5]["description"], "界".repeat(512));

    let space_id = store.resolve_space_selector("Project", false).unwrap();
    for space in ["project", space_id.as_str()] {
        args["exclude_space"] = json!(space);
        let filtered = store.call("image_similarity_inputs", &args).unwrap();
        assert_eq!(ids(&filtered["anchors"]), ordered_refs);
        assert_eq!(ids(&filtered["candidates"]), vec![visible["id"].clone()]);
    }
    args["scope"] = json!("trash");
    let trash = store.call("image_similarity_inputs", &args).unwrap();
    assert_eq!(ids(&trash["anchors"]), ordered_refs);
    assert_eq!(trash["candidates"], json!([]));

    for extra in [
        json!({"scope":"bogus"}),
        json!({"preference":"bogus"}),
        json!({"exclude_space":1}),
        json!({"exclude_space":"Missing Space"}),
        json!({"reference_ids":"id"}),
        json!({"reference_ids":[1]}),
        json!({"reference_ids":[" "]}),
        json!({"reference_ids":["bad\u{0000}id"]}),
        json!({"anchor":null}),
        json!({"anchor":" "}),
    ] {
        let mut args = json!({"anchor":anchor["id"]});
        args.as_object_mut()
            .unwrap()
            .extend(extra.as_object().unwrap().clone());
        assert!(
            store.call("image_similarity_inputs", &args).is_err(),
            "{args}"
        );
    }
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
        .map(|item| {
            let mut row = json!({"id":item.id,"name":item.name,"distance":0.5});
            if item.id == kept {
                row["signals"] = json!({"palette":1.0,"composition":0.4,"texture":0.0,
                    "context":-0.2,"preference":0.1,"note":"private helper data"});
            } else if item.id == moved {
                row["signals"] = json!({"palette":1.0001,"composition":0.4,"texture":0.0});
            }
            row
        })
        .collect();
    let reference = save("Reference");
    let second = save("Second reference");
    for id in [&anchor, &reference, &kept] {
        store
            .call(
                "agent_update",
                &json!({"id":id,"user_note":"private note",
            "description":"private description","tags":["private tag"]}),
            )
            .unwrap();
    }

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
cat > "$dir/rank-input.jsonl"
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
            "--reference",
            &second,
            "--reference",
            &reference,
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
    assert_eq!(response["data"]["model"], "apple-vision-r2");
    assert_eq!(
        items[0]["signals"],
        json!({"palette":1.0,"composition":0.4,"texture":0.0,
        "context":-0.2,"preference":0.1})
    );
    assert!(items[1].get("signals").is_none());
    let response_text = response.to_string();
    for private in [
        "private note",
        "private description",
        "private tag",
        "private helper data",
        vault.to_str().unwrap(),
    ] {
        assert!(!response_text.contains(private), "{response}");
    }
    let input = fs::read_to_string(helpers.join("rank-input.jsonl")).unwrap();
    let mut lines = input
        .lines()
        .map(|line| serde_json::from_str::<Value>(line).unwrap());
    let header = lines.next().unwrap();
    assert_eq!(header["mode"], "visual");
    assert_eq!(header["limit"], 3);
    assert_eq!(
        header["vault"],
        vault.canonicalize().unwrap().to_str().unwrap()
    );
    assert_eq!(header["anchor"]["id"], anchor);
    assert_eq!(header["anchor"]["note"], "private note");
    assert_eq!(header["references"][0]["id"], second);
    assert_eq!(header["references"][1]["id"], reference);
    assert_eq!(
        header["references"][1]["description"],
        "private description"
    );
    let lines: Vec<_> = lines.collect();
    assert_eq!(
        lines
            .iter()
            .map(|row| row["id"].as_str().unwrap())
            .collect::<Vec<_>>(),
        vec![replaced.as_str(), kept.as_str(), moved.as_str()]
    );
    assert_eq!(lines[1]["tags"], json!(["private tag"]));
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
            "name":"scrollable_find_similar_images","arguments":{"id":anchor,"space":"Project",
                "reference_ids":[reference,second],"mode":"composition"}
        }),
    );
    assert_ne!(scoped["result"]["isError"], true, "{scoped}");
    let items = scoped["result"]["structuredContent"]["data"]["items"]
        .as_array()
        .unwrap();
    assert_eq!(items.len(), 1, "{scoped}");
    assert_eq!(items[0]["id"], kept);
    assert!(items[0].get("signals").is_none());
    assert_eq!(
        scoped["result"]["structuredContent"]["data"]["model"],
        "scrollable-composition-v1"
    );

    fs::write(
        helpers.join("replace.json"),
        json!({"op":"update","args":{"id":reference,"file":replacement}}).to_string() + "\n",
    )
    .unwrap();
    let stale_reference = mcp(
        &binary,
        vault.to_str().unwrap(),
        "tools/call",
        json!({
            "name":"scrollable_find_similar_images","arguments":{"id":anchor,"reference_ids":[reference,second]}
        }),
    );
    assert_eq!(
        stale_reference["result"]["isError"], true,
        "{stale_reference}"
    );
    assert_eq!(
        stale_reference["result"]["structuredContent"]["error"]["code"],
        "conflict"
    );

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
    let schema = &tool["inputSchema"]["properties"]["reference_ids"];
    assert_eq!(schema["maxItems"], 19);
    assert_eq!(schema["uniqueItems"], true);
    for name in [
        "id",
        "space",
        "exclude_space",
        "preference",
        "limit",
        "mode",
        "reference_ids",
    ] {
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
        (json!({"id":id,"exclude_space":" "}), "invalid_input"),
        (json!({"id":id,"exclude_space":123}), "invalid_input"),
        (
            json!({"id":id,"exclude_space":"Unknown project"}),
            "not_found",
        ),
        (json!({"id":id,"limit":0}), "invalid_input"),
        (json!({"id":id,"limit":21}), "invalid_input"),
        (json!({"id":id,"mode":"unrecognized"}), "invalid_input"),
        (json!({"id":id,"reference_ids":"id"}), "invalid_input"),
        (json!({"id":id,"reference_ids":[id]}), "invalid_input"),
        (
            json!({"id":id,"reference_ids":["repeat","repeat"]}),
            "invalid_input",
        ),
        (
            json!({"id":id,"reference_ids":["bad\nref"]}),
            "invalid_input",
        ),
        (
            json!({"id":id,"reference_ids":(0..20).map(|i| i.to_string()).collect::<Vec<_>>()}),
            "invalid_input",
        ),
        (json!({"id":id,"reference_ids":["missing"]}), "not_found"),
        (json!({"id":id,"reference_ids":[trash_id]}), "not_found"),
        (json!({"id":id,"reference_ids":[note_id]}), "invalid_input"),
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
            vec!["capture", "similar", id, "--vault", vault, "--reference"],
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
                "--reference",
                id,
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
                "--reference",
                "unknown",
                "--reference",
                "unknown",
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
                "--reference",
                "missing",
            ],
            3,
            "not_found",
        ),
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
