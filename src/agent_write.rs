use super::*;

/// Applies a validated agent patch in one write transaction, including related rows.
impl Store {
    pub(super) fn agent_write(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let create = op == "agent_create";
        if !create {
            let id = required(args, "id")?;
            let version: i64 = tx.query_row(
                "SELECT revision FROM replica_changes WHERE capture_id = ?",
                [id],
                |row| row.get(0),
            )?;
            if let Some(expected) = args.get("if_version") {
                ensure!(
                    expected.as_i64() == Some(version),
                    "capture version conflict"
                );
            }
            if args.contains_key("attribution") {
                ensure!(
                    self.read(&tx, id)?.kind == "quote",
                    "quote attribution requires a quote capture"
                );
            }
        }

        let mut fields = args.clone();
        let allow_new = fields
            .remove("create_spaces")
            .and_then(|value| value.as_bool())
            .unwrap_or(false);
        for key in ["spaces", "add_spaces", "remove_spaces"] {
            if let Some(names) = fields.get_mut(key).and_then(Value::as_array_mut) {
                for name in names {
                    let supplied = name.as_str().context("space name must be text")?;
                    let mut query = tx.prepare(
                        "SELECT name FROM spaces WHERE name = ? COLLATE NOCASE
                        ORDER BY (name = ?) DESC, name LIMIT 2",
                    )?;
                    let candidates = query
                        .query_map([supplied, supplied], |row| row.get::<_, String>(0))?
                        .collect::<rusqlite::Result<Vec<_>>>()?;
                    match candidates.as_slice() {
                        [only] => *name = Value::String(only.clone()),
                        [first, ..] if first == supplied => {}
                        [] if allow_new && key != "remove_spaces" => {}
                        [] => bail!("space {supplied} does not exist"),
                        _ => bail!("space name {supplied} is ambiguous"),
                    }
                }
            }
        }

        let capture = self.write_capture(
            &tx,
            if create { "save" } else { "update" },
            &fields,
            None,
            None,
        )?;
        let id = &capture.id;
        patch_source_metadata(&tx, id, &fields)?;
        if let Some(items) = fields.get("add_comments").and_then(Value::as_array) {
            for text in items.iter().filter_map(Value::as_str) {
                tx.execute(
                    "INSERT INTO annotations(capture_id,kind,text) VALUES (?,'comment',?)",
                    params![id, text],
                )?;
            }
        }
        if let Some(items) = fields.get("update_comments").and_then(Value::as_array) {
            for item in items {
                ensure!(
                    tx.execute(
                        "UPDATE annotations SET text = ? WHERE capture_id = ? AND key = ?",
                        params![item["text"].as_str(), id, item["id"].as_str()]
                    )? == 1,
                    "comment does not exist on this capture"
                );
            }
        }
        if let Some(items) = fields.get("remove_comments").and_then(Value::as_array) {
            for key in items.iter().filter_map(Value::as_str) {
                ensure!(
                    tx.execute(
                        "DELETE FROM annotations WHERE capture_id = ? AND key = ?",
                        params![id, key]
                    )? == 1,
                    "comment does not exist on this capture"
                );
            }
        }
        let result = serde_json::to_value(self.read(&tx, id)?)?;
        tx.commit()?;
        Ok(result)
    }
}

pub(super) fn patch_source_metadata(
    tx: &Transaction<'_>,
    id: &str,
    fields: &Map<String, Value>,
) -> Result<()> {
    for (key, query) in [
        (
            "description",
            "UPDATE capture_source_metadata SET description = ? WHERE capture_id = ?",
        ),
        (
            "source_app",
            "UPDATE capture_source_metadata SET source_app = ? WHERE capture_id = ?",
        ),
    ] {
        if fields.contains_key(key) {
            let value = optional(fields, key)?.filter(|value| !value.trim().is_empty());
            tx.execute(
                "INSERT OR IGNORE INTO capture_source_metadata(capture_id) VALUES (?)",
                [id],
            )?;
            tx.execute(query, params![value, id])?;
        }
    }
    Ok(())
}
