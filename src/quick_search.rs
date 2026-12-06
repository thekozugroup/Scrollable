use super::*;
use serde_json::json;

impl Store {
    pub(super) fn quick_search(&self, args: &Map<String, Value>) -> Result<Value> {
        let query = optional(args, "query")?.unwrap_or_default();
        ensure!(!query.contains('\0'), "query contains a null character");
        let mut filters = match (optional(args, "space")?, args.get("filters")) {
            (Some(space), None) => Map::from_iter([("space".into(), space.into())]),
            (None, Some(filters)) => filters
                .as_object()
                .context("filters must be an object")?
                .clone(),
            (None, None) => Map::new(),
            _ => bail!("only one collection can be searched at a time"),
        };
        let legacy_collection = !filters.is_empty() || args.contains_key("filters");
        if let Some(chips) = args.get("chips") {
            ensure!(!legacy_collection, "use chips or a single collection");
            let chips = chips.as_array().context("Quick Search filters must be an array")?;
            ensure!(chips.len() <= 24, "too many Quick Search filters");
            if let Some(ordered) = chips.iter().filter_map(Value::as_object).find(|chip| {
                ["sort", "related_ids", "meaning_filter_ids"]
                    .iter()
                    .any(|key| chip.contains_key(*key))
            }) {
                // The first chip with its own order sorts the intersection before pagination.
                for key in ["sort", "seed", "related_ids", "meaning_filter_ids"] {
                    if let Some(value) = ordered.get(key) {
                        filters.insert(key.into(), value.clone());
                    }
                }
            }
            filters.insert("quick_search_filters".into(), Value::Array(chips.clone()));
        }
        if filters.contains_key("related_ids") || filters.contains_key("meaning_filter_ids") {
            filters.entry("sort").or_insert_with(|| "relevance".into());
        }
        // The collection's text filter and the search box must both match.
        let capture_query = [optional(&filters, "query")?.unwrap_or_default(), query].join(" ");
        if !capture_query.trim().is_empty() {
            filters.insert("query".into(), capture_query.trim().into());
        }
        filters.insert("limit".into(), 24.into());
        filters.insert("quick_search_space_names".into(), true.into());
        filters.insert("quick_search_updated_order".into(), true.into());

        let tx = self.db.unchecked_transaction()?;
        let captures = self.list(&filters)?;
        let mut destinations = Vec::new();
        if !legacy_collection && !query.trim().is_empty() {
            let terms = query_terms(query)
                .map(|term| term.text.to_lowercase())
                .collect::<Vec<_>>();
            if !terms.is_empty() {
                let terms = serde_json::to_string(&terms)?;
                let mut statement = tx.prepare(
                    "SELECT kind, id, name, color, icon, filters FROM (
                         SELECT 'space' AS kind, sync_id AS id, name, color, icon, NULL AS filters FROM spaces
                         UNION ALL
                         SELECT 'smart', id, name, sidebar_color, NULL, filters FROM smart_views
                     ) AS destination
                     WHERE NOT EXISTS (
                         SELECT 1 FROM json_each(?1) AS term WHERE NOT literal_contains(destination.name, term.value)
                     )
                     ORDER BY literal_contains(name, ?2) DESC, name COLLATE NOCASE, name, kind, id
                     LIMIT 12",
                )?;
                let mut rows = statement.query(params![terms, query.to_lowercase()])?;
                while let Some(row) = rows.next()? {
                    let stored: Option<String> = row.get(5)?;
                    destinations.push(json!({
                        "kind": row.get::<_, String>(0)?,
                        "id": row.get::<_, String>(1)?,
                        "name": row.get::<_, String>(2)?,
                        "color": row.get::<_, Option<String>>(3)?,
                        "icon": row.get::<_, Option<String>>(4)?,
                        "filters": stored.as_deref().map(serde_json::from_str::<Value>).transpose()?,
                    }));
                }
            }
        }
        tx.commit()?;
        Ok(json!({"captures": captures, "destinations": destinations}))
    }
}
