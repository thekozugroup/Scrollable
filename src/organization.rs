//! Atomic capture organization and device-local stacks.

use super::*;

impl Store {
    pub(super) fn list_ids(&self, args: &Map<String, Value>) -> Result<Vec<String>> {
        let (filter, mut values) = Self::capture_filter(args)?;
        let order = self.capture_order(args, &mut values)?;
        let mut statement = self.db.prepare(&format!(
            "SELECT c.id FROM captures c {filter} ORDER BY {order}"
        ))?;
        let rows = statement.query_map(params_from_iter(values), |row| row.get(0))?;
        Ok(rows.collect::<rusqlite::Result<_>>()?)
    }

    pub(super) fn read_batch(&self, args: &Map<String, Value>) -> Result<Value> {
        let ids: Vec<String> =
            serde_json::from_value(args.get("ids").cloned().context("ids are required")?)?;
        ensure!(ids.len() <= 16, "read_batch accepts at most 16 IDs");
        let tx = self.db.unchecked_transaction()?;
        let include_context = args
            .get("include_context")
            .map(|v| v.as_bool().context("include_context must be a boolean"))
            .transpose()?
            .unwrap_or(false);
        let captures = ids
            .iter()
            .map(|id| {
                if include_context {
                    self.agent_capture(&tx, id)
                } else {
                    Ok(serde_json::to_value(self.read(&tx, id)?)?)
                }
            })
            .collect::<Result<Vec<_>>>()?;
        tx.commit()?;
        Ok(serde_json::to_value(captures)?)
    }

    pub(super) fn organize(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        // This independent table deliberately does not participate in sync schema versioning.
        if op == "list_stacks" {
            let exists: bool = self.db.query_row(
                "SELECT EXISTS(SELECT 1 FROM sqlite_master WHERE name = 'library_stack_members')",
                [],
                |row| row.get(0),
            )?;
            let mut stacks = Map::new();
            if exists {
                let mut query = self
                    .db
                    .prepare("SELECT capture_id, stack FROM library_stack_members")?;
                let rows = query.query_map([], |row| {
                    Ok((row.get::<_, String>(0)?, row.get::<_, String>(1)?))
                })?;
                for row in rows {
                    let (id, stack) = row?;
                    stacks.insert(id, Value::String(stack));
                }
            }
            return Ok(Value::Object(stacks));
        }

        let ids: Vec<String> =
            serde_json::from_value(args.get("ids").cloned().context("ids are required")?)?;
        let ids: std::collections::BTreeSet<_> = ids.into_iter().collect();
        ensure!(!ids.is_empty(), "select at least one capture");

        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        if op == "bulk_organize" {
            let action = required(args, "action")?;
            let name = if matches!(
                action,
                "add_space" | "remove_space" | "add_tag" | "remove_tag"
            ) {
                Some(required(args, "name")?.trim())
            } else {
                None
            };
            let simple_update = match action {
                "star" => Some("UPDATE captures SET favorite = 1 WHERE id = ?"),
                "unstar" => Some("UPDATE captures SET favorite = 0 WHERE id = ?"),
                "trash" => Some("UPDATE captures SET trashed = 1 WHERE id = ?"),
                "restore" => Some("UPDATE captures SET trashed = 0 WHERE id = ?"),
                "archive" => Some(
                    "UPDATE captures SET triage = 'archive', inbox = 0, due_at = NULL WHERE id = ?",
                ),
                "inbox" => Some(
                    "UPDATE captures SET triage = 'inbox', inbox = 1, due_at = NULL WHERE id = ?",
                ),
                _ => None,
            };
            if let Some(sql) = simple_update {
                {
                    let mut statement = tx.prepare(sql)?;
                    for id in ids {
                        ensure!(statement.execute([&id])? == 1, "capture {id} is missing");
                    }
                }
                tx.commit()?;
                return Ok(Value::Null);
            }
            for id in ids {
                let capture = self.read(&tx, &id)?;
                let mut fields = Map::new();
                fields.insert("id".into(), id.into());
                match action {
                    "add_space" | "remove_space" | "add_tag" | "remove_tag" => {
                        let name = name.context("name is required")?;
                        ensure!(!name.is_empty(), "name must not be empty");
                        let (key, mut values) = if action.ends_with("space") {
                            ("spaces", capture.spaces)
                        } else {
                            ("tags", capture.tags)
                        };
                        if action.starts_with("add") {
                            if !values.iter().any(|value| value == name) {
                                values.push(name.to_owned());
                            }
                            if key == "spaces" && capture.inbox {
                                fields.insert("triage".into(), "archive".into());
                                fields.insert("due_at".into(), Value::Null);
                            }
                        } else {
                            values.retain(|value| value != name);
                        }
                        fields.insert(key.into(), serde_json::to_value(values)?);
                    }
                    _ => bail!("unknown organization action {action}"),
                }
                self.write_capture(&tx, "update", &fields, None, None)?;
            }
        } else {
            tx.execute_batch(
                "CREATE TABLE IF NOT EXISTS library_stack_members (
                    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
                    stack TEXT NOT NULL
                ) WITHOUT ROWID;
                CREATE INDEX IF NOT EXISTS library_stack_members_stack ON library_stack_members(stack);",
            )?;
            let stack = if op == "create_stack" {
                ensure!(ids.len() >= 2, "select at least two captures");
                Some(
                    tx.query_row("SELECT lower(hex(randomblob(16)))", [], |row| {
                        row.get::<_, String>(0)
                    })?,
                )
            } else {
                None
            };
            for id in ids {
                if let Some(stack) = &stack {
                    let trashed: bool = tx
                        .query_row("SELECT trashed FROM captures WHERE id = ?", [&id], |row| {
                            row.get(0)
                        })
                        .with_context(|| format!("read capture {id}"))?;
                    ensure!(!trashed, "cannot stack a trashed capture");
                    tx.execute(
                        "INSERT INTO library_stack_members(capture_id, stack) VALUES (?, ?)
                         ON CONFLICT(capture_id) DO UPDATE SET stack = excluded.stack",
                        params![id, stack],
                    )?;
                } else {
                    tx.execute(
                        "DELETE FROM library_stack_members WHERE stack =
                         (SELECT stack FROM library_stack_members WHERE capture_id = ?)",
                        [id],
                    )?;
                }
            }
            tx.execute(
                "DELETE FROM library_stack_members WHERE stack IN
                 (SELECT stack FROM library_stack_members GROUP BY stack HAVING count(*) < 2)",
                [],
            )?;
        }
        tx.commit()?;
        Ok(Value::Null)
    }
}

/// Applies case-insensitive removals before additions, retaining existing order.
pub(super) fn apply_membership_delta(
    args: &Map<String, Value>,
    add: &str,
    remove: &str,
    values: &mut Vec<String>,
) -> Result<bool> {
    let names = |key| -> Result<Vec<String>> {
        let Some(value) = args.get(key) else {
            return Ok(Vec::new());
        };
        let names: Vec<String> = serde_json::from_value(value.clone())
            .with_context(|| format!("{key} must be an array of strings"))?;
        Ok(names
            .into_iter()
            .map(|name| name.trim().to_owned())
            .filter(|name| !name.is_empty())
            .collect())
    };
    let removals = names(remove)?;
    let additions = names(add)?;
    let original_len = values.len();
    values.retain(|value| !removals.iter().any(|name| name.eq_ignore_ascii_case(value)));
    let mut changed = values.len() != original_len;
    for name in additions {
        if !values.iter().any(|value| name.eq_ignore_ascii_case(value)) {
            values.push(name);
            changed = true;
        }
    }
    Ok(changed)
}
