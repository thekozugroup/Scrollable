# Per-capture user note

Schema 17 adds nullable `user_note` to captures. It is independent of body, reader text, highlights and comments. Older vaults migrate with null; existing body text and comments are never reinterpreted. Save/update and version-checked `receipt_update` accept a string or null; whitespace-only strings clear the note. Get and agent Markdown expose it separately.

CSV exports use the public `user_note` column and keep body in the existing note file. Import treats those as distinct fields; a missing column preserves the current note during duplicate update. Database backups preserve the column. New replica records include a nonempty note and preserve explicit clearing between upgraded peers. Older peers use strict replica parsing and can reject records with this new field; upgrade all peers before synchronizing captures with user notes. A null field is omitted from wire records for legacy hash compatibility.

`tests/user_note.rs` checks a version conflict, separation from the body and an existing comment, agent Get and Markdown, CSV export/import, backup restore, two local replicas and note clearing. Stack migration coverage checks the version 17 upgrade. No native UI or real cloud account was used.

The build 144 native backup and public Get response each place the receipt note in a top-level `userNote` string. The directory importer maps that field into `user_note`, and explicit CLI Get returns `userNote` separately from original `content.note`. A synthetic import verifies the original Markdown body, comment, description and dedicated note survive independently. [Build 144 export mapping](reference-receipt.md)

Keyword and optional semantic search include the dedicated note. The schema 17 migration rebuilds the existing capture FTS index with its extra field. The fixture checks separate body and note hits and index removal after the note is cleared and replicated. Build 144 rejected text search in Trash. The active-vault follow-up verified lexical matching on the dedicated note through CLI and MCP. [Active rationale search](search-ranking.md#active-rationale-search-in-preview-292)
