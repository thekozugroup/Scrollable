use super::*;
use rusqlite::functions::FunctionFlags;

pub struct QueryTerm<'a> {
    pub text: &'a str,
    pub quoted: bool,
}

pub fn query_terms(query: &str) -> impl Iterator<Item = QueryTerm<'_>> {
    let punctuation = ['(', ')', '[', ']', '{', '}', '\'', '!', '?', ':', '.', '…'];
    query
        .split(['"', '“', '”'])
        .enumerate()
        .flat_map(move |(index, part)| {
            let quoted = index % 2 == 1;
            part.split(move |ch: char| !quoted && (ch.is_whitespace() || matches!(ch, ',' | ';')))
                .map(move |part| QueryTerm {
                    text: if quoted {
                        part
                    } else {
                        part.trim_matches(punctuation)
                    },
                    quoted,
                })
                .filter(|term| !term.text.trim().is_empty())
        })
}

pub fn reported_query_terms(query: &str) -> Vec<String> {
    let mut seen = std::collections::HashSet::new();
    query
        .split(['"', '“', '”'])
        .enumerate()
        .flat_map(|(index, part)| {
            let quoted = index % 2 == 1;
            part.split(move |ch: char| !quoted && ch.is_whitespace())
        })
        .map(|word| word.trim().to_lowercase())
        .filter(|term| !term.is_empty() && seen.insert(term.clone()))
        .collect()
}

pub fn collapse_spaces(text: &str) -> std::borrow::Cow<'_, str> {
    if !text.contains("  ") {
        return text.into();
    }
    let mut output = String::with_capacity(text.len());
    let mut previous_space = false;
    for ch in text.chars() {
        if ch != ' ' || !previous_space {
            output.push(ch);
        }
        previous_space = ch == ' ';
    }
    output.into()
}

pub(super) fn register(db: &Connection) -> Result<()> {
    db.create_scalar_function(
        "literal_contains",
        2,
        FunctionFlags::SQLITE_UTF8 | FunctionFlags::SQLITE_DETERMINISTIC,
        |context| {
            let Some(text) = context.get::<Option<String>>(0)? else {
                return Ok(false);
            };
            let needle = context.get::<String>(1)?;
            Ok(collapse_spaces(&text).to_lowercase().contains(&needle))
        },
    )?;
    Ok(())
}

pub(super) fn condition(query: &str, values: &mut Vec<SqlValue>, title_only: bool) -> String {
    match_condition(query, values, title_only, false)
}

pub(super) fn capture_condition(
    query: &str,
    values: &mut Vec<SqlValue>,
    space_names: bool,
) -> String {
    match_condition(query, values, false, space_names)
}

pub(super) const SPACE_NAME_MATCH: &str =
    "EXISTS (SELECT 1 FROM capture_spaces m JOIN spaces s ON s.sync_id = m.space
             WHERE m.capture = c.seq AND literal_contains(s.name, ?))";

fn match_condition(
    query: &str,
    values: &mut Vec<SqlValue>,
    title_only: bool,
    space_names: bool,
) -> String {
    let terms = query_terms(query);
    let mut subtotals = Vec::new();
    let mut indexed = Vec::new();
    for term in terms {
        if term.text.chars().take(3).count() == 3 {
            let phrase = format!("\"{}\"", term.text.replace('"', "\"\""));
            if title_only {
                indexed.push(phrase);
            } else {
                subtotals.push("(
                    c.seq IN (SELECT rowid FROM capture_search WHERE capture_search MATCH ?)
                    OR c.seq IN (SELECT rowid FROM reader_article_search WHERE reader_article_search MATCH ?)
                    OR c.seq IN (SELECT ca.capture FROM capture_authors ca JOIN author_names n ON n.author=ca.author
                                 WHERE literal_contains(n.normalized, ?))
                 )".to_owned());
                values.extend([
                    phrase.clone().into(),
                    phrase.into(),
                    term.text.to_lowercase().into(),
                ]);
            }
        } else if title_only {
            subtotals.push("literal_contains(c.title, ?)".to_owned());
            values.push(term.text.to_lowercase().into());
        } else {
            subtotals.push("(
                literal_contains(c.title, ?) OR literal_contains(c.body, ?) OR
                literal_contains(c.url, ?) OR literal_contains(c.tags, ?) OR literal_contains(c.user_note, ?) OR
                EXISTS (SELECT 1 FROM capture_search_fields f WHERE f.seq=c.seq AND
                    (literal_contains(f.description, ?) OR literal_contains(f.source_app, ?) OR literal_contains(f.comments, ?))) OR
                EXISTS (SELECT 1 FROM reader_articles a WHERE a.capture_id=c.id AND literal_contains(a.text, ?)) OR
                EXISTS (SELECT 1 FROM capture_authors ca JOIN author_names n ON n.author=ca.author
                        WHERE ca.capture=c.seq AND literal_contains(n.normalized, ?))
             )".to_owned());
            let needle = term.text.to_lowercase();
            values.extend((0..10).map(|_| SqlValue::from(needle.clone())));
        }
        if space_names {
            if let Some(fields) = subtotals.last_mut() {
                *fields = format!("({fields} OR {SPACE_NAME_MATCH})");
            }
            values.push(term.text.to_lowercase().into());
        }
    }
    if !indexed.is_empty() {
        subtotals.push(
            "c.seq IN (SELECT rowid FROM capture_search WHERE capture_search MATCH ?)".to_owned(),
        );
        values.push(format!("title : ({})", indexed.join(" AND ")).into());
    }
    if subtotals.is_empty() {
        "1".into()
    } else {
        subtotals.join(" AND ")
    }
}
