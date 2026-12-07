use serde_json::Value;
use std::{
    path::Path,
    process::{Command, Output},
};

fn run(vault: &Path, args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(args)
        .arg("--vault")
        .arg(vault)
        .output()
        .unwrap()
}

fn json_output(output: &Output) -> Value {
    serde_json::from_slice(&output.stdout)
        .unwrap_or_else(|error| panic!("{error}: {}", String::from_utf8_lossy(&output.stderr)))
}

fn success(vault: &Path, args: &[&str]) -> Value {
    let output = run(vault, args);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    json_output(&output)
}

#[test]
fn find_text_requires_active_captures_and_trash_browse_remains_available() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let saved = store
        .call("save", &json!({"title":"Navy sample","body":"Palette"}))
        .unwrap();
    store
        .call("update", &json!({"id":saved["id"],"trashed":true}))
        .unwrap();
    drop(store);

    for state in ["--deleted", "--all-states"] {
        for (base, format) in [
            (&["capture", "find"][..], Some("--json")),
            (&["find"][..], Some("--md")),
            (&["find"][..], Some("--paths")),
            (&["find"][..], None),
        ] {
            let mut args = base.to_vec();
            args.extend(["Navy", state, "--cursor", "wrong-cursor"]);
            args.extend(format);
            let output = run(vault, &args);
            assert_eq!(output.status.code(), Some(2), "{args:?}");
            if format == Some("--json") {
                assert!(output.stderr.is_empty());
                let error = &json_output(&output)["error"];
                assert_eq!(error["code"], "invalid_usage");
                assert_eq!(
                    error["message"],
                    "Text search currently supports live captures only."
                );
                assert!(error["suggestions"][0]
                    .as_str()
                    .unwrap()
                    .contains("omit the query"));
            } else {
                assert!(output.stdout.is_empty());
                assert!(String::from_utf8_lossy(&output.stderr)
                    .contains("hint: Text search covers active captures only"));
            }
        }
    }
    let browse = success(vault, &["capture", "find", "  ", "--deleted", "--json"]);
    assert_eq!(browse["data"]["items"][0]["capture"]["id"], saved["id"]);
    let legacy = success(vault, &["find", "Navy", "--scope", "trash"]);
    assert_eq!(legacy[0]["id"], saved["id"]);
    let invalid_limit = run(
        vault,
        &[
            "capture",
            "find",
            "Navy",
            "--deleted",
            "--limit",
            "201",
            "--json",
        ],
    );
    assert_eq!(invalid_limit.status.code(), Some(2));
    assert_eq!(
        json_output(&invalid_limit)["error"]["code"],
        "invalid_input"
    );
}

#[test]
fn find_and_list_explain_missing_tag_and_space_filters() {
    use serde_json::json;

    let vault = tempfile::tempdir().unwrap();
    let missing_tag = json!({
        "code":"not_found",
        "message":"No tag named “Missing filter” exists in this vault.",
        "details":{"selector":"Missing filter","candidates":[]},
        "retryable":false,
        "suggestions":["Tag names come from capture data; pick one from a find result's tag refinements or the tags list."]
    });
    let missing_space = json!({
        "code":"not_found",
        "message":"No Space named “Missing filter” exists in this vault.",
        "details":{"selector":"Missing filter","trashedCandidates":[]},
        "retryable":false
    });
    for command in ["find", "list"] {
        for (flag, expected) in [("--tag", &missing_tag), ("--space", &missing_space)] {
            let output = run(vault.path(), &["capture", command, flag, "Missing filter", "--json"]);
            assert_eq!(output.status.code(), Some(3), "{command} {flag}");
            assert!(output.stderr.is_empty());
            assert_eq!(&json_output(&output)["error"], expected);
        }
    }
}

#[test]
fn find_and_list_accept_repeated_pin_filter_and_reject_opposite_filters() {
    let vault = tempfile::tempdir().unwrap();
    for command in ["find", "list"] {
        for (first, opposite) in [("--pinned", "--not-pinned"), ("--not-pinned", "--pinned")] {
            success(vault.path(), &["capture", command, first, first, "--json"]);
            let rejected = run(vault.path(), &["capture", command, first, opposite, "--json"]);
            assert_eq!(rejected.status.code(), Some(2));
            assert_eq!(
                json_output(&rejected)["error"],
                serde_json::json!({
                    "code":"invalid_usage",
                    "message":"--pinned and --not-pinned are mutually exclusive.",
                    "retryable":false
                })
            );
            assert!(rejected.stderr.is_empty());
            for format in [None, Some("--md"), Some("--paths")] {
                let mut args = vec![command, first, opposite];
                args.extend(format);
                let rejected = run(vault.path(), &args);
                assert_eq!(rejected.status.code(), Some(2));
                assert!(rejected.stdout.is_empty());
                assert_eq!(
                    String::from_utf8(rejected.stderr).unwrap(),
                    "scrollable: --pinned and --not-pinned are mutually exclusive.\n"
                );
            }
        }
    }
}

#[test]
fn find_and_list_accept_repeated_lifecycle_flags_and_reject_different_states() {
    let vault = tempfile::tempdir().unwrap();
    let flags = ["--not-deleted", "--deleted", "--all-states"];
    for command in ["find", "list"] {
        for first in flags {
            success(vault.path(), &["capture", command, first, first, "--json"]);
            for second in flags.into_iter().filter(|flag| *flag != first) {
                let output = run(vault.path(), &["capture", command, first, second, "--json"]);
                assert_eq!(output.status.code(), Some(2));
                assert!(output.stderr.is_empty());
                let error = &json_output(&output)["error"];
                assert_eq!(error["code"], "invalid_usage");
                let message = error["message"].as_str().unwrap();
                assert!(message.starts_with(&format!(
                    "Error: Value to be set with flag '{second}' had already been set with flag '{first}'\n"
                )));
                let output = run(vault.path(), &[command, first, second, "--format", "json"]);
                assert_eq!(output.status.code(), Some(2));
                assert!(output.stdout.is_empty());
                let stderr = String::from_utf8(output.stderr).unwrap();
                assert!(stderr.starts_with("Error:"));
                assert!(stderr.contains(&format!("Usage: scrollable {command} ")));
            }
        }
    }
}

#[test]
fn find_and_list_use_the_last_triage_filter_and_report_invalid_values() {
    use serde_json::json;
    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    store
        .call("save", &json!({"title":"Inbox fixture"}))
        .unwrap();
    for (command, expected) in [
        ("find", "Unknown triage status: archive."),
        (
            "list",
            "“archive” is not a triage status. Use inbox or later.",
        ),
    ] {
        let accepted = success(
            vault.path(),
            &[command, "--triage", "bad", "--triage=inbox", "--json"],
        );
        assert_eq!(accepted["page"]["total"], 1);
        let accepted = success(
            vault.path(),
            &[
                "capture", command, "--triage", "inbox", "--triage", "later", "--json",
            ],
        );
        assert_eq!(accepted["page"]["total"], 0);
        let rejected = run(
            vault.path(),
            &[
                "capture",
                command,
                "--triage",
                "inbox",
                "--triage=archive",
                "--format",
                "json",
                "--request-id",
                "triage-test",
            ],
        );
        assert_eq!(rejected.status.code(), Some(2));
        assert!(rejected.stderr.is_empty());
        assert_eq!(json_output(&rejected)["requestId"], "triage-test");
        assert_eq!(
            json_output(&rejected)["error"],
            json!({"code":"invalid_input","message":expected,"details":{"allowed":["inbox","later","archived"]},"retryable":false})
        );
        let rejected = run(vault.path(), &[command, "--triage", "archive", "--paths"]);
        assert_eq!(rejected.status.code(), Some(2));
        assert!(rejected.stdout.is_empty());
        assert_eq!(
            String::from_utf8(rejected.stderr).unwrap(),
            format!("scrollable: {expected}\n  allowed: inbox, later, archived\n")
        );
    }
}

#[test]
fn find_and_list_match_inline_filter_arguments_and_validation() {
    use serde_json::json;

    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    store
        .call(
            "save",
            &json!({
                "title":"Copper card","kind":"note","tags":["Copper"],"spaces":["Style shelf"]
            }),
        )
        .unwrap();
    store
        .call(
            "save",
            &json!({"title":"Grid card","kind":"note","tags":["Grid"]}),
        )
        .unwrap();

    for command in ["find", "list"] {
        let accepted = success(
            vault.path(),
            &[
                "capture",
                command,
                "--type=note",
                "--tag=copper",
                "--space=Style shelf",
                "--sort",
                "opened",
                "--sort=created",
                "--order=desc",
                "--order=asc",
                "--json",
            ],
        );
        assert_eq!(accepted["page"]["total"], 1);

        let usage = run(
            vault.path(),
            &[command, "--order=ASC", "--order=asc", "--json"],
        );
        assert_eq!(usage.status.code(), Some(2));
        let error = &json_output(&usage)["error"];
        assert_eq!(error["code"], "invalid_usage");
        assert!(error["message"]
            .as_str()
            .unwrap()
            .contains("The value 'ASC' is invalid"));
        let plain = run(vault.path(), &[command, "--order=ASC", "--format", "json"]);
        assert_eq!(plain.status.code(), Some(2));
        assert!(plain.stdout.is_empty());
        assert!(String::from_utf8(plain.stderr)
            .unwrap()
            .contains(&format!("Usage: scrollable {command} ")));

        let selector = run(vault.path(), &[command, "--tag=#Copper", "--json"]);
        assert_eq!(selector.status.code(), Some(3));
        assert_eq!(
            json_output(&selector)["error"]["details"]["candidates"],
            json!(["Copper"])
        );

        let space = run(
            vault.path(),
            &[command, "--space= Style shelf ", "--tag=absent"],
        );
        assert_eq!(space.status.code(), Some(3));
        assert!(String::from_utf8(space.stderr)
            .unwrap()
            .contains("No Space named “ Style shelf ”"));

        let invalid_type = run(
            vault.path(),
            &[command, "--type=bad", "--space=absent", "--json"],
        );
        let error = &json_output(&invalid_type)["error"];
        assert_eq!(error["details"]["received"], json!(["bad"]));
        assert_eq!(error["details"]["allowed"][12], "social");
    }
    let find = success(
        vault.path(),
        &[
            "find",
            "--tag=Grid",
            "--tag=Copper",
            "--tag-match=all",
            "--tag-match=any",
            "--json",
        ],
    );
    assert_eq!(find["page"]["total"], 2);
}

#[test]
fn bare_find_keeps_raw_filtered_captures_and_reports_invalid_selectors() {
    use serde_json::json;

    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let saved = store
        .call("save", &json!({
            "title":"Copper card","kind":"note","tags":["Copper","Grid"],
            "spaces":["Style shelf"],"preference":"like"
        }))
        .unwrap();
    store
        .call("save", &json!({"title":"Grid card","kind":"note","tags":["Grid"]}))
        .unwrap();

    let raw = success(vault.path(), &[
        "find", "--tag", "copper", "--tag", "Grid", "--space", "Style shelf",
        "--type", "note", "--type", "image", "--sort", "opened", "--sort", "created",
        "--order", "asc", "--preference", "like",
    ]);
    assert_eq!(raw.as_array().unwrap().len(), 1);
    assert_eq!(raw[0]["id"], saved["id"]);

    for (args, status, message) in [
        (&["find", "--sort", "INVALID", "--sort", "created"][..], 2, "The value 'INVALID' is invalid"),
        (&["find", "--type"][..], 2, "Missing value for '--type <type>'"),
        (&["find", "--type", "NOTE"][..], 2, "Unknown capture type: NOTE."),
        (&["find", "--space", "Style missing"][..], 3, "No Space named “Style missing”"),
        (&["find", "--tag", "#Copper"][..], 3, "candidates: Copper"),
    ] {
        let output = run(vault.path(), args);
        assert_eq!(output.status.code(), Some(status), "{args:?}");
        assert!(output.stdout.is_empty(), "{args:?}");
        let stderr = String::from_utf8(output.stderr).unwrap();
        assert!(stderr.contains(message), "{stderr}");
    }
}

#[test]
fn markdown_find_and_list_render_their_existing_ordered_pages() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    for (title, body, tag) in [
        ("Ink alpha", "Ink on linen.", "texture"),
        ("Paper beta", "A study in ink.", "palette"),
    ] {
        store
            .call(
                "save",
                &json!({"kind":"note","title":title,"body":body,"tags":[tag]}),
            )
            .unwrap();
    }
    for base in [
        vec!["capture", "list", "--format", "md"],
        vec!["find", "ink", "--md", "--words-only"],
    ] {
        let mut args = base;
        args.extend(["--sort", "created", "--order", "asc", "--limit", "1"]);
        let first = run(vault, &args);
        assert!(
            first.status.success(),
            "{}",
            String::from_utf8_lossy(&first.stderr)
        );
        let first = String::from_utf8(first.stdout).unwrap();
        assert!(first.contains("**Ink alpha**"));
        assert!(!first.contains("**Paper beta**"));
        let cursor = first
            .lines()
            .find_map(|line| line.strip_prefix("Next: --cursor "))
            .unwrap();
        args.extend(["--cursor", cursor]);
        let second = run(vault, &args);
        assert!(second.status.success());
        let second = String::from_utf8(second.stdout).unwrap();
        assert!(second.contains("**Paper beta**"));
        assert!(!second.contains("Next: --cursor "));
        if args[0] == "find" {
            assert!(first.contains("matched: Title"));
            assert!(first.contains("Tags: #palette 1, #texture 1"));
            assert!(second.lines().any(|line| line.starts_with("2. `")));
        }
    }
    let output = run(
        vault,
        &["capture", "find", "ink", "--md", "--type", "image"],
    );
    assert!(output.status.success());
    let output = String::from_utf8(output.stdout).unwrap();
    assert!(output.contains("- Filters: types=image"));
    assert!(output.contains("Alternative: 2 matches before filters."));
    let output = run(vault, &["find", "ink", "--md", "--include", "context"]);
    assert!(output.status.success());
    assert!(String::from_utf8(output.stdout)
        .unwrap()
        .contains("### Text context"));
    assert_eq!(
        run(vault, &["list", "--md", "--paths"]).status.code(),
        Some(2)
    );
    assert_eq!(
        run(vault, &["find", "--md", "--cursor", "bad"])
            .status
            .code(),
        Some(2)
    );
    assert_eq!(
        run(vault, &["list", "--md", "--tag", "missing"])
            .status
            .code(),
        Some(3)
    );
    assert_eq!(
        success(vault, &["find", "ink", "--json"])["page"]["total"],
        2
    );
}

#[test]
fn grouped_created_sort_preserves_imported_subsecond_dates_and_ties() {
    use serde_json::json;
    use std::fs;
    use std::io::Write;
    use std::process::Stdio;

    let root = tempfile::tempdir().unwrap();
    let source = root.path().join("reference");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared).unwrap();
    fs::write(
        shared.join("vault.json"),
        json!({"schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}})
            .to_string(),
    )
    .unwrap();
    for (id, title, created) in [
        ("cap_A", "Newest A", "2026-12-03T20:50:37.900Z"),
        ("cap_B", "Newest B", "2026-12-03T20:50:37.900Z"),
        ("cap_Z", "Oldest", "2026-12-03T20:50:37.100Z"),
    ] {
        let folder = source.join("Library/2026/12").join(id);
        fs::create_dir_all(&folder).unwrap();
        let mut capture = json!({"schemaVersion":1,"id":id,"type":"link","title":title,"createdAt":created,"source":{"url":"https://example.invalid/"},"state":{},"organization":{},"content":{},"files":[]});
        if id == "cap_A" {
            capture["description"] = json!("Cobalt gradient source");
        } else if id == "cap_Z" {
            capture["userNote"] = json!("Cobalt gradient rationale");
        }
        fs::write(folder.join("capture.json"), capture.to_string()).unwrap();
    }
    let vault = root.path().join("candidate");
    let store = scrollable::Store::open(&vault).unwrap();
    assert_eq!(
        store
            .call("archive_import", &json!({"path":source}))
            .unwrap()["imported"],
        3
    );
    let find_args = ["find", "cobalt", "--words-only", "--json", "--limit", "1"];
    let first = success(&vault, &find_args);
    assert_eq!(first["data"]["items"][0]["capture"]["id"], "cap_A");
    let mut next = find_args.to_vec();
    next.extend(["--cursor", first["page"]["nextCursor"].as_str().unwrap()]);
    let second = success(&vault, &next);
    assert_eq!(second["data"]["items"][0]["capture"]["id"], "cap_Z");
    assert_eq!(second["data"]["items"][0]["rank"], 2);
    assert!(second["page"]["nextCursor"].is_null());
    for (order, expected) in [
        ("asc", ["cap_Z", "cap_A", "cap_B"]),
        ("desc", ["cap_A", "cap_B", "cap_Z"]),
    ] {
        for (base, collection) in [
            (&["capture", "list"][..], "captures"),
            (&["find"][..], "items"),
        ] {
            let mut args = base.to_vec();
            args.extend([
                "--json", "--sort", "created", "--order", order, "--limit", "1",
            ]);
            let mut cursor = None;
            for id in expected {
                let mut request = args.clone();
                if let Some(cursor) = cursor.as_deref() {
                    request.extend(["--cursor", cursor]);
                }
                let result = success(&vault, &request);
                let row = &result["data"][collection][0];
                assert_eq!(row.get("capture").unwrap_or(row)["id"], id);
                cursor = result["page"]["nextCursor"].as_str().map(str::to_owned);
            }
            assert!(cursor.is_none());
        }
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":{"state":"all","sort":"created","order":order}
        }});
        let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["mcp", "serve", "--vault"])
            .arg(&vault)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        writeln!(child.stdin.take().unwrap(), "{request}").unwrap();
        let output = child.wait_with_output().unwrap();
        assert!(output.status.success());
        let response = json_output(&output);
        let items = response["result"]["structuredContent"]["data"]["items"]
            .as_array()
            .unwrap();
        let ids: Vec<_> = items
            .iter()
            .map(|item| item["id"].as_str().unwrap())
            .collect();
        assert_eq!(ids, expected);
    }

    let peer_path = root.path().join("peer");
    let peer = scrollable::Store::open(&peer_path).unwrap();
    let shared_replica = root.path().join("shared-replica");
    fs::create_dir(&shared_replica).unwrap();
    let sync = json!({"path":shared_replica});
    store.call("sync", &sync).unwrap();
    peer.call("sync", &sync).unwrap();

    let id = json!({"id":"cap_A"});
    let old = store.call("read", &id).unwrap();
    let replacement = old["created_at"].as_i64().unwrap() - 86_400;
    let edit = json!({"id":"cap_A","created_at":replacement,"if_created_at":old["created_at"]});
    let new = store.call("set_capture_date", &edit).unwrap();
    assert_eq!(new["created_at"], replacement);
    assert!(new["updated_at"].as_i64() > old["updated_at"].as_i64());
    assert_eq!(store.call("set_capture_date", &edit).unwrap(), new);
    for requested in [json!(null), json!(i64::MAX), json!(replacement - 1)] {
        assert!(store
            .call(
                "set_capture_date",
                &json!({
                    "id":"cap_A", "created_at":requested, "if_created_at":old["created_at"]
                })
            )
            .is_err());
    }
    assert_eq!(store.call("read", &id).unwrap(), new);
    let projection = |vault: &Path| {
        let captures = success(
            vault,
            &[
                "capture", "list", "--json", "--sort", "created", "--order", "asc",
            ],
        );
        assert_eq!(captures["data"]["captures"][0]["id"], "cap_A");
        assert_eq!(
            captures["data"]["captures"][0]["createdAt"],
            "2026-12-02T20:50:37Z"
        );
    };
    projection(&vault);
    let rows = store
        .call(
            "list",
            &json!({"created_since":replacement,"created_before":replacement + 1}),
        )
        .unwrap();
    assert_eq!(rows.as_array().unwrap().len(), 1);
    assert_eq!(rows[0]["id"], "cap_A");
    store.call("sync", &sync).unwrap();
    peer.call("sync", &sync).unwrap();
    let remote = peer.call("read", &id).unwrap();
    assert_eq!(remote["created_at"], new["created_at"]);
    assert_eq!(remote["updated_at"], new["updated_at"]);
    projection(&peer_path);
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup})).unwrap();
    projection(&backup);
}

#[test]
fn queryless_find_alternatives_preserve_archive_folder_order_for_a_complete_import() {
    use serde_json::json;
    use std::{fs, io::Write, process::Stdio};

    let root = tempfile::tempdir().unwrap();
    let source = root.path().join("reference");
    let shared = source.join("System/shared");
    fs::create_dir_all(&shared).unwrap();
    fs::write(
        shared.join("vault.json"),
        json!({"schemaVersion":1,"vaultId":"vault_Test","app":{"minimumSupportedVersion":"2.0.0"}})
            .to_string(),
    )
    .unwrap();
    let library = source.join("Library");
    let rows = [
        ("2024/02", "cap_B", "2024-02-10T12:00:00Z"),
        ("2024/01", "cap_Z", "2024-01-22T12:00:00Z"),
        ("2023/12", "cap_M", "2023-12-10T12:00:00Z"),
        ("2024/01", "cap_A", "2024-01-15T12:00:00Z"),
        ("2024/01", "cap_K", "2024-01-02T12:00:00Z"),
    ];
    for (month, id, created) in rows {
        let folder = library.join(month).join(id);
        fs::create_dir_all(&folder).unwrap();
        fs::write(
            folder.join("capture.json"),
            json!({"schemaVersion":1,"id":id,"type":"link","title":id,"createdAt":created,
                "source":{"url":"https://example.invalid/"},"state":{},"organization":{},"content":{},"files":[]})
                .to_string(),
        )
        .unwrap();
    }
    let source_order: Vec<_> = ["2023/12", "2024/01", "2024/02"]
        .into_iter()
        .flat_map(|month| fs::read_dir(library.join(month)).unwrap())
        .map(|entry| entry.unwrap().file_name().into_string().unwrap())
        .collect();
    assert_eq!(source_order.len(), rows.len());

    let vault = root.path().join("candidate");
    let store = scrollable::Store::open(&vault).unwrap();
    assert_eq!(
        store
            .call("archive_import", &json!({"path":source}))
            .unwrap(),
        json!({"imported":rows.len(),"skipped":0,"invalid":0,"problems":[],
               "spaces":{"imported":0,"skipped":0,"invalid":0}})
    );

    let check_find = |query: Option<&str>, explicit_sort: bool, expected: &[String]| {
        let mut args = vec![
            "capture", "find", "--format", "json", "--type", "image", "--limit", "1",
        ];
        let mut arguments = json!({"types":["image"],"limit":1});
        if let Some(query) = query {
            args.push(query);
            arguments["query"] = json!(query);
        }
        if explicit_sort {
            args.extend(["--sort", "created", "--order", "desc"]);
            arguments["sort"] = json!("created");
            arguments["order"] = json!("desc");
        }
        let cli = success(&vault, &args);
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":arguments
        }});
        let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["mcp", "serve", "--vault"])
            .arg(&vault)
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .spawn()
            .unwrap();
        writeln!(child.stdin.take().unwrap(), "{request}").unwrap();
        let output = child.wait_with_output().unwrap();
        assert!(output.status.success());
        let mcp = json_output(&output);
        for (surface, result) in [("CLI", &cli), ("MCP", &mcp["result"]["structuredContent"])] {
            let case = format!("{surface}, query={query:?}, explicit_sort={explicit_sort}");
            assert_eq!(result["ok"], true, "{case}: {result}");
            assert_eq!(result["data"]["items"], json!([]), "{case}");
            assert_eq!(result["page"]["returned"], 0, "{case}");
            assert_eq!(result["page"]["total"], 0, "{case}");
            let alternative = &result["data"]["alternatives"]["withoutFilters"];
            assert_eq!(alternative["count"], expected.len(), "{case}");
            let ids: Vec<_> = alternative["samples"]
                .as_array()
                .unwrap()
                .iter()
                .map(|item| item.get("capture").unwrap_or(item)["id"].as_str().unwrap())
                .collect();
            assert_eq!(
                ids,
                expected[..3].iter().map(String::as_str).collect::<Vec<_>>(),
                "{case}"
            );
        }
    };

    let mut newest_first = rows;
    newest_first.sort_unstable_by_key(|&(_, _, created)| std::cmp::Reverse(created));
    let mut created_order: Vec<_> = newest_first
        .into_iter()
        .map(|(_, id, _)| id.to_owned())
        .collect();
    check_find(None, false, &source_order);
    check_find(Some("  "), false, &source_order);
    check_find(None, true, &source_order);
    check_find(Some("  "), true, &source_order);

    let receipts = rusqlite::Connection::open(vault.join("scrollable.sqlite3")).unwrap();
    receipts
        .execute(
            "UPDATE archive_imports SET source_dates = json_remove(source_dates, '$.browseOrder')
             WHERE capture_id = 'cap_M'",
            [],
        )
        .unwrap();
    check_find(None, false, &created_order);
    assert_eq!(
        store
            .call("archive_preview", &json!({"path":source}))
            .unwrap()["skipped"],
        rows.len()
    );
    check_find(None, false, &created_order);
    assert_eq!(
        store
            .call("archive_import", &json!({"path":source}))
            .unwrap()["skipped"],
        rows.len()
    );
    check_find(None, false, &source_order);

    let native = store
        .call("save", &json!({"title":"Native capture"}))
        .unwrap();
    created_order.insert(0, native["id"].as_str().unwrap().to_owned());
    check_find(None, false, &created_order);
}

#[test]
fn capture_search_reports_ranked_matches_and_words_only_status() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let body = store
        .call(
            "save",
            &json!({"title":"Surface", "body":"The sample is cobalt."}),
        )
        .unwrap();
    let title = store
        .call(
            "save",
            &json!({"title":"Cobalt tile", "body":"A glazed ceramic."}),
        )
        .unwrap();
    let words = success(
        vault,
        &[
            "capture",
            "search",
            "cobalt",
            "--words-only",
            "--json",
            "--limit",
            "1",
        ],
    );
    assert_eq!(
        words["data"]["meaning"],
        json!({"status":"words_only","found":0})
    );
    let item = &words["data"]["results"][0];
    assert_eq!(item["capture"]["id"], title["id"]);
    assert_eq!(item["rank"], 1);
    assert_eq!(item["matchedField"], "Title");
    assert_eq!(item["snippet"], "A glazed ceramic.");
    assert_eq!(item["capture"].get("url"), Some(&Value::Null));
    assert_eq!(words["page"], json!({"returned":1,"total":1,"hasMore":false,"nextCursor":null}));
    let page = success(
        vault,
        &["capture", "search", "cobalt", "--words-only", "--json", "--limit", "1", "--offset", "0"],
    );
    assert_eq!(page["data"]["results"], words["data"]["results"]);
    assert_eq!(page["page"]["total"], 2);
    assert_eq!(page["page"]["hasMore"], true);
    let cursor = page["page"]["nextCursor"].as_str().unwrap();
    let next = success(
        vault,
        &[
            "capture",
            "search",
            "cobalt",
            "--words-only",
            "--json",
            "--limit",
            "1",
            "--cursor",
            cursor,
        ],
    );
    let item = &next["data"]["results"][0];
    assert_eq!(item["capture"]["id"], body["id"]);
    assert_eq!(item["matchedField"], "Content");
    assert_eq!(item["rank"], 2);
    assert_eq!(
        success(vault, &["search", "cobalt"])["data"]["meaning"]["status"],
        "not_ready"
    );

    for (format, expected) in [
        ("md", "**Cobalt tile** — note: A glazed ceramic."),
        ("pretty", "1. Cobalt tile  ["),
    ] {
        let output = run(
            vault,
            &[
                "capture",
                "search",
                "cobalt",
                "--words-only",
                "--format",
                format,
            ],
        );
        assert!(output.status.success());
        let output = String::from_utf8(output.stdout).unwrap();
        assert!(output.contains(expected));
        assert!(output.contains("The sample is cobalt."));
        assert!(!output.contains("Search by meaning"));
        let capped = run(
            vault,
            &["capture", "search", "cobalt", "--words-only", "--limit", "1", "--format", format],
        );
        assert!(capped.status.success());
        assert!(!String::from_utf8(capped.stdout).unwrap().contains("Next: --cursor"));
        let paged = run(
            vault,
            &[
                "capture",
                "search",
                "cobalt",
                "--words-only",
                "--limit",
                "1",
                "--offset",
                "0",
                "--format",
                format,
            ],
        );
        let paged = String::from_utf8(paged.stdout).unwrap();
        assert!(paged.contains(&format!("Next: --cursor {cursor}")));
        let invalid = run(
            vault,
            &[
                "capture", "search", "cobalt", "--limit", "nope", "--format", format,
            ],
        );
        assert_eq!(invalid.status.code(), Some(2));
        assert!(invalid.stdout.is_empty());
    }
    let invalid = run(
        vault,
        &["capture", "search", "cobalt", "--json", "--limit", "0"],
    );
    assert_eq!(invalid.status.code(), Some(2));
    assert_eq!(json_output(&invalid)["error"]["code"], "invalid_input");

    // A cursor issued before ranked metadata was added still works on an unchanged native vault.
    use sha2::{Digest, Sha256};
    let old_hash = format!(
        "{:x}",
        Sha256::digest(serde_json::to_vec(&json!({"query":"cobalt"})).unwrap())
    );
    let old_cursor = format!("{old_hash}:1");
    let old_page = success(
        vault,
        &["search", "cobalt", "--limit", "1", "--cursor", &old_cursor],
    );
    assert_eq!(old_page["data"]["results"][0]["capture"]["id"], body["id"]);

    for index in 0..25 {
        store.call("save", &json!({"title":format!("Cobalt fixture {index}")})).unwrap();
    }
    for command in [&["capture", "search"][..], &["search"][..]] {
        let mut args = command.to_vec();
        args.extend(["cobalt", "--words-only", "--json"]);
        let capped = success(vault, &args);
        assert_eq!(capped["data"]["results"].as_array().unwrap().len(), 20);
        assert_eq!(capped["page"], json!({"returned":20,"total":20,"hasMore":false,"nextCursor":null}));
    }
}

#[test]
fn ranked_find_alternatives_keep_vault_scope_and_omit_context() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let id = |row: &Value| row["id"].as_str().unwrap().to_owned();
    let mut active = Vec::new();
    for n in 0..5 {
        let item = store
            .call(
                "save",
                &json!({
                    "title":format!("Linen {n}"),"body":"Saved swatch context","kind":"note",
                    "preference": if n == 4 {"dislike"} else {"like"}
                }),
            )
            .unwrap();
        active.push(id(&item));
    }
    let deleted = store
        .call("save", &json!({"title":"Linen deleted","kind":"note"}))
        .unwrap();
    store
        .call("update", &json!({"id":id(&deleted),"trashed":true}))
        .unwrap();

    let cli = success(
        vault,
        &[
            "find",
            "Linen",
            "--json",
            "--type",
            "image",
            "--limit",
            "1",
            "--sort",
            "created",
            "--order",
            "asc",
            "--include",
            "context",
        ],
    );
    assert_eq!(cli["page"]["total"], 0);
    let alternative = &cli["data"]["alternatives"]["withoutFilters"];
    assert_eq!(alternative["count"], 5);
    assert_eq!(alternative["samples"].as_array().unwrap().len(), 3);
    assert_eq!(alternative["samples"][0]["capture"]["id"], active[4]);
    assert!(alternative["samples"][0].get("detail").is_none());
    assert_eq!(
        success(
            vault,
            &["find", "Linen", "--json", "--type", "note", "--limit", "1"]
        )["data"]["alternatives"],
        json!({})
    );
    assert_eq!(
        success(vault, &["find", "missing", "--json", "--type", "image"])["data"]["alternatives"],
        json!({})
    );

    for mode in ["brief", "summary", "context"] {
        let request = json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{
            "name":"scrollable_find","arguments":{"query":"Linen","types":["image"],"include":mode,"preference":"like","limit":1}
        }});
        let mut process = Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(["mcp", "serve", "--vault"])
            .arg(vault)
            .stdin(std::process::Stdio::piped())
            .stdout(std::process::Stdio::piped())
            .spawn()
            .unwrap();
        use std::io::Write;
        writeln!(process.stdin.take().unwrap(), "{request}").unwrap();
        let response = json_output(&process.wait_with_output().unwrap());
        let alternative =
            &response["result"]["structuredContent"]["data"]["alternatives"]["withoutFilters"];
        assert_eq!(alternative["count"], 4);
        let samples = alternative["samples"].as_array().unwrap();
        assert_eq!(samples.len(), 3);
        assert_eq!(samples[0]["rank"], 1);
        assert_eq!(samples[0]["matchedField"], "Title");
        assert!(samples[0].get("detail").is_none());
        if mode == "brief" {
            assert_eq!(samples[0]["id"], active[3]);
            assert!(samples[0].get("capture").is_none());
        } else {
            assert_eq!(samples[0]["capture"]["id"], active[3]);
        }
    }
}

#[test]
fn grouped_get_markdown_keeps_order_context_and_batch_exit_codes() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let first = store
        .call("save", &json!({"kind":"note", "title":"First design", "body":"First line.\n\n- example", "tags":["palette"]}))
        .unwrap();
    let second = store
        .call(
            "save",
            &json!({"kind":"note", "title":"Second design", "body":"Second line.\n"}),
        )
        .unwrap();
    let first = first["id"].as_str().unwrap();
    let second = second["id"].as_str().unwrap();
    let missing = "cap_00000000000000000000";
    store
        .call(
            "add_annotation",
            &json!({"id":first,"kind":"comment","text":"Useful texture"}),
        )
        .unwrap();

    let result = run(
        vault,
        &[
            "capture",
            "get",
            second,
            first,
            "--format",
            "md",
            "--compact",
        ],
    );
    assert!(result.status.success());
    let markdown = String::from_utf8(result.stdout).unwrap();
    assert!(markdown.starts_with("## Second design\n"));
    assert!(markdown.contains("Second line.\n\n\n## First design"));
    assert!(markdown.contains("- Tags: palette\n"));
    assert!(markdown.ends_with("First line.\n\n- example\n"));

    let result = run(vault, &["get", first, "--md", "--include", "context"]);
    assert!(result.status.success());
    let markdown = String::from_utf8(result.stdout).unwrap();
    assert!(markdown.contains(&format!("scrollable://file/{first}/note")));
    assert!(markdown.contains("### Comments and highlights"));
    assert!(markdown.contains("Comment: Useful texture"));
    assert!(markdown.contains("### Text context\n\n#### note"));

    for (ids, code) in [(&[missing, first][..], 6), (&[missing][..], 3)] {
        let mut args = vec!["get", "--md"];
        args.extend(ids);
        let result = run(vault, &args);
        assert_eq!(result.status.code(), Some(code));
        assert!(result.stderr.is_empty());
        let markdown = String::from_utf8(result.stdout).unwrap();
        assert!(markdown.starts_with(&format!("## {missing}\n\n- Error:")));
        assert_eq!(markdown.contains("## First design"), code == 6);
    }
    let result = run(vault, &["get", first, missing, "--md", "--require-all"]);
    assert_eq!(result.status.code(), Some(3));
    assert!(result.stdout.is_empty());
    assert!(String::from_utf8(result.stderr).unwrap().contains(missing));
    assert_eq!(
        run(vault, &["get", first, "--md", "--json"]).status.code(),
        Some(2)
    );
    assert!(success(vault, &["get", first, "--format", "json"])["ok"] == true);
}

#[test]
fn markdown_note_titles_preserve_body_and_explicit_blank_titles() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let long = "🧑🏽‍🎨".repeat(81);
    let shortened = format!("{}…", "🧑🏽‍🎨".repeat(80));
    for (body, supplied, expected) in [
        ("\r\n## Loose **letterforms**\r\n\r\nKeep this line.  \r\n", None, Some("Loose letterforms\r\n\r\nKeep this line.")),
        ("- [x] Review [notes](https://example.invalid) and `type`\n", None, Some("Review notes and type")),
        ("![Cover](image.png)\nFirst   paragraph.", None, Some("First paragraph.")),
        ("###\nKeep this line", None, None),
        ("```swift\nlet x = 1\n```", None, None),
        ("---\nHeading below", None, None),
        (&long, None, Some(shortened.as_str())),
        ("Heading below", Some(""), None),
        ("Heading below", Some("  Keep **literal**  "), Some("Keep **literal**")),
    ] {
        let mut args = vec!["capture", "create", "--body", body, "--json"];
        if let Some(title) = supplied {
            args.extend(["--title", title]);
        }
        let result = success(vault, &args);
        let capture = &result["data"]["capture"];
        assert_eq!(capture.get("title").and_then(Value::as_str), expected, "{body:?}");
        let saved = success(vault, &["read", capture["id"].as_str().unwrap()]);
        assert_eq!(saved["body"], body);
    }
    let legacy = success(vault, &["note", "--body", "# **Legacy**\n\nKeep this line."]);
    assert_eq!(legacy["title"], "Legacy");
    assert_eq!(legacy["body"], "# **Legacy**\n\nKeep this line.");
}

#[test]
fn capture_create_reads_markdown_and_persists_its_source_metadata() {
    use std::io::Write;
    use std::process::Stdio;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let space = success(vault, &["space", "create", "Research"]);
    let body = "# First line\n\nSecond line.\n";
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args([
            "capture",
            "create",
            "--stdin",
            "--description",
            "Separate description",
            "--source-url",
            "https://example.invalid/note",
            "--source-app",
            "Synthetic agent",
            "--space",
            "Research",
            "--tag",
            "qa",
            "--format",
            "json",
            "--vault",
        ])
        .arg(vault)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(body.as_bytes())
        .unwrap();
    let output = child.wait_with_output().unwrap();
    assert!(output.status.success());
    let envelope = json_output(&output);
    assert_eq!(envelope["command"], "capture.create");
    assert_eq!(envelope["data"]["outcome"], "created");
    let capture = &envelope["data"]["capture"];
    assert_eq!(capture["title"], "First line");
    assert_eq!(capture["type"], "note");
    assert_eq!(capture["description"], "Separate description");
    assert_eq!(capture["source"]["app"], "Synthetic agent");
    assert_eq!(capture["source"]["url"], "https://example.invalid/note");
    assert_eq!(capture["tags"], serde_json::json!(["qa"]));
    assert_eq!(capture["spaceIds"][0], space["data"]["space"]["id"]);
    let persisted = success(vault, &["read", capture["id"].as_str().unwrap()]);
    assert_eq!(persisted["body"], body);

    for (flags, status, code) in [
        (&["--title", "Missing body"][..], 2, "invalid_usage"),
        (&["--body", "Some text", "--stdin"], 2, "invalid_usage"),
        (
            &["--body", " ", "--source-url", "ftp://example.invalid"],
            2,
            "invalid_field",
        ),
        (
            &["--body", "Some text", "--space", "Missing"],
            3,
            "not_found",
        ),
    ] {
        let mut args = vec!["capture", "create", "--json"];
        args.extend_from_slice(flags);
        let output = run(vault, &args);
        assert_eq!(output.status.code(), Some(status));
        assert_eq!(json_output(&output)["error"]["code"], code);
    }
    let list = success(vault, &["capture", "list", "--json"]);
    assert_eq!(list["data"]["captures"].as_array().unwrap().len(), 1);
}

#[test]
fn public_space_ids_match_capture_summaries_after_rename_and_reopen() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let saved = store
        .call(
            "save",
            &json!({"title":"Identifiers","spaces":["First","Second"]}),
        )
        .unwrap();
    let id = saved["id"].as_str().unwrap();
    let list = success(&vault, &["space", "list"]);
    let spaces = list["data"]["spaces"].as_array().unwrap();
    let first = spaces.iter().find(|s| s["name"] == "First").unwrap()["id"].clone();
    let second = spaces.iter().find(|s| s["name"] == "Second").unwrap()["id"].clone();
    assert!(first.is_string() && second.is_string() && first != second);
    store
        .call(
            "rename_space",
            &json!({"name":"First","new_name":"Renamed"}),
        )
        .unwrap();
    drop(store);
    let check = |capture: &Value| {
        assert_eq!(capture["spaces"], json!(["Renamed", "Second"]));
        assert_eq!(capture["space"], "Renamed");
        assert_eq!(capture["spaceIds"], json!([first, second]));
        assert_eq!(capture["primarySpaceId"], first);
    };
    let spaces = success(&vault, &["space", "list"]);
    assert_eq!(
        spaces["data"]["spaces"]
            .as_array()
            .unwrap()
            .iter()
            .find(|s| s["name"] == "Renamed")
            .unwrap()["id"],
        first
    );
    check(&success(&vault, &["capture", "get", id, "--json"])["data"]["items"][0]["capture"]);
    check(&success(&vault, &["capture", "list", "--json"])["data"]["captures"][0]);
    let find = success(
        &vault,
        &["find", "Identifiers", "--space", "Renamed", "--json"],
    );
    check(&find["data"]["items"][0]["capture"]);
    assert_eq!(find["data"]["items"][0]["spaces"][0]["id"], first);
    assert_eq!(
        find["data"]["interpretation"]["filters"]["spaces"][0]["id"],
        first
    );
    assert!(find["data"]["refinements"]["spaces"]
        .as_array()
        .unwrap()
        .iter()
        .any(|s| s["name"] == "Renamed" && s["id"] == first));
    let by_id = success(
        &vault,
        &[
            "find",
            "Identifiers",
            "--space",
            first.as_str().unwrap(),
            "--json",
        ],
    );
    assert_eq!(by_id["data"]["items"].as_array().unwrap().len(), 1);
    let legacy_find = success(
        &vault,
        &["find", "Identifiers", "--space", first.as_str().unwrap()],
    );
    assert_eq!(legacy_find.as_array().unwrap().len(), 1);
    success(
        &vault,
        &[
            "capture",
            "update",
            id,
            "--remove-space",
            first.as_str().unwrap(),
        ],
    );
    success(
        &vault,
        &[
            "capture",
            "update",
            id,
            "--add-space",
            first.as_str().unwrap(),
        ],
    );
    let legacy = success(&vault, &["capture", "get", id]);
    assert_eq!(
        legacy["data"]["items"][0]["capture"]["spaces"],
        json!(["Second", "Renamed"])
    );
}

#[test]
fn space_ids_are_consistent_across_a_large_page() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    for n in 0..100 {
        store
            .call(
                "save",
                &json!({"title":format!("Page item {n}"),"spaces":["Shared"]}),
            )
            .unwrap();
    }
    let id = store.space_identities().unwrap()["Shared"].clone();
    drop(store);
    let page = success(&vault, &["capture", "list", "--limit", "100", "--json"]);
    let captures = page["data"]["captures"].as_array().unwrap();
    assert_eq!(captures.len(), 100);
    assert!(captures
        .iter()
        .all(|capture| capture["spaceIds"] == json!([id]) && capture["primarySpaceId"] == id));
}

#[test]
fn public_triage_roundtrip_preserves_internal_archive() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let saved = store
        .call("save", &json!({"title":"Triage roundtrip"}))
        .unwrap();
    let id = saved["id"].as_str().unwrap();
    for (input, expected, internal) in [
        ("later", "later", "later"),
        ("archived", "archived", "archive"),
        ("archive", "archived", "archive"),
        ("inbox", "inbox", "inbox"),
    ] {
        let update = success(&vault, &["capture", "update", id, "--triage", input]);
        assert_eq!(update["data"]["capture"]["triage"], expected);
        assert_eq!(
            store.call("read", &json!({"id":id})).unwrap()["triage"],
            internal
        );
        assert_eq!(
            success(&vault, &["capture", "get", id, "--json"])["data"]["items"][0]["capture"]
                ["triage"],
            expected
        );
        assert_eq!(
            success(&vault, &["capture", "list", "--triage", expected, "--json"])["data"]["captures"]
                [0]["triage"],
            expected
        );
        let find = success(
            &vault,
            &[
                "find",
                "Triage",
                "--triage",
                expected,
                "--include-context",
                "--json",
            ],
        );
        assert_eq!(find["data"]["items"][0]["capture"]["triage"], expected);
        assert_eq!(
            find["data"]["items"][0]["detail"]["metadata"]["state"]["triage"],
            expected
        );
        assert_eq!(
            find["data"]["interpretation"]["filters"]["triage"],
            expected
        );
    }
}

#[test]
fn documented_commands_and_aliases_use_the_explicit_vault() {
    let fixture = tempfile::tempdir().unwrap();
    let vault = fixture.path().join("vault");
    assert_eq!(
        success(&vault, &["vaults"])["data"]["vaults"],
        serde_json::json!([])
    );
    assert!(!vault.exists());
    let source = fixture.path().join("synthetic.txt");
    std::fs::write(&source, "Synthetic fixture").unwrap();
    assert_eq!(
        success(&vault, &["space", "create", "Research"])["data"]["outcome"],
        "created"
    );
    assert_eq!(
        success(&vault, &["space", "create", "Research"])["data"]["outcome"],
        "existing"
    );
    assert_eq!(
        success(&vault, &["spaces"])["data"]["spaces"][0]["name"],
        "Research"
    );

    let result = success(
        &vault,
        &[
            "file",
            source.to_str().unwrap(),
            "--space",
            "Research",
            "--tag",
            "fixture",
            "--tag",
            "old",
            "--no-enrich",
            "--request-id",
            "qa",
        ],
    );
    assert_eq!(result["command"], "capture.create");
    assert_eq!(result["schemaVersion"], "scrollable.cli/v1");
    assert_eq!(result["meta"]["requestId"], "qa");
    let capture = &result["data"]["capture"];
    let id = capture["id"].as_str().unwrap();
    let stored = Path::new(capture["primaryPath"].as_str().unwrap());
    assert!(stored.starts_with(vault.canonicalize().unwrap()));
    assert_eq!(std::fs::read(stored).unwrap(), b"Synthetic fixture");
    assert!(!run(
        &vault,
        &["file", source.to_str().unwrap(), "--space", "Unknown"]
    )
    .status
    .success());

    let edited = success(
        &vault,
        &[
            "edit",
            id,
            "--pin",
            "--title",
            "Synthetic capture",
            "--remove-tag",
            "OLD",
            "--add-tag",
            "second",
            "--triage",
            "archived",
        ],
    );
    assert_eq!(edited["data"]["capture"]["pinned"], true);
    assert_eq!(
        edited["data"]["capture"]["tags"],
        serde_json::json!(["fixture", "second"])
    );
    assert_eq!(edited["data"]["capture"]["triage"], "archived");
    let result = success(
        &vault,
        &[
            "list", "--pinned", "--tag", "fixture", "--tag", "second", "--space", "Research",
        ],
    );
    assert_eq!(result["page"]["total"], 1);
    assert_eq!(result["data"]["captures"][0]["id"], id);
    assert_eq!(
        success(&vault, &["search", "Synthetic"])["data"]["results"][0]["capture"]["id"],
        id
    );
    let partial = run(&vault, &["get", "missing", id]);
    assert!(!partial.status.success());
    let result = json_output(&partial);
    assert_eq!(result["data"]["items"][0]["ok"], false);
    assert_eq!(result["data"]["items"][1]["capture"]["id"], id);

    let comment = success(
        &vault,
        &["comment", "add", id, "--text", "Synthetic comment"],
    );
    assert_eq!(comment["data"]["comment"]["text"], "Synthetic comment");
    let comments = success(&vault, &["comment", "list", id]);
    assert_eq!(comments["data"]["comments"].as_array().unwrap().len(), 1);
    assert_eq!(
        success(&vault, &["tags"])["data"]["tags"],
        serde_json::json!(["fixture", "second"])
    );
    let stats = success(&vault, &["stats"]);
    assert_eq!(stats["data"]["captureCount"], 1);
    assert_eq!(stats["data"]["pinnedCount"], 1);
    assert_eq!(stats["data"]["byType"]["file"], 1);
    assert_eq!(
        success(&vault, &["vaults"])["data"]["vaults"]
            .as_array()
            .unwrap()
            .len(),
        1
    );
}

#[test]
fn pagination_validation_and_legacy_output() {
    let vault = tempfile::tempdir().unwrap();
    let vault = vault.path();
    let older = success(
        vault,
        &["note", "--title", "Older", "--body", "Legacy raw body"],
    );
    let newer = success(vault, &["note", "--title", "Newer", "--body", "Second"]);
    assert_eq!(older["kind"], "note");
    let legacy = success(vault, &["find", "--limit", "2"]);
    assert!(legacy.is_array());
    assert_eq!(
        success(vault, &["read", older["id"].as_str().unwrap()])["body"],
        "Legacy raw body"
    );

    let first = success(
        vault,
        &["capture", "list", "--limit", "1", "--order", "asc"],
    );
    assert_eq!(first["data"]["captures"][0]["id"], older["id"]);
    assert!(first["data"]["captures"][0].get("body").is_none());
    let cursor = first["page"]["nextCursor"].as_str().unwrap();
    let second = success(
        vault,
        &["list", "--limit", "1", "--order", "asc", "--cursor", cursor],
    );
    assert_eq!(second["data"]["captures"][0]["id"], newer["id"]);
    assert_eq!(second["page"]["hasMore"], false);
    assert!(
        !run(vault, &["list", "--tag", "changed", "--cursor", cursor])
            .status
            .success()
    );
    assert!(!run(vault, &["list", "--limit", "0"]).status.success());
    assert!(!run(
        vault,
        &["edit", older["id"].as_str().unwrap(), "--pin", "--no-pin"]
    )
    .status
    .success());
    assert!(!Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .arg("list")
        .output()
        .unwrap()
        .status
        .success());
}

#[test]
fn explicit_json_read_commands_match_reference_envelope_shapes() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let saved = store
        .call(
            "save",
            &json!({"title":"Synthetic QA note",
        "body":"Synthetic apple note","tags":["qa"],"spaces":["QA Space"]}),
        )
        .unwrap();
    let id = saved["id"].as_str().unwrap();

    let found = success(
        &vault,
        &[
            "find",
            "Synthetic",
            "--words-only",
            "--include-context",
            "--json",
        ],
    );
    assert_eq!(found["command"], "capture.find");
    assert_eq!(
        found["page"],
        json!({"returned":1,"total":1,"hasMore":false,"nextCursor":null})
    );
    let item = &found["data"]["items"][0];
    assert_eq!(item["capture"]["id"], id);
    assert_eq!(item["matchedBy"], "words");
    assert_eq!(item["matchedField"], "Title");
    assert_eq!(item["rank"], 1);
    assert_eq!(item["snippet"], "Synthetic apple note");
    assert_eq!(
        item["detail"]["context"]["sections"][0]["text"],
        "Synthetic apple note"
    );
    assert_eq!(
        found["data"]["interpretation"]["meaning"]["status"],
        "words_only"
    );
    assert!(item.get("confidence").is_none());

    let empty = success(&vault, &["find", "impossiblephrase", "--json"]);
    assert_eq!(empty["data"]["items"], json!([]));
    assert_eq!(
        empty["data"]["refinements"],
        json!({"tags":[],"types":[],"spaces":[]})
    );
    assert_eq!(
        empty["data"]["interpretation"]["meaning"]["status"],
        "not_ready"
    );
    let list = success(&vault, &["capture", "list", "--limit", "1", "--json"]);
    assert_eq!(list["data"]["captures"][0]["id"], id);
    assert_eq!(list["data"]["captures"][0]["commentCount"], 0);
    assert_eq!(list["data"]["captures"][0]["fileCount"], 1);
    let get = success(
        &vault,
        &[
            "capture",
            "get",
            id,
            "--include-content",
            "--compact",
            "--json",
        ],
    );
    assert_eq!(
        get["data"]["items"][0]["capture"]["content"]["note"],
        "Synthetic apple note"
    );
    assert_eq!(get["data"]["items"][0]["capture"]["fileCount"], 1);
    assert_eq!(
        get["data"]["items"][0]["capture"]["files"][0]["kind"],
        "note"
    );
    assert!(get["data"]["items"][0]["capture"].get("comments").is_none());
    assert!(success(&vault, &["find", "Synthetic"]).is_array());
}

#[test]
fn explicit_filters_resolve_names_and_count_refinements_before_paging() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    for (space, tag) in [("Research", "Alpha"), ("Personal", "Beta")] {
        store
            .call(
                "save",
                &json!({"title":format!("Sample {space}"),"spaces":[space],"tags":[tag]}),
            )
            .unwrap();
    }
    let run_find = success(
        &vault,
        &[
            "find",
            "Sample",
            "--json",
            "--compact",
            "--limit",
            "1",
            "--tag",
            "alpha",
            "--tag",
            "BETA",
            "--tag-match",
            "any",
        ],
    );
    assert_eq!(run_find["page"]["total"], 2);
    assert_eq!(
        run_find["data"]["refinements"]["tags"],
        json!([
            {"value":"Alpha","count":1},{"value":"Beta","count":1}
        ])
    );
    let list = success(
        &vault,
        &[
            "list",
            "--json",
            "--compact",
            "--space",
            "research",
            "--space",
            "PERSONAL",
        ],
    );
    assert_eq!(list["page"]["total"], 2);
    let missing = run(&vault, &["find", "--json", "--space", "missing"]);
    assert!(!missing.status.success());
    assert_eq!(json_output(&missing)["error"]["code"], "not_found");
    assert!(success(&vault, &["find", "Sample"]).is_array());
}

#[test]
fn capabilities_is_vault_free_and_reports_only_working_commands() {
    let root = tempfile::tempdir().unwrap();
    let call = |arguments: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(arguments)
            .current_dir(root.path())
            .output()
            .unwrap()
    };
    let output = call(&["capabilities", "--json"]);
    assert!(output.status.success());
    let value = json_output(&output);
    assert_eq!(value["schemaVersion"], "scrollable.cli/v1");
    assert_eq!(value["command"], "capabilities");
    let commands = value["data"]["commands"].as_array().unwrap();
    assert_eq!(commands.len(), 32);
    for (path, access) in [
        ("capabilities", "none"),
        ("capture create", "vault.write"),
        ("capture open", "ui.open"),
        ("capture reveal", "ui.open"),
        ("capture pin", "vault.write"),
        ("capture submit", "vault.write"),
        ("capture similar", "vault.read"),
        ("capture unpin", "vault.write"),
        ("vault current", "vault.read"),
        ("index status", "vault.read"),
        ("index rebuild", "vault.write"),
        ("install cli", "none"),
        ("install completions", "none"),
        ("mcp serve", "vault.read"),
        ("mcp skill", "none"),
    ] {
        let command = commands.iter().find(|item| item["path"] == path).unwrap();
        assert_eq!(command["access"], access);
        assert_eq!(command["requiresVault"], access != "none");
    }
    let update = commands
        .iter()
        .find(|item| item["path"] == "capture update")
        .unwrap();
    let syntax = update["syntax"].as_str().unwrap();
    for flag in [
        "--description",
        "--source-app",
        "--quote-attribution",
        "--if-version",
    ] {
        assert!(syntax.contains(flag));
    }
    assert_eq!(update["aliases"][0], "edit");
    assert!(!call(&["capabilities", "--vault", "unwanted"])
        .status
        .success());
    assert!(!call(&["capabilities", "--format", "md"]).status.success());
    assert_eq!(std::fs::read_dir(root.path()).unwrap().count(), 0);
}

#[test]
fn capture_update_checks_versions_and_validates_the_whole_patch() {
    use serde_json::json;

    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let saved = store
        .call("save", &json!({"title":"Original","body":"Keep this body"}))
        .unwrap();
    let id = saved["id"].as_str().unwrap();
    let get = || {
        success(
            vault,
            &["capture", "get", id, "--json", "--include", "content"],
        )["data"]["items"][0]["capture"]
            .clone()
    };
    let initial = get();
    let version = initial["version"].as_i64().unwrap().to_string();
    let update = success(
        vault,
        &[
            "capture",
            "update",
            id,
            "--json",
            "--if-version",
            &version,
            "--description",
            "Synthetic description",
            "--source-app",
            "Fixture app",
            "--source-url",
            "https://example.invalid/source",
            "--pin",
            "--add-tag",
            "synthetic",
        ],
    );
    assert_eq!(update["data"]["capture"]["source"]["app"], "Fixture app");
    assert_eq!(
        update["data"]["capture"]["description"],
        "Synthetic description"
    );
    let updated = get();
    assert_eq!(updated["content"]["note"], "Keep this body");
    assert_eq!(updated["source"]["url"], "https://example.invalid/source");
    assert_eq!(updated["pinned"], true);
    assert_eq!(updated["tags"], json!(["synthetic"]));
    assert!(updated["version"].as_i64() > initial["version"].as_i64());

    for (flags, status, code) in [
        (
            &["--if-version", &version, "--title", "Stale"][..],
            5,
            "conflict",
        ),
        (&["--if-version", "-1", "--pin"], 2, "invalid_usage"),
        (
            &["--if-version", "9223372036854775808", "--pin"],
            2,
            "invalid_usage",
        ),
        (&["--if-version", &version], 2, "invalid_usage"),
        (
            &["--quote-attribution", "Someone", "--no-pin"],
            2,
            "invalid_field",
        ),
        (
            &["--source-url", "ftp://example.invalid", "--no-pin"],
            2,
            "invalid_field",
        ),
        (
            &["--source-url", "https://user@example.invalid", "--no-pin"],
            2,
            "invalid_field",
        ),
        (
            &["--triage", "invalid", "--description", "Rejected"],
            2,
            "invalid_input",
        ),
        (
            &["--add-space", "Missing", "--description", "Rejected"],
            3,
            "not_found",
        ),
    ] {
        let mut args = vec!["capture", "update", id, "--json"];
        args.extend_from_slice(flags);
        let output = run(vault, &args);
        assert_eq!(output.status.code(), Some(status), "{flags:?}");
        let error = json_output(&output)["error"].clone();
        assert_eq!(error["code"], code);
        if code == "conflict" {
            assert_eq!(error["details"]["id"], id);
            assert_eq!(error["details"]["expectedVersion"], initial["version"]);
            assert_eq!(error["details"]["currentVersion"], updated["version"]);
        }
        assert_eq!(get(), updated);
    }
    let missing = run(vault, &["capture", "update", "unknown", "--pin", "--json"]);
    assert_eq!(missing.status.code(), Some(3));
    assert_eq!(json_output(&missing)["error"]["code"], "not_found");

    success(
        vault,
        &[
            "capture",
            "update",
            id,
            "--description",
            "",
            "--source-app",
            "",
            "--source-url",
            "",
        ],
    );
    let cleared = get();
    assert!(cleared["description"].is_null());
    assert!(cleared["source"].is_null());

    for blank in ["", "   "] {
        let update = success(
            vault,
            &["capture", "update", id, "--title", blank, "--json"],
        );
        assert!(update["data"]["capture"].get("title").is_none());
        let capture = get();
        assert!(capture.get("title").is_none());
        assert_eq!(capture["content"]["note"], "Keep this body");
    }
    let hits = success(vault, &["find", "Keep", "--words-only", "--json"]);
    assert!(hits["data"]["items"][0]["capture"].get("title").is_none());
    let search = success(
        vault,
        &["capture", "search", "Keep", "--words-only", "--json"],
    );
    assert!(search["data"]["results"][0]["capture"].get("title").is_none());
    let exchange = tempfile::tempdir().unwrap();
    let sync = json!({"path":exchange.path()});
    store.call("sync", &sync).unwrap();
    let replica_dir = tempfile::tempdir().unwrap();
    let replica = scrollable::Store::open(replica_dir.path()).unwrap();
    assert_eq!(replica.call("sync", &sync).unwrap()["applied"], 1);
    let mirrored = replica.call("read", &json!({"id":id})).unwrap();
    assert_eq!(mirrored["title"], "");
    assert_eq!(mirrored["body"], "Keep this body");
    success(vault, &["capture", "update", id, "--title", " Restored ", "--json"]);
    assert_eq!(get()["title"], "Restored");

    let quote = store
        .call(
            "save",
            &json!({"kind":"quote","title":"Quote","body":"Synthetic quote"}),
        )
        .unwrap();
    let quote_id = quote["id"].as_str().unwrap();
    let attributed = success(
        vault,
        &[
            "capture",
            "update",
            quote_id,
            "--quote-attribution",
            "A. Writer",
        ],
    );
    assert_eq!(
        attributed["data"]["capture"]["quoteAttribution"],
        "A. Writer"
    );
    success(vault, &["edit", quote_id, "--quote-attribution", ""]);
    let quote = store.call("read", &json!({"id":quote_id})).unwrap();
    assert!(quote["attribution"].is_null());
    assert_eq!(quote["body"], "Synthetic quote");
}

#[test]
fn capture_pin_aliases_update_existing_ids_and_distinguish_errors() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let saved = store
        .call(
            "save",
            &json!({"title":"Keep","body":"Body","tags":["old"]}),
        )
        .unwrap();
    let id = saved["id"].as_str().unwrap();

    let output = success(&vault, &["capture", "pin", id, "--json"]);
    assert_eq!(output["command"], "capture.pin");
    assert_eq!(output["data"]["capture"]["pinned"], true);
    let missing = run(&vault, &["capture", "unpin", "--json"]);
    assert_eq!(missing.status.code(), Some(2));
    assert_eq!(json_output(&missing)["error"]["code"], "invalid_input");
    let unknown = run(&vault, &["capture", "pin", "unknown", "--json"]);
    assert_eq!(unknown.status.code(), Some(3));
    assert_eq!(json_output(&unknown)["error"]["code"], "not_found");
    let unrelated_flag = run(
        &vault,
        &["capture", "unpin", id, "--title", "other", "--json"],
    );
    assert_eq!(unrelated_flag.status.code(), Some(2));
    let current = store.call("read", &json!({"id":id})).unwrap();
    assert_eq!(current["favorite"], true);
    assert_eq!(current["tags"], saved["tags"]);
    let output = success(&vault, &["capture", "unpin", id]);
    assert_eq!(output["command"], "capture.unpin");
    assert_eq!(output["data"]["capture"]["pinned"], false);
    let mut unpinned = store.call("read", &json!({"id":id})).unwrap();
    assert!(unpinned["updated_at"].as_i64() > current["updated_at"].as_i64());
    success(&vault, &["capture", "unpin", id]);
    assert_eq!(store.call("read", &json!({"id":id})).unwrap(), unpinned);
    unpinned["updated_at"] = saved["updated_at"].clone();
    assert_eq!(unpinned, saved);
}

#[test]
fn get_batch_preserves_order_and_distinguishes_partial_and_required_results() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("vault");
    let store = scrollable::Store::open(&vault).unwrap();
    let a = store
        .call("save", &json!({"title":"A","body":"Stored note"}))
        .unwrap();
    let b = store
        .call(
            "save",
            &json!({"title":"B","kind":"link","url":"https://example.invalid"}),
        )
        .unwrap();
    let a = a["id"].as_str().unwrap();
    let b = b["id"].as_str().unwrap();
    let args = [
        "capture",
        "get",
        b,
        "missing",
        a,
        b,
        "--format",
        "json",
        "--include",
        "context",
    ];
    let partial = run(&vault, &args);
    assert_eq!(partial.status.code(), Some(6));
    let shorthand_json = run(
        &vault,
        &[
            "capture",
            "get",
            b,
            "missing",
            a,
            b,
            "--json",
            "--include",
            "context",
        ],
    );
    assert_eq!(shorthand_json.status.code(), Some(6));
    assert_eq!(
        json_output(&shorthand_json)["data"],
        json_output(&partial)["data"]
    );
    let value = json_output(&partial);
    assert_eq!(value["error"]["code"], "partial_failure");
    assert_eq!(value["error"]["details"]["failedCount"], 1);
    let items = value["data"]["items"].as_array().unwrap();
    assert_eq!(
        items.iter().map(|item| &item["id"]).collect::<Vec<_>>(),
        vec![&json!(b), &json!("missing"), &json!(a), &json!(b)]
    );
    assert_eq!(items[0]["capture"]["context"]["sections"], json!([]));
    assert_eq!(items[1]["error"]["code"], "not_found");
    assert_eq!(
        items[2]["capture"]["context"]["sections"][0]["text"],
        "Stored note"
    );

    let mut required = args.to_vec();
    required.push("--require-all");
    let required = run(&vault, &required);
    assert_eq!(required.status.code(), Some(3));
    let value = json_output(&required);
    assert_eq!(value["error"]["code"], "not_found");
    assert_eq!(value["error"]["details"]["id"], "missing");
    assert!(value["data"].is_null());
    assert_eq!(
        run(&vault, &["get", "missing", "--json"]).status.code(),
        Some(3)
    );
    let all_missing = run(&vault, &["get", "missing", "also-missing", "--json"]);
    assert_eq!(all_missing.status.code(), Some(3));
    let all_missing = json_output(&all_missing);
    assert_eq!(all_missing["error"]["code"], "not_found");
    assert_eq!(all_missing["error"]["details"]["failedCount"], 2);
    assert_eq!(all_missing["data"]["items"].as_array().unwrap().len(), 2);

    let bad = run(&vault, &["get", a, "--include", "unknown", "--json"]);
    assert_eq!(bad.status.code(), Some(2));
    assert_eq!(json_output(&bad)["error"]["code"], "invalid_input");
    let legacy = success(&vault, &["get", a, "--include-content"]);
    assert_eq!(legacy["data"]["items"][0]["capture"]["body"], "Stored note");
}

#[test]
fn json_read_envelopes_echo_request_and_report_typed_paging_errors() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(root.path()).unwrap();
    store
        .call("save", &json!({"title":"One","body":"Search Example"}))
        .unwrap();
    store
        .call("save", &json!({"title":"Two","body":"Search Example"}))
        .unwrap();
    let path = root.path();
    let found = success(
        path,
        &[
            "capture",
            "find",
            "Example",
            "--words-only",
            "--request-id",
            "trace",
            "--json",
        ],
    );
    assert_eq!(found["requestId"], "trace");
    assert_eq!(found["meta"]["requestId"], "trace");
    assert_eq!(found["page"]["returned"], 2);
    assert_eq!(found["data"]["items"][0]["matchedField"], "Content");
    let bad = run(path, &["list", "--limit", "0", "--json"]);
    assert_eq!(bad.status.code(), Some(2));
    assert_eq!(
        json_output(&bad)["error"]["details"],
        json!({"minimum":1,"maximum":200})
    );
    let bad = run(path, &["find", "Example", "--cursor", "invalid", "--json"]);
    assert_eq!(bad.status.code(), Some(2));
    assert_eq!(json_output(&bad)["error"]["code"], "invalid_input");
    let unknown = run(path, &["list", "--space", "absent", "--json"]);
    assert_eq!(unknown.status.code(), Some(3));
    assert_eq!(json_output(&unknown)["error"]["code"], "not_found");
}

#[test]
fn get_context_keeps_saved_body_and_reader_text_separate() {
    use serde_json::json;
    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    let url = "https://example.invalid/page";
    let capture = store.call("save", &json!({"title":"Article","kind":"link","url":url,
        "body":"My notes","reader_article":{"source_url":url,"final_url":url,"text":"Saved reader text"}})).unwrap();
    let id = capture["id"].as_str().unwrap();
    let output = success(
        vault.path(),
        &["get", id, "--json", "--include", "context", "--compact"],
    );
    let capture = &output["data"]["items"][0]["capture"];
    assert_eq!(capture["source"]["url"], url);
    assert_eq!(capture["context"]["sections"][0]["text"], "My notes");
    assert_eq!(
        capture["context"]["sections"][1]["text"],
        "Saved reader text"
    );
    assert!(capture.get("comments").is_none());
}

#[test]
fn link_reads_preserve_preferences_and_support_markdown_or_json() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path().join("library");
    let saved = success(
        &vault,
        &["note", "--title", "Paper", "--body", "Blue ink on linen"],
    );
    let id = saved["id"].as_str().unwrap();
    let uri = format!("scrollable://open/{id}");
    let plain = run(&vault, &["read", &uri]);
    assert!(plain.status.success());
    let markdown = String::from_utf8(plain.stdout).unwrap();
    assert!(markdown.contains("Blue ink on linen"));
    assert!(markdown.contains("Preference: neutral"));
    assert_eq!(
        run(&vault, &["read", &uri, "--md"]).stdout,
        markdown.as_bytes()
    );
    for link in [
        &uri,
        &format!("\u{72}esurf://open/{id}"),
        &format!("https://\u{72}esurf.so/open#{id}"),
    ] {
        let result = success(
            &vault,
            &["read", "--format", "json", link, "--request-id", "fixture"],
        );
        assert_eq!(result["command"], "link.read");
        assert_eq!(result["requestId"], "fixture");
        assert_eq!(result["data"]["link"], link.as_str());
        assert_eq!(result["data"]["markdown"], markdown.trim_end());
    }
    assert_eq!(success(&vault, &["read", id, "--json"])["id"], id);
    for (link, exit, code) in [
        ("\u{72}esurf://open/missing", 3, "not_found"),
        (
            "scrollable://handoff/00000000000000000000000000000000",
            3,
            "not_found",
        ),
        ("scrollable://handoff/bad", 2, "invalid_input"),
        ("file:///unrelated", 2, "invalid_input"),
    ] {
        let result = run(&vault, &["read", link, "--json"]);
        assert_eq!(result.status.code(), Some(exit));
        let output = json_output(&result);
        let error = &output["error"];
        assert_eq!(error["code"], code);
        if code == "not_found" {
            assert!(error.get("details").is_none());
        } else {
            assert_eq!(error["details"]["uri"], link);
        }
        if link.contains("/handoff/") && code == "not_found" {
            let message = error["message"].as_str().unwrap();
            assert!(message.contains("another library") && message.contains("30 days"));
        }
    }
    let absent = root.path().join("absent");
    assert!(!run(&absent, &["read", &uri]).status.success());
    assert!(!absent.exists());
}

#[test]
fn agent_guide_is_available_without_a_vault() {
    let guide = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_scrollable"))
            .args(args)
            .output()
            .unwrap()
    };
    let full = guide(&["mcp", "skill"]);
    let body = guide(&["mcp", "skill", "--body"]);
    assert!(full.status.success() && body.status.success());
    assert!(full.stdout.starts_with(&body.stdout));
    assert!(full.stdout.len() > body.stdout.len());
    assert!(String::from_utf8(body.stdout)
        .unwrap()
        .contains("scrollable_find_meaning"));
    assert!(!guide(&["mcp", "skill", "--unknown"]).status.success());
}

#[test]
fn find_matches_and_updates_capture_source_metadata() {
    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let created = success(
        vault,
        &[
            "capture",
            "create",
            "--title",
            "Metadata fixture",
            "--body",
            "ceruleanbody",
            "--description",
            "violetcaption",
            "--source-app",
            "magentaeditor",
            "--source-url",
            "https://example.invalid/provenance",
            "--json",
        ],
    );
    let id = created["data"]["capture"]["id"].as_str().unwrap();
    let search = |query| success(vault, &["find", query, "--words-only", "--json"]);
    for query in ["violetcap", "magentaed", "ceruleanbody violetcaption"] {
        assert_eq!(search(query)["data"]["items"][0]["capture"]["id"], id);
    }
    let found = search("ceruleanbody");
    let found_capture = &found["data"]["items"][0]["capture"];
    let initial = success(vault, &["capture", "get", id, "--json"]);
    let version = initial["data"]["items"][0]["capture"]["version"]
        .as_i64()
        .unwrap();
    assert_eq!(found_capture["version"], version);
    assert_eq!(found_capture["source"]["kind"], "url");
    assert_eq!(found_capture["source"]["domain"], "example.invalid");
    assert_eq!(found_capture["source"]["app"], "magentaeditor");
    assert_eq!(
        found_capture["source"]["url"],
        "https://example.invalid/provenance"
    );
    assert_eq!(found_capture["fileCount"], 1);
    let store = scrollable::Store::open(vault).unwrap();
    store
        .call(
            "receipt_update",
            &serde_json::json!({"id":id,"if_version":version,"user_note":"A separate note"}),
        )
        .unwrap();
    for annotation in [
        serde_json::json!({"id":id,"kind":"comment","text":"A comment"}),
        serde_json::json!({"id":id,"kind":"highlight","text":"","quote":"cerulean","start":0,"length":8}),
    ] {
        store.call("add_annotation", &annotation).unwrap();
    }
    let contextual = success(
        vault,
        &["find", "ceruleanbody", "--include", "context", "--json"],
    );
    let item = &contextual["data"]["items"][0];
    assert_eq!(item["capture"]["userNote"], "A separate note");
    let detail = &item["detail"];
    assert_eq!(item["capture"]["commentCount"], 2);
    assert_eq!(detail["comments"].as_array().unwrap().len(), 2);
    assert_eq!(detail["comments"][0]["isHighlight"], false);
    assert_eq!(detail["comments"][1]["isHighlight"], true);
    assert_eq!(detail["annotations"][1]["quote"], "cerulean");
    assert_eq!(detail["context"]["sections"][0]["fileId"], "note");
    let file = &detail["files"][0];
    assert_eq!(file["id"], "note");
    assert_eq!(file["sizeBytes"], "ceruleanbody".len());
    assert_eq!(file["mimeType"], "text/markdown");
    success(
        vault,
        &[
            "capture",
            "update",
            id,
            "--description",
            "",
            "--source-app",
            "emeraldeditor",
            "--json",
        ],
    );
    let stale = run(
        vault,
        &[
            "capture",
            "update",
            id,
            "--if-version",
            &version.to_string(),
            "--title",
            "Stale title",
            "--json",
        ],
    );
    assert_eq!(stale.status.code(), Some(5));
    assert_eq!(json_output(&stale)["error"]["code"], "conflict");
    for query in ["violetcaption", "magentaeditor"] {
        assert_eq!(search(query)["data"]["items"], serde_json::json!([]));
    }
    assert_eq!(
        search("emeraldeditor ceruleanbody")["data"]["items"][0]["capture"]["id"],
        id
    );
}

#[test]
fn index_commands_repair_derived_data_and_roll_back_on_failure() -> anyhow::Result<()> {
    use rusqlite::{params, Connection};
    use serde_json::json;

    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let missing = run(&vault, &["index", "status", "--json"]);
    assert_eq!(missing.status.code(), Some(7));
    assert_eq!(json_output(&missing)["error"]["code"], "vault_unavailable");
    assert!(!vault.exists());
    let store = scrollable::Store::open(&vault)?;
    let status = || success(&vault, &["index", "status", "--json"])["data"].clone();
    assert_eq!(status()["liveCaptureCount"], 0);
    assert_eq!(status()["upToDate"], true);
    let article = json!({"source_url":"https://example.invalid/start","final_url":"https://example.invalid/end","text":"obsidianreader"});
    let indexed = store.call("save", &json!({"title":"Article","kind":"link","url":article["source_url"],"tags":["Quartz"],"reader_article":article}))?;
    let missing = store.call("agent_create", &json!({"title":"Note","kind":"note","body":"granitebody","description":"jadecaption","source_app":"ambereditor"}))?;
    let trash = store.call("save", &json!({"title":"Trash","body":"sapphirerecovery"}))?;
    store.call("update", &json!({"id":trash["id"],"trashed":true}))?;
    let source = store.call("read", &json!({"id":missing["id"]}))?;
    assert_eq!(status()["indexedCaptureCount"], 2);

    let db = Connection::open(vault.join("scrollable.sqlite3"))?;
    db.execute(
        "DELETE FROM capture_search WHERE rowid=(SELECT seq FROM captures WHERE id=?)",
        [missing["id"].as_str().unwrap()],
    )?;
    db.execute("UPDATE reader_article_search SET text='stalereader' WHERE rowid=(SELECT seq FROM captures WHERE id=?)", [indexed["id"].as_str().unwrap()])?;
    db.execute_batch(
        "INSERT INTO capture_search(rowid,body) VALUES(777,'orphaned'); DELETE FROM capture_tags;",
    )?;
    let before = status();
    for key in [
        "missingCaptureCount",
        "staleCaptureCount",
        "orphanedEntryCount",
    ] {
        assert_eq!(before[key], 1);
    }
    assert_eq!(before["organizationStale"], true);
    assert_eq!(before["upToDate"], false);

    db.execute_batch("CREATE TRIGGER block_tag_rebuild BEFORE INSERT ON capture_tags BEGIN SELECT raise(ABORT,'fixture failure'); END;")?;
    let failed = run(&vault, &["index", "rebuild", "--json"]);
    assert_eq!(failed.status.code(), Some(1));
    assert_eq!(json_output(&failed)["error"]["code"], "command_failed");
    assert_eq!(status(), before);
    assert_eq!(
        store.call("list_ids", &json!({"query":"stalereader"}))?,
        json!([indexed["id"]])
    );
    db.execute_batch("DROP TRIGGER block_tag_rebuild;")?;

    let rebuilt = success(
        &vault,
        &[
            "index",
            "rebuild",
            "--format",
            "json",
            "--request-id",
            "fix-fixture",
        ],
    );
    assert_eq!(rebuilt["command"], "index.rebuild");
    assert_eq!(rebuilt["requestId"], "fix-fixture");
    assert_eq!(rebuilt["data"]["indexedCaptureCount"], 2);
    let after = status();
    assert_eq!(after["upToDate"], true);
    assert_eq!(after["lastReconciledAt"], rebuilt["data"]["rebuiltAt"]);
    for term in ["granitebody", "jadecaption", "ambereditor"] {
        assert_eq!(
            store.call("list_ids", &json!({"query":term}))?,
            json!([missing["id"]])
        );
    }
    assert_eq!(
        store.call(
            "list_ids",
            &json!({"query":"obsidianreader","tag":"Quartz"})
        )?,
        json!([indexed["id"]])
    );
    assert_eq!(
        store.call("list_ids", &json!({"query":"stalereader"}))?,
        json!([])
    );
    assert_eq!(
        store.call(
            "list_ids",
            &json!({"query":"sapphirerecovery","scope":"trash"})
        )?,
        json!([trash["id"]])
    );
    assert_eq!(store.call("read", &json!({"id":missing["id"]}))?, source);

    let repeat = run(&vault, &["index", "rebuild", "--md"]);
    assert!(repeat.status.success());
    assert!(String::from_utf8(repeat.stdout)?.contains("Rebuilt 2 captures."));
    assert_eq!(status()["upToDate"], true);
    let invalid = run(&vault, &["index", "status", "unexpected", "--json"]);
    assert_eq!(invalid.status.code(), Some(2));
    assert_eq!(json_output(&invalid)["error"]["code"], "invalid_usage");
    let changed = "renewedcaption";
    db.execute(
        "UPDATE capture_source_metadata SET description=? WHERE capture_id=?",
        params![changed, missing["id"].as_str().unwrap()],
    )?;
    assert_eq!(
        store.call("list_ids", &json!({"query":changed}))?,
        json!([missing["id"]])
    );
    assert_eq!(
        store.call("list_ids", &json!({"query":"jadecaption"}))?,
        json!([])
    );
    Ok(())
}

#[test]
fn vault_current_keeps_identity_across_rename_backup_and_explicit_selection() -> anyhow::Result<()>
{
    use scrollable::Store;
    use serde_json::json;
    use std::fs;

    let root = tempfile::tempdir()?;
    let original = root.path().join("Research α");
    let other = root.path().join("Other");
    let renamed = root.path().join("Renamed");
    let backup = root.path().join("Backup");
    let run_without_selection = |vault: Option<&Path>| {
        let mut command = Command::new(env!("CARGO_BIN_EXE_scrollable"));
        command.args(["vault", "current", "--json"]);
        if let Some(vault) = vault {
            command.env("SCROLLABLE_VAULT", vault);
        } else {
            command.env_remove("SCROLLABLE_VAULT");
        }
        command.output().unwrap()
    };
    let unselected = run_without_selection(None);
    assert_eq!(unselected.status.code(), Some(7));
    let missing = run(&original, &["vault", "current", "--json"]);
    assert_eq!(missing.status.code(), Some(7));
    assert!(!original.exists());
    fs::create_dir(&original)?;
    let invalid = run(&original, &["vault", "current", "--json"]);
    assert_eq!(invalid.status.code(), Some(1));
    assert_eq!(json_output(&invalid)["error"]["code"], "vault_invalid");
    let store = Store::open(&original)?;
    let data = success(
        &original,
        &["vault", "current", "--json", "--request-id", "fixture"],
    );
    let id = data["data"]["id"].as_str().unwrap();
    assert_eq!(data["requestId"], "fixture");
    assert_eq!(data["meta"]["vaultId"], id);
    assert_eq!(data["data"]["name"], "Research α");
    assert_eq!(data["data"]["schemaVersion"], 38);
    assert_eq!(data["data"]["environment"], "custom");
    assert_eq!(data["data"]["path"], json!(original.canonicalize()?));
    assert!(id.starts_with("vault_") && id.len() == 38);
    store.call("backup", &json!({"path":backup}))?;
    drop(store);
    fs::rename(&original, &renamed)?;
    let database = renamed.join("scrollable.sqlite3");
    let before = fs::read(&database)?;
    let env_target = run_without_selection(Some(&renamed));
    assert!(env_target.status.success());
    let moved = json_output(&env_target);
    assert_eq!(moved["data"]["id"], id);
    assert_eq!(moved["data"]["name"], "Research α");
    assert_eq!(moved["data"]["path"], json!(renamed.canonicalize()?));
    assert_eq!(fs::read(&database)?, before);
    assert_eq!(
        success(&backup, &["vault", "current", "--json"])["data"]["id"],
        id
    );
    Store::open(&other)?;
    let explicit = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .env("SCROLLABLE_VAULT", &renamed)
        .args(["vault", "current", "--format", "json", "--vault"])
        .arg(&other)
        .output()?;
    assert!(explicit.status.success());
    assert_ne!(json_output(&explicit)["data"]["id"], id);
    let pretty = run(&renamed, &["vault", "current", "--md"]);
    assert!(pretty.status.success());
    assert!(String::from_utf8(pretty.stdout)?.contains("Research α (custom)"));
    #[cfg(unix)]
    {
        let alias = root.path().join("Alias");
        std::os::unix::fs::symlink(&renamed, &alias)?;
        assert_eq!(
            success(&alias, &["vault", "current", "--json"])["data"],
            moved["data"]
        );
    }
    Ok(())
}

#[test]
fn capture_ui_checks_permission_id_and_primary_before_dispatch() -> anyhow::Result<()> {
    use scrollable::Store;
    use serde_json::json;
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let note = store.call(
        "save",
        &json!({"title":"Open fixture","body":"Fixture body"}),
    )?;
    let note = note["id"].as_str().unwrap();
    for action in ["open", "reveal"] {
        let denied = run(
            &vault,
            &["capture", action, note, "--non-interactive", "--json"],
        );
        assert_eq!(denied.status.code(), Some(4));
        assert_eq!(
            json_output(&denied)["error"]["code"],
            "interaction_required"
        );
        let absent = run(
            &vault,
            &[
                "capture",
                action,
                "absent",
                "--non-interactive",
                "--allow-ui",
                "--json",
            ],
        );
        assert_eq!(absent.status.code(), Some(3));
        assert_eq!(json_output(&absent)["error"]["code"], "not_found");
    }
    let primary = |id| {
        run(
            &vault,
            &[
                "capture",
                "reveal",
                id,
                "--file",
                "primary",
                "--allow-ui",
                "--json",
            ],
        )
    };
    let file_missing = primary(note);
    assert_eq!(file_missing.status.code(), Some(1));
    assert_eq!(
        json_output(&file_missing)["error"]["code"],
        "content_unavailable"
    );
    let invalid = run(
        &vault,
        &["capture", "reveal", note, "--file", "../outside", "--json"],
    );
    assert_eq!(invalid.status.code(), Some(2));
    assert_eq!(json_output(&invalid)["error"]["code"], "invalid_usage");
    #[cfg(unix)]
    {
        let outside = root.path().join("outside.txt");
        std::fs::write(&outside, "Fixture file")?;
        let capture = store.call(
            "save",
            &json!({"title":"Bad attachment","kind":"file","file":outside}),
        )?;
        let file = Path::new(capture["file"].as_str().unwrap());
        std::fs::remove_file(file)?;
        std::os::unix::fs::symlink(&outside, file)?;
        let rejected = primary(capture["id"].as_str().unwrap());
        assert_eq!(rejected.status.code(), Some(1));
        assert_eq!(
            json_output(&rejected)["error"]["code"],
            "content_unavailable"
        );
    }
    Ok(())
}

#[test]
fn find_response_budget_keeps_every_rank_and_cursor() {
    let vault = tempfile::tempdir().unwrap();
    let store = scrollable::Store::open(vault.path()).unwrap();
    for index in 0..4 {
        store.call("save", &serde_json::json!({
            "title":format!("Budget probe {index}"), "body":format!("budgetprobe {}", "e\u{301}".repeat(21_000))
        })).unwrap();
    }
    let args = [
        "find",
        "budgetprobe",
        "--json",
        "--include",
        "context",
        "--limit",
        "50",
    ];
    let mut seen = std::collections::HashSet::new();
    let mut next = None::<String>;
    for rank in 1..=4 {
        let mut page_args = args.to_vec();
        if let Some(cursor) = &next {
            page_args.extend(["--cursor", cursor]);
        }
        let reply = success(vault.path(), &page_args);
        let context = &reply["data"]["items"][0]["detail"]["context"];
        let section = &context["sections"][0];
        assert_eq!(context["complete"], false);
        assert_eq!(section["truncated"], true);
        assert_eq!(section["sizeBytes"], "budgetprobe ".len() + 21_000 * 3);
        assert_eq!(
            section["text"],
            format!(
                "budgetprobe {}",
                "e\u{301}".repeat(20_000 - "budgetprobe ".len())
            )
        );
        let item = &reply["data"]["items"][0];
        assert_eq!(item["rank"], rank);
        assert!(seen.insert(item["capture"]["id"].clone()));
        assert_eq!(reply["page"]["total"], 4);
        assert_eq!(reply["page"]["returned"], 1);
        assert_eq!(reply["page"]["hasMore"], rank < 4);
        next = reply["page"]["nextCursor"].as_str().map(str::to_owned);
        if rank < 4 {
            assert_eq!(reply["warnings"][0]["code"], "page_truncated");
            assert_eq!(
                reply["warnings"][0]["details"],
                serde_json::json!({"requested":50,"returned":1})
            );
            assert!(next.is_some());
        } else {
            assert_eq!(reply["warnings"], serde_json::json!([]));
            assert!(next.is_none());
        }
    }
}

#[test]
fn cursors_detect_result_changes_but_allow_unrelated_edits() {
    use serde_json::json;
    let root = tempfile::tempdir().unwrap();
    let vault = root.path();
    let store = scrollable::Store::open(vault).unwrap();
    let save = |title| {
        store
            .call("save", &json!({"title":title,"body":"Synthetic fixture"}))
            .unwrap()
    };
    let first = save("Cursorcheck Alpha");
    let second = save("Cursorcheck Beta");
    save("Cursorcheck Gamma");
    let outside = save("Outside query");

    let args = [
        "find",
        "Cursorcheck",
        "--order",
        "asc",
        "--sort",
        "created",
        "--limit",
        "1",
        "--json",
    ];
    let page = success(vault, &args);
    let cursor = page["page"]["nextCursor"].as_str().unwrap();
    let mut next = args.to_vec();
    next.extend(["--cursor", cursor]);

    store
        .call(
            "update",
            &json!({"id":outside["id"],"body":"Unrelated change"}),
        )
        .unwrap();
    store
        .call(
            "update",
            &json!({"id":second["id"],"title":"Cursorcheck Beta edit"}),
        )
        .unwrap();
    let continued = success(vault, &next);
    assert_eq!(continued["data"]["items"][0]["capture"]["id"], second["id"]);
    assert_eq!(continued["data"]["items"][0]["rank"], 2);

    store
        .call(
            "update",
            &json!({"id":first["id"],"title":"Removed from matches"}),
        )
        .unwrap();
    store
        .call(
            "update",
            &json!({"id":outside["id"],"title":"Cursorcheck replacement"}),
        )
        .unwrap();
    assert_eq!(
        success(vault, &args)["page"]["total"],
        page["page"]["total"]
    );
    let error = run(vault, &next);
    assert_eq!(error.status.code(), Some(5));
    let envelope = json_output(&error);
    assert_eq!(envelope["error"]["code"], "conflict");
    assert!(envelope["data"].is_null());

    let list_args = ["capture", "list", "--limit", "1", "--json"];
    let list = success(vault, &list_args);
    save("New capture");
    let mut next = list_args.to_vec();
    next.extend(["--cursor", list["page"]["nextCursor"].as_str().unwrap()]);
    assert_eq!(run(vault, &next).status.code(), Some(5));
}
