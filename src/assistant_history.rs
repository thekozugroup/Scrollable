use crate::{optional_integer, required, Store};
use anyhow::{ensure, Context, Result};
use rusqlite::{params, OptionalExtension};
use serde::{Deserialize, Serialize};
use serde_json::{json, Map, Value};

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Exchange {
    id: String,
    provider: String,
    model_id: String,
    question: String,
    text: String,
    sources: Vec<Source>,
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Source {
    id: usize,
    title: String,
    excerpt: String,
    #[serde(rename = "captureID")]
    capture_id: String,
}

impl Store {
    pub(super) fn assistant_history(&self, args: &Map<String, Value>) -> Result<Value> {
        let before = optional_integer(args, "before")?;
        let mut statement = self.db.prepare(
            "SELECT sequence,id,question FROM assistant_exchanges
             WHERE sequence < ? ORDER BY sequence DESC LIMIT 41",
        )?;
        let mut rows = statement
            .query_map([before.unwrap_or(i64::MAX)], |row| {
                Ok(json!({
                    "sequence": row.get::<_, i64>(0)?,
                    "id": row.get::<_, String>(1)?,
                    "question": row.get::<_, String>(2)?,
                }))
            })?
            .collect::<rusqlite::Result<Vec<_>>>()?;
        let next = if rows.len() == 41 {
            rows.pop();
            rows.last().and_then(|row| row["sequence"].as_i64())
        } else {
            None
        };
        Ok(json!({"items": rows, "next": next}))
    }

    pub(super) fn read_assistant_exchange(&self, args: &Map<String, Value>) -> Result<Value> {
        let id = required(args, "id")?.to_ascii_uppercase();
        let payload: String = self
            .db
            .query_row(
                "SELECT payload FROM assistant_exchanges WHERE id = ?",
                [id],
                |row| row.get(0),
            )
            .optional()?
            .context("Assistant exchange was not found")?;
        Ok(serde_json::from_str(&payload)?)
    }

    pub(super) fn save_assistant_exchange(&self, args: &Map<String, Value>) -> Result<Value> {
        let mut exchange =
            Exchange::deserialize(args.get("exchange").context("exchange is required")?)?;
        ensure!(
            valid_exchange_id(&exchange.id)
                && matches!(
                    exchange.provider.as_str(),
                    "OpenAI" | "Anthropic" | "Gemini" | "OpenRouter" | "Ollama"
                )
                && !exchange.model_id.trim().is_empty()
                && exchange.model_id.len() <= 180
                && !exchange.question.trim().is_empty()
                && exchange.question.len() <= 4096
                && !exchange.text.trim().is_empty()
                && exchange.text.len() <= 1_048_576
                && exchange.sources.len() <= 6
                && exchange.sources.iter().enumerate().all(|(index, source)| {
                    source.id == index + 1
                        && source.title.len() <= 256
                        && source.excerpt.len() <= 1200
                        && !source.capture_id.is_empty()
                        && source.capture_id.len() <= 256
                }),
            "invalid Assistant exchange"
        );
        exchange.id.make_ascii_uppercase();
        let expected = required(args, "vault_id")?;
        let payload = serde_json::to_string(&exchange)?;
        let inserted = self.db.execute(
            "INSERT INTO assistant_exchanges(id,question,payload)
             SELECT ?,?,? FROM vault_identity WHERE singleton = 1 AND 'vault_' || id = ?
             ON CONFLICT(id) DO NOTHING",
            params![exchange.id, exchange.question, payload, expected],
        )?;
        if inserted == 0 {
            let existing: Option<String> = self.db.query_row(
                "SELECT e.payload FROM assistant_exchanges e JOIN vault_identity v ON v.singleton = 1
                 WHERE e.id = ? AND 'vault_' || v.id = ?",
                params![exchange.id, expected],
                |row| row.get(0),
            ).optional()?;
            ensure!(
                existing.as_deref() == Some(payload.as_str()),
                "Assistant exchange or vault identity changed"
            );
        }
        Ok(Value::Null)
    }
}

fn valid_exchange_id(id: &str) -> bool {
    id.len() == 36
        && id.bytes().enumerate().all(|(index, byte)| {
            if [8, 13, 18, 23].contains(&index) {
                byte == b'-'
            } else {
                byte.is_ascii_hexdigit()
            }
        })
}
