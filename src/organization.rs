//! Atomic capture organization and device-local stacks.

use super::*;

impl Store {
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
                    "star" | "unstar" => {
                        fields.insert("favorite".into(), (action == "star").into());
                    }
                    "trash" | "restore" => {
                        fields.insert("trashed".into(), (action == "trash").into());
                    }
                    "archive" | "inbox" => {
                        fields.insert("triage".into(), action.into());
                        fields.insert("due_at".into(), Value::Null);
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
                    let capture = self.read(&tx, &id)?;
                    ensure!(!capture.trashed, "cannot stack a trashed capture");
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
