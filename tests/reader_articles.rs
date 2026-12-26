use anyhow::Result;
use scrollable::Store;
use serde_json::json;
use std::fs;

#[test]
fn article_is_atomic_separate_searchable_and_survives_backup_replica() -> Result<()> {
    let root = tempfile::tempdir()?;
    let vault = root.path().join("vault");
    let store = Store::open(&vault)?;
    let article = json!({"source_url":"https://example.com/start","final_url":"https://example.com/final","text":"Quetzalcoatl extracted article"});
    let saved = store.call("save", &json!({"title":"Link", "kind":"link", "url":"https://example.com/start", "body":"My personal note", "reader_article":article}))?;
    let id = &saved["id"];
    assert_eq!(store.call("reader_article", &json!({"id":id}))?, article);
    let graph = store.call("graph_inputs", &json!({}))?;
    assert_eq!(graph[0]["id"], *id);
    assert_eq!(
        graph[0]["excerpt"],
        "My personal note Quetzalcoatl extracted article"
    );
    assert_eq!(
        store.call("read", &json!({"id":id}))?["body"],
        "My personal note"
    );
    assert_eq!(
        store.call("agent_read", &json!({"id":id}))?["reader_article"],
        article
    );
    assert_eq!(
        store.call("list", &json!({"query":"quetzalcoatl"}))?[0]["id"],
        *id
    );
    assert!(store.call("save_reader_article", &json!({"id":id,"source_url":"https://example.com/old","final_url":"https://example.com/final","text":"bad"})).is_err());
    assert!(store
        .call(
            "save",
            &json!({"title":"Invalid","kind":"note","reader_article":article})
        )
        .is_err());
    assert_eq!(store.call("count", &json!({}))?, 1);
    let backup = root.path().join("backup");
    store.call("backup", &json!({"path":backup}))?;
    assert_eq!(
        Store::open(&backup)?.call("reader_article", &json!({"id":id}))?,
        article
    );
    let shared = root.path().join("shared");
    fs::create_dir(&shared)?;
    store.call("sync", &json!({"path":shared}))?;
    let other = Store::open(&root.path().join("other"))?;
    other.call("sync", &json!({"path":shared}))?;
    assert_eq!(other.call("reader_article", &json!({"id":id}))?, article);
    drop(store);
    let store = Store::open(&vault)?;
    assert_eq!(store.call("reader_article", &json!({"id":id}))?, article);
    store.call("update", &json!({"id":id,"url":"https://example.com/new"}))?;
    assert_eq!(
        store.call("reader_article", &json!({"id":id}))?,
        json!(null)
    );
    assert!(store
        .call("list", &json!({"query":"quetzalcoatl"}))?
        .as_array()
        .unwrap()
        .is_empty());
    assert_eq!(
        store.call("read", &json!({"id":id}))?["body"],
        "My personal note"
    );
    assert!(store
        .call("reader_article", &json!({"id":"missing"}))
        .is_err());
    Ok(())
}

#[test]
fn rejects_non_links_trashed_and_invalid_urls() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let note = store.call("save", &json!({"title":"Note","body":"keep"}))?;
    assert!(store
        .call("reader_article", &json!({"id":note["id"]}))
        .is_err());
    let link = store.call("save", &json!({"title":"Link","url":"https://example.com"}))?;
    let id = &link["id"];
    assert!(store.call("save_reader_article", &json!({"id":id,"source_url":"https://example.com","final_url":"file:///etc/passwd","text":"x"})).is_err());
    store.call("save_reader_article", &json!({"id":id,"source_url":"https://example.com","final_url":"https://example.com/page","text":"saved"}))?;
    store.call("update", &json!({"id":id,"trashed":true}))?;
    assert!(store.call("reader_article", &json!({"id":id})).is_err());
    assert!(store.call("save_reader_article", &json!({"id":id,"source_url":"https://example.com","final_url":"https://example.com/page","text":"bad"})).is_err());
    store.call("update", &json!({"id":id,"trashed":false}))?;
    assert_eq!(
        store.call("reader_article", &json!({"id":id}))?["text"],
        "saved"
    );
    Ok(())
}

#[test]
fn existing_web_capture_kinds_accept_reader_content() -> Result<()> {
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    for kind in ["link", "url", "web", "article", "Web"] {
        let saved = store.call("save", &json!({"title":"Web reference","kind":kind,"url":"https://example.com/start","reader_article":{"source_url":"https://example.com/start","final_url":"https://example.com/page","text":"Paper swatches"}}))?;
        let article = store.call("reader_article", &json!({"id":saved["id"]}))?;
        assert_eq!(article["text"], "Paper swatches");
        let graph = store.call("graph_inputs", &json!({}))?;
        assert_eq!(graph[0]["id"], saved["id"]);
        assert_eq!(graph[0]["excerpt"].as_str().unwrap().trim(), "Paper swatches");
    }
    Ok(())
}

#[test]
fn article_roundtrips_through_mcp_read_and_get() -> Result<()> {
    use std::io::Write;
    use std::process::{Command, Stdio};
    let root = tempfile::tempdir()?;
    let store = Store::open(root.path())?;
    let saved = store.call("save", &json!({"title":"Agent article","preference":"dislike","url":"https://example.com","body":"private note","reader_article":{"source_url":"https://example.com","final_url":"https://example.com/path","text":"Offline article text"}}))?;
    let id = saved["id"].as_str().unwrap();
    let handoff = store.call("create_handoff", &json!({"ids":[id]}))?;
    let batch = store.call("read_batch", &json!({"ids":[id],"include_context":true}))?;
    assert_eq!(batch[0]["reader_article"]["text"], "Offline article text");
    assert!(store.call("read_batch", &json!({"ids":[id]}))?[0]
        .get("reader_article")
        .is_none());
    let requests = [
        json!({"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"scrollable_get","arguments":{"ids":[id]}}}),
        json!({"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"scrollable_read","arguments":{"uri":format!("scrollable://open/{id}")}}}),
        json!({"jsonrpc":"2.0","id":3,"method":"resources/read","params":{"uri":handoff["uri"]}}),
    ];
    let mut child = Command::new(env!("CARGO_BIN_EXE_scrollable"))
        .args(["mcp", "--vault", root.path().to_str().unwrap()])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()?;
    child.stdin.take().unwrap().write_all(
        (requests
            .iter()
            .map(|r| r.to_string())
            .collect::<Vec<_>>()
            .join("\n")
            + "\n")
            .as_bytes(),
    )?;
    let output = child.wait_with_output()?;
    assert!(output.status.success());
    let lines: Vec<serde_json::Value> = String::from_utf8(output.stdout)?
        .lines()
        .map(serde_json::from_str)
        .collect::<std::result::Result<_, _>>()?;
    assert_eq!(
        lines[0]["result"]["structuredContent"]["data"]["items"][0]["capture"]["reader_article"]
            ["text"],
        "Offline article text"
    );
    let single = lines[1]["result"]["content"][0]["text"].as_str().unwrap();
    let handoff = lines[2]["result"]["contents"][0]["text"].as_str().unwrap();
    for expected in [
        "Preference: dislike",
        "Source: https://example.com",
        "private note",
        "Offline article text",
    ] {
        assert!(single.contains(expected), "{expected} missing from capture");
    }
    assert!(handoff.contains(single));
    Ok(())
}
