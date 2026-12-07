CREATE TABLE reader_articles (
    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
    source_url TEXT NOT NULL,
    final_url TEXT NOT NULL,
    text TEXT NOT NULL
) WITHOUT ROWID;
CREATE VIRTUAL TABLE reader_article_search USING fts5(text, tokenize='unicode61 remove_diacritics 2', prefix='2 3');
CREATE TRIGGER reader_article_insert AFTER INSERT ON reader_articles BEGIN
    INSERT INTO reader_article_search(rowid, text) SELECT seq, NEW.text FROM captures WHERE id = NEW.capture_id;
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;
CREATE TRIGGER reader_article_update AFTER UPDATE ON reader_articles BEGIN
    DELETE FROM reader_article_search WHERE rowid = (SELECT seq FROM captures WHERE id = OLD.capture_id);
    INSERT INTO reader_article_search(rowid, text) SELECT seq, NEW.text FROM captures WHERE id = NEW.capture_id;
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = NEW.capture_id;
END;
CREATE TRIGGER reader_article_delete AFTER DELETE ON reader_articles BEGIN
    DELETE FROM reader_article_search WHERE rowid = (SELECT seq FROM captures WHERE id = OLD.capture_id);
    UPDATE replica_changes SET revision = revision + 1 WHERE capture_id = OLD.capture_id;
END;
CREATE TRIGGER reader_article_capture_delete BEFORE DELETE ON captures BEGIN
    DELETE FROM reader_article_search WHERE rowid = OLD.seq;
END;
CREATE TRIGGER reader_article_url_change AFTER UPDATE OF url, kind ON captures
WHEN OLD.url IS NOT NEW.url OR OLD.kind IS NOT NEW.kind BEGIN
    DELETE FROM reader_articles WHERE capture_id = NEW.id;
END;
PRAGMA user_version = 10;
