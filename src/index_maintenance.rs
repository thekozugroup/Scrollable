use super::{Context, Path, Result, Store, Transaction, TransactionBehavior, Value};
use rusqlite::{Connection, OpenFlags};
use serde_json::json;

impl Store {
    /// Inspect the live lexical indexes in an existing vault without opening it for writes.
    pub fn search_index_status(vault: &Path) -> Result<Value> {
        let database = vault.join("scrollable.sqlite3").canonicalize()?;
        let db = Connection::open_with_flags(&database, OpenFlags::SQLITE_OPEN_READ_ONLY)?;
        db.busy_timeout(std::time::Duration::from_secs(5))?;
        let tx = db.unchecked_transaction()?;
        // FTS5's contentless table exposes row IDs. Reader text also has a stored copy to compare.
        let counts = tx.query_row(
            "WITH live AS (
                SELECT c.seq, f.rowid AS capture_row, r.capture_id AS article,
                       s.rowid AS article_row, r.text AS saved_text, s.text AS indexed_text
                FROM captures c LEFT JOIN capture_search f ON f.rowid=c.seq
                LEFT JOIN reader_articles r ON r.capture_id=c.id
                LEFT JOIN reader_article_search s ON s.rowid=c.seq
                WHERE c.trashed=0
             ) SELECT
                (SELECT count(*) FROM live),
                (SELECT count(*) FROM live WHERE capture_row IS NOT NULL AND (article IS NULL OR article_row IS NOT NULL)),
                (SELECT count(*) FROM live WHERE capture_row IS NULL OR (article IS NOT NULL AND article_row IS NULL)),
                (SELECT count(*) FROM live WHERE capture_row IS NOT NULL AND article_row IS NOT NULL AND saved_text IS NOT NULL
                    AND indexed_text IS NOT saved_text),
                (SELECT count(*) FROM (
                    SELECT s.rowid FROM capture_search s LEFT JOIN captures c ON c.seq=s.rowid WHERE c.seq IS NULL
                    UNION
                    SELECT s.rowid FROM reader_article_search s LEFT JOIN captures c ON c.seq=s.rowid
                        LEFT JOIN reader_articles r ON r.capture_id=c.id WHERE r.capture_id IS NULL)),
                EXISTS(SELECT c.seq, j.value FROM captures c, json_each(c.tags) j
                       EXCEPT SELECT capture, tag FROM capture_tags)
                 OR EXISTS(SELECT capture, tag FROM capture_tags
                           EXCEPT SELECT c.seq, j.value FROM captures c, json_each(c.tags) j),
                (SELECT coalesce(sum(pgsize),0) FROM dbstat
                    WHERE name GLOB 'capture_search_*' OR name GLOB 'reader_article_search_*'
                          OR name IN ('capture_tags', 'capture_tags_capture'))",
            [],
            |row| Ok((row.get::<_, i64>(0)?, row.get::<_, i64>(1)?, row.get::<_, i64>(2)?,
                      row.get::<_, i64>(3)?, row.get::<_, i64>(4)?, row.get::<_, bool>(5)?,
                      row.get::<_, i64>(6)?)),
        ).context("inspect lexical indexes (open the vault with the current app if it needs migration)")?;
        let (live, indexed, missing, stale, orphaned, organization_stale, size) = counts;
        let records_rebuild = tx.query_row(
            "SELECT EXISTS(SELECT 1 FROM sqlite_schema WHERE name='search_index_maintenance' AND type='table')",
            [],
            |row| row.get::<_, bool>(0),
        )?;
        let mut status = json!({
            "path":database, "cacheVersion":1, "exists":true, "sizeBytes":size,
            "indexedCaptureCount":indexed, "liveCaptureCount":live, "missingCaptureCount":missing,
            "staleCaptureCount":stale, "orphanedEntryCount":orphaned,
            "organizationStale":organization_stale,
            "upToDate":missing == 0 && stale == 0 && orphaned == 0 && !organization_stale,
        });
        if records_rebuild {
            status["lastReconciledAt"] = tx
                .query_row(
                    "SELECT rebuilt_at FROM search_index_maintenance WHERE id=1",
                    [],
                    |row| row.get::<_, String>(0),
                )?
                .into();
        }
        tx.commit()?;
        Ok(status)
    }

    /// Repopulate the derived index tables together so readers observe the old or new indexes.
    pub fn rebuild_search_index(&self) -> Result<Value> {
        let tx = Transaction::new_unchecked(&self.db, TransactionBehavior::Immediate)?;
        tx.execute_batch(
            "INSERT INTO capture_search(capture_search) VALUES ('delete-all');
             INSERT INTO capture_search(rowid,title,body,url,tags,user_note,description,source_app,comments)
                SELECT * FROM capture_literal_search_fields;
             DELETE FROM reader_article_search;
             INSERT INTO reader_article_search(rowid,text)
                SELECT c.seq,r.text FROM reader_articles r JOIN captures c ON c.id=r.capture_id;
             DELETE FROM capture_tags;
             INSERT INTO capture_tags(tag,capture) SELECT DISTINCT j.value,c.seq FROM captures c, json_each(c.tags) j;
             CREATE TABLE IF NOT EXISTS search_index_maintenance (
                 id INTEGER PRIMARY KEY CHECK(id=1), rebuilt_at TEXT NOT NULL
             );
             INSERT OR REPLACE INTO search_index_maintenance(id,rebuilt_at)
                 VALUES(1,strftime('%Y-%m-%dT%H:%M:%fZ','now'));",
        )?;
        let (count, time): (i64, String) = tx.query_row(
            "SELECT (SELECT count(*) FROM captures WHERE trashed=0), rebuilt_at FROM search_index_maintenance WHERE id=1",
            [],
            |row| Ok((row.get(0)?, row.get(1)?)),
        )?;
        tx.commit()?;
        Ok(json!({"indexedCaptureCount":count,"path":self.db.path(),"rebuiltAt":time}))
    }
}
