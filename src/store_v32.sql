CREATE TABLE assistant_exchanges (
    sequence INTEGER PRIMARY KEY AUTOINCREMENT,
    id TEXT NOT NULL UNIQUE,
    question TEXT NOT NULL,
    payload TEXT NOT NULL
);
PRAGMA user_version = 32;
