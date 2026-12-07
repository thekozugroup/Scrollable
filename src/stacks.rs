use super::*;
use std::collections::HashSet;

#[derive(serde::Serialize)]
struct Stack {
    id: String,
    name: Option<String>,
    members: Vec<String>,
}

impl Store {
    fn stack_details(&self) -> Result<Vec<Stack>> {
        let mut query = self.db.prepare(
            "SELECT s.id, s.name, m.capture_id FROM library_stacks s
             JOIN library_stack_members m ON m.stack = s.id ORDER BY s.id, m.position",
        )?;
        let mut rows = query.query([])?;
        let mut stacks: Vec<Stack> = Vec::new();
        while let Some(row) = rows.next()? {
            let id: String = row.get(0)?;
            let member = row.get(2)?;
            if let Some(stack) = stacks.last_mut().filter(|s| s.id == id) {
                stack.members.push(member);
            } else {
                stacks.push(Stack {
                    id,
                    name: row.get(1)?,
                    members: vec![member],
                });
            }
        }
        Ok(stacks)
    }

    pub(super) fn stacks(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        match op {
            "stack_selection" => {
                let stack = required(args, "stack")?;
                let mut query = self.db.prepare(
                    "SELECT c.id FROM library_stack_members m JOIN captures c ON c.id=m.capture_id
                     WHERE m.stack=? AND c.trashed=0 ORDER BY m.position",
                )?;
                let ids = query
                    .query_map([stack], |row| row.get::<_, String>(0))?
                    .collect::<rusqlite::Result<Vec<_>>>()?;
                return Ok(serde_json::to_value(ids)?);
            }
            "list_stack_details" => return Ok(serde_json::to_value(self.stack_details()?)?),
            "list_stacks" => {
                let mut membership = Map::new();
                for stack in self.stack_details()? {
                    for member in stack.members {
                        membership.insert(member, Value::String(stack.id.clone()));
                    }
                }
                return Ok(Value::Object(membership));
            }
            _ => {}
        }
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        match op {
            "promote_stack" => {
                let stack = required(args, "stack")?;
                let stored_name: Option<String> = tx
                    .query_row(
                        "SELECT name FROM library_stacks WHERE id = ?",
                        [stack],
                        |row| row.get(0),
                    )
                    .optional()?
                    .context("stack is missing")?;
                let explicit = optional(args, "name")?;
                let name = explicit
                    .unwrap_or(stored_name.as_deref().unwrap_or("New space"))
                    .trim();
                ensure!(!name.is_empty(), "Enter a Space name.");
                let members = {
                    let mut query = tx.prepare(
                        "SELECT capture_id FROM library_stack_members WHERE stack = ? ORDER BY position",
                    )?;
                    let rows = query.query_map([stack], |row| row.get::<_, String>(0))?;
                    rows.collect::<rusqlite::Result<Vec<_>>>()?
                };
                ensure!(members.len() >= 2, "The stack no longer has two captures.");
                let exists: bool = tx.query_row(
                    "SELECT EXISTS(SELECT 1 FROM spaces WHERE name = ? COLLATE NOCASE)",
                    [name],
                    |row| row.get(0),
                )?;
                ensure!(
                    explicit.is_none() || !exists,
                    "A Space named ‘{name}’ already exists. Choose a different name."
                );
                let id: String = tx.query_row(
                    "INSERT INTO spaces(name) VALUES (?) RETURNING sync_id",
                    [name],
                    |row| row.get(0),
                )?;
                {
                    // Append just the new membership so existing positions and capture fields stay intact.
                    let mut insert = tx.prepare(
                        "INSERT INTO capture_spaces(capture, space, position)
                         SELECT c.seq, ?1, COALESCE((SELECT MAX(position) FROM capture_spaces WHERE capture = c.seq), -1) + 1
                         FROM captures c WHERE c.id = ?2",
                    )?;
                    for member in &members {
                        ensure!(
                            insert.execute(params![id, member])? == 1,
                            "A stack capture is missing."
                        );
                    }
                }
                tx.execute("DELETE FROM library_stack_members WHERE stack = ?", [stack])?;
                tx.execute("DELETE FROM library_stacks WHERE id = ?", [stack])?;
                tx.commit()?;
                return Ok(serde_json::json!({"id":id,"name":name,"ids":members}));
            }
            "create_stack" => {
                let ids = selection(args)?;
                ensure!(ids.len() >= 2, "select at least two captures");
                let name = optional(args, "name")?
                    .map(str::trim)
                    .filter(|s| !s.is_empty());
                let stack: String = tx.query_row(
                    "INSERT INTO library_stacks(id, name) VALUES(lower(hex(randomblob(16))), ?) RETURNING id",
                    [name], |row| row.get(0),
                )?;
                append(&tx, &stack, &ids)?;
            }
            "append_stack" | "rename_stack" | "delete_stack" => {
                let stack = required(args, "stack")?;
                let exists: bool = tx.query_row(
                    "SELECT EXISTS(SELECT 1 FROM library_stacks WHERE id = ?)",
                    [stack],
                    |r| r.get(0),
                )?;
                ensure!(exists, "stack is missing");
                match op {
                    "append_stack" => append(&tx, stack, &selection(args)?)?,
                    "rename_stack" => {
                        let name = string(args, "name")?.trim();
                        tx.execute(
                            "UPDATE library_stacks SET name = NULLIF(?, '') WHERE id = ?",
                            [name, stack],
                        )?;
                    }
                    _ => {
                        let trash = args
                            .get("trash_items")
                            .and_then(Value::as_bool)
                            .context("trash_items must be a boolean")?;
                        if trash {
                            tx.execute(
                                "UPDATE captures SET trashed = 1 WHERE trashed = 0 AND id IN
                                 (SELECT capture_id FROM library_stack_members WHERE stack = ?)",
                                [stack],
                            )?;
                        }
                        tx.execute("DELETE FROM library_stack_members WHERE stack = ?", [stack])?;
                    }
                }
            }
            "remove_stack_members" | "ungroup_stack" => {
                let sql = if op == "remove_stack_members" {
                    "DELETE FROM library_stack_members WHERE capture_id = ?"
                } else {
                    "DELETE FROM library_stack_members WHERE stack =
                     (SELECT stack FROM library_stack_members WHERE capture_id = ?)"
                };
                let mut remove = tx.prepare(sql)?;
                for id in selection(args)? {
                    remove.execute([id])?;
                }
            }
            _ => bail!("unknown stack operation"),
        }
        Self::prune_empty_stacks(&tx)?;
        tx.commit()?;
        Ok(Value::Null)
    }

    pub(super) fn prune_empty_stacks(tx: &Transaction<'_>) -> Result<()> {
        tx.execute(
            "DELETE FROM library_stack_members WHERE stack IN
             (SELECT stack FROM library_stack_members GROUP BY stack HAVING count(*) < 2)",
            [],
        )?;
        tx.execute(
            "DELETE FROM library_stacks WHERE NOT EXISTS
             (SELECT 1 FROM library_stack_members WHERE stack = library_stacks.id)",
            [],
        )?;
        Ok(())
    }
}

fn selection(args: &Map<String, Value>) -> Result<Vec<String>> {
    let mut ids: Vec<String> =
        serde_json::from_value(args.get("ids").cloned().context("ids are required")?)?;
    let mut seen = HashSet::new();
    ids.retain(|id| seen.insert(id.clone()));
    ensure!(!ids.is_empty(), "select at least one capture");
    Ok(ids)
}

pub(super) fn append(tx: &Transaction, stack: &str, ids: &[String]) -> Result<()> {
    let mut position: i64 = tx.query_row(
        "SELECT COALESCE(MAX(position), 0) FROM library_stack_members WHERE stack = ?",
        [stack],
        |row| row.get(0),
    )?;
    let mut status = tx.prepare("SELECT trashed FROM captures WHERE id = ?")?;
    let mut add = tx.prepare(
        "INSERT INTO library_stack_members(capture_id, stack, position) VALUES(?, ?, ?)
         ON CONFLICT(capture_id) DO UPDATE SET stack = excluded.stack, position = excluded.position
         WHERE library_stack_members.stack <> excluded.stack",
    )?;
    for id in ids {
        let trashed: bool = status
            .query_row([id], |row| row.get(0))
            .with_context(|| format!("read capture {id}"))?;
        ensure!(!trashed, "cannot stack a trashed capture");
        position = position.checked_add(1).context("stack is full")?;
        add.execute(params![id, stack, position])?;
    }
    Ok(())
}
