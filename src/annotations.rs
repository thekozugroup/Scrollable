use super::{optional, optional_integer, required, string, Store};
use anyhow::{ensure, Result};
use rusqlite::{params, Connection, OptionalExtension, Row, Transaction, TransactionBehavior};
use serde::Serialize;
use serde_json::{json, Map, Value};

const FIELDS: &str = "key, capture_id, kind, text, page, start, length, quote, created_at";

#[derive(Serialize)]
struct Annotation {
    key: String,
    capture_id: String,
    kind: String,
    text: String,
    page: Option<i64>,
    start: Option<i64>,
    length: Option<i64>,
    quote: Option<String>,
    created_at: i64,
}

impl Annotation {
    fn from_row(row: &Row<'_>) -> rusqlite::Result<Self> {
        Ok(Self {
            key: row.get(0)?,
            capture_id: row.get(1)?,
            kind: row.get(2)?,
            text: row.get(3)?,
            page: row.get(4)?,
            start: row.get(5)?,
            length: row.get(6)?,
            quote: row.get(7)?,
            created_at: row.get(8)?,
        })
    }
}

impl Store {
    pub(super) fn annotations(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        let id = required(args, "id")?;
        match op {
            "add_annotation" | "add_annotation_receipt" => {
                let kind = required(args, "kind")?;
                ensure!(
                    matches!(kind, "highlight" | "comment"),
                    "invalid annotation kind"
                );
                let text = string(args, "text")?;
                let quote = optional(args, "quote")?;
                ensure!(
                    !text.trim().is_empty()
                        || (kind == "highlight"
                            && quote.is_some_and(|quote| !quote.trim().is_empty())),
                    "annotation text is empty"
                );
                let page = optional_integer(args, "page")?;
                let start = optional_integer(args, "start")?;
                let length = optional_integer(args, "length")?;
                ensure!(page.is_none_or(|n| n >= 0), "page must be nonnegative");
                match (start, length) {
                    (None, None) => {}
                    (Some(start), Some(length))
                        if start >= 0 && length > 0 && start.checked_add(length).is_some() => {}
                    _ => anyhow::bail!("start and length must form a valid range"),
                }
                let insert = |db: &Connection| {
                    db.query_row(
                        &format!("INSERT INTO annotations(capture_id, kind, text, page, start, length, quote)
                            SELECT id, ?, ?, ?, ?, ?, ? FROM captures WHERE id = ? RETURNING {FIELDS}"),
                        params![kind, text, page, start, length, quote, id],
                        Annotation::from_row,
                    )
                };
                if op == "add_annotation" {
                    return Ok(serde_json::to_value(insert(&self.db)?)?);
                }
                let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
                let annotation = insert(&tx)?;
                let mut capture = serde_json::to_value(self.read(&tx, id)?)?;
                let count: i64 = tx.query_row(
                    "SELECT count(*) FROM annotations WHERE capture_id = ? AND kind = 'comment'",
                    [id],
                    |row| row.get(0),
                )?;
                capture["commentCount"] = json!(count);
                tx.commit()?;
                Ok(json!({"capture":capture,"comment":annotation}))
            }
            "delete_annotation" => {
                let count = self.db.execute(
                    "DELETE FROM annotations WHERE capture_id = ? AND key = ?",
                    params![id, required(args, "key")?],
                )?;
                ensure!(count == 1, "annotation not found");
                Ok(Value::Null)
            }
            _ => {
                let mut annotations = Self::capture_annotations(&self.db, id)?;
                if args.get("include_anchor_hints") == Some(&Value::Bool(true)) {
                    let receipt: Option<String> = self
                        .db
                        .query_row(
                            "SELECT source_dates FROM archive_imports WHERE capture_id = ?",
                            [id],
                            |row| row.get(0),
                        )
                        .optional()?;
                    if let Some(receipt) = receipt {
                        let receipt: Value = serde_json::from_str(&receipt)?;
                        let by_key = &receipt["annotationProvenance"];
                        let pdf_hash = receipt["fileAliases"].as_object().and_then(|aliases| {
                            let mut originals =
                                aliases.values().filter(|alias| alias["kind"] == "pdf");
                            let hash = originals.next()?["sha256"].as_str()?;
                            originals.next().is_none().then_some(hash)
                        });
                        for annotation in annotations.as_array_mut().into_iter().flatten() {
                            if let Some(source) =
                                annotation["key"].as_str().and_then(|key| by_key.get(key))
                            {
                                for field in ["sourceId", "textPrefix", "textSuffix"] {
                                    if let Some(value) = source.get(field) {
                                        annotation[field] = value.clone();
                                    }
                                }
                                if let (Some(hash), Some(rects)) =
                                    (pdf_hash, source.get("pdfRects"))
                                {
                                    annotation["pdfSourceSHA256"] = Value::from(hash);
                                    annotation["pdfRects"] = rects.clone();
                                }
                            }
                        }
                    }
                }
                Ok(annotations)
            }
        }
    }
    pub(super) fn capture_annotations(db: &rusqlite::Connection, id: &str) -> Result<Value> {
        let mut query = db.prepare_cached(&format!(
            "SELECT {FIELDS} FROM annotations WHERE capture_id = ? ORDER BY seq"
        ))?;
        let annotations = query
            .query_map([id], Annotation::from_row)?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        Ok(serde_json::to_value(annotations)?)
    }
}
