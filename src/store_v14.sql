-- Earlier vaults created this table on the first stack operation.
CREATE TABLE IF NOT EXISTS library_stack_members (
    capture_id TEXT PRIMARY KEY REFERENCES captures(id) ON DELETE CASCADE,
    stack TEXT NOT NULL
) WITHOUT ROWID;
CREATE TABLE library_stacks (
    id TEXT PRIMARY KEY,
    name TEXT
) WITHOUT ROWID;
INSERT INTO library_stacks(id) SELECT DISTINCT stack FROM library_stack_members;
ALTER TABLE library_stack_members ADD COLUMN position INTEGER NOT NULL DEFAULT 0;
-- Earlier stacks stored no insertion order. Give them a repeatable order by capture ID.
WITH ranked AS MATERIALIZED (
    SELECT capture_id, row_number() OVER (PARTITION BY stack ORDER BY capture_id) AS n
    FROM library_stack_members
)
UPDATE library_stack_members SET position = (SELECT n FROM ranked WHERE ranked.capture_id = library_stack_members.capture_id);
DROP INDEX IF EXISTS library_stack_members_stack;
CREATE UNIQUE INDEX library_stack_positions ON library_stack_members(stack, position);
PRAGMA user_version = 14;
