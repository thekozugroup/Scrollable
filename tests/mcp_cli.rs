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
    drop(call);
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
