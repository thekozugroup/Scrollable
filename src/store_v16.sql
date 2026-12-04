-- Copy before installing triggers so the migration preserves capture and replica history.
CREATE TABLE spaces_v16 (
    sync_id TEXT PRIMARY KEY NOT NULL DEFAULT (lower(hex(randomblob(16)))),
    name TEXT NOT NULL,
    area TEXT REFERENCES areas(name) ON UPDATE CASCADE ON DELETE SET NULL,
    color TEXT,
    icon TEXT
) WITHOUT ROWID;
INSERT INTO spaces_v16(sync_id, name, area, color, icon)
SELECT s.sync_id, COALESCE(p.value,s.name), s.area,s.color,s.icon
FROM spaces s LEFT JOIN space_replica_properties p ON p.id=s.sync_id AND p.field='name';

CREATE TABLE capture_spaces_v16 (
    capture INTEGER NOT NULL REFERENCES captures(seq) ON DELETE CASCADE,
    space TEXT NOT NULL REFERENCES spaces_v16(sync_id) ON DELETE CASCADE,
    position INTEGER NOT NULL,
    PRIMARY KEY(capture, position),
    UNIQUE(space, capture)
) WITHOUT ROWID;
INSERT INTO capture_spaces_v16
SELECT m.capture,s.sync_id,m.position FROM capture_spaces m
LEFT JOIN spaces s ON s.name=m.space;

DROP TABLE capture_spaces;
DROP TABLE spaces;
ALTER TABLE spaces_v16 RENAME TO spaces;
ALTER TABLE capture_spaces_v16 RENAME TO capture_spaces;
CREATE INDEX spaces_labels ON spaces(name COLLATE NOCASE);
CREATE INDEX spaces_area ON spaces(area);
CREATE TRIGGER validate_spaces_name_insert BEFORE INSERT ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0) OR (length(CAST(NEW.area AS BLOB)) > 16384 OR instr(NEW.area, char(0)) > 0))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;
CREATE TRIGGER validate_spaces_name_update BEFORE UPDATE OF name, area ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND ((OLD.name IS NOT NEW.name AND (length(CAST(NEW.name AS BLOB)) > 16384 OR instr(NEW.name, char(0)) > 0)) OR (OLD.area IS NOT NEW.area AND (length(CAST(NEW.area AS BLOB)) > 16384 OR instr(NEW.area, char(0)) > 0)))
BEGIN
    SELECT RAISE(ABORT, 'Space and Area names must be at most 16384 UTF-8 bytes and contain no NUL');
END;
CREATE TRIGGER space_replica_delete AFTER DELETE ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
BEGIN
    INSERT INTO space_replica_properties(id, field, clock, value)
        VALUES (OLD.sync_id, 'deleted', 1, '1')
        ON CONFLICT(id, field) DO NOTHING;
END;
CREATE TRIGGER replica_space_update AFTER UPDATE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE sync_id = OLD.space)
BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER replica_space_delete AFTER DELETE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE sync_id = OLD.space)
BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;
CREATE TRIGGER capture_history_space_delete AFTER DELETE ON capture_spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton = 1) = 0
    AND EXISTS (SELECT 1 FROM spaces WHERE sync_id = OLD.space)
BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = (SELECT id FROM captures WHERE seq = OLD.capture);
END;
CREATE TRIGGER replica_space_insert AFTER INSERT ON capture_spaces BEGIN
    UPDATE replica_changes SET revision = revision + 1
        WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER capture_history_space_insert AFTER INSERT ON capture_spaces BEGIN
    UPDATE capture_history SET updated_at = max(updated_at + 1, CAST(unixepoch('subsec') * 1000 AS INTEGER))
    WHERE capture_id = (SELECT id FROM captures WHERE seq = NEW.capture);
END;
CREATE TRIGGER space_replica_insert AFTER INSERT ON spaces BEGIN
 INSERT INTO space_replica_properties(id,field,clock,value)
 SELECT NEW.sync_id,p.field,1,p.value FROM (
 SELECT 'name' field,NEW.name value UNION ALL SELECT 'color',NEW.color UNION ALL SELECT 'icon',NEW.icon UNION ALL SELECT 'area',NEW.area
 UNION ALL SELECT 'area_id',(SELECT id FROM area_replica_lifetimes WHERE name=NEW.area AND deleted=0 ORDER BY id LIMIT 1)) p
 WHERE (SELECT applying FROM space_replica_control WHERE singleton=1)=0;
END;
CREATE TRIGGER space_replica_update AFTER UPDATE OF name,color,icon,area ON spaces
WHEN (SELECT applying FROM space_replica_control WHERE singleton=1)=0 BEGIN
 INSERT INTO space_replica_properties(id,field,clock,value)
 SELECT NEW.sync_id,'name',1,NEW.name WHERE OLD.name IS NOT NEW.name
 UNION ALL SELECT NEW.sync_id,'color',1,NEW.color WHERE OLD.color IS NOT NEW.color
 UNION ALL SELECT NEW.sync_id,'icon',1,NEW.icon WHERE OLD.icon IS NOT NEW.icon
 UNION ALL SELECT NEW.sync_id,'area',1,NEW.area WHERE OLD.area IS NOT NEW.area
 UNION ALL SELECT NEW.sync_id,'area_id',1,(SELECT id FROM area_replica_lifetimes WHERE name=NEW.area AND deleted=0 ORDER BY id LIMIT 1) WHERE OLD.area IS NOT NEW.area
 ON CONFLICT(id,field) DO UPDATE SET clock=clock+1,value=excluded.value;
END;
PRAGMA user_version=16;
