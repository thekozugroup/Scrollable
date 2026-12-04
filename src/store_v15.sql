CREATE TABLE area_replica_inventory(folder TEXT PRIMARY KEY, fingerprint TEXT NOT NULL, revision INTEGER NOT NULL) WITHOUT ROWID;
CREATE TABLE area_replica_lifetimes (id TEXT PRIMARY KEY, name TEXT NOT NULL, deleted INTEGER NOT NULL DEFAULT 0) WITHOUT ROWID;
INSERT INTO area_replica_lifetimes(id,name) SELECT legacy_space_id(name),name FROM areas;
INSERT OR IGNORE INTO area_replica_lifetimes(id,name) SELECT legacy_space_id(area),area FROM spaces WHERE area IS NOT NULL;
INSERT INTO space_replica_properties(id,field,clock,value)
SELECT id,'area_id',clock,CASE WHEN value IS NULL THEN NULL ELSE legacy_space_id(value) END
FROM space_replica_properties WHERE field='area';
CREATE TRIGGER area_replica_insert AFTER INSERT ON areas
WHEN (SELECT applying FROM space_replica_control WHERE singleton=1)=0 BEGIN
 INSERT INTO area_replica_lifetimes(id,name) VALUES(lower(hex(randomblob(16))),NEW.name);
 UPDATE space_replica_control SET revision=revision+1 WHERE singleton=1;
END;
CREATE TRIGGER area_replica_delete BEFORE DELETE ON areas
WHEN (SELECT applying FROM space_replica_control WHERE singleton=1)=0 BEGIN
 UPDATE area_replica_lifetimes SET deleted=1 WHERE name=OLD.name AND deleted=0;
 UPDATE space_replica_control SET revision=revision+1 WHERE singleton=1;
END;
DROP TRIGGER space_replica_insert;
CREATE TRIGGER space_replica_insert AFTER INSERT ON spaces BEGIN
 UPDATE spaces SET sync_id=lower(hex(randomblob(16))) WHERE name=NEW.name AND sync_id IS NULL;
 INSERT INTO space_replica_properties(id,field,clock,value)
 SELECT s.sync_id,p.field,1,p.value FROM spaces s, (
 SELECT 'name' field,NEW.name value UNION ALL SELECT 'color',NEW.color UNION ALL SELECT 'icon',NEW.icon UNION ALL SELECT 'area',NEW.area
 UNION ALL SELECT 'area_id',(SELECT id FROM area_replica_lifetimes WHERE name=NEW.area AND deleted=0 ORDER BY id LIMIT 1)) p
 WHERE s.name=NEW.name AND (SELECT applying FROM space_replica_control WHERE singleton=1)=0;
END;
DROP TRIGGER space_replica_update;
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
PRAGMA user_version=15;
