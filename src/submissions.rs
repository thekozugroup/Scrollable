use super::Store;
use anyhow::{ensure, Context, Result};
use rusqlite::{params, OptionalExtension, Transaction, TransactionBehavior};
use serde_json::{Map, Value};
use sha2::{Digest, Sha256};

impl Store {
    pub(super) fn submit_once(&self, args: &Map<String, Value>) -> Result<Value> {
        let key = args
            .get("retry_key")
            .and_then(Value::as_str)
            .context("retry_key must be a string")?;
        ensure!(
            !key.trim().is_empty() && key.len() <= 512,
            "retry_key must contain 1 to 512 bytes"
        );
        let capture = args
            .get("capture")
            .and_then(Value::as_object)
            .context("capture must be an object")?;
        ensure!(
            capture
                .keys()
                .all(|k| matches!(k.as_str(), "title" | "kind" | "body" | "url")),
            "unsupported capture field"
        );
        let kind = capture
            .get("kind")
            .and_then(Value::as_str)
            .context("kind must be a string")?;
        ensure!(
            matches!(kind, "note" | "link"),
            "only notes and links are supported"
        );
        let title = capture
            .get("title")
            .and_then(Value::as_str)
            .context("title must be a string")?;
        let content = match kind {
            "note" => capture.get("body"),
            _ => capture.get("url"),
        }
        .and_then(Value::as_str)
        .context("capture content must be a string")?;
        ensure!(
            !title.trim().is_empty() && !content.trim().is_empty(),
            "title and content must not be empty"
        );
        ensure!(capture.len() == 3, "unexpected capture fields");
        let hash = Sha256::digest(serde_json::to_vec(&[kind, title, content])?);
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        tx.execute_batch("CREATE TABLE IF NOT EXISTS mcp_submission_keys (retry_key TEXT PRIMARY KEY, content_hash BLOB NOT NULL, capture_id TEXT NOT NULL)")?;
        let existing: Option<(Vec<u8>, String)> = tx
            .query_row(
                "SELECT content_hash, capture_id FROM mcp_submission_keys WHERE retry_key = ?",
                [key],
                |row| Ok((row.get(0)?, row.get(1)?)),
            )
            .optional()?;
        let result = if let Some((previous_hash, id)) = existing {
            ensure!(
                previous_hash == hash.as_slice(),
                "retry key already used for different content"
            );
            self.read(&tx, &id)?
        } else {
            let saved = self.write_capture(&tx, "save", capture, None, None)?;
            tx.execute("INSERT INTO mcp_submission_keys(retry_key, content_hash, capture_id) VALUES (?, ?, ?)", params![key, hash.as_slice(), saved.id])?;
            saved
        };
        let result = serde_json::to_value(result)?;
        tx.commit()?;
        Ok(result)
    }
}
