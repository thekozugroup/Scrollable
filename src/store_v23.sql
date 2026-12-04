CREATE TABLE vault_identity (
    singleton INTEGER PRIMARY KEY CHECK(singleton=1),
    id TEXT NOT NULL UNIQUE,
    name TEXT NOT NULL
);
