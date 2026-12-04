use super::*;
use rusqlite::{Connection, OptionalExtension};
use serde::{Deserialize, Serialize};

#[derive(Clone, Serialize, Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct ReaderArticle {
    pub source_url: String,
    pub final_url: String,
    pub text: String,
}

fn valid_url(url: &str) -> bool {
    url.strip_prefix("https://")
        .or_else(|| url.strip_prefix("http://"))
        .and_then(|tail| tail.split(['/', '?', '#']).next())
        .is_some_and(|host| {
            !host.is_empty()
                && !host.contains('@')
                && !url.contains(char::is_whitespace)
                && !url.contains(char::is_control)
                && !url.contains('\\')
        })
}

pub(super) fn link_kind(kind: &str) -> bool {
    ["link", "url", "web", "article"]
        .iter()
        .any(|value| kind.eq_ignore_ascii_case(value))
}

pub(super) fn valid_article(article: &ReaderArticle) -> bool {
    valid_url(&article.source_url)
        && valid_url(&article.final_url)
        && !article.text.trim().is_empty()
}

pub(super) fn stored_reader_article(db: &Connection, id: &str) -> Result<Option<ReaderArticle>> {
    db.query_row(
        "SELECT source_url, final_url, text FROM reader_articles WHERE capture_id = ?",
        [id],
        |row| {
            Ok(ReaderArticle {
                source_url: row.get(0)?,
                final_url: row.get(1)?,
                text: row.get(2)?,
            })
        },
    )
    .optional()
    .map_err(Into::into)
}

pub(super) fn write_reader_article(
    tx: &Transaction<'_>,
    id: &str,
    article: &ReaderArticle,
) -> Result<()> {
    tx.execute("INSERT INTO reader_articles(capture_id,source_url,final_url,text) VALUES (?,?,?,?) ON CONFLICT(capture_id) DO UPDATE SET source_url=excluded.source_url,final_url=excluded.final_url,text=excluded.text", params![id,article.source_url,article.final_url,article.text])?;
    Ok(())
}

impl Store {
    pub(super) fn article(&self, db: &Connection, id: &str) -> Result<Option<ReaderArticle>> {
        let capture = self.read(db, id)?;
        ensure!(
            link_kind(&capture.kind) && !capture.trashed,
            "reader article requires an active link capture"
        );
        db.query_row("SELECT source_url, final_url, text FROM reader_articles WHERE capture_id = ? AND source_url = ?", params![id, capture.url], |row| Ok(ReaderArticle { source_url: row.get(0)?, final_url: row.get(1)?, text: row.get(2)? })).optional().map_err(Into::into)
    }

    pub(super) fn put_article(
        &self,
        tx: &Transaction<'_>,
        id: &str,
        article: &ReaderArticle,
    ) -> Result<()> {
        let capture = self.read(tx, id)?;
        ensure!(
            link_kind(&capture.kind) && !capture.trashed,
            "reader article requires an active link capture"
        );
        ensure!(
            capture.url.as_deref() == Some(&article.source_url),
            "reader article source URL is stale"
        );
        ensure!(
            valid_url(&article.source_url) && valid_url(&article.final_url),
            "reader article URLs must be HTTP or HTTPS"
        );
        ensure!(
            !article.text.trim().is_empty(),
            "reader article text is empty"
        );
        write_reader_article(tx, id, article)
    }

    pub(super) fn save_article(&self, args: &Map<String, Value>) -> Result<Value> {
        let id = required(args, "id")?;
        let article = ReaderArticle {
            source_url: required(args, "source_url")?.into(),
            final_url: required(args, "final_url")?.into(),
            text: required(args, "text")?.into(),
        };
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        self.put_article(&tx, id, &article)?;
        tx.commit()?;
        Ok(serde_json::to_value(article)?)
    }
}
