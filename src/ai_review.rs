use super::*;
use serde::Deserialize;

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Suggestions {
    title: Option<String>,
    summary: Option<String>,
    tags: Option<Vec<String>>,
    space: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    spaces: Option<Vec<String>>,
}

impl Suggestions {
    fn empty(&self) -> bool {
        self.title.is_none()
            && self.summary.is_none()
            && self.tags.as_ref().is_none_or(Vec::is_empty)
            && self.space.is_none()
            && self.spaces.as_ref().is_none_or(Vec::is_empty)
    }

    fn validate(&self) -> Result<()> {
        let valid = |value: &str, limit| {
            !value.trim().is_empty() && value.len() <= limit && !value.contains('\0')
        };
        if let Some(title) = &self.title {
            ensure!(
                valid(title, 640)
                    && !title.chars().any(|character| {
                        character.is_control() || matches!(character, '\u{2028}' | '\u{2029}')
                    }),
                "invalid suggested title"
            );
        }
        if let Some(summary) = &self.summary {
            ensure!(valid(summary, 1200), "invalid suggested summary");
        }
        if let Some(tags) = &self.tags {
            ensure!(
                tags.len() <= 8
                    && tags
                        .iter()
                        .all(|tag| valid(tag, 80) && !tag.chars().any(char::is_control)),
                "invalid suggested tags"
            );
        }
        if let Some(space) = &self.space {
            ensure!(valid(space, 3_000), "invalid suggested Space");
        }
        if let Some(spaces) = &self.spaces {
            ensure!(
                self.space.is_none(),
                "space and spaces are mutually exclusive"
            );
            ensure!(
                (1..=2).contains(&spaces.len())
                    && spaces.iter().all(|space| valid(space, 3_000))
                    && (spaces.len() < 2 || !spaces[0].eq_ignore_ascii_case(&spaces[1])),
                "invalid suggested Spaces"
            );
        }
        ensure!(!self.empty(), "the provider returned no usable suggestions");
        Ok(())
    }
}

impl Store {
    pub(super) fn ai_review(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        let id = required(args, "id")?;
        let behavior = if op == "ai_review" {
            TransactionBehavior::Deferred
        } else {
            TransactionBehavior::Immediate
        };
        let tx = Transaction::new_unchecked(&self.db, behavior)?;
        let (version, trashed, same_source): (i64, bool, bool) = tx.query_row(
            "SELECT r.revision,c.trashed,c.title IS ? AND c.body IS ?
             FROM captures c JOIN replica_changes r ON r.capture_id=c.id WHERE c.id=?",
            params![optional(args, "title")?, optional(args, "body")?, id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
        )?;
        ensure!(!trashed, "capture is in Trash");
        let stored: Option<(String, i64, String)> = tx.query_row(
            "SELECT review_id,capture_version,payload FROM capture_ai_reviews WHERE capture_id=?", [id],
            |row| Ok((row.get(0)?, row.get(1)?, row.get(2)?)),
        ).optional()?;
        if op == "claim_automatic_ai" {
            let claimed = !trashed
                && stored.is_none()
                && args.get("if_version").and_then(Value::as_i64) == Some(version)
                && tx.execute("INSERT OR IGNORE INTO capture_ai_attempts VALUES(?)", [id])? == 1;
            tx.commit()?;
            return Ok(claimed.into());
        }

        let review = match op {
            "ai_review" => stored
                .map(|(review_id, version, payload)| -> Result<_> {
                    Ok((
                        review_id,
                        version,
                        serde_json::from_str::<Suggestions>(&payload)?,
                    ))
                })
                .transpose()?,
            "save_ai_review" => {
                ensure!(
                    args.get("if_version").and_then(Value::as_i64) == Some(version),
                    "capture version conflict"
                );
                ensure!(stored.is_none(), "suggestions changed; reopen the review");
                let proposal = args
                    .get("suggestions")
                    .context("suggestions are required")?;
                ensure!(
                    proposal.to_string().len() <= 16_384,
                    "suggestions are too large"
                );
                let mut suggestions: Suggestions = serde_json::from_value(proposal.clone())?;
                suggestions.validate()?;
                if suggestions
                    .spaces
                    .as_ref()
                    .is_some_and(|spaces| spaces.len() == 1)
                {
                    suggestions.space = suggestions
                        .spaces
                        .take()
                        .and_then(|mut spaces| spaces.pop());
                }
                let review_id = tx.query_row("SELECT lower(hex(randomblob(16)))", [], |row| {
                    row.get::<_, String>(0)
                })?;
                tx.execute(
                    "INSERT OR REPLACE INTO capture_ai_reviews VALUES(?,?,?,?)",
                    params![id, review_id, version, serde_json::to_string(&suggestions)?],
                )?;
                Some((review_id, version, suggestions))
            }
            "discard_ai_review" | "apply_ai_review" => {
                let (review_id, source_version, payload) =
                    stored.context("suggestions are no longer available")?;
                ensure!(
                    required(args, "review_id")? == review_id,
                    "suggestions changed; reopen the review"
                );
                if op == "discard_ai_review" {
                    tx.execute("DELETE FROM capture_ai_reviews WHERE capture_id=?", [id])?;
                    None
                } else {
                    ensure!(source_version == version, "capture version conflict");
                    let mut suggestions: Suggestions = serde_json::from_str(&payload)?;
                    let fields = args
                        .get("fields")
                        .and_then(Value::as_array)
                        .context("suggestion fields are required")?;
                    ensure!((1..=3).contains(&fields.len()), "select 1 to 3 suggestions");
                    let keyword = optional(args, "keyword")?;
                    let selected_spaces = args
                        .get("spaces")
                        .map(|value| value.as_array().context("spaces must be an array"))
                        .transpose()?;
                    if let Some(selected) = selected_spaces {
                        ensure!(
                            fields
                                .iter()
                                .filter(|field| field.as_str() == Some("space"))
                                .count()
                                == 1,
                            "spaces requires one space field"
                        );
                        ensure!(
                            (1..=2).contains(&selected.len())
                                && selected.iter().all(Value::is_string)
                                && (selected.len() < 2 || selected[0] != selected[1]),
                            "select 1 to 2 distinct Spaces"
                        );
                    }
                    ensure!(
                        keyword.is_none()
                            || fields
                                .iter()
                                .filter(|field| field.as_str() == Some("tags"))
                                .count()
                                == 1,
                        "keyword requires one tags field"
                    );
                    let mut patch = Map::from_iter([("id".into(), Value::from(id))]);
                    for field in fields {
                        match field.as_str() {
                            Some("title") => {
                                patch.insert(
                                    "title".into(),
                                    suggestions
                                        .title
                                        .take()
                                        .context("no suggested title")?
                                        .into(),
                                );
                            }
                            Some("tags") => {
                                let mut tags = suggestions
                                    .tags
                                    .take()
                                    .filter(|tags| !tags.is_empty())
                                    .context("no suggested tags")?;
                                let accepted = if let Some(keyword) = keyword {
                                    let index = tags
                                        .iter()
                                        .position(|tag| tag == keyword)
                                        .context("keyword is no longer suggested")?;
                                    let accepted = tags.remove(index);
                                    tags.retain(|tag| !tag.eq_ignore_ascii_case(&accepted));
                                    if !tags.is_empty() {
                                        suggestions.tags = Some(tags);
                                    }
                                    vec![accepted]
                                } else {
                                    tags
                                };
                                patch.insert("add_tags".into(), serde_json::to_value(accepted)?);
                            }
                            Some("space") => {
                                let mut names = suggestions
                                    .spaces
                                    .take()
                                    .or_else(|| suggestions.space.take().map(|name| vec![name]))
                                    .context("no suggested Space")?;
                                let accepted = if let Some(selected) = selected_spaces {
                                    let mut accepted = Vec::new();
                                    for value in selected {
                                        let index = names
                                            .iter()
                                            .position(|name| Some(name.as_str()) == value.as_str())
                                            .context("Space is no longer suggested")?;
                                        accepted.push(names.remove(index));
                                    }
                                    accepted
                                } else {
                                    std::mem::take(&mut names)
                                };
                                let spaces = accepted
                                    .iter()
                                    .map(|name| {
                                        lookup_space_label(&tx, name)?
                                            .context("the suggested Space no longer exists")
                                    })
                                    .collect::<Result<Vec<_>>>()?;
                                if names.len() == 1 {
                                    suggestions.space = names.pop();
                                } else if !names.is_empty() {
                                    suggestions.spaces = Some(names);
                                }
                                patch.insert("add_spaces".into(), serde_json::to_value(spaces)?);
                            }
                            _ => bail!("unsupported suggestion field"),
                        }
                    }
                    let capture = self.write_capture(&tx, "update", &patch, None, None)?;
                    tx.execute("INSERT OR IGNORE INTO capture_ai_applied VALUES(?)", [id])?;
                    if suggestions.empty() {
                        tx.execute("DELETE FROM capture_ai_reviews WHERE capture_id=?", [id])?;
                        None
                    } else {
                        let next =
                            tx.query_row("SELECT lower(hex(randomblob(16)))", [], |row| {
                                row.get::<_, String>(0)
                            })?;
                        tx.execute("UPDATE capture_ai_reviews SET review_id=?,capture_version=?,payload=? WHERE capture_id=?",
                            params![next,capture.version,serde_json::to_string(&suggestions)?,id])?;
                        Some((next, capture.version, suggestions))
                    }
                }
            }
            _ => unreachable!(),
        };
        tx.commit()?;
        let review = review.map_or(Value::Null, |(review_id, source_version, suggestions)| serde_json::json!({
            "id": review_id, "stale": op == "ai_review" && source_version != version, "suggestions": suggestions
        }));
        Ok(if op == "ai_review" {
            serde_json::json!({"version":version,"same_source":same_source,"review":review})
        } else {
            review
        })
    }
}
