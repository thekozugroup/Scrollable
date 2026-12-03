mod mcp;
use anyhow::{bail, Context, Result};
use scrollable::Store;
use serde_json::{json, Value};
use std::{
    env,
    io::{self, Read},
    path::PathBuf,
};

const HELP: &str = "Usage: scrollable <command> --vault PATH [options]\n\nCommands:\n  find [QUERY] [--type KIND] [--space NAME] [--tag TAG] [--limit N] [--offset N]\n  read ID\n  note --title TITLE (--body TEXT | --stdin) [--space NAME] [--tag TAG]\n  link URL [--title TITLE] [--space NAME] [--tag TAG]\n  mcp serve [--allow-write] [--allow-add] [--allow-organize] [--allow-trash]\n  rpc\n\nHuman commands return JSON. MCP writes require --allow-write and enabled vault permissions.";
fn main() {
    if let Err(error) = run() {
        eprintln!("{error:#}");
        std::process::exit(1);
    }
}
fn run() -> Result<()> {
    let mut argv = env::args().skip(1).collect::<Vec<_>>();
    if argv.is_empty() || argv.iter().any(|a| a == "--help" || a == "-h") || argv[0] == "help" {
        println!("{HELP}");
        return Ok(());
    }
    let command = argv.remove(0);
    if command == "mcp" && argv.first().is_some_and(|s| s == "serve") {
        argv.remove(0);
    }
    let mut vault: Option<PathBuf> = None;
    let mut write = false;
    let mut add = false;
    let mut organize = false;
    let mut trash = false;
    let mut positional = Vec::new();
    let mut fields = serde_json::Map::new();
    let mut tags = Vec::new();
    let mut stdin = false;
    let mut args = argv.into_iter();
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--vault" => {
                if vault.is_some() {
                    bail!("duplicate --vault")
                }
                vault = Some(args.next().context("--vault requires a path")?.into());
            }
            "--allow-write" if command == "mcp" => write = true,
            "--allow-add" if command == "mcp" => add = true,
            "--allow-organize" if command == "mcp" => organize = true,
            "--allow-trash" if command == "mcp" => trash = true,
            "--json" if command != "rpc" && command != "mcp" => {}
            "--stdin" if command == "note" => stdin = true,
            "--title" | "--body" | "--space" | "--tag" | "--type" | "--limit" | "--offset"
            | "--preference" | "--scope" => {
                let value = args
                    .next()
                    .with_context(|| format!("{arg} requires a value"))?;
                let allowed = match arg.as_str() {
                    "--title" => command == "note" || command == "link",
                    "--body" => command == "note",
                    "--space" | "--tag" => ["find", "note", "link"].contains(&command.as_str()),
                    _ => command == "find",
                };
                if !allowed {
                    bail!("unknown argument: {arg}");
                }
                let key = match arg.as_str() {
                    "--type" => "kind",
                    _ => &arg[2..],
                };
                if key == "tag" && command != "find" {
                    tags.push(Value::String(value));
                    continue;
                }
                let value = if key == "limit" || key == "offset" {
                    json!(value
                        .parse::<u64>()
                        .context("expected nonnegative integer")?)
                } else {
                    json!(value)
                };
                if fields.insert(key.into(), value).is_some() {
                    bail!("duplicate {arg}");
                }
            }
            _ if arg.starts_with('-') => bail!("unknown argument: {arg}"),
            _ => positional.push(arg),
        }
    }
    let vault = vault.context("--vault is required")?;
    if stdin && fields.contains_key("body") {
        bail!("use --body or --stdin, not both");
    }
    if stdin {
        let mut input = String::new();
        io::stdin().read_to_string(&mut input)?;
        fields.insert("body".into(), json!(input));
    }
    if !tags.is_empty() {
        fields.insert("tags".into(), json!(tags));
    }
    let store = Store::open(&vault)?;
    if command == "rpc" {
        if !positional.is_empty() {
            bail!("unexpected argument");
        }
        let mut input = String::new();
        io::stdin().read_to_string(&mut input)?;
        let request: Value = serde_json::from_str(&input).context("invalid request JSON")?;
        let op = request
            .get("op")
            .and_then(Value::as_str)
            .context("op must be a string")?;
        let args = request
            .get("args")
            .filter(|v| v.is_object())
            .context("args must be an object")?;
        println!("{}", store.call(op, args)?);
        return Ok(());
    }
    if command == "mcp" {
        if !positional.is_empty() {
            bail!("unexpected argument");
        }
        let scoped = add || organize || trash;
        return mcp::serve(
            &store,
            &vault,
            mcp::Permissions {
                add: write && (!scoped || add),
                organize: write && (!scoped || organize),
                trash: write && (!scoped || trash),
            },
        );
    }
    let op = match command.as_str() {
        "find" => {
            if positional.len() > 1 {
                bail!("find accepts one query");
            }
            if let Some(q) = positional.first() {
                fields.insert("query".into(), json!(q));
            }
            "list"
        }
        "read" => {
            if positional.len() != 1 {
                bail!("read requires one capture ID");
            }
            fields.insert("id".into(), json!(positional[0]));
            "read"
        }
        "note" => {
            if !positional.is_empty()
                || !fields.contains_key("title")
                || !fields.contains_key("body")
            {
                bail!("note requires --title and --body or --stdin");
            }
            fields.insert("kind".into(), json!("note"));
            "save"
        }
        "link" => {
            if positional.len() != 1 {
                bail!("link requires one URL");
            }
            fields.insert("url".into(), json!(positional[0]));
            fields
                .entry("title")
                .or_insert_with(|| json!(positional[0]));
            fields.insert("kind".into(), json!("link"));
            "save"
        }
        _ => bail!("unknown command: {command}"),
    };
    println!(
        "{}",
        serde_json::to_string_pretty(&store.call(op, &Value::Object(fields))?)?
    );
    Ok(())
}
