use anyhow::{bail, ensure, Context, Result};
use scrollable::{LocalSubmission, Store};
use serde_json::{json, Value};
use std::{fs::File, io::Read, path::Path};

pub(super) const USAGE: &str =
    "capture submit --vault PATH --request PATH [--attachment-paths PATH] [--json]";

pub(super) fn run(args: &[String]) -> Result<()> {
    if args == ["--help"] || args == ["-h"] {
        println!("Usage: scrollable {USAGE}");
        return Ok(());
    }
    let mut flags = std::collections::HashMap::new();
    let mut iter = args.iter();
    while let Some(flag) = iter.next() {
        match flag.as_str() {
            "--vault" | "--request" | "--attachment-paths" | "--request-id" => {
                let value = iter
                    .next()
                    .with_context(|| format!("{flag} requires a value"))?;
                ensure!(
                    !value.is_empty() && flags.insert(flag.as_str(), value).is_none(),
                    "invalid or duplicate {flag}"
                );
            }
            "--json" | "--compact" | "--non-interactive" | "--no-color" => {}
            "--format" if iter.next().is_some_and(|value| value == "json") => {}
            _ => bail!("unsupported capture submit argument: {flag}"),
        }
    }
    let vault = flags.get("--vault").context("--vault is required")?;
    let path = flags.get("--request").context("--request is required")?;
    let result = (|| -> Result<Value> {
        let request = LocalSubmission::parse(read_json(path)?)?;
        let paths = flags
            .get("--attachment-paths")
            .map(|path| {
                serde_json::from_value(read_json(path)?).context("invalid attachment paths")
            })
            .transpose()?
            .unwrap_or_default();
        Store::open(Path::new(vault))?.submit_local(request, &paths)
    })();
    let (data, error, status) = match result {
        Ok(data) => {
            let error = partial_error(&data);
            let status = if error.is_some() { 6 } else { 0 };
            (data, error, status)
        }
        Err(error) => {
            let message = format!("{error:#}");
            let (code, status) = if message.starts_with("idempotency_conflict:") {
                ("idempotency_conflict", 5)
            } else {
                ("invalid_input", 2)
            };
            (
                Value::Null,
                Some(json!({"code":code,"message":message,"retryable":false})),
                status,
            )
        }
    };
    let mut envelope = super::cli_capabilities::envelope("capture.submit", data, error);
    if let Some(id) = flags.get("--request-id") {
        envelope["requestId"] = json!(id);
    }
    println!("{}", serde_json::to_string_pretty(&envelope)?);
    if status != 0 {
        std::process::exit(status)
    }
    Ok(())
}

pub(super) fn partial_error(data: &Value) -> Option<Value> {
    let rejected = data["counts"]["rejected"].as_u64().unwrap_or(0);
    (rejected > 0).then(|| {
        let count = data["items"].as_array().map_or(0, Vec::len);
        json!({"code":"partial_failure",
            "message":format!("{rejected} of {count} captures failed. See per-item results."),
            "retryable":false})
    })
}

fn read_json(path: &str) -> Result<Value> {
    const LIMIT: u64 = 8 * 1024 * 1024;
    ensure!(
        std::fs::metadata(path)?.is_file(),
        "request input must be a regular file"
    );
    let mut bytes = Vec::new();
    File::open(path)?.take(LIMIT + 1).read_to_end(&mut bytes)?;
    ensure!(bytes.len() as u64 <= LIMIT, "request input is too large");
    Ok(serde_json::from_slice(&bytes)?)
}
