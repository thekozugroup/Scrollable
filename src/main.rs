mod cli_capabilities;
mod cli_completion_scripts;
mod cli_find;
mod cli_install;
mod cli_markdown;
mod cli_submit;
mod cli_ui;
mod image_similarity;
mod mcp;
mod mcp_connections;
use anyhow::{bail, ensure, Context, Result};
use scrollable::Store;
use serde_json::{json, Map, Value};
use std::{
    env,
    io::{self, Read},
    path::{Path, PathBuf},
};

const HELP: &str = "Usage: scrollable <command> --vault PATH [options]\n\nCommands:\n  find [QUERY] [--type KIND] [--space NAME] [--tag TAG] [--sort updated|opened] [--order asc|desc] [--limit N] [--offset N]\n  read ID | read LINK [--json | --md]\n  mcp skill [--body]\n  capabilities --json\n  note [--title TITLE] (--body TEXT | --stdin) [--space NAME] [--tag TAG]\n  link URL [--title TITLE] [--space NAME] [--tag TAG]\n  file PATH [--title TITLE] [--tag TAG] [--space NAME] [--create-spaces]\n  capture create (--body TEXT | --stdin) [--title TITLE]\n  capture list | get ID... | update ID | pin ID | unpin ID | search QUERY | submit --request PATH\n  capture open ID | reveal ID [--file primary]\n  capture similar ID [--space NAME|ID] [--preference like|dislike|neutral] [--limit N] [--mode visual|composition]\n  comment add ID --text TEXT | list ID\n  space list | create NAME\n  tag list\n  vault current | stats | list\n  index status | rebuild\n  install cli | completions\n  Aliases: list, get, edit, search, spaces, tags, stats, vaults\n  mcp serve [--allow-write] [--allow-add] [--allow-organize] [--allow-trash]\n  rpc\n\nHuman commands return JSON. MCP writes require --allow-write and enabled vault permissions.";
fn main() {
    if let Err(error) = run() {
        if let Some(error) = error.downcast_ref::<FilterParseError>() {
            eprintln!("{error}");
            std::process::exit(2);
        }
        eprintln!("{error:#}");
        std::process::exit(1);
    }
}
fn run() -> Result<()> {
    let mut argv = env::args().skip(1).collect::<Vec<_>>();
    if argv.first().is_some_and(|arg| arg == "capture")
        && argv.get(1).is_some_and(|arg| arg == "submit")
    {
        return cli_submit::run(&argv[2..]);
    }
    if argv.first().is_some_and(|v| v == "mcp") && argv.get(1).is_some_and(|v| v == "skill") {
        match &argv[2..] {
            [] => print!("{}", mcp::SKILL),
            [arg] if arg == "--body" => print!("{}", mcp::SKILL_BODY),
            [arg] if arg == "--help" || arg == "-h" => {
                println!("Usage: scrollable mcp skill [--body]")
            }
            _ => bail!("usage: scrollable mcp skill [--body]"),
        }
        return Ok(());
    }
    if argv.first().is_some_and(|arg| arg == "capabilities") {
        return cli_capabilities::run(&argv[1..]);
    }
    if argv.first().is_some_and(|arg| arg == "capture")
        && argv.get(1).is_some_and(|arg| arg == "similar")
    {
        return image_similarity::run_cli(&argv[2..]);
    }
    if argv.first().is_some_and(|arg| arg == "install") {
        return cli_install::run(&argv[1..]);
    }
    if argv.first().is_some_and(|arg| arg == "find") {
        let mut flags = argv[1..].iter().take_while(|arg| arg.as_str() != "--");
        let standalone_order = flags.clone().any(|arg| arg == "--order")
            && !flags
                .clone()
                .any(|arg| arg == "--sort" || arg == "--scope" || arg == "--preference");
        if standalone_order
            || flags.any(|arg| {
                matches!(
                    arg.as_str(),
                    "--json"
                        | "--md"
                        | "--format"
                        | "--paths"
                        | "--deleted"
                        | "--all-states"
                        | "--not-deleted"
                        | "--pinned"
                        | "--not-pinned"
                        | "--triage"
                        | "--tag-match"
                        | "--space-match"
                ) || arg.split_once('=').is_some_and(|(flag, _)| {
                    matches!(
                        flag,
                        "--type"
                            | "--tag"
                            | "--space"
                            | "--triage"
                            | "--tag-match"
                            | "--space-match"
                            | "--sort"
                            | "--order"
                    )
                })
            })
        {
            return run_compat(("capture.find", 1), &argv);
        }
    }
    if let Some(command) = compatibility_command(&argv) {
        return run_compat(command?, &argv);
    }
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
    let mut track_connection = true;
    let mut positional = Vec::new();
    let mut fields = serde_json::Map::new();
    let mut tags = Vec::new();
    let mut stdin = false;
    let mut args = argv.iter();
    while let Some(arg) = args.next() {
        match arg.as_str() {
            "--vault" => {
                if vault.is_some() {
                    bail!("duplicate --vault")
                }
                vault = Some(args.next().context("--vault requires a path")?.into());
            }
            "--storage" if command == "import-storage" => {
                let value = args.next().context("--storage requires a value")?;
                if fields.insert("storage".into(), json!(value)).is_some() {
                    bail!("duplicate --storage");
                }
            }
            "--allow-write" if command == "mcp" => write = true,
            "--allow-add" if command == "mcp" => add = true,
            "--allow-organize" if command == "mcp" => organize = true,
            "--allow-trash" if command == "mcp" => trash = true,
            "--no-connection-status" if command == "mcp" => track_connection = false,
            "--json" if command != "rpc" && command != "mcp" => {}
            "--stdin" if command == "note" => stdin = true,
            "--non-interactive" if command == "note" => {}
            "--type" | "--tag" | "--space" | "--sort" | "--order" if command == "find" => {
                let value = read_filter_value(
                    "capture.find",
                    std::slice::from_ref(&command),
                    arg,
                    None,
                    &mut args,
                )?;
                let key = match arg.as_str() {
                    "--type" => "kinds",
                    "--tag" => "tags",
                    "--space" => "spaces",
                    _ => {
                        fields.insert(arg[2..].into(), json!(value));
                        continue;
                    }
                };
                push(&mut fields, key, value);
            }
            "--title" | "--body" | "--space" | "--tag" | "--limit" | "--offset"
            | "--preference" | "--scope" => {
                let value = args
                    .next()
                    .with_context(|| format!("{arg} requires a value"))?;
                let allowed = match arg.as_str() {
                    "--title" => command == "note" || command == "link",
                    "--body" => command == "note",
                    "--space" | "--tag" => matches!(command.as_str(), "note" | "link"),
                    _ => command == "find",
                };
                if !allowed {
                    bail!("unknown argument: {arg}");
                }
                let key = &arg[2..];
                if key == "tag" {
                    tags.push(Value::String(value.to_owned()));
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
            _ => positional.push(arg.clone()),
        }
    }
    if command == "import-storage" {
        if positional.len() != 1 {
            bail!("import-storage requires one file");
        }
        fields.insert("file".into(), json!(positional[0]));
        println!("{}", scrollable::prepare_import_storage(&fields)?);
        return Ok(());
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
        if op == "mcp_connection_status" {
            let (active, recipients) = mcp_connections::status(&vault)?;
            println!("{}", json!({"active":active,"recipients":recipients}));
            return Ok(());
        }
        let store = Store::open(&vault)?;
        let result = match op {
            "library_meaning_ids" => mcp::meaning::library_ids(&store, &vault, args)?,
            "vault_identity" => json!({"id":vault_current(&vault)?["id"]}),
            _ => store.call(op, args)?,
        };
        println!("{result}");
        return Ok(());
    }
    let store = Store::open(&vault)?;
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
            track_connection,
        );
    }
    if let Some(selector) = fields.get("space").and_then(Value::as_str) {
        fields.insert(
            "space".into(),
            json!(store.resolve_space_selector(selector, command != "find")?),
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
            if let Some(error) = cli_find::resolve_filters(&store, &mut fields)? {
                exit_filter_error(&error);
            }
            let sort = fields.remove("sort");
            let order = fields.remove("order");
            let ascending = ascending_order(order.as_ref().and_then(Value::as_str))?;
            let has_query = positional
                .first()
                .is_some_and(|query| !query.trim().is_empty());
            let sort = sort.as_ref().and_then(Value::as_str);
            let order_by = history_sort(sort, ascending, true).or(match sort {
                Some(sort) if sort == "created" || !has_query => Some(if ascending {
                    "cli_created_asc"
                } else {
                    "cli_created"
                }),
                _ if ascending => Some("oldest"),
                _ => None,
            });
            if let Some(order_by) = order_by {
                fields.insert("sort".into(), json!(order_by));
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
            if !positional.is_empty() || !fields.contains_key("body") {
                bail!("note requires --body or --stdin");
            }
            if let Some(Value::String(title)) = fields.get_mut("title") {
                *title = title.trim().to_owned();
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

fn compatibility_command(args: &[String]) -> Option<Result<(&'static str, usize)>> {
    let first = args.first()?.as_str();
    let second = args.get(1).map(String::as_str);
    let cmd = match (first, second) {
        ("read", _)
            if args
                .iter()
                .skip(1)
                .any(|arg| arg.contains("://") || arg == "--md" || arg == "--format") =>
        {
            ("link.read", 1)
        }
        ("file", _) => ("capture.create", 1),
        ("capture", Some("create")) => ("capture.note", 2),
        ("capture", Some("find")) => ("capture.find", 2),
        ("capture", Some("list")) | ("list", _) => {
            ("capture.list", if first == "list" { 1 } else { 2 })
        }
        ("capture", Some("get")) | ("get", _) => {
            ("capture.get", if first == "get" { 1 } else { 2 })
        }
        ("capture", Some("update")) | ("edit", _) => {
            ("capture.update", if first == "edit" { 1 } else { 2 })
        }
        ("capture", Some("open")) => ("capture.open", 2),
        ("open", _) => ("capture.open", 1),
        ("capture", Some("reveal")) => ("capture.reveal", 2),
        ("capture", Some("pin")) => ("capture.pin", 2),
        ("capture", Some("unpin")) => ("capture.unpin", 2),
        ("capture", Some("search")) | ("search", _) => {
            ("capture.search", if first == "search" { 1 } else { 2 })
        }
        ("comment", Some("add")) => ("comment.add", 2),
        ("comment", Some("list")) => ("comment.list", 2),
        ("space", Some("list")) | ("spaces", _) => {
            ("space.list", if first == "spaces" { 1 } else { 2 })
        }
        ("space", Some("create")) => ("space.create", 2),
        ("tag", Some("list")) | ("tags", _) => ("tag.list", if first == "tags" { 1 } else { 2 }),
        ("vault", Some("stats")) | ("stats", _) => {
            ("vault.stats", if first == "stats" { 1 } else { 2 })
        }
        ("vault", Some("current")) => ("vault.current", 2),
        ("vault", Some("list")) | ("vaults", _) => {
            ("vault.list", if first == "vaults" { 1 } else { 2 })
        }
        ("index", Some("status")) => ("index.status", 2),
        ("index", Some("rebuild")) => ("index.rebuild", 2),
        ("capture" | "comment" | "space" | "tag" | "vault" | "index", _) => {
            if matches!(second, None | Some("--help" | "-h")) {
                return None;
            }
            return Some(Err(anyhow::anyhow!("unknown subcommand for {first}")));
        }
        _ => return None,
    };
    Some(Ok(cmd))
}

fn compatibility_usage(command: &str) -> &str {
    match command {
        "link.read" => "read LINK [--md | --format pretty|md|json]",
        "capture.create" => "file PATH [--title TITLE] [--description TEXT] [--tag TAG]... [--space NAME]... [--create-spaces] [--no-enrich]",
        "capture.note" => "capture create [--title TITLE] (--body TEXT | --stdin) [--description TEXT] [--source-url URL] [--source-app NAME] [--tag TAG]... [--space NAME]...",
        "capture.find" => "find [QUERY] [--words-only] [--include context|--include-context] [--compact] [--type KIND]... [--tag NAME]... [--space NAME]... [--tag-match all|any] [--space-match all|any] [--triage STATE] [--pinned|--not-pinned] [--not-deleted|--deleted|--all-states] [--sort relevance|created|updated|opened] [--order asc|desc] [--limit N] [--cursor TOKEN|--offset N] [--paths | --md | --format md|json]",
        "capture.list" => "capture list [--type KIND]... [--tag TAG]... [--space NAME]... [--triage STATE] [--pinned | --not-pinned] [--deleted | --all-states] [--sort created|updated|opened] [--order asc|desc] [--limit N] [--cursor TOKEN | --offset N] [--paths | --md | --format md|json] [--compact]",
        "capture.get" => "capture get ID... [--include content|context] [--require-all] [--compact] [--md | --format md|json]",
        "capture.update" => "capture update ID [--title TITLE] [--description TEXT] [--source-url URL] [--source-app NAME] [--quote-attribution TEXT] [--if-version N] [--pin | --no-pin] [--triage STATE] [--add-tag TAG | --remove-tag TAG]... [--add-space NAME | --remove-space NAME]...",
        "capture.open" => "capture open ID [--allow-ui] [--format pretty|md|json]",
        "capture.reveal" => "capture reveal ID [--allow-ui] [--file primary] [--format pretty|md|json]",
        "capture.pin" => "capture pin ID",
        "capture.unpin" => "capture unpin ID",
        "capture.search" => "capture search QUERY [--words-only] [--limit N] [--offset N | --cursor TOKEN] [--order asc|desc] [--md | --format pretty|md|json] (start pagination with --offset 0)",
        "comment.add" => "comment add ID --text TEXT",
        "comment.list" => "comment list ID",
        "space.create" => "space create NAME [--color COLOR] [--icon ICON]",
        "space.list" => "space list",
        "tag.list" => "tag list",
        "vault.stats" => "vault stats",
        "vault.current" => "vault current [--format pretty|md|json]",
        "index.status" => "index status [--format pretty|md|json]",
        "index.rebuild" => "index rebuild [--format pretty|md|json]",
        _ => "vault list",
    }
}

fn json_read(command: &str) -> bool {
    matches!(
        command,
        "capture.find"
            | "capture.list"
            | "capture.get"
            | "capture.search"
            | "link.read"
            | "index.status"
            | "index.rebuild"
            | "vault.current"
            | "capture.open"
            | "capture.reveal"
    )
}

fn markdown_capture_read(command: &str) -> bool {
    matches!(
        command,
        "capture.get" | "capture.list" | "capture.find" | "capture.search"
    )
}

fn run_compat((command, skip): (&str, usize), argv: &[String]) -> Result<()> {
    let flags = argv[skip..]
        .split(|arg| arg == "--")
        .next()
        .unwrap_or_default();
    let markdown = markdown_capture_read(command)
        && (flags.iter().any(|arg| arg == "--md")
            || flags
                .windows(2)
                .any(|pair| pair[0] == "--format" && pair[1] == "md"));
    let pretty_search = command == "capture.search"
        && flags
            .windows(2)
            .any(|pair| pair[0] == "--format" && pair[1] == "pretty");
    let json_flag = flags.iter().any(|arg| arg == "--json");
    let structured = json_flag
        || flags
            .windows(2)
            .any(|pair| pair[0] == "--format" && pair[1] == "json");
    let public_update = command == "capture.update" && skip == 2;
    let filter_command = matches!(command, "capture.find" | "capture.list");
    if !public_update
        && !filter_command
        && !markdown
        && !pretty_search
        && !matches!(
            command,
            "capture.pin"
                | "capture.unpin"
                | "index.status"
                | "index.rebuild"
                | "vault.current"
                | "capture.open"
                | "capture.reveal"
        )
        && !(structured && json_read(command))
    {
        return run_compat_inner(command, skip, argv);
    }
    if let Err(err) = run_compat_inner(command, skip, argv) {
        if let Some(parse_error) = err.downcast_ref::<FilterParseError>() {
            if json_flag {
                println!(
                    "{}",
                    cli_capabilities::envelope(
                        command,
                        Value::Null,
                        Some(
                            json!({"code":"invalid_usage","message":parse_error.0,"retryable":false})
                        )
                    )
                );
            } else {
                eprintln!("{}", parse_error.0);
            }
            std::process::exit(2);
        }
        let usage = err.downcast_ref::<cli_find::InputError>();
        if !structured && !markdown && filter_command && usage.is_none() {
            return Err(err);
        }
        if structured {
            println!(
                "{}",
                cli_capabilities::envelope(
                    command,
                    Value::Null,
                    Some(
                        usage.map(|error| error.0.clone()).unwrap_or_else(|| {
                            json!({"code":if public_update || matches!(command, "index.status" | "index.rebuild" | "vault.current" | "capture.open" | "capture.reveal") {"invalid_usage"} else {"invalid_input"},"message":format!("{err:#}"),"retryable":false})
                        })
                    )
                )
            );
        } else if let Some(usage) = usage {
            eprintln!("scrollable: {usage}");
        } else {
            eprintln!("{err:#}");
        }
        std::process::exit(2);
    }
    Ok(())
}

#[derive(Debug)]
struct FilterParseError(String);

impl std::fmt::Display for FilterParseError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(&self.0)
    }
}

impl std::error::Error for FilterParseError {}

impl FilterParseError {
    fn new(message: &str, command: &str, invocation: &[String]) -> Self {
        let invocation = invocation.join(" ");
        let arguments = if command == "capture.find" {
            "[<options>] [<query>]"
        } else {
            "<options>"
        };
        Self(format!(
            "{message}\nUsage: scrollable {invocation} {arguments}\n  See 'scrollable {invocation} --help' for more information."
        ))
    }
}

fn run_compat_inner(command: &str, skip: usize, argv: &[String]) -> Result<()> {
    let public_update = command == "capture.update" && skip == 2;
    let pin_alias = matches!(command, "capture.pin" | "capture.unpin");
    let index = matches!(command, "index.status" | "index.rebuild");
    let vault_current = command == "vault.current";
    let ui = matches!(command, "capture.open" | "capture.reveal");
    let mut options = Map::new();
    let mut positional = Vec::new();
    let mut vault = None;
    let mut request_id = None;
    let started = std::time::Instant::now();
    let groups = matches!(command, "capture.list" | "capture.find");
    let creates_note = command == "capture.note";
    let mut explicit_json = false;
    let mut markdown = false;
    let mut pretty_search = false;
    let mut lifecycle_flag = None;
    let mut args = argv[skip..].iter();
    while let Some(arg) = args.next() {
        let (flag, inline) = arg
            .split_once('=')
            .filter(|(flag, _)| {
                groups && (*flag == "--triage" || filter_option(command, flag).is_some())
            })
            .map_or((arg.as_str(), None), |(flag, value)| (flag, Some(value)));
        let value = |args: &mut std::slice::Iter<'_, String>| -> Result<String> {
            if groups && filter_option(command, flag).is_some() {
                return read_filter_value(command, &argv[..skip], flag, inline, args);
            }
            inline
                .map(str::to_owned)
                .or_else(|| args.next().cloned())
                .with_context(|| format!("{arg} requires a value"))
        };
        let key = match flag {
            "--" => {
                positional.extend(args.cloned());
                break;
            }
            "--help" | "-h" => {
                println!(
                    "Usage: scrollable {} --vault PATH [--json] [--request-id ID]",
                    compatibility_usage(command)
                );
                return Ok(());
            }
            "--vault" => {
                ensure!(vault.is_none(), "duplicate --vault");
                vault = Some(PathBuf::from(value(&mut args)?));
                continue;
            }
            "--request-id" => {
                ensure!(request_id.is_none(), "duplicate --request-id");
                request_id = Some(value(&mut args)?);
                continue;
            }
            "--json" => {
                ensure!(
                    !markdown && !pretty_search,
                    "output options are mutually exclusive"
                );
                explicit_json = true;
                continue;
            }
            "--non-interactive" if ui => "non_interactive",
            "--allow-ui" if ui => "allow_ui",
            "--file" if command == "capture.reveal" => "primary",
            "--non-interactive" | "--no-color" | "--verbose" => continue,
            "--md" if markdown_capture_read(command) => {
                ensure!(
                    !explicit_json && !markdown && !pretty_search,
                    "output options are mutually exclusive"
                );
                markdown = true;
                continue;
            }
            "--md" if command == "link.read" || index || vault_current || ui => {
                explicit_json = false;
                continue;
            }
            "--format" => {
                let format = value(&mut args)?;
                ensure!(
                    !markdown && !pretty_search,
                    "output options are mutually exclusive"
                );
                if markdown_capture_read(command) && format == "md" {
                    ensure!(!explicit_json, "output options are mutually exclusive");
                    markdown = true;
                    continue;
                }
                if command == "capture.search" && format == "pretty" {
                    ensure!(!explicit_json, "output options are mutually exclusive");
                    pretty_search = true;
                    continue;
                }
                if (command == "link.read" || index || vault_current || ui)
                    && matches!(format.as_str(), "pretty" | "md")
                {
                    explicit_json = false;
                    continue;
                }
                ensure!(format == "json", "unsupported output format");
                explicit_json = true;
                continue;
            }
            "--version" if index || vault_current || ui => {
                println!("{}", env!("CARGO_PKG_VERSION"));
                return Ok(());
            }
            "--no-enrich" if command == "capture.create" => "no_enrich",
            "--stdin" if creates_note => "stdin",
            "--body" if creates_note => "markdown",
            "--description" if creates_note || matches!(command, "capture.create" | "capture.update") => "description",
            "--source-app" if creates_note || command == "capture.update" => "source_app",
            "--source-url" if creates_note => "source_url",
            "--create-spaces" if command == "capture.create" => "create_spaces",
            "--compact" if groups || command == "capture.get" => "compact",
            "--compact" => continue,
            "--paths" if groups => "paths",
            "--words-only" if matches!(command, "capture.find" | "capture.search") => "words_only",
            "--include-context" if command == "capture.find" => {
                set(&mut options, "include", json!("context"))?;
                continue;
            }
            "--tag-match" | "--space-match" if command == "capture.find" => &flag[2..],
            "--require-all" if command == "capture.get" => "require_all",
            "--include-content" if command == "capture.get" => {
                set(&mut options, "include", json!("content"))?;
                continue;
            }
            "--pinned" | "--not-pinned" if groups => {
                let pinned = json!(arg == "--pinned");
                if options
                    .get("favorite")
                    .is_some_and(|previous| *previous != pinned)
                {
                    return Err(cli_find::InputError(json!({
                        "code":"invalid_usage",
                        "message":"--pinned and --not-pinned are mutually exclusive.",
                        "retryable":false
                    }))
                    .into());
                }
                options.insert("favorite".into(), pinned);
                continue;
            }
            "--pin" | "--no-pin" if command == "capture.update" => {
                set(&mut options, "favorite", json!(arg == "--pin"))?;
                continue;
            }
            "--not-deleted" | "--deleted" | "--all-states" if groups => {
                if let Some(previous) = lifecycle_flag {
                    if previous == arg {
                        continue;
                    }
                    return Err(FilterParseError::new(&format!(
                        "Error: Value to be set with flag '{arg}' had already been set with flag '{previous}'"
                    ), command, &argv[..skip])
                    .into());
                }
                lifecycle_flag = Some(arg);
                set(
                    &mut options,
                    "scope",
                    json!(if arg == "--deleted" { "trash" } else { "all" }),
                )?;
                if arg == "--all-states" {
                    set(&mut options, "all_states", json!(true))?;
                }
                continue;
            }
            "--tag" | "--space" | "--type"
                if groups || (command == "capture.create" || creates_note) && flag != "--type" =>
            {
                let key = match flag {
                    "--tag" => "tags",
                    "--space" => "spaces",
                    _ => "kinds",
                };
                push(&mut options, key, value(&mut args)?);
                continue;
            }
            "--add-tag" | "--remove-tag" | "--add-space" | "--remove-space"
                if command == "capture.update" =>
            {
                let key = match arg.as_str() {
                    "--add-tag" => "add_tags",
                    "--remove-tag" => "remove_tags",
                    "--add-space" => "add_spaces",
                    _ => "remove_spaces",
                };
                push(&mut options, key, value(&mut args)?);
                continue;
            }
            "--color" | "--icon" if command == "space.create" => &arg[2..],
            "--title" if creates_note || matches!(command, "capture.create" | "capture.update") => {
                "title"
            }
            "--source-url" if command == "capture.update" => "url",
            "--quote-attribution" if command == "capture.update" => "attribution",
            "--if-version" if command == "capture.update" => "if_version",
            "--text" if command == "comment.add" => "text",
            "--include" if matches!(command, "capture.get" | "capture.find") => "include",
            "--triage" if groups => {
                options.insert("triage".into(), json!(value(&mut args)?));
                continue;
            }
            "--triage" if command == "capture.update" => "triage",
            "--limit" | "--offset" | "--cursor" | "--sort" | "--order"
                if groups || command == "capture.search" =>
            {
                &flag[2..]
            }
            _ if arg.starts_with('-') => bail!("unsupported argument for {command}: {arg}"),
            _ => {
                positional.push(arg.clone());
                continue;
            }
        };
        if groups && matches!(key, "tag-match" | "space-match" | "sort" | "order") {
            let value = value(&mut args)?;
            options.insert(key.replace('-', "_"), json!(value));
            continue;
        }
        let value = match key {
            "create_spaces" | "compact" | "paths" | "require_all" | "words_only" | "stdin"
            | "no_enrich" => {
                json!(true)
            }
            "non_interactive" | "allow_ui" => json!(true),
            "primary" => {
                ensure!(value(&mut args)? == "primary", "--file must be primary");
                json!(true)
            }
            "if_version" => {
                let version = value(&mut args)?
                    .parse::<i64>()
                    .context("invalid --if-version")?;
                ensure!(version >= 0, "--if-version must be nonnegative");
                json!(version)
            }
            "limit" | "offset" => json!(value(&mut args)?
                .parse::<u64>()
                .context("expected nonnegative integer")?),
            _ => json!(value(&mut args)?),
        };
        set(&mut options, key, value)?;
    }
    let arity = match command {
        "capture.get" => 1..=usize::MAX,
        "capture.find" => 0..=1,
        "capture.create" | "capture.update" | "capture.search" | "comment.add" | "comment.list"
        | "space.create" | "capture.pin" | "capture.unpin" | "link.read" | "capture.open"
        | "capture.reveal" => 1..=1,
        _ => 0..=0,
    };
    ensure!(
        arity.contains(&positional.len()),
        "wrong number of arguments for {command}"
    );
    if (vault_current || ui) && vault.is_none() {
        vault = env::var_os("SCROLLABLE_VAULT")
            .filter(|path| !path.is_empty())
            .map(Into::into);
        if vault.is_none() {
            let message = "Select a Scrollable library with --vault PATH or SCROLLABLE_VAULT.";
            if explicit_json {
                let mut response = cli_capabilities::envelope(
                    command,
                    Value::Null,
                    Some(json!({"code":"vault_unavailable","message":message,"retryable":false})),
                );
                if let Some(id) = request_id {
                    response["requestId"] = id.into();
                }
                println!("{response}");
            } else {
                eprintln!("{message}");
            }
            std::process::exit(7);
        }
    }
    let vault = vault.context("--vault is required")?;
    ensure!(!vault.as_os_str().is_empty(), "--vault requires a path");
    if groups {
        if let Some(triage) = options.get("triage").and_then(Value::as_str) {
            const ALLOWED: [&str; 3] = ["inbox", "later", "archived"];
            if !ALLOWED.contains(&triage) {
                let message = if command == "capture.find" {
                    format!("Unknown triage status: {triage}.")
                } else {
                    format!("“{triage}” is not a triage status. Use inbox or later.")
                };
                if explicit_json {
                    let mut response = cli_capabilities::envelope(
                        command,
                        Value::Null,
                        Some(json!({"code":"invalid_input","message":message,
                                    "details":{"allowed":ALLOWED},"retryable":false})),
                    );
                    if let Some(id) = request_id {
                        response["requestId"] = id.into();
                    }
                    println!("{response}");
                } else {
                    eprintln!("scrollable: {message}\n  allowed: {}", ALLOWED.join(", "));
                }
                std::process::exit(2);
            }
        }
    }
    if markdown || pretty_search {
        ensure!(
            !options.contains_key("paths"),
            "--paths cannot be combined with Markdown output"
        );
        ensure!(
            vault.join("scrollable.sqlite3").is_file(),
            "selected vault does not exist"
        );
    }
    if command == "capture.get" && (explicit_json || markdown) {
        ensure!(
            positional
                .iter()
                .all(|id| !id.trim().is_empty() && !id.chars().any(char::is_control)),
            "capture IDs must be nonblank and contain no control characters"
        );
        ensure!(
            matches!(
                options.get("include").and_then(Value::as_str),
                None | Some("content" | "context")
            ),
            "--include expects content or context"
        );
        ensure!(
            vault.join("scrollable.sqlite3").is_file(),
            "selected vault does not exist"
        );
    }
    if pin_alias || public_update || command == "link.read" {
        ensure!(
            !positional[0].trim().is_empty()
                && (!public_update || !positional[0].chars().any(char::is_control)),
            "capture ID must not be empty"
        );
        ensure!(
            vault.join("scrollable.sqlite3").is_file(),
            "selected vault does not exist"
        );
    }
    if markdown && command == "capture.get" {
        options.entry("include").or_insert_with(|| json!("content"));
    }
    let mut warnings = Vec::new();
    let (data, page, error) = match execute_compat(
        command,
        &vault,
        options,
        &positional,
        explicit_json || markdown || pretty_search,
        public_update,
        &mut warnings,
    ) {
        Ok(result) => result,
        Err(error) => {
            let failure = if explicit_json && json_read(command)
                || matches!(command, "capture.find" | "capture.list" | "capture.search")
            {
                error
                    .downcast_ref::<cli_find::InputError>()
                    .map(|error| error.0.clone())
            } else {
                None
            };
            let failure = failure.unwrap_or_else(|| {
                let code = if matches!(
                    error.downcast_ref::<rusqlite::Error>(),
                    Some(rusqlite::Error::QueryReturnedNoRows)
                ) {
                    "not_found"
                } else {
                    "command_failed"
                };
                json!({"code":code,"message":format!("{error:#}"),"retryable":false})
            });
            (Value::Null, Value::Null, Some(failure))
        }
    };
    let find_usage_error = command == "capture.find"
        && !explicit_json
        && error
            .as_ref()
            .is_some_and(|error| error["code"] == "invalid_usage");
    if groups && !explicit_json {
        if let Some(error) = error.as_ref().filter(|error| {
            error["details"].get("selector").is_some() || error["details"].get("received").is_some()
        }) {
            exit_filter_error(error);
        }
    }
    if markdown || pretty_search || find_usage_error {
        let output = if find_usage_error {
            None
        } else {
            match command {
                "capture.get" => data["items"]
                    .as_array()
                    .map(|items| cli_markdown::capture_get(items)),
                "capture.list" if error.is_none() => Some(cli_markdown::capture_list(&data, &page)),
                "capture.find" if error.is_none() => {
                    Some(cli_markdown::capture_find(&data, &page, &warnings))
                }
                "capture.search" if error.is_none() => {
                    Some(cli_markdown::capture_search(&data, &page, pretty_search))
                }
                _ => None,
            }
        };
        if let Some(output) = output {
            print!("{output}");
        } else if let Some(error) = &error {
            eprintln!("{}", error["message"].as_str().unwrap_or("Read failed"));
            if let Some(hints) = error["suggestions"].as_array() {
                for hint in hints.iter().filter_map(Value::as_str) {
                    eprintln!("  hint: {hint}");
                }
            }
        }
        if let Some(error) = error {
            std::process::exit(match error["code"].as_str() {
                Some("invalid_input" | "invalid_usage") => 2,
                Some("not_found" | "ambiguous_selector") => 3,
                Some("conflict") => 5,
                Some("partial_failure") => 6,
                _ => 1,
            });
        }
        return Ok(());
    }
    if command == "link.read" && !explicit_json {
        if let Some(error) = error {
            eprintln!("{}", error["message"].as_str().unwrap_or("Read failed"));
            std::process::exit(match error["code"].as_str() {
                Some("not_found") => 3,
                Some("invalid_input") => 2,
                _ => 1,
            });
        }
        println!("{}", data["markdown"].as_str().context("missing Markdown")?);
        return Ok(());
    }
    if ui && !explicit_json && error.is_none() {
        let target = data["path"]
            .as_str()
            .or_else(|| data["uri"].as_str())
            .context("missing action destination")?;
        println!(
            "{} {}\n{target}",
            if command == "capture.open" {
                "Opened"
            } else {
                "Revealed"
            },
            positional[0]
        );
        return Ok(());
    }
    if (index || vault_current) && !explicit_json {
        if let Some(error) = error {
            eprintln!("{}", error["message"].as_str().unwrap_or("Command failed"));
            std::process::exit(if error["code"] == "vault_unavailable" {
                7
            } else {
                1
            });
        }
        let path = data["path"].as_str().context("missing index path")?;
        if vault_current {
            println!(
                "{} (custom)\nid:   {}\npath: {path}",
                data["name"].as_str().context("missing vault name")?,
                data["id"].as_str().context("missing vault ID")?
            );
        } else if command == "index.rebuild" {
            println!(
                "Rebuilt {} captures.\npath: {path}",
                data["indexedCaptureCount"]
            );
        } else {
            let state = if data["upToDate"] == true {
                "up to date"
            } else {
                "stale"
            };
            println!("path: {path}\nstate: {state}\ncaptures: {} indexed / {} live\ndifferences: {} missing, {} stale, {} orphaned\nsize: {} bytes",
                data["indexedCaptureCount"], data["liveCaptureCount"], data["missingCaptureCount"],
                data["staleCaptureCount"], data["orphanedEntryCount"], data["sizeBytes"]);
            if let Some(time) = data["lastReconciledAt"].as_str() {
                println!("reconciled: {time}");
            }
        }
        return Ok(());
    }
    if let Some(paths) = data.as_str() {
        print!("{paths}");
        return Ok(());
    }
    let failure_exit = match error.as_ref().and_then(|error| error["code"].as_str()) {
        Some("not_found")
            if creates_note
                || pin_alias
                || public_update
                || ui
                || explicit_json && json_read(command) =>
        {
            3
        }
        Some("invalid_usage" | "invalid_field") if creates_note || public_update => 2,
        Some("invalid_usage") if command == "capture.find" => 2,
        Some("invalid_input") if public_update => 2,
        Some("conflict")
            if matches!(
                command,
                "capture.update" | "capture.find" | "capture.list" | "capture.search"
            ) =>
        {
            5
        }
        Some("interaction_required") if ui => 4,
        Some("invalid_input") if ui => 2,
        Some("invalid_input") if explicit_json && json_read(command) => 2,
        Some("vault_unavailable") if index || vault_current || ui => 7,
        Some("partial_failure") if command == "capture.get" && explicit_json => 6,
        _ => 1,
    };
    let failed = error.is_some();
    let mut meta = json!({"cliVersion": env!("CARGO_PKG_VERSION")});
    if explicit_json && json_read(command) {
        meta["durationMs"] = json!(started.elapsed().as_millis());
        meta["vaultEnvironment"] = json!("custom");
        if vault_current && !failed {
            meta["vaultId"] = data["id"].clone();
        }
    }
    if let Some(id) = &request_id {
        meta["requestId"] = json!(id);
    }
    let mut envelope = json!({
        "schemaVersion": "scrollable.cli/v1", "command": if creates_note { "capture.create" } else { command }, "ok": !failed,
        "data": data, "page": page, "meta": meta, "warnings": warnings
    });
    if explicit_json && json_read(command) {
        if let Some(id) = request_id {
            envelope["requestId"] = json!(id);
        }
    }
    if let Some(error) = error {
        envelope["error"] = error;
    }
    println!("{}", serde_json::to_string_pretty(&envelope)?);
    if failed {
        std::process::exit(failure_exit);
    }
    Ok(())
}

fn read_filter_value(
    command: &str,
    invocation: &[String],
    flag: &str,
    inline: Option<&str>,
    args: &mut std::slice::Iter<'_, String>,
) -> Result<String> {
    let (allowed, choices, help) = filter_option(command, flag).context("unknown filter")?;
    let label = format!("{flag} <{}>", &flag[2..]);
    let parsed = match inline {
        Some("") => None,
        Some(value) => Some(value),
        None => args
            .next()
            .map(String::as_str)
            .filter(|value| !value.starts_with("--")),
    };
    let problem = match parsed {
        Some(value) if allowed.is_empty() || allowed.contains(&value) => {
            return Ok(value.to_owned())
        }
        Some(value) => format!(
            "The value '{value}' is invalid for '{label}'. Please provide one of {choices}."
        ),
        None => format!("Missing value for '{label}'"),
    };
    let message = format!("Error: {problem}\nHelp:  {label}  {help}");
    Err(FilterParseError::new(&message, command, invocation).into())
}

fn exit_filter_error(error: &Value) -> ! {
    eprintln!(
        "scrollable: {}",
        error["message"].as_str().unwrap_or_default()
    );
    if let Some(details) = error["details"].as_object() {
        for (key, value) in details {
            let text = if let Some(values) = value.as_array() {
                values
                    .iter()
                    .filter_map(Value::as_str)
                    .collect::<Vec<_>>()
                    .join(", ")
            } else {
                value.as_str().unwrap_or_default().to_owned()
            };
            eprintln!("  {key}: {text}");
        }
    }
    if let Some(hints) = error["suggestions"].as_array() {
        for hint in hints.iter().filter_map(Value::as_str) {
            eprintln!("  hint: {hint}");
        }
    }
    std::process::exit(if error["code"] == "invalid_input" {
        2
    } else {
        3
    });
}

fn filter_option(
    command: &str,
    flag: &str,
) -> Option<(&'static [&'static str], &'static str, &'static str)> {
    let find = command == "capture.find";
    Some(match flag {
        "--type" if find => (&[], "", "Filter by capture type. Repeatable; any may match."),
        "--type" => (&[], "", "Filter by capture type. Repeatable."),
        "--tag" if find => (&[], "", "Filter by exact tag name. Repeatable."),
        "--tag" => (&[], "", "Filter by tag. Repeatable; all must match."),
        "--space" => (&[], "", "Filter by Space ID or unique name. Repeatable."),
        "--tag-match" if find => (&["all", "any"], "'all' and 'any'", "How repeated tags combine: all or any."),
        "--space-match" if find => (&["all", "any"], "'all' and 'any'", "How repeated Spaces combine: all or any."),
        "--sort" if find => (
            &["relevance", "created", "updated", "opened"],
            "'relevance', 'created', 'updated' or 'opened'",
            "Sort by relevance, created, updated, or opened. Defaults to relevance with text, created otherwise.",
        ),
        "--sort" => (
            &["created", "updated", "opened"],
            "'created', 'updated' or 'opened'",
            "Sort field: created, updated, or opened.",
        ),
        "--order" => (&["asc", "desc"], "'asc' and 'desc'", "Sort order: asc or desc."),
        _ => return None,
    })
}

fn set(options: &mut Map<String, Value>, key: &str, value: Value) -> Result<()> {
    ensure!(
        options.insert(key.into(), value).is_none(),
        "duplicate or conflicting option: {key}"
    );
    Ok(())
}

fn push(options: &mut Map<String, Value>, key: &str, value: String) {
    options
        .entry(key)
        .or_insert_with(|| json!([]))
        .as_array_mut()
        .unwrap()
        .push(json!(value));
}

fn execute_compat(
    command: &str,
    vault: &Path,
    mut options: Map<String, Value>,
    positional: &[String],
    explicit_json: bool,
    public_update: bool,
    warnings: &mut Vec<Value>,
) -> Result<(Value, Value, Option<Value>)> {
    let vault = std::path::absolute(vault)?;
    if matches!(command, "capture.open" | "capture.reveal") {
        if options.contains_key("non_interactive") && !options.contains_key("allow_ui") {
            return Ok((
                Value::Null,
                Value::Null,
                Some(
                    json!({"code":"interaction_required","message":"Use --allow-ui to permit the visible action in non-interactive mode.","retryable":false}),
                ),
            ));
        }
        let (data, error) = cli_ui::perform(
            command,
            &vault,
            &positional[0],
            options.contains_key("primary"),
        )?;
        return Ok((data, Value::Null, error));
    }
    if command == "vault.list" {
        let vaults = if vault.join("scrollable.sqlite3").is_file() {
            vec![json!({"path": vault.canonicalize()?})]
        } else {
            Vec::new()
        };
        return Ok((json!({"vaults": vaults}), Value::Null, None));
    }
    if matches!(command, "index.status" | "index.rebuild" | "vault.current") {
        if !vault.join("scrollable.sqlite3").is_file() {
            let invalid = command == "vault.current" && vault.exists();
            return Ok((
                Value::Null,
                Value::Null,
                Some(json!({
                    "code":if invalid { "vault_invalid" } else { "vault_unavailable" },
                    "message":if invalid { "Selected folder does not contain a Scrollable database." } else { "Selected Scrollable vault does not exist." },
                    "details":{"path":vault}, "retryable":false,
                })),
            ));
        }
        let data = match command {
            "vault.current" => match vault_current(&vault) {
                Ok(data) => data,
                Err(error) => {
                    return Ok((
                        Value::Null,
                        Value::Null,
                        Some(json!({
                            "code":"vault_invalid", "message":format!("{error:#}"), "details":{"path":vault}, "retryable":false,
                        })),
                    ))
                }
            },
            "index.status" => Store::search_index_status(&vault)?,
            _ => Store::open(&vault)?.rebuild_search_index()?,
        };
        return Ok((data, Value::Null, None));
    }
    let store = Store::open(&vault)?;
    store.expire_trash()?;
    if command == "link.read" {
        let uri = &positional[0];
        return Ok(match mcp::read_link(&store, &vault, uri) {
            Ok(text) => (json!({"link":uri, "markdown":text}), Value::Null, None),
            Err((code, message)) => {
                let mut error = json!({"code":code,"message":message,"retryable":false});
                if code != "not_found" {
                    error["details"] = json!({"uri":uri});
                }
                (Value::Null, Value::Null, Some(error))
            }
        });
    }
    let id = || json!({"id": positional[0]});
    let mut page = Value::Null;
    let mut error = None;
    let compact = options.remove("compact").is_some();
    let needs_dates = command == "capture.find"
        || explicit_json && matches!(command, "capture.get" | "capture.list" | "capture.search");
    let dates = needs_dates
        .then(|| cli_find::SourceDates::open(&vault))
        .transpose()?;
    let failure = |code: &str, message: &str| {
        Ok((
            Value::Null,
            Value::Null,
            Some(json!({"code":code,"message":message,"retryable":false})),
        ))
    };
    let data = match command {
        "capture.note" => {
            let stdin = options.remove("stdin").is_some();
            if stdin == options.contains_key("markdown") {
                return failure("invalid_usage", "Supply exactly one of --body or --stdin.");
            }
            if stdin {
                let mut input = String::new();
                io::stdin().read_to_string(&mut input)?;
                options.insert("markdown".into(), json!(input));
            }
            let fields = match mcp::write_contract::map("scrollable_create", options) {
                Ok(fields) => fields,
                Err(error) => return failure("invalid_field", &error.to_string()),
            };
            let capture = match store.call("agent_create", &fields) {
                Ok(capture) => capture,
                Err(error) if error.to_string().contains("does not exist") => {
                    return failure("not_found", &error.to_string());
                }
                Err(error) => return Err(error),
            };
            let dates = cli_find::SourceDates::open(&vault)?;
            let capture = cli_find::detail(
                &store,
                &dates,
                &vault,
                capture,
                None,
                compact,
                &mut (8 * 1024 * 1024, 4 * 1024 * 1024),
            )?;
            json!({"capture":capture,"outcome":"created"})
        }
        "capture.create" => {
            let path = Path::new(&positional[0]);
            ensure!(
                path.metadata()?.is_file(),
                "attachment must be a regular file"
            );
            path.file_name()
                .and_then(|name| name.to_str())
                .context("attachment needs a filename")?;
            options.insert("file".into(), json!(path));
            options.insert("kind".into(), json!(attachment_kind(path)));
            let create_spaces = options.remove("create_spaces").is_some();
            resolve_spaces(&store, options.get_mut("spaces"), create_spaces)?;
            let enrich = options.remove("no_enrich").is_none();
            let mut result = store.save_or_reuse_local_file(&options, enrich)?;
            let mut capture = capture_output(result["capture"].take(), false);
            cli_find::add_space_ids(capture.as_object_mut().unwrap())?;
            cli_find::add_source_fields(capture.as_object_mut().unwrap(), None);
            result["capture"] = capture;
            result
        }
        "capture.find" => {
            return cli_find::execute(
                &store,
                dates.as_ref().unwrap(),
                &vault,
                options,
                positional.first().map(String::as_str),
                warnings,
            )
        }
        "capture.search" => {
            let words_only = options.remove("words_only").is_some();
            let paginated = options.contains_key("offset") || options.contains_key("cursor");
            if !paginated {
                options.entry("limit").or_insert(json!(20));
            }
            let query = positional[0].trim();
            options.insert("query".into(), json!(positional[0]));
            options.insert("precise_search".into(), json!(true));
            let meaning = mcp::meaning::integrate(
                &store,
                &vault,
                &mut options,
                words_only,
                mcp::saved_permissions(&vault)["meaning"] == true,
            );
            let list = list_rows(&store, options, false, true)?;
            page = list.page;
            if !paginated {
                page["total"] = page["returned"].clone();
                page["hasMore"] = json!(false);
                page["nextCursor"] = Value::Null;
            }
            let mut results = Vec::with_capacity(list.rows.len());
            for (index, capture) in list.rows.into_iter().enumerate() {
                let comments = capture["id"].as_str().and_then(|id| list.comments.get(id));
                let mut item = cli_find::find_match(
                    &capture,
                    comments.map(String::as_str),
                    (!query.is_empty()).then_some(query),
                    false,
                    list.offset + index as u64 + 1,
                );
                if list
                    .meaning_matches
                    .contains(capture["id"].as_str().unwrap_or_default())
                {
                    item = cli_find::meaning_match(&capture, list.offset + index as u64 + 1);
                } else {
                    item["matchedBy"] = json!("words");
                }
                if query.is_empty() {
                    if let Some(excerpt) = cli_find::browse_excerpt(&capture) {
                        item["snippet"] = json!(excerpt);
                    }
                }
                let detail = dates
                    .as_ref()
                    .map(|dates| cli_find::find_summary(&store, dates, &capture))
                    .transpose()?;
                let mut capture = capture_output(capture, false);
                if let Some(Value::Object(detail)) = detail {
                    let fields = capture.as_object_mut().expect("capture object");
                    omit_blank_title(fields);
                    fields.extend(detail);
                }
                item["capture"] = capture;
                results.push(item);
            }
            let meaning = cli_find::cli_meaning_status(meaning, list.meaning_total);
            json!({"results":results,"meaning":meaning})
        }
        "capture.list" => {
            let paths = options.remove("paths").is_some();
            options.insert("space_match".into(), json!("any"));
            if let Some(error) = cli_find::resolve_filters(&store, &mut options)? {
                return Ok((Value::Null, Value::Null, Some(error)));
            }
            let list = list_rows(&store, options, false, true)?;
            let captures = list.rows;
            let pagination = list.page;
            if paths {
                let lines = primary_paths(&captures)?;
                return Ok((json!(lines), Value::Null, None));
            }
            page = pagination;
            let captures = if explicit_json {
                captures
                    .into_iter()
                    .map(|capture| cli_find::summary(&store, dates.as_ref().unwrap(), capture))
                    .collect::<Result<Vec<_>>>()?
            } else {
                captures
                    .into_iter()
                    .map(|capture| capture_output(capture, false))
                    .collect()
            };
            json!({"captures":captures})
        }
        "capture.get" => {
            let include = options.get("include").and_then(Value::as_str);
            ensure!(
                matches!(include, None | Some("content" | "context")),
                "--include expects content or context"
            );
            let mut items = Vec::new();
            let mut failed = 0;
            let mut budgets = (8 * 1024 * 1024, 4 * 1024 * 1024);
            for id in positional {
                let op = if explicit_json { "agent_read" } else { "read" };
                match store.call(op, &json!({"id": id})) {
                    Ok(mut capture) => {
                        let mut capture = if explicit_json {
                            let fields = capture.as_object_mut().expect("store capture object");
                            fields.remove("reader_article");
                            fields.remove("annotations");
                            cli_find::detail(
                                &store,
                                dates.as_ref().unwrap(),
                                &vault,
                                capture,
                                include,
                                compact,
                                &mut budgets,
                            )?
                        } else {
                            capture_output(capture, include.is_some() && !compact)
                        };
                        if !explicit_json {
                            let comments = capture_comments(&store, &json!({"id": id}))?;
                            capture["commentCount"] = json!(comments.len());
                            if !compact {
                                capture["comments"] = json!(comments);
                            }
                        }
                        items.push(json!({"id":id,"ok":true,"capture":capture}));
                    }
                    Err(error)
                        if error
                            .downcast_ref::<rusqlite::Error>()
                            .is_some_and(|error| {
                                matches!(error, rusqlite::Error::QueryReturnedNoRows)
                            }) =>
                    {
                        let missing = if explicit_json {
                            capture_get_missing(id)
                        } else {
                            json!({"code":"not_found","message":"Capture not found"})
                        };
                        if options.contains_key("require_all") {
                            if explicit_json {
                                return Ok((Value::Null, Value::Null, Some(missing)));
                            }
                            return Err(error);
                        }
                        failed += 1;
                        items.push(json!({"id":id,"ok":false,"error":missing}));
                    }
                    Err(error) => return Err(error),
                }
            }
            if explicit_json {
                error = capture_get_batch_error(&items);
            } else if failed > 0 {
                error = Some(
                    json!({"code":"partial_failure","message":format!("{failed} capture(s) were not found"),"retryable":false}),
                );
            }
            json!({"items":items})
        }
        "capture.update" | "capture.pin" | "capture.unpin" => {
            if command != "capture.update" {
                options.insert("favorite".into(), json!(command == "capture.pin"));
            }
            if options.keys().all(|key| key == "if_version") {
                if public_update {
                    return failure("invalid_usage", "The update contains no changes.");
                }
                bail!("capture update requires a change");
            }
            if let Some(Value::String(title)) = options.get_mut("title").filter(|_| public_update) {
                *title = title.trim().to_owned();
            }
            if let Some(triage) = options.get("triage").and_then(Value::as_str) {
                let (state, due) = match triage {
                    "inbox" => ("inbox", Value::Null),
                    "archive" | "archived" => ("archive", Value::Null),
                    "later" => {
                        let tomorrow = std::time::SystemTime::now()
                            .duration_since(std::time::UNIX_EPOCH)?
                            .as_secs()
                            + 86_400;
                        ("later", json!(tomorrow))
                    }
                    _ if public_update => return failure("invalid_input", "invalid triage state"),
                    _ => bail!("invalid triage state"),
                };
                options.insert("triage".into(), json!(state));
                options.insert("due_at".into(), due);
            }
            if let Some(url) = options.get("url").and_then(Value::as_str) {
                if url.is_empty() {
                    options.insert("url".into(), Value::Null);
                } else {
                    let host = url
                        .strip_prefix("https://")
                        .or_else(|| url.strip_prefix("http://"))
                        .or_else(|| {
                            let (scheme, rest) = url.split_once("://")?;
                            (public_update
                                && (scheme.eq_ignore_ascii_case("https")
                                    || scheme.eq_ignore_ascii_case("http")))
                            .then_some(rest)
                        })
                        .and_then(|rest| rest.split(['/', '?', '#']).next());
                    if host.is_none_or(str::is_empty)
                        || url.contains(char::is_whitespace)
                        || url.contains(char::is_control)
                        || public_update
                            && (host.is_some_and(|host| host.contains('@')) || url.contains('\\'))
                    {
                        if public_update {
                            return failure("invalid_field", "source URL must use HTTP or HTTPS");
                        }
                        bail!("source URL must use HTTP or HTTPS");
                    }
                }
            }
            let expected_version = options.get("if_version").and_then(Value::as_i64);
            options.insert("id".into(), json!(positional[0]));
            let op = if command == "capture.update" {
                "agent_update"
            } else {
                "update"
            };
            let capture = match store.call(op, &Value::Object(options)) {
                Ok(capture) => capture,
                Err(error) => {
                    let message = error.to_string();
                    match message.as_str() {
                        "capture version conflict" => {
                            let mut conflict = json!({
                                "code":"conflict",
                                "message":"The capture changed after it was read.",
                                "retryable":false,
                                "details":{"id":positional[0],"expectedVersion":expected_version}
                            });
                            if let Ok(current) = store.call("capture_version", &id()) {
                                conflict["details"]["currentVersion"] = current;
                            }
                            return Ok((Value::Null, Value::Null, Some(conflict)));
                        }
                        "quote attribution requires a quote capture" => {
                            return failure("invalid_field", &message)
                        }
                        _ if public_update
                            && message.starts_with("space ")
                            && message.ends_with(" does not exist") =>
                        {
                            return failure("not_found", &message);
                        }
                        _ => return Err(error),
                    }
                }
            };
            let mut capture = capture_output(capture, false);
            if public_update {
                omit_blank_title(capture.as_object_mut().unwrap());
                let receipt = cli_find::SourceDates::open(&vault)?.for_capture(&positional[0])?;
                cli_find::add_source_fields(capture.as_object_mut().unwrap(), receipt.as_ref());
                if let Some(attribution) = capture["attribution"].as_str() {
                    capture["quoteAttribution"] = json!(attribution);
                }
            }
            json!({"capture":capture, "outcome":"updated"})
        }
        "comment.add" => {
            let text = options
                .get("text")
                .and_then(Value::as_str)
                .context("comment add requires --text")?;
            let mut capture = capture_output(store.call("read", &id())?, false);
            let comment = store.call(
                "add_annotation",
                &json!({"id":positional[0],"kind":"comment","text":text}),
            )?;
            capture["commentCount"] = json!(capture_comments(&store, &id())?.len());
            json!({"capture":capture,"comment":comment})
        }
        "comment.list" => {
            store.call("read", &id())?;
            json!({"comments":capture_comments(&store, &id())?})
        }
        "space.list" => json!({"spaces":store.call("space_details", &json!({}))?}),
        "space.create" => {
            let name = positional[0].trim();
            ensure!(!name.is_empty(), "space name must not be empty");
            let before = store.resolve_space_selector(name, true)?;
            let existing = store.space_labels()?.contains_key(&before);
            options.insert("name".into(), json!(name));
            store.call("add_space", &Value::Object(options.clone()))?;
            let id = store.resolve_space_selector(name, false)?;
            let spaces = store.call("space_details", &json!({}))?;
            let space = spaces
                .as_array()
                .unwrap()
                .iter()
                .find(|space| space["id"] == id)
                .context("Space was removed")?;
            json!({"space":space,"outcome":if existing {"existing"} else {"created"}})
        }
        "tag.list" => json!({"tags": store.call("tags", &json!({}))?}),
        "vault.stats" => vault_stats(&store)?,
        _ => unreachable!("recognized compatibility command"),
    };
    Ok((data, page, error))
}

fn primary_paths(captures: &[Value]) -> Result<String> {
    let mut lines = String::new();
    for path in captures.iter().filter_map(|item| item["file"].as_str()) {
        ensure!(
            !path.contains(['\n', '\r']),
            "cannot print a path containing a line break"
        );
        lines.push_str(path);
        lines.push('\n');
    }
    Ok(lines)
}

fn capture_comments(store: &Store, id: &Value) -> Result<Vec<Value>> {
    let mut annotations: Vec<Value> = serde_json::from_value(store.call("annotations", id)?)?;
    annotations.retain(|item| item["kind"] == "comment");
    Ok(annotations)
}

fn resolve_spaces(store: &Store, names: Option<&mut Value>, allow_new: bool) -> Result<()> {
    if let Some(names) = names.and_then(Value::as_array_mut) {
        for name in names {
            *name = json!(store.resolve_space_selector(
                name.as_str().context("invalid Space selector")?,
                allow_new
            )?);
        }
    }
    Ok(())
}

fn attachment_kind(path: &Path) -> &'static str {
    match path
        .extension()
        .and_then(|ext| ext.to_str())
        .unwrap_or_default()
        .to_ascii_lowercase()
        .as_str()
    {
        "png" | "jpg" | "jpeg" | "gif" | "heic" | "webp" | "tiff" => "image",
        "pdf" => "pdf",
        "mp4" | "mov" | "m4v" | "webm" => "video",
        "mp3" | "m4a" | "wav" | "aiff" | "flac" => "audio",
        _ => "file",
    }
}

fn capture_get_missing(id: &str) -> Value {
    json!({"code":"not_found","message":format!("No capture with the ID “{id}” exists in this vault."),
        "details":{"id":id},"retryable":false})
}

fn capture_get_batch_error(items: &[Value]) -> Option<Value> {
    let failed = items.iter().filter(|item| item["ok"] == false).count();
    match failed {
        0 => None,
        1 if items.len() == 1 => Some(items[0]["error"].clone()),
        _ => {
            let (code, message) = if failed == items.len() {
                (
                    "not_found",
                    format!("All {failed} requested items failed. Per-item results are in data."),
                )
            } else {
                (
                    "partial_failure",
                    format!(
                        "{failed} of the requested items failed. Per-item results are in data."
                    ),
                )
            };
            Some(
                json!({"code":code,"message":message,"retryable":false,"details":{"failedCount":failed}}),
            )
        }
    }
}

fn history_date(value: &Value) -> Option<Value> {
    let timestamp = chrono::DateTime::from_timestamp_millis(value.as_i64()?)?;
    Some(json!(
        timestamp.to_rfc3339_opts(chrono::SecondsFormat::Millis, true)
    ))
}

fn capture_created_date(value: &Value) -> Option<Value> {
    let timestamp = chrono::DateTime::from_timestamp(value.as_i64()?, 0)?;
    Some(json!(
        timestamp.to_rfc3339_opts(chrono::SecondsFormat::Secs, true)
    ))
}

fn capture_output(mut capture: Value, include_body: bool) -> Value {
    let fields = capture.as_object_mut().expect("store capture object");
    public_triage(fields);
    for (from, to) in [
        ("kind", "type"),
        ("favorite", "pinned"),
        ("trashed", "deleted"),
        ("file", "primaryPath"),
        ("created_at", "createdAt"),
        ("updated_at", "updatedAt"),
        ("opened_at", "openedAt"),
    ] {
        if let Some(mut value) = fields.remove(from) {
            if from == "created_at" {
                if let Some(date) = capture_created_date(&value) {
                    value = date;
                }
            }
            if matches!(from, "updated_at" | "opened_at") {
                let Some(date) = history_date(&value) else {
                    continue;
                };
                value = date;
            }
            fields.insert(to.into(), value);
        }
    }
    if !include_body {
        fields.remove("body");
    }
    capture
}

fn omit_blank_title(fields: &mut Map<String, Value>) {
    if fields
        .get("title")
        .and_then(Value::as_str)
        .is_some_and(|title| title.trim().is_empty())
    {
        fields.remove("title");
    }
}

fn public_triage(fields: &mut Map<String, Value>) {
    if fields.get("triage").is_some_and(|value| value == "archive") {
        fields.insert("triage".into(), json!("archived"));
    }
}

fn ascending_order(order: Option<&str>) -> Result<bool> {
    match order {
        None | Some("desc") => Ok(false),
        Some("asc") => Ok(true),
        _ => bail!("--order expects asc or desc"),
    }
}

fn history_sort(sort: Option<&str>, ascending: bool, grouped: bool) -> Option<&'static str> {
    match (sort, ascending, grouped) {
        (Some("updated"), false, true) => Some("cli_updated"),
        (Some("updated"), true, true) => Some("cli_updated_asc"),
        (Some("opened"), false, true) => Some("cli_opened"),
        (Some("opened"), true, true) => Some("cli_opened_asc"),
        (Some("updated"), false, false) => Some("updated"),
        (Some("updated"), true, false) => Some("updated_asc"),
        (Some("opened"), false, false) => Some("opened"),
        (Some("opened"), true, false) => Some("opened_asc"),
        _ => None,
    }
}

struct CaptureListPage {
    rows: Vec<Value>,
    comments: std::collections::HashMap<String, String>,
    page: Value,
    offset: u64,
    options_hash: String,
    result_hash: String,
    refinements: Value,
    alternatives: Option<scrollable::FindAlternatives>,
    meaning_total: u64,
    meaning_matches: std::collections::HashSet<String>,
}

impl CaptureListPage {
    fn cli_cursor(&self, returned: usize) -> Value {
        json!(format!(
            "p2:{}:{}:{}",
            self.options_hash,
            self.offset + returned as u64,
            self.result_hash
        ))
    }
}

fn list_rows(
    store: &Store,
    mut options: Map<String, Value>,
    include_refinements: bool,
    grouped: bool,
) -> Result<CaptureListPage> {
    let precise_search = options.remove("precise_search").is_some();
    let meaning_ids = options.remove("meaning_ids");
    let limit = options
        .remove("limit")
        .and_then(|n| n.as_u64())
        .unwrap_or(50);
    cli_find::validate_limit(limit, 200)?;
    let offset = options.remove("offset").and_then(|n| n.as_u64());
    let cursor = options.remove("cursor");
    ensure!(
        offset.is_none() || cursor.is_none(),
        "use either --offset or --cursor"
    );
    let options_sort = options.remove("sort");
    let explicit_sort = options_sort.is_some();
    ensure!(
        matches!(
            options_sort.as_ref().and_then(Value::as_str),
            None | Some("created" | "relevance" | "updated" | "opened")
        ),
        "sort must be created, relevance, updated, or opened"
    );
    let order = options.remove("order");
    let ascending = ascending_order(order.as_ref().and_then(Value::as_str))?;
    let sort_field = options_sort.as_ref().and_then(Value::as_str);
    let history_sort = history_sort(sort_field, ascending, grouped);
    let sort = history_sort.unwrap_or(if ascending { "oldest" } else { "newest" });
    let has_query = options.contains_key("query") || options.contains_key("query_colors");
    let browse_search = precise_search
        && options["query"]
            .as_str()
            .is_some_and(|query| query.trim().is_empty());
    let precise_creation = grouped
        && (sort_field == Some("created") || sort_field.is_none() && (!has_query || browse_search));
    if ((has_query && !browse_search) || options.contains_key("color"))
        && sort == "newest"
        && (sort_field == Some("relevance") || !explicit_sort && order.is_some())
    {
        options.insert("sort".into(), json!("relevance"));
    } else if sort != "newest" || order.is_some() || !has_query || explicit_sort {
        options.insert("sort".into(), json!(sort));
    }
    if let Some(triage) = options.get_mut("triage") {
        match triage.as_str() {
            Some("inbox" | "later" | "archive") => {}
            Some("archived") => *triage = json!("archive"),
            _ => bail!("invalid triage filter"),
        }
    }
    use sha2::{Digest, Sha256};
    let options_hash = format!("{:x}", Sha256::digest(serde_json::to_vec(&options)?));
    let mut expected_result = None;
    let offset = if let Some(cursor) = &cursor {
        let cursor = cursor.as_str().ok_or_else(cli_find::cursor_error)?;
        let (hash, tail) = cursor
            .strip_prefix("p2:")
            .unwrap_or(cursor)
            .split_once(':')
            .ok_or_else(cli_find::cursor_error)?;
        let (offset, checksum) = if cursor.starts_with("p2:") {
            let (offset, checksum) = tail.split_once(':').ok_or_else(cli_find::cursor_error)?;
            (offset, Some(checksum))
        } else {
            (tail, None)
        };
        if hash != options_hash {
            return Err(cli_find::cursor_query_error().into());
        }
        expected_result = checksum;
        offset
            .parse::<u64>()
            .map_err(|_| cli_find::cursor_error())?
    } else {
        offset.unwrap_or(0)
    };

    if options.remove("all_states").is_some() {
        options.insert("scope".into(), json!("any_state"));
    }
    if let Some(ids) = meaning_ids.filter(|_| cursor.is_none() || expected_result.is_some()) {
        options.insert("meaning_ids".into(), ids);
    }
    if precise_creation {
        options.insert(
            "sort".into(),
            json!(if ascending {
                "cli_created_asc"
            } else {
                "cli_created"
            }),
        );
    }
    options.insert("limit".into(), json!(limit));
    options.insert("offset".into(), json!(offset));
    let snapshot = store.find_page(&options, include_refinements && offset == 0)?;
    cli_find::validate_cursor_result(expected_result, &snapshot.fingerprint)?;
    let refinements = match snapshot.refinements {
        Some([kinds, tags, spaces]) => cli_find::FindRefinements {
            kinds,
            tags,
            spaces,
        }
        .json(&store.space_labels()?),
        None => json!({"tags":[],"spaces":[],"types":[]}),
    };
    let next = offset + snapshot.rows.len() as u64;
    let mut result = CaptureListPage {
        rows: snapshot.rows,
        comments: snapshot.comments,
        offset,
        options_hash,
        result_hash: snapshot.fingerprint,
        refinements,
        alternatives: snapshot.alternatives,
        meaning_total: snapshot.meaning_total,
        meaning_matches: snapshot.meaning_matches,
        page: json!({"returned":next - offset,"total":snapshot.total,"hasMore":next < snapshot.total}),
    };
    result.page["nextCursor"] = if next < snapshot.total {
        result.cli_cursor(result.rows.len())
    } else {
        Value::Null
    };
    Ok(result)
}

fn capture_rows(
    store: &Store,
    mut options: Map<String, Value>,
) -> impl Iterator<Item = Result<Value>> + '_ {
    const BATCH: usize = 200;
    let mut offset = 0;
    let mut rows = Vec::new().into_iter();
    let mut done = false;
    std::iter::from_fn(move || {
        if let Some(row) = rows.next() {
            return Some(Ok(row));
        }
        if done {
            return None;
        }
        options.insert("limit".into(), json!(BATCH));
        options.insert("offset".into(), json!(offset));
        match store
            .call("list", &json!(options))
            .and_then(|data| serde_json::from_value::<Vec<Value>>(data).map_err(Into::into))
        {
            Ok(page) => {
                done = page.len() < BATCH;
                offset += page.len();
                rows = page.into_iter();
                rows.next().map(Ok)
            }
            Err(error) => {
                done = true;
                Some(Err(error))
            }
        }
    })
}

fn vault_current(path: &Path) -> Result<Value> {
    let vault = path.canonicalize()?;
    let db = rusqlite::Connection::open_with_flags(
        vault.join("scrollable.sqlite3"),
        rusqlite::OpenFlags::SQLITE_OPEN_READ_ONLY,
    )?;
    db.busy_timeout(std::time::Duration::from_secs(5))?;
    let schema: i64 = db.query_row("PRAGMA user_version", [], |row| row.get(0))?;
    let (id, name): (String, String) = db.query_row(
        "SELECT id,name FROM vault_identity WHERE singleton=1", [],
        |row| Ok((row.get(0)?, row.get(1)?)),
    ).context("read vault identity (older libraries acquire an identity when opened in the current app)")?;
    Ok(
        json!({"id":format!("vault_{id}"),"name":name,"path":vault,"schemaVersion":schema,"environment":"custom"}),
    )
}

fn vault_stats(store: &Store) -> Result<Value> {
    let mut by_type = std::collections::BTreeMap::new();
    let mut captures = 0;
    let mut pinned = 0;
    for row in capture_rows(store, Map::new()) {
        let row = row?;
        *by_type
            .entry(
                row["kind"]
                    .as_str()
                    .context("missing capture type")?
                    .to_owned(),
            )
            .or_insert(0_u64) += 1;
        captures += 1;
        pinned += u64::from(row["favorite"] == true);
    }
    let count_entries = |operation| -> Result<usize> {
        let list: Vec<Value> = serde_json::from_value(store.call(operation, &json!({}))?)?;
        Ok(list.len())
    };
    Ok(json!({
        "byType":by_type, "captureCount":captures, "pinnedCount":pinned,
        "deletedCount":store.call("count", &json!({"scope":"trash"}))?,
        "spaceCount":count_entries("spaces")?, "tagCount":count_entries("tags")?
    }))
}
