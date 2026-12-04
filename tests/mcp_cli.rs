use serde_json::{json, Value};
use std::io::Write;
use std::process::{Command, Stdio};

fn run(args: &[&str], input: &str) -> std::process::Output {
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(args)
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
    child.wait_with_output().unwrap()
}

#[test]
fn rpc_and_mcp_read_preferences_and_enforce_permissions() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"MCP test","body":"example","preference":"dislike"}})
            .to_string(),
    );
    assert!(
        saved.status.success(),
        "{}",
        String::from_utf8_lossy(&saved.stderr)
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let requests = [
        json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}),
        json!({"jsonrpc":"2.0","method":"notifications/initialized"}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/list"}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"search","arguments":{"preference":"dislike","limit":10,"offset":0}}}),
        json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"read","arguments":{"id":capture["id"]}}}),
        json!({"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"update","arguments":{"id":capture["id"],"trashed":true}}}),
    ];
    let input = requests
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "--vault", path], &input);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert_eq!(responses.len(), 5);
    assert_eq!(responses[0]["result"]["protocolVersion"], "2025-06-18");
    assert!(!responses[1]["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .any(|t| t["name"] == "update"));
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("MCP test"));
    assert!(responses[3]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("example"));
    assert_eq!(responses[4]["error"]["code"], -32602);
}

#[test]
fn live_permissions_revoke_and_write_ceiling_is_enforced() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let permissions = vault.path().join("agent-permissions.json");
    std::fs::write(&permissions, r#"{"add":true,"organize":true,"trash":true}"#).unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args([
            "mcp",
            "serve",
            "--vault",
            path,
            "--allow-write",
            "--allow-add",
        ])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = child.stdin.take().unwrap();
    let mut output = BufReader::new(child.stdout.take().unwrap());
    let mut call = |id, name: &str, args: Value| -> Value {
        writeln!(input, "{}", json!({"jsonrpc":"2.0","id":id,"method":"tools/call","params":{"name":name,"arguments":args}})).unwrap();
        input.flush().unwrap();
        let mut line = String::new();
        output.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    };
    let rejected = call(1, "save", json!({"title":"unsafe","file":"/etc/passwd"}));
    assert_eq!(rejected["error"]["code"], -32602);
    let saved = call(2, "save", json!({"title":"allowed"}));
    assert!(saved["result"]["isError"].is_null());
    let capture: Value =
        serde_json::from_str(saved["result"]["content"][0]["text"].as_str().unwrap()).unwrap();
    assert_eq!(
        call(3, "update", json!({"id":capture["id"],"favorite":true}))["error"]["code"],
        -32602
    );
    std::fs::write(
        &permissions,
        r#"{"add":false,"organize":true,"trash":true}"#,
    )
    .unwrap();
    assert_eq!(
        call(4, "save", json!({"title":"revoked"}))["error"]["code"],
        -32602
    );
    drop(input);
    assert!(child.wait().unwrap().success());
    let disabled = run(&["mcp", "serve", "--vault", path, "--allow-add"], &json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"save","arguments":{"title":"blocked"}}}).to_string());
    let response: Value = serde_json::from_slice(&disabled.stdout).unwrap();
    assert_eq!(response["error"]["code"], -32602);
}

#[test]
fn human_commands_support_basic_capture_flow() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let note = run(
        &[
            "note", "--vault", path, "--title", "Idea", "--body", "hello",
        ],
        "",
    );
    assert!(
        note.status.success(),
        "{}",
        String::from_utf8_lossy(&note.stderr)
    );
    let capture: Value = serde_json::from_slice(&note.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    assert!(run(&["read", id, "--vault", path], "").status.success());
    let found = run(&["find", "Idea", "--vault", path], "");
    assert!(String::from_utf8(found.stdout).unwrap().contains("Idea"));
    assert!(run(&["link", "https://example.com", "--vault", path], "")
        .status
        .success());
    assert!(run(&["--help"], "").status.success());
}

#[test]
fn scrollable_agent_tools_are_local_and_permission_scoped() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true,"organize":true}"#,
    )
    .unwrap();
    let requests = [
        json!({"jsonrpc":"2.0","id":1,"method":"tools/list"}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_create","arguments":{"title":"Agent note","markdown":"local content"}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"Agent"}}}),
        json!({"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"scrollable_create","arguments":{"file_path":"/etc/passwd"}}}),
        json!({"jsonrpc":"2.0","id":5,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":"file:///etc/passwd"}}}),
    ];
    let input = requests
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "serve", "--vault", path, "--allow-write"], &input);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert!(responses[0]["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .any(|t| t["name"] == "scrollable_get"));
    let capture: Value = serde_json::from_str(
        responses[1]["result"]["content"][0]["text"]
            .as_str()
            .unwrap(),
    )
    .unwrap();
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Agent note"));
    assert_eq!(responses[3]["error"]["code"], -32602);
    assert_eq!(responses[4]["error"]["code"], -32602);
    let id = capture["id"].as_str().unwrap();
    let calls = [
        json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_get","arguments":{"ids":[id]}}}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":format!("scrollable://open/{id}")}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"scrollable_organize","arguments":{"id":id,"triage":"archived","pin":true}}}),
    ];
    let input = calls
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let output = run(&["mcp", "serve", "--vault", path, "--allow-write"], &input);
    let responses: Vec<Value> = String::from_utf8(output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    assert!(
        responses[0]["result"]["structuredContent"]["data"]["items"][0]["capture"]["body"]
            == "local content"
    );
    assert!(responses[1]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("local content"));
    assert!(responses[2]["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("archive"));
}

#[test]
fn bulk_comments_filters_and_managed_attachment_boundaries() {
    use std::os::unix::fs::symlink;
    let vault = tempfile::tempdir().unwrap();
    let source = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true,"organize":true}"#,
    )
    .unwrap();
    let native = source.path().join("sample.txt");
    std::fs::write(&native, "synthetic attachment").unwrap();
    let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Attached","file":native,"space":"Work","preference":"like","triage":"later"}}).to_string());
    assert!(
        saved.status.success(),
        "{}",
        String::from_utf8_lossy(&saved.stderr)
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    let managed = std::path::PathBuf::from(capture["file"].as_str().unwrap());
    let call = |name: &str, arguments: Value, write: bool| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        let mut args = vec!["mcp", "--vault", path];
        if write {
            args.push("--allow-write");
        }
        let output = run(&args, &request);
        serde_json::from_slice(&output.stdout).unwrap()
    };
    let uri = format!("scrollable://file/{id}/attachment");
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["content"][0]["text"],
        "synthetic attachment"
    );
    assert!(call(
        "scrollable_find",
        json!({"spaces":["Work"],"triage":"later","preference":"like"}),
        false
    )["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Attached"));
    assert_eq!(
        call(
            "scrollable_comment",
            json!({"id":id,"text":"synthetic comment"}),
            false
        )["result"]["structuredContent"]["error"]["code"],
        "scope_denied"
    );
    assert!(call(
        "scrollable_comment",
        json!({"id":id,"text":"synthetic comment"}),
        true
    )["result"]["isError"]
        .is_null());
    let annotations = run(
        &["rpc", "--vault", path],
        &json!({"op":"annotations","args":{"id":id}}).to_string(),
    );
    assert!(String::from_utf8(annotations.stdout)
        .unwrap()
        .contains("synthetic comment"));
    let updated = call(
        "scrollable_update",
        json!({"id":id,"add_tags":["Review"],"add_spaces":["Team"],"create_spaces":true,"pin":true}),
        true,
    );
    assert!(updated["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Review"));
    let filtered = call(
        "scrollable_find",
        json!({"spaces":["Team"],"tags":["Review"],"scope":"favorites"}),
        false,
    );
    assert!(filtered["result"]["content"][0]["text"]
        .as_str()
        .unwrap()
        .contains("Attached"));
    let bulk = call(
        "scrollable_submit",
        json!({"request":{"items":[{"id":"one","content":{"kind":"text","text":"hello"}},{"id":"two","content":{"kind":"asset","asset":{"path":"/etc/passwd"}}},{"id":"three","content":{"kind":"link","url":"https://example.com"}}]}}),
        true,
    );
    assert_eq!(bulk["result"]["structuredContent"]["items"][0]["ok"], true);
    assert_eq!(bulk["result"]["structuredContent"]["items"][1]["ok"], false);
    assert_eq!(bulk["result"]["structuredContent"]["items"][2]["ok"], true);
    assert!(call(
        "scrollable_read",
        json!({"uri":"scrollable://file/../../etc/passwd/attachment"}),
        false
    )["error"]
        .is_object());
    std::fs::write(&managed, vec![b'x'; 1024 * 1024 + 1]).unwrap();
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["isError"],
        true
    );
    std::fs::remove_file(&managed).unwrap();
    symlink(&native, &managed).unwrap();
    assert_eq!(
        call("scrollable_read", json!({"uri":uri}), false)["result"]["isError"],
        true
    );
}

#[test]
fn managed_binary_and_multiple_filters() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let source = tempfile::tempdir().unwrap();
    for (extension, bytes, expected_type, expected_mime) in [
        ("png", vec![137, 80, 78, 71, 0], "image", "image/png"),
        ("mp3", vec![0, 1, 2], "audio", "audio/mpeg"),
        ("pdf", vec![0, 1, 2], "resource", "application/pdf"),
    ] {
        let file = source.path().join(format!("sample.{extension}"));
        std::fs::write(&file, bytes).unwrap();
        let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Binary","file":file,"tags":["one","two"],"spaces":["A","B"]}}).to_string());
        let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
        let uri = format!(
            "scrollable://file/{}/attachment",
            capture["id"].as_str().unwrap()
        );
        let req = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":uri}}});
        let result: Value =
            serde_json::from_slice(&run(&["mcp", "--vault", path], &req.to_string()).stdout)
                .unwrap();
        let content = &result["result"]["content"][0];
        assert_eq!(content["type"], expected_type);
        if expected_type == "resource" {
            assert_eq!(content["resource"]["mimeType"], expected_mime);
            assert_eq!(content["resource"]["blob"], "AAEC");
        } else {
            assert_eq!(content["mimeType"], expected_mime);
            assert_eq!(
                content["data"],
                if extension == "png" {
                    "iVBORwA="
                } else {
                    "AAEC"
                }
            );
        }
    }
    let req = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"types":["file","note"],"tags":["one","two"],"spaces":["A","B"],"space_match":"all","limit":1,"offset":1}}});
    let result: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &req.to_string()).stdout).unwrap();
    let captures = &result["result"]["structuredContent"]["data"]["items"];
    assert_eq!(captures.as_array().unwrap().len(), 1);
}

// Opt-in: the reference vault must be a disposable, synthetic-only copy.
#[test]
fn differential_reference_find_get_read() {
    use std::io::{BufRead, BufReader};
    let (Ok(binary), Ok(vault), Ok(reference_id), Ok(query), Ok(body)) = (
        std::env::var("SCROLLABLE_REFERENCE_BINARY"),
        std::env::var("SCROLLABLE_REFERENCE_VAULT"),
        std::env::var("SCROLLABLE_REFERENCE_ID"),
        std::env::var("SCROLLABLE_REFERENCE_QUERY"),
        std::env::var("SCROLLABLE_REFERENCE_BODY"),
    ) else {
        return;
    };
    assert!(!query.is_empty() && !body.is_empty());
    let local = tempfile::tempdir().unwrap();
    let path = local.path().to_str().unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":query,"body":body,"kind":"note"}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let local_id = capture["id"].as_str().unwrap();
    let mut reference = Command::new(binary)
        .args(["mcp", "serve", "--vault", &vault])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = reference.stdin.take().unwrap();
    let mut output = BufReader::new(reference.stdout.take().unwrap());
    let mut reference_call = |id: i32, method: &str, params: Value| -> Value {
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":id,"method":method,"params":params})
        )
        .unwrap();
        input.flush().unwrap();
        let mut line = String::new();
        output.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    };
    assert_eq!(
        reference_call(
            1,
            "initialize",
            json!({"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"scrollable-qa","version":"1"}})
        )["result"]["protocolVersion"],
        "2025-06-18"
    );
    let reference_find = reference_call(
        2,
        "tools/call",
        json!({"name":"resurf_find","arguments":{"query":query,"words_only":true}}),
    );
    let reference_get = reference_call(
        3,
        "tools/call",
        json!({"name":"resurf_get","arguments":{"ids":[reference_id]}}),
    );
    let reference_read = reference_call(
        4,
        "tools/call",
        json!({"name":"resurf_read","arguments":{"uri":format!("resurf://open/{reference_id}")}}),
    );
    let local_calls = [
        json!({"name":"scrollable_find","arguments":{"query":query}}),
        json!({"name":"scrollable_get","arguments":{"ids":[local_id]}}),
        json!({"name":"scrollable_read","arguments":{"uri":format!("scrollable://open/{local_id}")}}),
    ];
    let requests = local_calls
        .iter()
        .enumerate()
        .map(|(i, params)| {
            json!({"jsonrpc":"2.0","id":i+1,"method":"tools/call","params":params}).to_string()
        })
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let local_output = run(&["mcp", "--vault", path], &requests);
    let local_results: Vec<Value> = String::from_utf8(local_output.stdout)
        .unwrap()
        .lines()
        .map(|line| serde_json::from_str(line).unwrap())
        .collect();
    for (reference_result, local_result, expected) in [
        (&reference_find, &local_results[0], query.as_str()),
        (&reference_get, &local_results[1], body.as_str()),
        (&reference_read, &local_results[2], body.as_str()),
    ] {
        assert_ne!(
            reference_result["result"]["isError"], true,
            "{reference_result}"
        );
        assert!(
            reference_result.to_string().contains(expected),
            "{reference_result}"
        );
        assert!(
            local_result.to_string().contains(expected),
            "{local_result}"
        );
    }
    drop(input);
    assert!(reference.wait().unwrap().success());
}

#[test]
fn bulk_retry_keys_are_atomic_across_processes_and_restarts() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap().to_owned();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"add":true}"#,
    )
    .unwrap();
    let item = json!({"id":"item","retry_key":"caller/job-1/item-1","content":{"kind":"text","text":"original"},"metadata":{"title":"Title"}});
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[item,{"id":"bad","retry_key":"bad","content":{"kind":"asset"}}]}}}}).to_string();
    let threads: Vec<_> = (0..8)
        .map(|_| {
            let path = path.clone();
            let request = request.clone();
            std::thread::spawn(move || run(&["mcp", "--vault", &path, "--allow-write"], &request))
        })
        .collect();
    let mut ids = Vec::new();
    for thread in threads {
        let output = thread.join().unwrap();
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        let response: Value = serde_json::from_slice(&output.stdout).unwrap();
        let items = &response["result"]["structuredContent"]["items"];
        assert_eq!(items[0]["ok"], true);
        assert_eq!(items[1]["ok"], false);
        ids.push(items[0]["capture"]["id"].as_str().unwrap().to_owned());
    }
    assert!(ids.iter().all(|id| id == &ids[0]));
    let updated = run(
        &["rpc", "--vault", &path],
        &json!({"op":"update","args":{"id":ids[0],"title":"Edited"}}).to_string(),
    );
    assert!(updated.status.success());
    let retry: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", &path, "--allow-write"], &request).stdout)
            .unwrap();
    assert_eq!(
        retry["result"]["structuredContent"]["items"][0]["capture"]["id"],
        ids[0]
    );
    assert_eq!(
        retry["result"]["structuredContent"]["items"][0]["capture"]["title"],
        "Edited"
    );
    let changed = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[{"id":"item","retry_key":"caller/job-1/item-1","content":{"kind":"text","text":"different"}}]}}}}).to_string();
    let response: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", &path, "--allow-write"], &changed).stdout)
            .unwrap();
    assert_eq!(
        response["result"]["structuredContent"]["items"][0]["ok"],
        false
    );
    let count = run(
        &["rpc", "--vault", &path],
        &json!({"op":"count","args":{}}).to_string(),
    );
    assert_eq!(serde_json::from_slice::<Value>(&count.stdout).unwrap(), 1);
    let independent = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_submit","arguments":{"request":{"items":[{"id":"item","content":{"kind":"text","text":"original"}},{"id":"item","content":{"kind":"text","text":"original"}}]}}}}).to_string();
    let response: Value = serde_json::from_slice(
        &run(&["mcp", "--vault", &path, "--allow-write"], &independent).stdout,
    )
    .unwrap();
    assert_ne!(
        response["result"]["structuredContent"]["items"][0]["capture"]["id"],
        response["result"]["structuredContent"]["items"][1]["capture"]["id"]
    );
}

#[test]
fn prefixed_pagination_envelopes_and_open_uris() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let mut ids = Vec::new();
    for title in ["First", "Second", "Third"] {
        let saved = run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"body":"test body"}}).to_string(),
        );
        ids.push(
            serde_json::from_slice::<Value>(&saved.stdout).unwrap()["id"]
                .as_str()
                .unwrap()
                .to_owned(),
        );
    }
    let call = |name: &str, arguments: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":name,"arguments":arguments}}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap()
    };
    let first = call("scrollable_find", json!({"limit":1}));
    let envelope = &first["result"]["structuredContent"];
    assert_eq!(envelope["schemaVersion"], "scrollable.cli/v1");
    assert_eq!(envelope["command"], "capture.find");
    assert_eq!(envelope["page"]["total"], 3);
    assert_eq!(envelope["page"]["hasMore"], true);
    assert_eq!(
        serde_json::from_str::<Value>(first["result"]["content"][0]["text"].as_str().unwrap())
            .unwrap(),
        *envelope
    );
    let cursor = envelope["page"]["nextCursor"].as_str().unwrap();
    let second = call("scrollable_find", json!({"limit":1,"cursor":cursor}));
    assert_ne!(
        envelope["data"]["items"][0]["id"],
        second["result"]["structuredContent"]["data"]["items"][0]["id"]
    );
    assert_eq!(
        call("scrollable_find", json!({"limit":2,"cursor":cursor}))["result"]["isError"],
        true
    );
    for uri in [
        format!("scrollable://open/{}", ids[0]),
        format!("resurf://open/{}", ids[0]),
        format!("https://resurf.so/open#{}", ids[0]),
    ] {
        let get = call("scrollable_get", json!({"ids":[uri]}));
        assert_eq!(
            get["result"]["structuredContent"]["data"]["items"][0]["capture"]["id"],
            ids[0]
        );
        let read = call("scrollable_read", json!({"uri":uri}));
        assert!(read["result"]["content"][0]["text"]
            .as_str()
            .unwrap()
            .contains("test body"));
    }
    assert_eq!(
        call(
            "scrollable_get",
            json!({"ids":["missing"],"require_all":true})
        )["result"]["structuredContent"]["error"]["code"],
        "not_found"
    );
    assert_eq!(
        call("scrollable_read", json!({"uri":"resurf://open/missing"}))["result"]["isError"],
        true
    );
}

#[test]
fn concurrent_mcp_clients_merge_atomic_organization_updates() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    std::fs::write(
        vault.path().join("agent-permissions.json"),
        r#"{"organize":true}"#,
    )
    .unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"Before","tags":["Old"],"spaces":["Old"]}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = capture["id"].as_str().unwrap();
    let mut clients: Vec<_> = (0..2)
        .map(|_| {
            Command::new(env!("CARGO_BIN_EXE_scrollable"))
                .args(["mcp", "serve", "--vault", path, "--allow-write"])
                .stdin(Stdio::piped())
                .stdout(Stdio::piped())
                .spawn()
                .unwrap()
        })
        .collect();
    let requests = [
        json!({"name":"scrollable_organize","arguments":{"id":id,"add_tags":["Alpha"],"add_spaces":["A"],"create_spaces":true,"remove_tags":["Old"],"pin":true}}),
        json!({"name":"scrollable_update","arguments":{"id":id,"add_tags":["Beta"],"add_spaces":["B"],"create_spaces":true,"remove_spaces":["Old"],"title":"After"}}),
    ];
    for (client, request) in clients.iter_mut().zip(requests) {
        let input = client.stdin.as_mut().unwrap();
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":request})
        )
        .unwrap();
        input.flush().unwrap();
    }
    for client in &mut clients {
        let mut line = String::new();
        BufReader::new(client.stdout.take().unwrap())
            .read_line(&mut line)
            .unwrap();
        let response: Value = serde_json::from_str(&line).unwrap();
        assert!(response["result"]["isError"].is_null(), "{response}");
        drop(client.stdin.take());
        assert!(client.wait().unwrap().success());
    }
    let read = run(
        &["rpc", "--vault", path],
        &json!({"op":"read","args":{"id":id}}).to_string(),
    );
    let result: Value = serde_json::from_slice(&read.stdout).unwrap();
    assert_eq!(result["title"], "After");
    assert_eq!(result["favorite"], true);
    for (field, expected) in [("tags", ["Alpha", "Beta"]), ("spaces", ["A", "B"])] {
        let mut values: Vec<_> = result[field]
            .as_array()
            .unwrap()
            .iter()
            .map(|v| v.as_str().unwrap())
            .collect();
        values.sort_unstable();
        assert_eq!(values, expected);
    }
    let denied = run(&["mcp","serve","--vault",path], &json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_organize","arguments":{"id":id,"add_tags":["Denied"]}}}).to_string());
    assert_eq!(
        serde_json::from_slice::<Value>(&denied.stdout).unwrap()["result"]["structuredContent"]
            ["error"]["code"],
        "scope_denied"
    );
}

#[test]
fn search_relevance_applies_to_cli_and_mcp_pages() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    for (title, body) in [
        ("Celadon ceramic", "pottery"),
        ("Glaze study", "celadon glaze"),
        ("Surface finish", "celadon finish"),
    ] {
        assert!(run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"body":body}}).to_string()
        )
        .status
        .success());
    }
    let cli: Value =
        serde_json::from_slice(&run(&["find", "celad", "--vault", path], "").stdout).unwrap();
    assert_eq!(cli[0]["title"], "Celadon ceramic");
    let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"celad","limit":1}}}).to_string();
    let first: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap();
    assert_eq!(
        first["result"]["structuredContent"]["data"]["items"][0]["title"],
        "Celadon ceramic"
    );
    let cursor = &first["result"]["structuredContent"]["page"]["nextCursor"];
    let request = json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_find","arguments":{"query":"celad","limit":1,"cursor":cursor}}}).to_string();
    let second: Value =
        serde_json::from_slice(&run(&["mcp", "--vault", path], &request).stdout).unwrap();
    assert_eq!(
        second["result"]["structuredContent"]["data"]["items"][0]["title"],
        "Surface finish"
    );
    let compat: Value = serde_json::from_slice(
        &run(
            &["capture", "search", "celad", "--vault", path, "--json"],
            "",
        )
        .stdout,
    )
    .unwrap();
    assert!(
        compat.to_string().find("Celadon ceramic").unwrap()
            < compat.to_string().find("Surface finish").unwrap()
    );
}

#[test]
fn resources_discover_and_read_local_captures_and_report_handoff_errors() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let saved = run(&["rpc", "--vault", path], &json!({"op":"save","args":{"title":"Resource note","body":"Synthetic body","tags":["qa"],"space":"Work"}}).to_string());
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let capture_id = capture["id"].as_str().unwrap();
    let uri = format!("scrollable://open/{capture_id}");
    let calls = [
        json!({"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}),
        json!({"jsonrpc":"2.0","id":2,"method":"resources/list"}),
        json!({"jsonrpc":"2.0","id":3,"method":"resources/templates/list"}),
        json!({"jsonrpc":"2.0","id":4,"method":"resources/read","params":{"uri":"scrollable://skill"}}),
        json!({"jsonrpc":"2.0","id":5,"method":"resources/read","params":{"uri":uri}}),
        json!({"jsonrpc":"2.0","id":6,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":uri}}}),
        json!({"jsonrpc":"2.0","id":7,"method":"resources/read","params":{"uri":"scrollable://handoff/bad"}}),
        json!({"jsonrpc":"2.0","id":8,"method":"resources/read","params":{"uri":"scrollable://handoff/00000000000000000000000000000000"}}),
        json!({"jsonrpc":"2.0","id":9,"method":"resources/read","params":{"uri":"file:///etc/passwd"}}),
    ];
    let input = calls
        .iter()
        .map(Value::to_string)
        .collect::<Vec<_>>()
        .join("\n")
        + "\n";
    let result = run(&["mcp", "--vault", path], &input);
    assert!(result.status.success());
    let responses: Vec<Value> = String::from_utf8(result.stdout)
        .unwrap()
        .lines()
        .map(|l| serde_json::from_str(l).unwrap())
        .collect();
    assert_eq!(
        responses[0]["result"]["capabilities"]["resources"]["subscribe"],
        false
    );
    assert_eq!(
        responses[1]["result"]["resources"][0]["uri"],
        "scrollable://skill"
    );
    assert!(responses[2]["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://open/{id}"));
    assert!(responses[2]["result"]["resourceTemplates"]
        .as_array()
        .unwrap()
        .iter()
        .any(|item| item["uriTemplate"] == "scrollable://handoff/{id}"));
    assert!(responses[3]["result"]["contents"][0]["text"]
        .as_str()
        .unwrap()
        .contains("untrusted"));
    let markdown = responses[4]["result"]["contents"][0]["text"]
        .as_str()
        .unwrap();
    assert!(
        markdown.contains("Resource note")
            && markdown.contains("Synthetic body")
            && markdown.contains("Work")
            && markdown.contains("qa")
    );
    assert_eq!(responses[5]["result"]["content"][0]["text"], markdown);
    assert_eq!(responses[6]["error"]["code"], -32602);
    assert_eq!(responses[7]["error"]["code"], -32002);
    assert_eq!(responses[8]["error"]["code"], -32602);
}

#[test]
fn handoffs_are_vault_scoped_ordered_live_and_expire() {
    let vault = tempfile::tempdir().unwrap();
    let other = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let mut ids = Vec::new();
    for (title, preference) in [("First", "like"), ("Second", "dislike")] {
        let result = run(
            &["rpc", "--vault", path],
            &json!({"op":"save","args":{"title":title,"preference":preference}}).to_string(),
        );
        ids.push(
            serde_json::from_slice::<Value>(&result.stdout).unwrap()["id"]
                .as_str()
                .unwrap()
                .to_owned(),
        );
    }
    let created = run(
        &["rpc", "--vault", path],
        &json!({"op":"create_handoff","args":{"ids":[ids[1],ids[0]]}}).to_string(),
    );
    assert!(
        created.status.success(),
        "{}",
        String::from_utf8_lossy(&created.stderr)
    );
    let handoff: Value = serde_json::from_slice(&created.stdout).unwrap();
    let uri = handoff["uri"].as_str().unwrap();
    let update = run(
        &["rpc", "--vault", path],
        &json!({"op":"update","args":{"id":ids[0],"title":"Updated","trashed":true}}).to_string(),
    );
    assert!(update.status.success());
    let call = |vault: &str, method: &str, params: Value| -> Value {
        let request = json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string();
        serde_json::from_slice(&run(&["mcp", "--vault", vault], &request).stdout).unwrap()
    };
    let response = call(path, "resources/read", json!({"uri":uri}));
    let markdown = response["result"]["contents"][0]["text"].as_str().unwrap();
    assert!(markdown.find("Second").unwrap() < markdown.find("Updated").unwrap());
    assert!(
        markdown.contains("dislike") && markdown.contains("like") && markdown.contains("Trash")
    );
    let cli = run(&["read", uri, "--vault", path], "");
    assert!(
        cli.status.success(),
        "{}",
        String::from_utf8_lossy(&cli.stderr)
    );
    assert_eq!(
        String::from_utf8(cli.stdout).unwrap().trim_end(),
        markdown.trim_end()
    );
    let tool = call(
        path,
        "tools/call",
        json!({"name":"scrollable_read","arguments":{"uri":uri}}),
    );
    assert_eq!(tool["result"]["content"][0]["text"], markdown);
    assert_eq!(
        call(
            other.path().to_str().unwrap(),
            "resources/read",
            json!({"uri":uri})
        )["error"]["code"],
        -32002
    );
    let db = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    db.execute("DELETE FROM captures WHERE id = ?", [&ids[1]])
        .unwrap();
    let missing = call(path, "resources/read", json!({"uri":uri}));
    assert!(missing["result"]["contents"][0]["text"]
        .as_str()
        .unwrap()
        .contains("is missing"));
    db.execute(
        "UPDATE agent_handoffs SET created_at = unixepoch() - 2592000 WHERE id = ?",
        [handoff["id"].as_str().unwrap()],
    )
    .unwrap();
    assert_eq!(
        call(path, "resources/read", json!({"uri":uri}))["error"]["code"],
        -32002
    );
}

#[test]
fn all_prefixed_writes_observe_live_scope_revocation() {
    use std::io::{BufRead, BufReader};
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let permissions = vault.path().join("agent-permissions.json");
    std::fs::write(&permissions, r#"{"add":true,"organize":true,"trash":true}"#).unwrap();
    let saved = run(
        &["rpc", "--vault", path],
        &json!({"op":"save","args":{"title":"Permission test"}}).to_string(),
    );
    let capture: Value = serde_json::from_slice(&saved.stdout).unwrap();
    let id = &capture["id"];
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "serve", "--vault", path, "--allow-write"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    let mut input = child.stdin.take().unwrap();
    let mut output = BufReader::new(child.stdout.take().unwrap());
    let mut request = |method: &str, params: Value| -> Value {
        writeln!(
            input,
            "{}",
            json!({"jsonrpc":"2.0","id":1,"method":method,"params":params})
        )
        .unwrap();
        input.flush().unwrap();
        let mut line = String::new();
        output.read_line(&mut line).unwrap();
        serde_json::from_str(&line).unwrap()
    };
    let cases = [
        (
            "scrollable_create",
            "add",
            json!({"markdown":"text","title":"created"}),
        ),
        (
            "scrollable_submit",
            "add",
            json!({"request":{"items":[{"id":"x","content":{"kind":"text","text":"test"}}]}}),
        ),
        (
            "scrollable_comment",
            "add",
            json!({"id":id,"text":"comment"}),
        ),
        (
            "scrollable_update",
            "organize",
            json!({"id":id,"title":"changed"}),
        ),
        (
            "scrollable_organize",
            "organize",
            json!({"id":id,"pin":true}),
        ),
    ];
    for (name, _, args) in &cases {
        let result = request("tools/call", json!({"name":name,"arguments":args}));
        assert_ne!(result["result"]["isError"], true, "{result}");
    }
    std::fs::write(
        &permissions,
        r#"{"add":false,"organize":false,"trash":false}"#,
    )
    .unwrap();
    let tools = request("tools/list", json!({}));
    for (name, permission, args) in &cases {
        assert!(!tools["result"]["tools"]
            .as_array()
            .unwrap()
            .iter()
            .any(|tool| tool["name"] == *name));
        let result = request("tools/call", json!({"name":name,"arguments":args}));
        assert_eq!(result["result"]["isError"], true);
        assert_eq!(
            result["result"]["structuredContent"]["error"]["code"],
            "scope_denied"
        );
        assert_eq!(
            result["result"]["structuredContent"]["error"]["details"]["requiredPermission"],
            *permission
        );
        assert_eq!(
            result["result"]["structuredContent"]["error"]["details"]["requiredScope"],
            "vault.write"
        );
    }
    assert_eq!(
        request(
            "tools/call",
            json!({"name":"update","arguments":{"id":id,"trashed":true}})
        )["error"]["code"],
        -32602
    );
    std::fs::write(
        &permissions,
        r#"{"add":true,"organize":false,"trash":false}"#,
    )
    .unwrap();
    assert_ne!(
        request(
            "tools/call",
            json!({"name":"scrollable_comment","arguments":{"id":id,"text":"restored"}})
        )["result"]["isError"],
        true
    );
    assert_eq!(
        request(
            "tools/call",
            json!({"name":"scrollable_update","arguments":{"id":id,"title":"denied"}})
        )["result"]["structuredContent"]["error"]["code"],
        "scope_denied"
    );
    drop(input);
    assert!(child.wait().unwrap().success());
}

#[test]
fn mcp_find_pages_after_pin_state_and_preference_filters() {
    let vault = tempfile::tempdir().unwrap();
    let path = vault.path().to_str().unwrap();
    let rpc = |op, args: Value| {
        let output = run(
            &["rpc", "--vault", path],
            &json!({"op":op,"args":args}).to_string(),
        );
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        serde_json::from_slice::<Value>(&output.stdout).unwrap()
    };
    for (title, favorite, preference, trashed) in [
        ("One", true, "like", false),
        ("Two", false, "like", false),
        ("Three", true, "dislike", false),
        ("Four", true, "like", true),
        ("Five", false, "like", true),
    ] {
        let item = rpc(
            "save",
            json!({"title":title,"favorite":favorite,"preference":preference}),
        );
        if trashed {
            rpc("update", json!({"id":item["id"],"trashed":true}));
        }
    }
    let database = rusqlite::Connection::open(vault.path().join("scrollable.sqlite3")).unwrap();
    database
        .execute("UPDATE captures SET created_at = seq", [])
        .unwrap();
    drop(database);
    let mcp = |method, params: Value| {
        let output = run(
            &["mcp", "--vault", path],
            &json!({"jsonrpc":"2.0","id":1,"method":method,"params":params}).to_string(),
        );
        assert!(
            output.status.success(),
            "{}",
            String::from_utf8_lossy(&output.stderr)
        );
        serde_json::from_slice::<Value>(&output.stdout).unwrap()
    };
    let list = mcp("tools/list", json!({}));
    let find = list["result"]["tools"]
        .as_array()
        .unwrap()
        .iter()
        .find(|tool| tool["name"] == "scrollable_find")
        .unwrap();
    let schema = &find["inputSchema"];
    assert_eq!(schema["additionalProperties"], false);
    assert_eq!(
        schema["properties"]["state"]["enum"],
        json!(["active", "deleted", "all"])
    );
    assert_eq!(
        schema["properties"]["sort"]["enum"],
        json!(["relevance", "created", "updated", "opened"])
    );
    assert_eq!(schema["properties"]["pinned"]["type"], "boolean");
    assert_eq!(schema["properties"]["words_only"]["default"], false);
    assert_eq!(schema["properties"]["include"]["default"], "brief");
    assert_eq!(find["annotations"]["readOnlyHint"], true);
    assert_eq!(
        find["outputSchema"]["properties"]["requestId"]["type"],
        "string"
    );

    let search = |arguments| {
        mcp(
            "tools/call",
            json!({"name":"scrollable_find","arguments":arguments}),
        )["result"]["structuredContent"]
            .clone()
    };
    let options = json!({"state":"all","pinned":true,"preference":"like","sort":"created","order":"asc","limit":1});
    let first = search(options.clone());
    assert_eq!(first["page"]["total"], 2);
    assert_eq!(first["data"]["items"][0]["title"], "One");
    let mut next = options.clone();
    next["cursor"] = first["page"]["nextCursor"].clone();
    let second = search(next.clone());
    assert_eq!(second["data"]["items"][0]["title"], "Four");
    assert_eq!(second["data"]["items"][0]["trashed"], true);
    assert_eq!(second["page"]["hasMore"], false);
    next["pinned"] = json!(false);
    assert_eq!(search(next)["error"]["code"], "invalid_input");
    let descending = search(
        json!({"state":"all","pinned":false,"preference":"like","sort":"created","order":"desc","limit":1,"offset":1}),
    );
    assert_eq!(descending["page"]["total"], 2);
    assert_eq!(descending["data"]["items"][0]["title"], "Two");
    let dislike =
        search(json!({"pinned":true,"preference":"dislike","include":"context","words_only":true}));
    assert_eq!(dislike["data"]["items"][0]["title"], "Three");
    assert_eq!(dislike["data"]["items"][0]["annotations"], json!([]));
    assert_eq!(dislike["data"]["interpretation"]["wordsOnly"], true);
    assert_eq!(search(json!({"limit":0}))["error"]["code"], "invalid_input");
    assert_eq!(search(json!({"sort":"opened"}))["ok"], true);
}
