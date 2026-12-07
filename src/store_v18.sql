CREATE TABLE smart_views (
    id TEXT PRIMARY KEY NOT NULL DEFAULT (
        lower(hex(randomblob(4)) || '-' || hex(randomblob(2)) || '-4' ||
              substr(hex(randomblob(2)), 2) || '-' ||
              substr('89ab', (random() & 3) + 1, 1) ||
              substr(hex(randomblob(2)), 2) || '-' || hex(randomblob(6)))
    ),
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    filters TEXT NOT NULL CHECK (json_valid(filters) AND json_type(filters) = 'object')
);
PRAGMA user_version = 18;
