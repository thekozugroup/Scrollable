use serde_json::{json, Value};
use std::{
    fs,
    path::Path,
    process::{Command, Output},
};

fn install(home: &Path, shell: &str) -> Command {
    let mut cmd = Command::new(env!("CARGO_BIN_EXE_scrollable"));
    cmd.arg("install")
        .current_dir(home)
        .env("HOME", home)
        .env("SHELL", shell)
        .env_remove("XDG_DATA_HOME");
    cmd
}

fn report(output: Output, status: i32) -> Value {
    assert_eq!(
        output.status.code(),
        Some(status),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    serde_json::from_slice(&output.stdout).unwrap()
}

#[test]
fn completions_use_shell_paths_and_support_an_explicit_output() {
    let home = tempfile::tempdir().unwrap();
    let home = home.path();
    for (shell, path, auto_loads, signature) in [
        ("zsh", ".zsh/completions/_scrollable", false, "#compdef"),
        (
            "bash",
            ".local/share/bash-completion/completions/scrollable",
            true,
            "compgen",
        ),
        (
            "fish",
            ".config/fish/completions/scrollable.fish",
            true,
            "complete -c scrollable",
        ),
    ] {
        let mut command = install(home, &format!("/bin/{shell}"));
        let result = report(command.args(["completions", "--json"]).output().unwrap(), 0);
        assert_eq!(result["data"]["path"], json!(home.join(path)));
        assert_eq!(result["data"]["shell"], shell);
        assert_eq!(result["data"]["autoLoads"], auto_loads);
        let script = fs::read_to_string(home.join(path)).unwrap();
        assert!(script.contains(signature));
        assert!(script.lines().any(|line| line.contains("capabilities")
            && line.contains("install")
            && line.contains("vault")));
        assert!(script.contains("completions"));
        assert!(script.contains("dry-run"));
    }
    let path = home.join("custom/script");
    let args = [
        "completions",
        "--shell",
        "zsh",
        "--output",
        "custom/script",
        "--format",
        "json",
        "--request-id",
        "completions-test",
    ];
    let mut command = install(home, "/bin/sh");
    let result = report(command.args(args).output().unwrap(), 0);
    assert_eq!(result["requestId"], "completions-test");
    assert_eq!(result["data"]["autoLoads"], false);
    assert_eq!(
        fs::read_to_string(path).unwrap(),
        fs::read_to_string(home.join(".zsh/completions/_scrollable")).unwrap()
    );
    let result = report(
        install(home, "/bin/sh")
            .args(["completions", "--json"])
            .output()
            .unwrap(),
        2,
    );
    assert_eq!(result["error"]["code"], "invalid_input");
}

#[cfg(unix)]
#[test]
fn link_dry_run_conflicts_and_repeated_installations() {
    use std::os::unix::fs::PermissionsExt;

    let home = tempfile::tempdir().unwrap();
    let home = home.path();
    let directory = home.join(".local/bin");
    let earlier = home.join("earlier");
    let dest = directory.join("scrollable");
    let another_cli = earlier.join("scrollable");
    let path = std::env::join_paths([&earlier, &directory]).unwrap();
    let run = |extra: &[&str], status| {
        report(
            install(home, "/bin/bash")
                .args(["cli", "--json"])
                .args(extra)
                .env("PATH", &path)
                .output()
                .unwrap(),
            status,
        )
    };

    let planned = run(&["--dry-run"], 0);
    assert_eq!(planned["data"]["outcome"], "planned");
    assert_eq!(planned["data"]["onPath"], false);
    assert!(!directory.exists());
    fs::create_dir_all(&earlier).unwrap();
    fs::write(&another_cli, "#!/bin/sh\n").unwrap();
    fs::set_permissions(&another_cli, fs::Permissions::from_mode(0o755)).unwrap();
    let created = run(&[], 0);
    assert_eq!(created["data"]["outcome"], "created");
    assert_eq!(
        created["data"]["effectiveBinary"],
        json!(another_cli.canonicalize().unwrap())
    );
    assert_eq!(created["data"]["conflicts"][0]["shadowsLink"], true);
    assert_eq!(
        fs::read_link(&dest).unwrap(),
        Path::new(created["data"]["source"].as_str().unwrap())
    );
    assert_eq!(run(&["--dry-run"], 0)["data"]["outcome"], "unchanged");
    let invoked = Command::new(&dest)
        .args(["install", "cli", "--json"])
        .env("HOME", home)
        .env("PATH", &path)
        .output()
        .unwrap();
    assert_eq!(report(invoked, 0)["data"]["outcome"], "unchanged");

    fs::remove_file(&dest).unwrap();
    fs::write(&dest, "existing file").unwrap();
    assert_eq!(run(&["--dry-run"], 5)["error"]["code"], "conflict");
    assert_eq!(fs::read_to_string(&dest).unwrap(), "existing file");
    assert_eq!(run(&["--force"], 0)["data"]["outcome"], "replaced");
    fs::remove_file(&dest).unwrap();
    fs::create_dir(&dest).unwrap();
    assert_eq!(run(&["--force"], 5)["error"]["code"], "conflict");
    assert!(dest.is_dir());
}
