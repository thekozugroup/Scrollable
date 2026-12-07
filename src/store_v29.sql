CREATE TABLE capture_deletions (
    id TEXT PRIMARY KEY
) WITHOUT ROWID;

CREATE TABLE deleted_capture_files (
    name TEXT PRIMARY KEY
) WITHOUT ROWID;

CREATE TRIGGER capture_deletion_invalidates_replica AFTER INSERT ON capture_deletions
BEGIN
    DELETE FROM replica_inventory;
END;

CREATE TRIGGER capture_id_is_not_retired BEFORE INSERT ON captures
WHEN EXISTS (SELECT 1 FROM capture_deletions WHERE id = NEW.id)
BEGIN
    SELECT RAISE(ABORT, 'capture ID was permanently deleted');
END;

PRAGMA user_version = 29;
