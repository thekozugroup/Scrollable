use super::*;
use serde_json::json;

impl Store {
    pub(super) fn save_or_organize_link(&self, args: &Map<String, Value>) -> Result<Value> {
        ensure!(
            args.keys().all(|key| matches!(
                key.as_str(),
                "url"
                    | "title"
                    | "body"
                    | "space"
                    | "spaces"
                    | "tags"
                    | "triage"
                    | "reader_article"
            )),
            "unsupported link capture field"
        );
        let url = required(args, "url")?.trim();
        let key = link_key(url).context("expected a valid HTTP or HTTPS URL")?;
        let title = optional(args, "title")?
            .filter(|value| !value.trim().is_empty())
            .unwrap_or(url);
        optional(args, "body")?;
        if let Some(value) = args.get("triage") {
            validate_triage(value.as_str().context("triage must be a string")?)?;
        }
        let space = optional(args, "space")?;
        ensure!(
            space.is_none() || !args.contains_key("spaces"),
            "provide either space or spaces"
        );
        let mut args = args.clone();
        args.remove("space");
        if let Some(space) = space {
            args.insert("spaces".into(), json!([space]));
        }
        let article = args
            .remove("reader_article")
            .map(serde_json::from_value::<reader_articles::ReaderArticle>)
            .transpose()?;
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        let existing = {
            let mut query = tx.prepare(
                "SELECT id,url FROM captures WHERE trashed=0 AND kind='link' AND url IS NOT NULL ORDER BY seq"
            )?;
            let mut rows = query.query([])?;
            let mut matched = None;
            while let Some(row) = rows.next()? {
                let candidate: String = row.get(1)?;
                if link_key(&candidate).as_ref() == Some(&key) {
                    matched = Some(row.get::<_, String>(0)?);
                    break;
                }
            }
            matched
        };
        let (outcome, capture) = if let Some(id) = existing {
            let mut fields = Map::from_iter([("id".into(), json!(id))]);
            for (source, target) in [("spaces", "add_spaces"), ("tags", "add_tags")] {
                if let Some(value) = args.get(source) {
                    fields.insert(target.into(), value.clone());
                }
            }
            let capture = if fields.len() == 1 {
                self.read(&tx, &id)?
            } else {
                self.write_capture(&tx, "update", &fields, None, None)?
            };
            ("reused", capture)
        } else {
            let mut fields = args;
            fields.insert("url".into(), json!(url));
            fields.insert("title".into(), json!(title));
            (
                "saved",
                self.write_capture(&tx, "save", &fields, None, None)?,
            )
        };
        if let Some(article) = article {
            let should_store = outcome == "saved"
                || (capture.url.as_deref() == Some(article.source_url.as_str())
                    && self.article(&tx, &capture.id)?.is_none());
            if should_store {
                self.put_article(&tx, &capture.id, &article)?;
            }
        }
        tx.commit()?;
        Ok(json!({"outcome":outcome,"capture":capture}))
    }
}

// Normalize the measured components only. Keep the original spelling in the capture.
fn link_key(url: &str) -> Option<String> {
    let (scheme, address) = url.split_once("://")?;
    let scheme = scheme.to_ascii_lowercase();
    if !matches!(scheme.as_str(), "http" | "https")
        || url
            .chars()
            .any(|c| c.is_control() || c.is_whitespace() || c == '\\')
    {
        return None;
    }
    let (authority, tail) =
        address.split_at(address.find(['/', '?', '#']).unwrap_or(address.len()));
    if authority.is_empty() || authority.contains('@') {
        return None;
    }
    let authority = authority.to_ascii_lowercase();
    let (path_query, fragment) = tail
        .split_once('#')
        .map_or((tail, None), |(p, f)| (p, Some(f)));
    let (path, query) = path_query
        .split_once('?')
        .map_or((path_query, None), |(p, q)| (p, Some(q)));
    let mut key = format!("{scheme}://{authority}{path}");
    if let Some(query) = query {
        let mut kept = query
            .split('&')
            .filter(|field| {
                let name = field
                    .split_once('=')
                    .map_or(*field, |(name, _)| name)
                    .to_ascii_lowercase();
                !matches!(
                    name.as_str(),
                    "utm_source"
                        | "utm_medium"
                        | "utm_campaign"
                        | "utm_term"
                        | "utm_content"
                        | "utm_id"
                        | "fbclid"
                        | "gclid"
                )
            })
            .collect::<Vec<_>>();
        // Reordering distinct parameters preserves the observed behavior. Keep the
        // order of repeated values for applications that interpret them in order.
        kept.sort_by(|left, right| {
            let key = |field: &str| field.find('=').unwrap_or(field.len());
            left[..key(left)].cmp(&right[..key(right)])
        });
        if !kept.is_empty() {
            key.push('?');
            key.push_str(&kept.join("&"));
        }
    }
    if let Some(fragment) = fragment {
        key.push('#');
        key.push_str(fragment);
    }
    Some(key)
}
