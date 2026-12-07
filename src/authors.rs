use super::*;
use rusqlite::OptionalExtension;
use serde::Deserialize;

#[derive(Clone, Debug, Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Author {
    pub name: String,
    #[serde(default)]
    pub aliases: Vec<String>,
}

const AUTHOR_JSON: &str = "json_object('name', a.name, 'aliases',
    (SELECT json_group_array(display) FROM
        (SELECT display FROM author_names WHERE author = a.id AND alias = 1 ORDER BY normalized)))";

pub(super) fn name_key(name: &str) -> String {
    name.trim().to_lowercase()
}

pub(super) fn check_name(name: &str) -> Result<&str> {
    let name = name.trim();
    ensure!(
        !name.is_empty() && name.len() <= 512 && !name.chars().any(char::is_control),
        "author names must be nonblank, at most 512 bytes, and contain no control characters"
    );
    Ok(name)
}

pub(super) fn validate(authors: &[Author]) -> Result<()> {
    for author in authors {
        check_name(&author.name)?;
        for alias in &author.aliases {
            check_name(alias)?;
        }
    }
    Ok(())
}

pub(super) fn resolve(db: &Connection, name: &str) -> Result<Option<i64>> {
    Ok(db
        .query_row(
            "SELECT author FROM author_names WHERE normalized = ?",
            [name_key(name)],
            |row| row.get(0),
        )
        .optional()?)
}

fn register(db: &Connection, author: &Author, strict: bool) -> Result<i64> {
    let name = check_name(&author.name)?;
    let id = match resolve(db, name)? {
        Some(id) => id,
        None => {
            let id: i64 = db.query_row(
                "INSERT INTO authors(name) VALUES (?) RETURNING id",
                [name],
                |row| row.get(0),
            )?;
            db.execute(
                "INSERT INTO author_names VALUES (?, ?, ?, 0)",
                params![name_key(name), name, id],
            )?;
            id
        }
    };
    for alias in &author.aliases {
        let alias = check_name(alias)?;
        if let Some(owner) = resolve(db, alias)? {
            ensure!(
                !strict || owner == id,
                "author alias already belongs to another author"
            );
        } else {
            db.execute(
                "INSERT INTO author_names VALUES (?, ?, ?, 1)",
                params![name_key(alias), alias, id],
            )?;
        }
    }
    Ok(id)
}

pub(super) fn replace(
    db: &Connection,
    capture: &str,
    authors: &[Author],
    strict: bool,
) -> Result<()> {
    let seq: i64 = db.query_row("SELECT seq FROM captures WHERE id = ?", [capture], |row| {
        row.get(0)
    })?;
    db.execute("DELETE FROM capture_authors WHERE capture = ?", [seq])?;
    for author in authors {
        let author = register(db, author, strict)?;
        db.execute(
            "INSERT OR IGNORE INTO capture_authors VALUES (?, ?)",
            params![seq, author],
        )?;
    }
    Ok(())
}

impl Store {
    pub(super) fn author_operation(&self, op: &str, args: &Map<String, Value>) -> Result<Value> {
        match op {
            "authors" => {
                let query = name_key(optional(args, "query")?.unwrap_or_default());
                let mut statement = self.db.prepare(&format!(
                    "SELECT {AUTHOR_JSON} FROM authors a WHERE ?1 = '' OR EXISTS (
                        SELECT 1 FROM author_names WHERE author = a.id AND instr(normalized, ?1) > 0
                     ) ORDER BY a.name COLLATE NOCASE, a.name LIMIT 100"
                ))?;
                let rows = statement.query_map([query], |row| row.get::<_, String>(0))?;
                let values = rows
                    .map(|row| Ok(serde_json::from_str::<Value>(&row?)?))
                    .collect::<Result<Vec<_>>>()?;
                Ok(Value::Array(values))
            }
            "capture_authors" => {
                let capture = self.read(&self.db, required(args, "id")?)?;
                Ok(serde_json::json!({"authors":capture.authors,"attribution":capture.attribution}))
            }
            _ => {
                let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
                let name = check_name(required(args, "name")?)?;
                if op == "add_author" {
                    let aliases = match args.get("aliases") {
                        Some(value) => serde_json::from_value(value.clone())?,
                        None => Vec::new(),
                    };
                    let id = register(
                        &tx,
                        &Author {
                            name: name.to_owned(),
                            aliases,
                        },
                        true,
                    )?;
                    let author: String = tx.query_row(
                        &format!("SELECT {AUTHOR_JSON} FROM authors a WHERE id = ?"),
                        [id],
                        |row| row.get(0),
                    )?;
                    tx.commit()?;
                    return Ok(serde_json::from_str(&author)?);
                }
                let capture = required(args, "id")?;
                let seq: i64 =
                    tx.query_row("SELECT seq FROM captures WHERE id = ?", [capture], |row| {
                        row.get(0)
                    })?;
                if op == "link_author" {
                    let author = register(
                        &tx,
                        &Author {
                            name: name.to_owned(),
                            aliases: Vec::new(),
                        },
                        true,
                    )?;
                    tx.execute(
                        "INSERT OR IGNORE INTO capture_authors VALUES (?, ?)",
                        params![seq, author],
                    )?;
                } else if let Some(author) = resolve(&tx, name)? {
                    tx.execute(
                        "DELETE FROM capture_authors WHERE capture = ? AND author = ?",
                        params![seq, author],
                    )?;
                }
                let capture = self.read(&tx, capture)?;
                tx.commit()?;
                Ok(serde_json::json!({"authors":capture.authors,"attribution":capture.attribution}))
            }
        }
    }
}
