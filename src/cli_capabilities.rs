//! Vault-independent discovery of Scrollable's public CLI.
use super::compatibility_usage;
use anyhow::{bail, Result};
use serde_json::{json, Value};

pub(super) fn envelope(command: &str, data: Value, error: Option<Value>) -> Value {
    let mut output = json!({
        "schemaVersion":"scrollable.cli/v1","command":command,"ok":error.is_none(),
        "data":data,"page":null,"warnings":[],"meta":{"cliVersion":env!("CARGO_PKG_VERSION")}
    });
    if let Some(error) = error {
        output["error"] = error;
    }
    output
}

pub(super) fn run(args: &[String]) -> Result<()> {
    match args {
        [] => {}
        [arg] if arg == "--json" => {}
        [arg, format] if arg == "--format" && format == "json" => {}
        [arg] if arg == "--help" || arg == "-h" => {
            println!("Usage: scrollable capabilities [--json | --format json]");
            return Ok(());
        }
        _ => bail!("invalid capabilities usage; use capabilities --json"),
    }

    let mut commands = Vec::new();
    for (path, syntax, formats, access) in commands_catalog() {
        let mut item = json!({"path":path,"syntax":if access == "none" {syntax.to_owned()}
            else {format!("{syntax} --vault PATH")},"outputFormats":formats,"access":access,
            "requiresVault":access != "none"});
        if path == "find" {
            item["syntax"] = json!(format!("{syntax} --vault PATH"));
            item["aliases"] = json!(["capture find"]);
            item["legacySyntax"] = json!("find [QUERY] --vault PATH [--type KIND] [--space NAME] [--tag NAME] [--preference VALUE] [--scope SCOPE] [--limit N] [--offset N]");
        }
        if path == "capture update" {
            item["aliases"] = json!(["edit"]);
        }
        commands.push(item);
    }
    println!(
        "{}",
        serde_json::to_string_pretty(&envelope(
            "capabilities",
            json!({
                "commands":commands,
                "aliases":{"list":"capture list","get":"capture get","search":"capture search",
                    "edit":"capture update","spaces":"space list","tags":"tag list",
                    "stats":"vault stats","vaults":"vault list","mcp":"mcp serve"},
                "outputFormats":["json","paths","json-rpc","md"],
                "writeRequirements":{
                    "cli":"Select a writable vault with --vault PATH. CLI writes have no MCP permission flag.",
                    "rpc":"Operation-dependent. Read a single JSON request from stdin.",
                    "mcp":"Read-only tools by default. Writes require --allow-write and enabled vault permissions. Scoped flags limit the write ceiling."
                }
            }),
            None
        ))?
    );
    Ok(())
}

type CommandInfo = (
    &'static str,
    &'static str,
    &'static [&'static str],
    &'static str,
);

pub(super) fn commands_catalog() -> [CommandInfo; 32] {
    [
        (
            "capabilities",
            "capabilities [--json | --format json]",
            &["json"][..],
            "none",
        ),
        (
            "find",
            compatibility_usage("capture.find"),
            &["json", "paths", "md"][..],
            "vault.read",
        ),
        (
            "read",
            "read ID | read LINK [--json | --md]",
            &["json", "md"][..],
            "vault.read",
        ),
        ("mcp skill", "mcp skill [--body]", &["md"][..], "none"),
        (
            "note",
            "note --title TITLE (--body TEXT | --stdin) [--tag NAME]... [--space NAME]",
            &["json"][..],
            "vault.write",
        ),
        (
            "link",
            "link URL [--title TITLE] [--tag NAME]... [--space NAME]",
            &["json"][..],
            "vault.write",
        ),
        (
            "file",
            compatibility_usage("capture.create"),
            &["json"][..],
            "vault.write",
        ),
        (
            "capture create",
            compatibility_usage("capture.note"),
            &["json"][..],
            "vault.write",
        ),
        (
            "capture submit",
            super::cli_submit::USAGE,
            &["json"][..],
            "vault.write",
        ),
        (
            "capture list",
            compatibility_usage("capture.list"),
            &["json", "paths", "md"][..],
            "vault.read",
        ),
        (
            "capture get",
            compatibility_usage("capture.get"),
            &["json", "md"][..],
            "vault.read",
        ),
        (
            "capture search",
            compatibility_usage("capture.search"),
            &["json", "md", "pretty"][..],
            "vault.read",
        ),
        (
            "capture similar",
            super::image_similarity::USAGE,
            &["json"][..],
            "vault.read",
        ),
        (
            "capture update",
            compatibility_usage("capture.update"),
            &["json"][..],
            "vault.write",
        ),
        (
            "capture open",
            compatibility_usage("capture.open"),
            &["pretty", "md", "json"][..],
            "ui.open",
        ),
        (
            "capture reveal",
            compatibility_usage("capture.reveal"),
            &["pretty", "md", "json"][..],
            "ui.open",
        ),
        (
            "capture pin",
            compatibility_usage("capture.pin"),
            &["json"][..],
            "vault.write",
        ),
        (
            "capture unpin",
            compatibility_usage("capture.unpin"),
            &["json"][..],
            "vault.write",
        ),
        (
            "comment add",
            compatibility_usage("comment.add"),
            &["json"][..],
            "vault.write",
        ),
        (
            "comment list",
            compatibility_usage("comment.list"),
            &["json"][..],
            "vault.read",
        ),
        (
            "space list",
            compatibility_usage("space.list"),
            &["json"][..],
            "vault.read",
        ),
        (
            "space create",
            compatibility_usage("space.create"),
            &["json"][..],
            "vault.write",
        ),
        (
            "tag list",
            compatibility_usage("tag.list"),
            &["json"][..],
            "vault.read",
        ),
        (
            "vault list",
            compatibility_usage("vault.list"),
            &["json"][..],
            "vault.read",
        ),
        (
            "vault current",
            compatibility_usage("vault.current"),
            &["pretty", "md", "json"][..],
            "vault.read",
        ),
        (
            "vault stats",
            compatibility_usage("vault.stats"),
            &["json"][..],
            "vault.read",
        ),
        (
            "index status",
            compatibility_usage("index.status"),
            &["pretty", "md", "json"][..],
            "vault.read",
        ),
        (
            "index rebuild",
            compatibility_usage("index.rebuild"),
            &["pretty", "md", "json"][..],
            "vault.write",
        ),
        (
            "install cli",
            super::cli_install::CLI_USAGE,
            &["pretty", "md", "json"],
            "none",
        ),
        (
            "install completions",
            super::cli_install::COMPLETIONS_USAGE,
            &["pretty", "md", "json"],
            "none",
        ),
        ("rpc", "rpc", &["json"][..], "vault.operation"),
        (
            "mcp serve",
            "mcp serve [--allow-write] [--allow-add] [--allow-organize] [--allow-trash]",
            &["json-rpc"][..],
            "vault.read",
        ),
    ]
}
