use super::*;
use serde_json::json;

const TYPES: &[(&str, &str)] = &[
    ("Article", "article"),
    ("Audio", "audio"),
    ("Code", "code"),
    ("Color", "color"),
    ("File", "file"),
    ("Image", "image"),
    ("Link", "link"),
    ("Note", "note"),
    ("PDF", "pdf"),
    ("Product", "product"),
    ("Quote", "quote"),
    ("Social", "social"),
    ("Video", "video"),
    ("Voice note", "voiceNote"),
];
const DATES: &[(&str, &str)] = &[
    ("Last month", "last_month"),
    ("Last week", "last_week"),
    ("This month", "this_month"),
    ("This week", "this_week"),
    ("Today", "today"),
];
const SOURCES: &[(&str, &str)] = &[
    ("Figma", "figma.com"),
    ("GitHub", "github.com"),
    ("Reddit", "reddit.com"),
    ("Twitter", "x.com"),
    ("YouTube", "youtube"),
];

fn filter_suggestion(kind: &str, name: &str, value: &str, filters: Value) -> Value {
    json!({"id":format!("{kind}:{value}"),"kind":kind,"name":name,"filters":filters})
}

fn built_in_suggestions(query: &str) -> Vec<Value> {
    let mut matches = Vec::new();
    let mut add = |suggestion: Value, alias: bool| {
        let name = suggestion["name"]
            .as_str()
            .unwrap_or_default()
            .to_lowercase();
        let rank = if name == query {
            0
        } else if name.starts_with(query) {
            1
        } else if alias {
            2
        } else if name.contains(query) {
            3
        } else {
            return;
        };
        matches.push((rank, name, suggestion));
    };
    for &(name, kind) in TYPES {
        add(filter_suggestion("type", name, kind, json!({"kind":kind})), false);
    }
    // Build 144 includes ordinary, region-captured, and URL-backed images in Screenshot.
    add(
        filter_suggestion("type", "Screenshot", "screenshot", json!({"kind":"image"})),
        false,
    );
    for &(name, period) in DATES {
        add(
            filter_suggestion("date", name, period, json!({"created_period":period})),
            false,
        );
    }
    for &(name, source) in SOURCES {
        add(
            filter_suggestion("source", name, source, json!({"source":source})),
            false,
        );
    }
    for (name, sort) in [("Recent", "newest"), ("Random", "shuffle")] {
        add(
            filter_suggestion("sort", name, sort, json!({"sort":sort})),
            false,
        );
    }
    add(
        filter_suggestion("filter", "Pinned", "pinned", json!({"pinned":true})),
        false,
    );
    add(
        filter_suggestion("filter", "Reading", "reading", json!({"has_reader":true})),
        false,
    );
    for color in color_search::quick_search_options(query)
        .as_array()
        .into_iter()
        .flatten()
    {
        let (Some(name), Some(hex)) = (color["name"].as_str(), color["hex"].as_str()) else {
            continue;
        };
        let filters = if name.starts_with('#') {
            json!({"color":hex})
        } else {
            json!({"named_color":name})
        };
        let mut title = name.to_owned();
        title[..1].make_ascii_uppercase();
        let mut suggestion = filter_suggestion("color", &title, name, filters);
        suggestion["color"] = hex.into();
        add(
            suggestion,
            color["is_prefix"] == false || name.starts_with('#'),
        );
    }
    matches.sort_by(|(rank, name, _), (other_rank, other_name, _)| {
        (rank, name).cmp(&(other_rank, other_name))
    });
    matches
        .into_iter()
        .take(5)
        .map(|(_, _, suggestion)| suggestion)
        .collect()
}

pub(super) fn color_filters(filters: &Map<String, Value>, query: &str) -> Option<(Map<String, Value>, bool)> {
    let (color_query, explicit) = color_search::quick_search_query(query);
    if !color_query.contains_key("query_colors") {
        return None;
    }
    let mut colored = filters.clone();
    colored.remove("query");
    colored.extend(color_query);
    Some((colored, explicit))
}

impl Store {
    pub(super) fn quick_search(&self, args: &Map<String, Value>) -> Result<Value> {
        let query = optional(args, "query")?.unwrap_or_default().trim();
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
        let mut selected: &[Value] = &[];
        if let Some(chips) = args.get("chips") {
            ensure!(!legacy_collection, "use chips or a single collection");
            let chips = chips
                .as_array()
                .context("Quick Search filters must be an array")?;
            ensure!(chips.len() <= 24, "too many Quick Search filters");
            if let Some(ids) = args.get("selected_suggestions") {
                let ids = ids.as_array().context("selected suggestions must be an array")?;
                ensure!(ids.len() <= chips.len(), "too many selected suggestions");
                ensure!(ids.iter().all(Value::is_string), "selected suggestion IDs must be strings");
                selected = ids;
            }
            if let Some(ordered) = chips.iter().filter_map(Value::as_object).find(|chip| {
                [
                    "sort",
                    "related_ids",
                    "meaning_filter_ids",
                    "color",
                    "named_color",
                ]
                .iter()
                .any(|key| chip.contains_key(*key))
            }) {
                // The first chip with its own order sorts the intersection before pagination.
                for key in [
                    "sort",
                    "seed",
                    "related_ids",
                    "meaning_filter_ids",
                    "color",
                    "named_color",
                ] {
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
        let mut captures = Vec::new();
        let mut include_literal = true;
        if !query.is_empty() && !legacy_collection {
            if let Some((colored, explicit)) = color_filters(&filters, &capture_query) {
                captures = self.list(&colored)?;
                include_literal = !explicit;
            }
        }
        if include_literal && captures.len() < 24 {
            for capture in self.list(&filters)? {
                if !captures.iter().any(|existing| existing.id == capture.id) {
                    captures.push(capture);
                    if captures.len() == 24 {
                        break;
                    }
                }
            }
        }
        let mut destinations = Vec::new();
        if !legacy_collection && !query.is_empty() {
            let lower = query.to_lowercase();
            destinations = built_in_suggestions(&lower);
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
                let mut statement = tx.prepare(
                    "SELECT DISTINCT tag FROM capture_tags t JOIN captures c ON c.seq = t.capture
                     WHERE c.trashed = 0 AND literal_contains(tag, ?1)
                     ORDER BY tag COLLATE NOCASE, tag LIMIT 12",
                )?;
                let tags = statement.query_map([&lower], |row| row.get::<_, String>(0))?;
                for tag in tags {
                    let tag = tag?;
                    destinations.push(filter_suggestion("tag", &tag, &tag, json!({"tag":tag})));
                }
            }
            destinations.retain(|destination| !selected.contains(&destination["id"]));
            destinations.truncate(12);
        }
        tx.commit()?;
        Ok(json!({"captures": captures, "destinations": destinations}))
    }
}
