use super::{cli_capabilities, cli_completion_scripts, compatibility_usage};
use anyhow::{bail, ensure, Context, Result};
use serde_json::{json, Value};
use std::{
    env, fs,
    io::{ErrorKind, Write},
    path::{Path, PathBuf},
    time::Instant,
};

pub(super) const CLI_USAGE: &str =
    "install cli [--force] [--dry-run] [--json | --md | --format pretty|md|json] [--request-id ID]";
pub(super) const COMPLETIONS_USAGE: &str =
    "install completions [--shell zsh|bash|fish] [--output PATH] [--json | --md | --format pretty|md|json] [--request-id ID]";
const SHELLS: [&str; 3] = ["zsh", "bash", "fish"];

#[derive(Default)]
struct Options<'a> {
    format: Option<&'a str>,
    request_id: Option<&'a str>,
    shell: Option<&'a str>,
    output: Option<&'a str>,
    force: bool,
    dry_run: bool,
    compact: bool,
}

struct Failure {
    status: i32,
    error: Value,
}

impl Failure {
    fn new(status: i32, code: &str, message: impl Into<String>) -> Self {
        Self {
            status,
            error: json!({"code":code,"message":message.into(),"retryable":false}),
        }
    }
}

impl From<anyhow::Error> for Failure {
    fn from(error: anyhow::Error) -> Self {
        Self::new(1, "operation_failed", format!("{error:#}"))
    }
}

pub(super) fn run(args: &[String]) -> Result<()> {
    let Some((leaf, args)) = args.split_first() else {
        println!("Usage: scrollable install <cli|completions>");
        return Ok(());
    };
    let usage = match leaf.as_str() {
        "--help" | "-h" => {
            println!("Usage: scrollable install <cli|completions>");
            return Ok(());
        }
        "cli" => CLI_USAGE,
        "completions" => COMPLETIONS_USAGE,
        _ => bail!("Usage: scrollable install <cli|completions>"),
    };
    let started = Instant::now();
    let mut options = Options::default();
    let declared_json = args.iter().any(|arg| arg == "--json")
        || args
            .windows(2)
            .any(|pair| pair[0] == "--format" && pair[1] == "json");
    let command = format!("install.{leaf}");
    let outcome = match options.parse(leaf, args) {
        Ok(true) => {
            println!("Usage: scrollable {usage}");
            return Ok(());
        }
        Ok(false) if leaf == "cli" => install_link(&options),
        Ok(false) => install_completions(&options),
        Err(error) => Err(Failure::new(2, "invalid_usage", format!("{error:#}"))),
    };
    if declared_json {
        let (data, error) = match &outcome {
            Ok(report) => (report.clone(), None),
            Err(failure) => (Value::Null, Some(failure.error.clone())),
        };
        let mut response = cli_capabilities::envelope(&command, data, error);
        response["meta"]["durationMs"] = json!(started.elapsed().as_millis());
        if let Some(id) = options.request_id {
            response["requestId"] = json!(id);
        }
        if options.compact {
            println!("{response}");
        } else {
            println!("{}", serde_json::to_string_pretty(&response)?);
        }
    } else if let Ok(report) = &outcome {
        if leaf == "cli" {
            println!(
                "{} {} → {}",
                match report["outcome"].as_str() {
                    Some("planned") => "Would link",
                    Some("unchanged") => "Already linked",
                    _ => "Linked",
                },
                report["linkPath"].as_str().unwrap_or_default(),
                report["source"].as_str().unwrap_or_default()
            );
            if let Some(conflict) = report["conflicts"]
                .as_array()
                .and_then(|items| items.iter().find(|item| item["shadowsLink"] == true))
            {
                println!(
                    "PATH selects {} before the installed link.",
                    conflict["path"].as_str().unwrap_or_default()
                );
            }
        } else {
            println!(
                "Installed {} completions to {}.",
                report["shell"].as_str().unwrap_or_default(),
                report["path"].as_str().unwrap_or_default()
            );
        }
        if let Some(step) = report["manualStep"]
            .as_str()
            .or(report["pathStep"].as_str())
        {
            println!("{step}");
        }
    } else if let Err(failure) = &outcome {
        eprintln!("{}", failure.error["message"].as_str().unwrap_or_default());
    }
    if let Err(failure) = outcome {
        std::process::exit(failure.status);
    }
    Ok(())
}

impl<'a> Options<'a> {
    fn parse(&mut self, leaf: &str, args: &'a [String]) -> Result<bool> {
        let mut args = args.iter().map(String::as_str);
        let mut vault = None;
        while let Some(arg) = args.next() {
            let mut value = || {
                args.next()
                    .filter(|value| !value.is_empty() && !value.starts_with("--"))
                    .with_context(|| format!("{arg} requires a value"))
            };
            let format = match arg {
                "--help" | "-h" => return Ok(true),
                "--json" => "json",
                "--md" => "md",
                "--format" => value()?,
                "--force" if leaf == "cli" => {
                    self.force = true;
                    continue;
                }
                "--dry-run" if leaf == "cli" => {
                    self.dry_run = true;
                    continue;
                }
                "--shell" if leaf == "completions" => {
                    ensure!(self.shell.is_none(), "duplicate {arg}");
                    let shell = value()?;
                    ensure!(SHELLS.contains(&shell), "expected zsh, bash, or fish");
                    self.shell = Some(shell);
                    continue;
                }
                "--output" if leaf == "completions" => {
                    ensure!(self.output.is_none(), "duplicate {arg}");
                    self.output = Some(value()?);
                    continue;
                }
                "--compact" => {
                    self.compact = true;
                    continue;
                }
                "--request-id" => {
                    ensure!(self.request_id.is_none(), "duplicate {arg}");
                    self.request_id = Some(value()?);
                    continue;
                }
                "--vault" => {
                    ensure!(vault.is_none(), "duplicate {arg}");
                    vault = Some(value()?);
                    continue;
                }
                "--no-color" | "--non-interactive" | "--verbose" => continue,
                _ => bail!("unknown argument: {arg}"),
            };
            ensure!(
                self.format.is_none(),
                "output options are mutually exclusive"
            );
            ensure!(
                matches!(format, "pretty" | "md" | "json"),
                "expected pretty, md, or json"
            );
            self.format = Some(format);
        }
        Ok(false)
    }
}

fn home() -> Result<PathBuf> {
    env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|path| path.is_absolute())
        .context("HOME must be set to an absolute path")
}

fn login_shell() -> String {
    env::var_os("SHELL")
        .and_then(|shell| {
            Path::new(&shell)
                .file_name()
                .map(|name| name.to_string_lossy().into_owned())
        })
        .unwrap_or_default()
}

fn install_completions(options: &Options<'_>) -> Result<Value, Failure> {
    let login = login_shell();
    let shell = options.shell.unwrap_or(&login);
    if !SHELLS.contains(&shell) {
        let mut failure = Failure::new(
            2,
            "invalid_input",
            format!("Unsupported login shell: {shell:?}."),
        );
        failure.error["details"] = json!({"allowed":SHELLS});
        failure.error["suggestions"] = json!(["Pass --shell zsh, --shell bash, or --shell fish."]);
        return Err(failure);
    }
    let mut report = json!({"shell":shell,"autoLoads":false});
    let path = if let Some(output) = options.output {
        std::path::absolute(output).context("resolve completion output path")?
    } else {
        let home = home()?;
        match shell {
            "zsh" => {
                report["manualStep"] =
                    json!("Add fpath=(~/.zsh/completions $fpath) before compinit in ~/.zshrc.");
                home.join(".zsh/completions/_scrollable")
            }
            "bash" => {
                report["autoLoads"] = json!(true);
                report["manualStep"] =
                    json!("Requires bash-completion v2 (brew install bash-completion@2).");
                env::var_os("XDG_DATA_HOME")
                    .map(PathBuf::from)
                    .filter(|path| path.is_absolute())
                    .unwrap_or_else(|| home.join(".local/share"))
                    .join("bash-completion/completions/scrollable")
            }
            _ => {
                report["autoLoads"] = json!(true);
                home.join(".config/fish/completions/scrollable.fish")
            }
        }
    };
    let mut syntax = cli_capabilities::commands_catalog()
        .iter()
        .map(|(path, usage, _, access)| {
            let vault = if *access == "none" { "" } else { " --vault" };
            (*path, format!("{usage}{vault} --help"))
        })
        .collect::<Vec<_>>();
    for (alias, command) in [
        ("capture find", "capture.find"),
        ("list", "capture.list"),
        ("get", "capture.get"),
        ("edit", "capture.update"),
        ("search", "capture.search"),
        ("spaces", "space.list"),
        ("tags", "tag.list"),
        ("vaults", "vault.list"),
        ("stats", "vault.stats"),
    ] {
        syntax.push((
            alias,
            format!("{} --vault --help", compatibility_usage(command)),
        ));
    }
    let commands = syntax
        .iter()
        .map(|(path, usage)| (*path, usage.as_str()))
        .collect::<Vec<_>>();
    let script = cli_completion_scripts::render(shell, &commands);
    write_completion(&path, &script)?;
    report["path"] = json!(path);
    Ok(report)
}

fn write_completion(path: &Path, script: &str) -> Result<()> {
    let parent = path
        .parent()
        .context("completion path needs a parent directory")?;
    fs::create_dir_all(parent).with_context(|| format!("create {}", parent.display()))?;
    if let Some(target) = metadata(path)? {
        ensure!(
            target.is_file(),
            "completion output is not a regular file: {}",
            path.display()
        );
    }
    let mut staged = tempfile::NamedTempFile::new_in(parent)?;
    staged.write_all(script.as_bytes())?;
    staged
        .persist(path)
        .with_context(|| format!("write {}", path.display()))?;
    Ok(())
}

fn metadata(path: &Path) -> Result<Option<fs::Metadata>> {
    match fs::symlink_metadata(path) {
        Ok(metadata) => Ok(Some(metadata)),
        Err(error) if error.kind() == ErrorKind::NotFound => Ok(None),
        Err(error) => Err(error).with_context(|| format!("inspect {}", path.display())),
    }
}

#[cfg(unix)]
fn install_link(options: &Options<'_>) -> Result<Value, Failure> {
    use std::os::unix::{fs::symlink, fs::PermissionsExt};

    let source = env::current_exe()
        .and_then(fs::canonicalize)
        .context("locate running CLI")?;
    let directory = home()?.join(".local/bin");
    let path = directory.join("scrollable");
    let entry = metadata(&path)?;
    let is_link = entry.as_ref().is_some_and(|entry| entry.is_symlink());
    let unchanged = fs::canonicalize(&path).is_ok_and(|target| target == source);
    if !unchanged
        && entry
            .as_ref()
            .is_some_and(|entry| !is_link && (!options.force || !entry.is_file()))
    {
        let mut failure = Failure::new(
            5,
            "conflict",
            format!("Refusing to replace {}", path.display()),
        );
        failure.error["details"] = json!({"path":path});
        if entry.as_ref().is_some_and(|entry| entry.is_file()) {
            failure.error["suggestions"] = json!(["Use --force to replace the regular file."]);
        }
        return Err(failure);
    }
    let outcome = if unchanged {
        "unchanged"
    } else if options.dry_run {
        "planned"
    } else {
        fs::create_dir_all(&directory)
            .with_context(|| format!("create {}", directory.display()))?;
        if let Some(entry) = entry {
            use std::os::unix::fs::MetadataExt;
            let staging = tempfile::tempdir_in(&directory).context("stage CLI link")?;
            let staged_link = staging.path().join("link");
            symlink(&source, &staged_link).context("stage CLI symlink")?;
            let current = metadata(&path)?;
            let same_entry = current.is_some_and(|current| {
                current.ino() == entry.ino() && current.dev() == entry.dev()
            });
            if !same_entry {
                return Err(Failure::new(
                    5,
                    "conflict",
                    "Install path changed. Retry the command.",
                ));
            }
            fs::rename(&staged_link, &path)
                .with_context(|| format!("replace {}", path.display()))?;
            "replaced"
        } else {
            symlink(&source, &path).with_context(|| format!("create {}", path.display()))?;
            "created"
        }
    };
    let dirs = env::var_os("PATH")
        .map(|value| env::split_paths(&value).collect::<Vec<_>>())
        .unwrap_or_default();
    let link_position = fs::canonicalize(&directory)
        .ok()
        .and_then(|normalized_dir| {
            dirs.iter().position(|dir| {
                let dir = if dir.as_os_str().is_empty() {
                    Path::new(".")
                } else {
                    dir
                };
                fs::canonicalize(dir).is_ok_and(|canonical| canonical == normalized_dir)
            })
        });
    let mut report = json!({"source":source,"linkPath":path,"outcome":outcome,
        "onPath":link_position.is_some(),"conflicts":[]});
    if let Some(position) = link_position {
        let mut effective = source.clone();
        let mut conflicts = Vec::new();
        for (index, dir) in dirs.iter().enumerate() {
            let candidate = dir.join("scrollable");
            let Ok(resolved) = fs::canonicalize(&candidate) else {
                continue;
            };
            if index == position
                || resolved == source
                || !fs::metadata(&resolved)
                    .is_ok_and(|entry| entry.is_file() && entry.permissions().mode() & 0o111 != 0)
            {
                continue;
            }
            let shadows = index < position;
            if shadows && effective == source {
                effective.clone_from(&resolved);
            }
            conflicts.push(json!({"path":candidate,"resolvedPath":resolved,"shadowsLink":shadows}));
        }
        report["conflicts"] = json!(conflicts);
        report["effectiveBinary"] = json!(effective);
    } else {
        report["pathStep"] = json!(match login_shell().as_str() {
            "fish" => "fish_add_path ~/.local/bin",
            "bash" => "export PATH=\"$HOME/.local/bin:$PATH\"  # in ~/.bash_profile",
            _ => "export PATH=\"$HOME/.local/bin:$PATH\"  # in ~/.zshrc",
        });
    }
    Ok(report)
}

#[cfg(not(unix))]
fn install_link(_: &Options<'_>) -> Result<Value, Failure> {
    Err(Failure::new(
        1,
        "unsupported",
        "CLI symlink installation requires Unix.",
    ))
}
