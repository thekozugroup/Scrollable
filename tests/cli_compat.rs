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
    assert_eq!(edited["data"]["capture"]["triage"], "archive");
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
