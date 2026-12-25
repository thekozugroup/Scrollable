//! Atomic capture organization and device-local stacks.

use super::*;
use std::collections::BTreeSet;

impl Store {
    pub(super) fn list_ids(&self, args: &Map<String, Value>) -> Result<Vec<String>> {
        let (filter, mut values) = self.capture_filter(args)?;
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

    pub(super) fn assign_space(&self, args: &Map<String, Value>) -> Result<Value> {
        let target = required(args, "id")?;
        let additive = args
            .get("additive")
            .and_then(Value::as_bool)
            .context("additive must be a boolean")?;
        let ids = capture_selection(args)?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let target_id: String = tx
            .query_row(
                "SELECT sync_id FROM spaces WHERE sync_id = ?",
                [target],
                |row| row.get(0),
            )
            .optional()?
            .context("Space no longer exists in this library")?;

        for id in ids {
            let capture = self.read(&tx, &id)?;
            ensure!(!capture.trashed, "capture {id} is in Trash");
            let mut spaces = if additive {
                capture.space_ids.clone()
            } else {
                Vec::new()
            };
            if !spaces.contains(&target_id) {
                spaces.push(target_id.clone());
            }
            let mut fields = Map::new();
            archive_filed_inbox(capture.inbox, &mut fields);
            if spaces != capture.space_ids {
                fields.insert("spaces".into(), serde_json::to_value(spaces)?);
            }
            if !fields.is_empty() {
                fields.insert("id".into(), id.into());
                self.write_capture(&tx, "update", &fields, None, None)?;
            }
        }
        tx.commit()?;
        Ok(Value::Null)
    }

    pub(super) fn organize(&self, args: &Map<String, Value>) -> Result<Value> {
        let action = required(args, "action")?;
        if action == "restore_all_trash" {
            self.db
                .execute("UPDATE captures SET trashed = 0 WHERE trashed = 1", [])?;
            return Ok(Value::Null);
        }
        let ids = capture_selection(args)?;

        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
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
            "inbox" => {
                Some("UPDATE captures SET triage = 'inbox', inbox = 1, due_at = NULL WHERE id = ?")
            }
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
        let mut shared_fields = Map::new();
        match action {
            "add_spaces" => {
                let selectors: Vec<String> = serde_json::from_value(
                    args.get("spaces").cloned().context("spaces are required")?,
                )
                .context("spaces must be an array of strings")?;
                ensure!(!selectors.is_empty(), "select at least one Space");
                let space_ids = selectors
                    .iter()
                    .map(|selector| resolve_space_selector(&tx, selector, false))
                    .collect::<Result<Vec<_>>>()?;
                shared_fields.insert("add_spaces".into(), serde_json::to_value(space_ids)?);
            }
            "schedule" => {
                ensure!(args.contains_key("due_at"), "due_at is required");
                let due_at = optional_integer(args, "due_at")?;
                let triage = if due_at.is_some() { "later" } else { "inbox" };
                shared_fields.insert("triage".into(), triage.into());
                shared_fields.insert("due_at".into(), serde_json::to_value(due_at)?);
            }
            _ => {}
        }
        for id in ids {
            let capture = self.read(&tx, &id)?;
            let mut fields = shared_fields.clone();
            if matches!(action, "add_space" | "add_spaces" | "schedule") {
                ensure!(!capture.trashed, "capture {id} is in Trash");
            }
            fields.insert("id".into(), id.into());
            match action {
                "add_spaces" => archive_filed_inbox(capture.inbox, &mut fields),
                "schedule" => {}
                "add_space" | "remove_space" | "add_tag" | "remove_tag" => {
                    let name = name.context("name is required")?;
                    ensure!(!name.is_empty(), "name must not be empty");
                    let (key, mut values) = if action.ends_with("space") {
                        ("spaces", capture.space_ids)
                    } else {
                        ("tags", capture.tags)
                    };
                    let selector = if key == "spaces" {
                        if action.starts_with("add") {
                            ensure_space(&tx, name)?
                        } else {
                            resolve_space_selector(&tx, name, false)?
                        }
                    } else {
                        name.to_owned()
                    };
                    if action.starts_with("add") {
                        if !values.iter().any(|value| value == &selector) {
                            values.push(selector.clone());
                        }
                        if key == "spaces" {
                            archive_filed_inbox(capture.inbox, &mut fields);
                        }
                    } else {
                        values.retain(|value| value != &selector);
                    }
                    fields.insert(key.into(), serde_json::to_value(values)?);
                }
                _ => bail!("unknown organization action {action}"),
            }
            self.write_capture(&tx, "update", &fields, None, None)?;
        }
        tx.commit()?;
        Ok(Value::Null)
    }
}

pub(super) fn capture_selection(args: &Map<String, Value>) -> Result<BTreeSet<String>> {
    let ids: BTreeSet<String> =
        serde_json::from_value(args.get("ids").cloned().context("ids are required")?)?;
    ensure!(!ids.is_empty(), "select at least one capture");
    Ok(ids)
}

fn archive_filed_inbox(inbox: bool, fields: &mut Map<String, Value>) {
    if inbox {
        fields.insert("triage".into(), "archive".into());
        fields.insert("due_at".into(), Value::Null);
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
