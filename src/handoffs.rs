use super::*;
use serde_json::json;

impl Store {
    pub(super) fn handoff(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        use rusqlite::OptionalExtension;
        if op == "create_handoff" {
            let ids: Vec<String> =
                serde_json::from_value(args.get("ids").cloned().context("ids are required")?)?;
            ensure!(
                !ids.is_empty() && ids.len() <= 1000,
                "select 1 to 1000 captures"
            );
            let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
            for id in &ids {
                self.read(&tx, id)?;
            }
            tx.execute_batch("CREATE TABLE IF NOT EXISTS agent_handoffs (id TEXT PRIMARY KEY, created_at INTEGER NOT NULL, capture_ids TEXT NOT NULL)")?;
            let id: String = tx.query_row("INSERT INTO agent_handoffs(id, created_at, capture_ids) VALUES(lower(hex(randomblob(16))), unixepoch(), ?) RETURNING id", [serde_json::to_string(&ids)?], |row| row.get(0))?;
            tx.commit()?;
            Ok(json!({"id":id,"uri":format!("scrollable://handoff/{id}"),"expires_in":2592000}))
        } else {
            let id = required(args, "id")?;
            ensure!(
                id.len() == 32
                    && id
                        .bytes()
                        .all(|b| b.is_ascii_digit() || (b'a'..=b'f').contains(&b)),
                "invalid handoff ID"
            );
            let tx = self.db.unchecked_transaction()?;
            let exists: bool = tx.query_row("SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE type='table' AND name='agent_handoffs')", [], |row| row.get(0))?;
            ensure!(exists, "handoff not found or expired");
            let ids: Option<String> = tx.query_row("SELECT capture_ids FROM agent_handoffs WHERE id = ? AND created_at > unixepoch() - 2592000", [id], |row| row.get(0)).optional()?;
            let ids: Vec<String> =
                serde_json::from_str(&ids.context("handoff not found or expired")?)?;
            let mut items = Vec::with_capacity(ids.len());
            for id in ids {
                match self.agent_capture(&tx, &id) {
                    Ok(capture) => items.push(json!({"id":id,"capture":capture})),
                    Err(error)
                        if error
                            .downcast_ref::<rusqlite::Error>()
                            .is_some_and(|e| matches!(e, rusqlite::Error::QueryReturnedNoRows)) =>
                    {
                        items.push(json!({"id":id,"missing":true}))
                    }
                    Err(error) => return Err(error),
                }
            }
            tx.commit()?;
            Ok(json!({"items":items}))
        }
    }
}
