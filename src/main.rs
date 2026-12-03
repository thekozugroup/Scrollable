mod mcp;
use anyhow::{bail, ensure, Context, Result};
use scrollable::Store;
use serde_json::{json, Map, Value};
use std::{
    env,
    io::{self, Read},
    path::{Path, PathBuf},
};

const HELP: &str = "Usage: scrollable <command> --vault PATH [options]\n\nCommands:\n  find [QUERY] [--type KIND] [--space NAME] [--tag TAG] [--limit N] [--offset N]\n  read ID\n  note --title TITLE (--body TEXT | --stdin) [--space NAME] [--tag TAG]\n  link URL [--title TITLE] [--space NAME] [--tag TAG]\n  file PATH [--title TITLE] [--tag TAG] [--space NAME] [--create-spaces]\n  capture list | get ID... | update ID | search QUERY\n  comment add ID --text TEXT | list ID\n  space list | create NAME\n  tag list\n  vault stats | list\n  Aliases: list, get, edit, search, spaces, tags, stats, vaults\n  mcp serve [--allow-write] [--allow-add] [--allow-organize] [--allow-trash]\n  rpc\n\nHuman commands return JSON. MCP writes require --allow-write and enabled vault permissions.";
fn main() {
    if let Err(error) = run() {
        eprintln!("{error:#}");
        std::process::exit(1);
    }
}
fn run() -> Result<()> {
    let mut argv = env::args().skip(1).collect::<Vec<_>>();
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

fn compatibility_command(args: &[String]) -> Option<Result<(&'static str, usize)>> {
    let first = args.first()?.as_str();
    let second = args.get(1).map(String::as_str);
    let cmd = match (first, second) {
        ("file", _) => ("capture.create", 1),
        ("capture", Some("list")) | ("list", _) => {
            ("capture.list", if first == "list" { 1 } else { 2 })
        }
        ("capture", Some("get")) | ("get", _) => {
            ("capture.get", if first == "get" { 1 } else { 2 })
        }
        ("capture", Some("update")) | ("edit", _) => {
            ("capture.update", if first == "edit" { 1 } else { 2 })
        }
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
        ("vault", Some("list")) | ("vaults", _) => {
            ("vault.list", if first == "vaults" { 1 } else { 2 })
        }
        ("capture" | "comment" | "space" | "tag" | "vault", _) => {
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
        "capture.create" => "file PATH [--title TITLE] [--tag TAG]... [--space NAME]... [--create-spaces]",
        "capture.list" => "capture list [--type KIND]... [--tag TAG]... [--space NAME]... [--triage STATE] [--pinned | --not-pinned] [--deleted | --all-states] [--sort created] [--order asc|desc] [--limit N] [--cursor TOKEN | --offset N] [--paths]",
        "capture.get" => "capture get ID... [--include content|context] [--require-all] [--compact]",
        "capture.update" => "capture update ID [--title TITLE] [--source-url URL] [--pin | --no-pin] [--triage STATE] [--add-tag TAG | --remove-tag TAG]... [--add-space NAME | --remove-space NAME]...",
        "capture.search" => "capture search QUERY [--limit N] [--cursor TOKEN | --offset N] [--order asc|desc]",
        "comment.add" => "comment add ID --text TEXT",
        "comment.list" => "comment list ID",
        "space.create" => "space create NAME",
        "space.list" => "space list",
        "tag.list" => "tag list",
        "vault.stats" => "vault stats",
        _ => "vault list",
    }
}

fn run_compat((command, skip): (&str, usize), argv: &[String]) -> Result<()> {
    let mut options = Map::new();
    let mut positional = Vec::new();
    let mut vault = None;
    let mut request_id = None;
    let mut args = argv[skip..].iter();
    while let Some(arg) = args.next() {
        let value = |args: &mut std::slice::Iter<'_, String>| {
            args.next()
                .cloned()
                .with_context(|| format!("{arg} requires a value"))
        };
        let key = match arg.as_str() {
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
            "--json" | "--non-interactive" | "--no-color" | "--verbose" => continue,
            "--format" => {
                ensure!(value(&mut args)? == "json", "only JSON output is supported");
                continue;
            }
            "--no-enrich" if command == "capture.create" => continue,
            "--create-spaces" if command == "capture.create" => "create_spaces",
            "--compact" if command == "capture.get" => "compact",
            "--compact" => continue,
            "--paths" if command == "capture.list" => "paths",
            "--require-all" if command == "capture.get" => "require_all",
            "--include-content" if command == "capture.get" => {
                set(&mut options, "include", json!("content"))?;
                continue;
            }
            "--pinned" | "--not-pinned" if command == "capture.list" => {
                set(&mut options, "favorite", json!(arg == "--pinned"))?;
                continue;
            }
            "--pin" | "--no-pin" if command == "capture.update" => {
                set(&mut options, "favorite", json!(arg == "--pin"))?;
                continue;
            }
            "--not-deleted" | "--deleted" | "--all-states" if command == "capture.list" => {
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
                if command == "capture.list" || command == "capture.create" && arg != "--type" =>
            {
                let key = match arg.as_str() {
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
            "--title" if matches!(command, "capture.create" | "capture.update") => "title",
            "--source-url" if command == "capture.update" => "url",
            "--text" if command == "comment.add" => "text",
            "--include" if command == "capture.get" => "include",
            "--triage" if matches!(command, "capture.list" | "capture.update") => "triage",
            "--limit" | "--offset" | "--cursor" | "--sort" | "--order"
                if matches!(command, "capture.list" | "capture.search") =>
            {
                &arg[2..]
            }
            _ if arg.starts_with('-') => bail!("unsupported argument for {command}: {arg}"),
            _ => {
                positional.push(arg.clone());
                continue;
            }
        };
        let value = match key {
            "create_spaces" | "compact" | "paths" | "require_all" => json!(true),
            "limit" | "offset" => json!(value(&mut args)?
                .parse::<u64>()
                .context("expected nonnegative integer")?),
            _ => json!(value(&mut args)?),
        };
        set(&mut options, key, value)?;
    }
    let arity = match command {
        "capture.get" => 1..=usize::MAX,
        "capture.create" | "capture.update" | "capture.search" | "comment.add" | "comment.list"
        | "space.create" => 1..=1,
        _ => 0..=0,
    };
    ensure!(
        arity.contains(&positional.len()),
        "wrong number of arguments for {command}"
    );
    let vault = vault.context("--vault is required")?;
    ensure!(!vault.as_os_str().is_empty(), "--vault requires a path");
    let (data, page, error) = match execute_compat(command, &vault, options, &positional) {
        Ok(result) => result,
        Err(error) => {
            let code = if matches!(
                error.downcast_ref::<rusqlite::Error>(),
                Some(rusqlite::Error::QueryReturnedNoRows)
            ) {
                "not_found"
            } else {
                "command_failed"
            };
            (
                Value::Null,
                Value::Null,
                Some(json!({"code":code,"message":format!("{error:#}"),"retryable":false})),
            )
        }
    };
    if let Some(paths) = data.as_str() {
        print!("{paths}");
        return Ok(());
    }
    let failed = error.is_some();
    let mut meta = json!({"cliVersion": env!("CARGO_PKG_VERSION")});
    if let Some(id) = request_id {
        meta["requestId"] = json!(id);
    }
    let mut envelope = json!({
        "schemaVersion": "scrollable.cli/v1", "command": command, "ok": !failed,
        "data": data, "page": page, "meta": meta, "warnings": []
    });
    if let Some(error) = error {
        envelope["error"] = error;
    }
    println!("{}", serde_json::to_string_pretty(&envelope)?);
    if failed {
        std::process::exit(1);
    }
    Ok(())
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
) -> Result<(Value, Value, Option<Value>)> {
    let vault = std::path::absolute(vault)?;
    if command == "vault.list" {
        let vaults = if vault.join("scrollable.sqlite3").is_file() {
            vec![json!({"path": vault.canonicalize()?})]
        } else {
            Vec::new()
        };
        return Ok((json!({"vaults": vaults}), Value::Null, None));
    }
    let store = Store::open(&vault)?;
    let id = || json!({"id": positional[0]});
    let mut page = Value::Null;
    let mut error = None;
    let compact = options.remove("compact").is_some();
    let data = match command {
        "capture.create" => {
            let path = Path::new(&positional[0]);
            ensure!(
                path.metadata()?.is_file(),
                "attachment must be a regular file"
            );
            let title = path
                .file_name()
                .and_then(|name| name.to_str())
                .context("attachment needs a filename")?;
            options.entry("title").or_insert_with(|| json!(title));
            options.insert("file".into(), json!(path));
            options.insert("kind".into(), json!(attachment_kind(path)));
            let create_spaces = options.remove("create_spaces").is_some();
            if !create_spaces {
                check_spaces(&store, options.get("spaces"))?;
            }
            let capture = store.call("save", &Value::Object(options))?;
            json!({"capture": capture_output(capture, false), "outcome": "created"})
        }
        "capture.list" | "capture.search" => {
            if command == "capture.search" {
                options.insert("query".into(), json!(positional[0]));
            }
            let paths = options.remove("paths").is_some();
            let (captures, pagination) = list_compat(&store, options)?;
            if paths {
                let mut lines = String::new();
                for path in captures.iter().filter_map(|item| item["file"].as_str()) {
                    ensure!(
                        !path.contains(['\n', '\r']),
                        "cannot print a path containing a line break"
                    );
                    lines.push_str(path);
                    lines.push('\n');
                }
                return Ok((json!(lines), Value::Null, None));
            }
            page = pagination;
            let captures = captures
                .into_iter()
                .map(|capture| capture_output(capture, false));
            if command == "capture.search" {
                let results: Vec<_> = captures
                    .map(|capture| json!({"capture":capture,"matchedBy":"words"}))
                    .collect();
                json!({"results":results})
            } else {
                json!({"captures":captures.collect::<Vec<_>>()})
            }
        }
        "capture.get" => {
            let include = options.get("include").and_then(Value::as_str);
            ensure!(
                matches!(include, None | Some("content" | "context")),
                "--include expects content or context"
            );
            let mut items = Vec::new();
            let mut failed = 0;
            for id in positional {
                match store.call("read", &json!({"id": id})) {
                    Ok(capture) => {
                        let mut capture = capture_output(capture, include.is_some() && !compact);
                        let comments = capture_comments(&store, &json!({"id": id}))?;
                        capture["commentCount"] = json!(comments.len());
                        if !compact {
                            capture["comments"] = json!(comments);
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
                        if options.contains_key("require_all") {
                            return Err(error);
                        }
                        failed += 1;
                        items.push(json!({"id":id,"ok":false,"error":{"code":"not_found","message":"Capture not found"}}));
                    }
                    Err(error) => return Err(error),
                }
            }
            if failed > 0 {
                error = Some(
                    json!({"code":"partial_failure","message":format!("{failed} capture(s) were not found"),"retryable":false}),
                );
            }
            json!({"items":items})
        }
        "capture.update" => {
            ensure!(!options.is_empty(), "capture update requires a change");
            check_spaces(&store, options.get("add_spaces"))?;
            check_spaces(&store, options.get("remove_spaces"))?;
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
                        .and_then(|rest| rest.split(['/', '?', '#']).next());
                    ensure!(
                        host.is_some_and(|host| !host.is_empty())
                            && !url.contains(char::is_whitespace)
                            && !url.contains(char::is_control),
                        "source URL must use HTTP or HTTPS"
                    );
                }
            }
            options.insert("id".into(), json!(positional[0]));
            let capture = store.call("update", &Value::Object(options))?;
            json!({"capture": capture_output(capture, false), "outcome":"updated"})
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
        "space.list" => {
            let spaces: Vec<String> = serde_json::from_value(store.call("spaces", &json!({}))?)?;
            json!({"spaces": spaces.iter().map(|name| json!({"name":name})).collect::<Vec<_>>()})
        }
        "space.create" => {
            let name = positional[0].trim();
            ensure!(!name.is_empty(), "space name must not be empty");
            let spaces: Vec<String> = serde_json::from_value(store.call("spaces", &json!({}))?)?;
            let outcome = if spaces.iter().any(|space| space == name) {
                "existing"
            } else {
                "created"
            };
            store.call("add_space", &json!({"name":name}))?;
            json!({"space":{"name":name},"outcome":outcome})
        }
        "tag.list" => json!({"tags": store.call("tags", &json!({}))?}),
        "vault.stats" => vault_stats(&store)?,
        _ => unreachable!("recognized compatibility command"),
    };
    Ok((data, page, error))
}

fn capture_comments(store: &Store, id: &Value) -> Result<Vec<Value>> {
    let mut annotations: Vec<Value> = serde_json::from_value(store.call("annotations", id)?)?;
    annotations.retain(|item| item["kind"] == "comment");
    Ok(annotations)
}

fn check_spaces(store: &Store, names: Option<&Value>) -> Result<()> {
    if let Some(names) = names.and_then(Value::as_array) {
        let spaces: Vec<String> = serde_json::from_value(store.call("spaces", &json!({}))?)?;
        for name in names.iter().filter_map(Value::as_str) {
            ensure!(
                spaces.iter().any(|space| space == name.trim()),
                "space does not exist: {name}"
            );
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

fn capture_output(mut capture: Value, include_body: bool) -> Value {
    let fields = capture.as_object_mut().expect("store capture object");
    for (from, to) in [
        ("kind", "type"),
        ("favorite", "pinned"),
        ("trashed", "deleted"),
        ("file", "primaryPath"),
        ("created_at", "createdAt"),
    ] {
        if let Some(mut value) = fields.remove(from) {
            if from == "created_at" {
                if let Some(timestamp) = value
                    .as_i64()
                    .and_then(|time| chrono::DateTime::from_timestamp(time, 0))
                {
                    value = json!(timestamp.to_rfc3339_opts(chrono::SecondsFormat::Secs, true));
                }
            }
            fields.insert(to.into(), value);
        }
    }
    if !include_body {
        fields.remove("body");
    }
    capture
}

fn list_compat(store: &Store, mut options: Map<String, Value>) -> Result<(Vec<Value>, Value)> {
    let limit = options
        .remove("limit")
        .and_then(|n| n.as_u64())
        .unwrap_or(50);
    ensure!(
        (1..=200).contains(&limit),
        "--limit must be between 1 and 200"
    );
    let offset = options.remove("offset").and_then(|n| n.as_u64());
    let cursor = options.remove("cursor");
    ensure!(
        offset.is_none() || cursor.is_none(),
        "use either --offset or --cursor"
    );
    let sort = options.remove("sort");
    let explicit_sort = sort.is_some();
    ensure!(
        matches!(
            sort.as_ref().and_then(Value::as_str),
            None | Some("created")
        ),
        "only --sort created is supported"
    );
    let order = options.remove("order");
    let sort = match order.as_ref().and_then(Value::as_str) {
        None | Some("desc") => "newest",
        Some("asc") => "oldest",
        _ => bail!("--order expects asc or desc"),
    };
    if sort != "newest" || order.is_some() || options.get("query").is_none() || explicit_sort {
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
    let signature = format!("{:x}", Sha256::digest(serde_json::to_vec(&options)?));
    let offset = match cursor {
        Some(cursor) => {
            let (_, offset) = cursor
                .as_str()
                .and_then(|cursor| cursor.split_once(':'))
                .filter(|(hash, _)| *hash == signature)
                .context("cursor does not match the list request")?;
            offset.parse::<u64>().context("invalid cursor")?
        }
        None => offset.unwrap_or(0),
    };

    let all_states = options.remove("all_states").is_some();
    let favorite = options.remove("favorite").and_then(|value| value.as_bool());
    // Pass single filters to the store and intersect repeatable filters before paging.
    let kinds = take_strings(&mut options, "kinds")?;
    let tags = take_strings(&mut options, "tags")?;
    let spaces = take_strings(&mut options, "spaces")?;
    for (key, values) in [("kind", &kinds), ("tag", &tags), ("space", &spaces)] {
        if values.len() == 1 {
            options.insert(key.into(), json!(&values[0]));
        }
    }
    let mut total = 0;
    let mut result = Vec::new();
    if !all_states && favorite.is_none() && kinds.len() <= 1 && spaces.len() <= 1 && tags.len() <= 1
    {
        total = store
            .call("count", &json!(options))?
            .as_u64()
            .context("invalid capture count")?;
        if offset < total {
            options.insert("limit".into(), json!(limit));
            options.insert("offset".into(), json!(offset));
            result = serde_json::from_value(store.call("list", &json!(options))?)?;
        }
    } else {
        let mut collect = |row: Value| -> Result<()> {
            let contains = |key: &str, required: &Vec<String>| {
                required.iter().all(|name| {
                    row[key]
                        .as_array()
                        .is_some_and(|values| values.iter().any(|value| value == name.as_str()))
                })
            };
            if favorite.is_none_or(|want| row["favorite"] == want)
                && (kinds.is_empty() || kinds.iter().any(|kind| row["kind"] == kind.as_str()))
                && contains("tags", &tags)
                && contains("spaces", &spaces)
            {
                if total >= offset && result.len() < limit as usize {
                    result.push(row);
                }
                total += 1;
            }
            Ok(())
        };
        if all_states {
            // Store exposes separate active and trash scopes. Merge their ordered streams.
            let active = capture_rows(store, options.clone());
            options.insert("scope".into(), json!("trash"));
            let trash = capture_rows(store, options);
            let (mut active, mut trash) = (active.peekable(), trash.peekable());
            while let (Some(a), Some(b)) = (active.peek(), trash.peek()) {
                let a = a.as_ref().map_err(|e| anyhow::anyhow!("{e:#}"))?;
                let b = b.as_ref().map_err(|e| anyhow::anyhow!("{e:#}"))?;
                let key = |item: &Value| item["created_at"].as_i64().unwrap_or_default();
                if if sort == "newest" {
                    key(a) >= key(b)
                } else {
                    key(a) <= key(b)
                } {
                    collect(active.next().unwrap()?)?;
                } else {
                    collect(trash.next().unwrap()?)?;
                }
            }
            for row in active.chain(trash) {
                collect(row?)?;
            }
        } else {
            for row in capture_rows(store, options) {
                collect(row?)?;
            }
        }
    }
    let next = offset.saturating_add(result.len() as u64);
    let pagination = json!({
        "returned":result.len(), "total":total, "hasMore":next < total,
        "nextCursor":(next < total).then(|| format!("{signature}:{next}"))
    });
    Ok((result, pagination))
}

fn take_strings(options: &mut Map<String, Value>, key: &str) -> Result<Vec<String>> {
    options
        .remove(key)
        .map(serde_json::from_value)
        .transpose()
        .map(|values| values.unwrap_or_default())
        .map_err(Into::into)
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
