use super::*;
use serde_json::json;

const MAX_QUERY_BYTES: usize = 4096;
const FILTERS: &[&str] = &[
    "scope",
    "query",
    "meaning",
    "text_criteria",
    "like_this",
    "like_this_mode",
    "like_this_references",
    "like_this_exclude_space",
    "like_this_limit",
    "kind",
    "kinds",
    "color",
    "named_color",
    "space",
    "spaces",
    "tag",
    "tags",
    "author",
    "area",
    "preference",
    "source",
    "pinned",
    "untagged",
    "unenriched",
    "unopened",
    "has_note",
    "has_comments",
    "has_reminder",
    "created_days",
    "created_today",
    "created_since",
    "created_before",
    "created_period",
    "sort",
    "seed",
];

impl Store {
    pub(super) fn smart_views(&self) -> Result<Value> {
        let mut statement = self.db.prepare(
            "SELECT id, name, filters, sidebar_color FROM smart_views ORDER BY name COLLATE NOCASE, name, id",
        )?;
        let rows = statement.query_map([], smart_view_row)?;
        Ok(Value::Array(rows.collect::<rusqlite::Result<_>>()?))
    }

    pub(super) fn write_smart_view(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        if op == "delete_smart_view" {
            return self
                .db
                .query_row(
                    "DELETE FROM smart_views WHERE id = ? RETURNING id, name, filters, sidebar_color",
                    [required(args, "id")?],
                    smart_view_row,
                )
                .optional()?
                .context("Smart Space not found");
        }

        let name = args
            .contains_key("name")
            .then(|| required(args, "name").map(str::trim))
            .transpose()?;
        let filters = args
            .get("filters")
            .map(|value| self.saved_filters(value))
            .transpose()?;
        let sidebar_color = optional(args, "sidebar_color")?
            .map(color_search::normalized)
            .transpose()?;
        let set_color = args.contains_key("sidebar_color");
        if op == "add_smart_view" {
            return Ok(self.db.query_row(
                "INSERT INTO smart_views(name, filters, sidebar_color) VALUES (?, ?, ?) RETURNING id, name, filters, sidebar_color",
                params![
                    name.context("name is required")?,
                    filters.context("filters is required")?,
                    sidebar_color
                ],
                smart_view_row,
            )?);
        }

        let id = required(args, "id")?;
        ensure!(
            name.is_some() || filters.is_some() || set_color,
            "name, filters or sidebar_color is required"
        );
        self.db
            .query_row(
                "UPDATE smart_views SET name = coalesce(?, name), filters = coalesce(?, filters),
                 sidebar_color = CASE WHEN ? THEN ? ELSE sidebar_color END
             WHERE id = ? RETURNING id, name, filters, sidebar_color",
                params![name, filters, set_color, sidebar_color, id],
                smart_view_row,
            )
            .optional()?
            .context("Smart Space not found")
    }

    pub(super) fn saved_filters(&self, value: &Value) -> Result<String> {
        let filters = value.as_object().context("filters must be an object")?;
        for (key, value) in filters {
            ensure!(
                FILTERS.contains(&key.as_str()),
                "unknown saved filter {key}"
            );
            match key.as_str() {
                "pinned" | "untagged" | "unenriched" | "unopened" | "has_note" | "has_comments"
                | "has_reminder" => {
                    // Validated by capture_filter.
                }
                "created_since" | "created_before" => {
                    ensure!(value.is_i64(), "{key} must be an integer")
                }
                "created_period" => {
                    ensure!(matches!(value.as_str(), Some("today" | "this_week" | "last_week" | "this_month" | "last_month")),
                            "invalid saved calendar period");
                    ensure!(filters.get("created_since").is_some_and(Value::is_i64)
                            && filters.get("created_before").is_some_and(Value::is_i64),
                            "saved calendar period requires absolute boundaries");
                }
                "created_today" => ensure!(value.is_boolean(), "created_today must be a boolean"),
                "spaces" => {
                    let spaces = value.as_array().context("spaces must be an array")?;
                    ensure!(
                        !spaces.is_empty() && spaces.iter().all(|space| space.as_str().is_some_and(|selector| !selector.trim().is_empty())),
                        "spaces must contain nonempty selectors"
                    );
                }
                "kinds" => {
                    let kinds = value.as_array().context("kinds must be an array")?;
                    ensure!(
                        !kinds.is_empty() && kinds.iter().all(|kind| kind.as_str().is_some_and(|name| !name.trim().is_empty())),
                        "kinds must contain nonempty strings"
                    );
                    ensure!(!filters.contains_key("kind"), "kind and kinds cannot be combined");
                }
                "tags" => {
                    let tags = value.as_array().context("tags must be an array")?;
                    ensure!(
                        tags.iter()
                            .all(|tag| tag.as_str().is_some_and(|name| !name.trim().is_empty())),
                        "tags must contain only nonempty strings"
                    );
                    if let Some(tag) = filters.get("tag") {
                        ensure!(
                            tags.as_slice() == std::slice::from_ref(tag),
                            "tag and tags must specify the same single tag"
                        );
                    }
                }
                "sort" => ensure!(value.as_str() == Some("shuffle"), "saved sort must be shuffle"),
                "seed" => ensure!(
                    value.is_i64() && filters.get("sort").and_then(Value::as_str) == Some("shuffle"),
                    "seed must be an integer for random sort"
                ),
                "meaning" => ensure!(
                    value.as_str().is_some_and(|query| !query.trim().is_empty()
                        && query.chars().count() <= 512 && !query.contains('\0')),
                    "meaning must be nonempty text up to 512 characters"
                ),
                "text_criteria" => {
                    let criteria = value.as_array().context("text_criteria must be an array")?;
                    let terms = criteria
                        .iter()
                        .map(|value| {
                            value
                                .as_str()
                                .filter(|term| !term.trim().is_empty())
                                .context("text criteria must be nonempty strings")
                        })
                        .collect::<Result<Vec<_>>>()?;
                    ensure!(
                        !terms.is_empty()
                            && Some(terms.join(" ").as_str()) == optional(filters, "query")?,
                        "text criteria must reproduce the saved query"
                    );
                }
                "created_days" => ensure!(
                    value
                        .as_i64()
                        .is_some_and(|days| (1..=i64::MAX / 86_400).contains(&days)),
                    "created_days must be a positive integer that fits in seconds"
                ),
                "author" => {
                    authors::check_name(value.as_str().context("author must be a string")?)?;
                }
                "like_this" => ensure!(
                    value.as_str().is_some_and(valid_image_similarity_id),
                    "like_this must be a valid capture ID"
                ),
                "like_this_references" => {
                    let anchor = filters.get("like_this").and_then(Value::as_str)
                        .context("Additional references require like_this")?;
                    let ids = value.as_array().context("Expected an array of reference IDs")?;
                    let mut seen = std::collections::HashSet::from([anchor]);
                    ensure!(
                        (1..=5000).contains(&ids.len())
                            && ids.iter().all(|id| id.as_str().is_some_and(|s|
                                valid_image_similarity_id(s) && seen.insert(s))),
                        "Additional references must be distinct capture IDs"
                    );
                }
                "like_this_exclude_space" => ensure!(
                    filters.contains_key("like_this")
                        && value.as_str().is_some_and(valid_image_similarity_id),
                    "Excluded Space requires a valid Space selector and like_this"
                ),
                "like_this_limit" => ensure!(
                    filters.contains_key("like_this")
                        && value.as_u64().is_some_and(|n| (1..=200).contains(&n)),
                    "Image result limit requires like_this and must be 1 to 200"
                ),
                "like_this_mode" => {
                    ensure!(
                        value.as_str() == Some("composition"),
                        "like_this_mode must be composition"
                    );
                    ensure!(
                        filters.contains_key("like_this"),
                        "like_this_mode requires like_this"
                    );
                }
                _ => ensure!(value.is_string(), "{key} must be a string"),
            }
        }
        if let Some(query) = optional(filters, "query")? {
            ensure!(
                query.len() <= MAX_QUERY_BYTES,
                "query exceeds {MAX_QUERY_BYTES} bytes"
            );
        }
        self.capture_filter(filters)?;
        Ok(serde_json::to_string(filters)?)
    }
}

fn smart_view_row(row: &Row<'_>) -> rusqlite::Result<Value> {
    let filters: String = row.get(2)?;
    let filters: Value = serde_json::from_str(&filters).map_err(|error| {
        rusqlite::Error::FromSqlConversionFailure(2, rusqlite::types::Type::Text, Box::new(error))
    })?;
    let mut view =
        json!({"id":row.get::<_, String>(0)?, "name":row.get::<_, String>(1)?, "filters":filters});
    if let Some(color) = row.get::<_, Option<String>>(3)? {
        view["sidebar_color"] = json!(color);
    }
    Ok(view)
}
