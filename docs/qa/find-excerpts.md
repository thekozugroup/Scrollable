# MCP Find lexical excerpts

The Build 144 helper ran through stdio with an explicit disposable vault. Scrollable used an independent vault seeded with the same 15 synthetic notes, titles, descriptions, tags, URLs, and source apps. The projector compared every result's rank, match mode, match field, and excerpt in brief, summary, and context. Test queries included repeated and quoted terms, prefixes, mixed case, punctuation, accented words, empty queries, missing terms, fields that shared a match, and a late match within a long note. The compared result fields exclude IDs, app-specific fields, and the full response envelope.

| Projection | Preview 72 | Preview 73 |
| --- | ---: | ---: |
| Rank, match mode, match field, and excerpt | 15/84 | 84/84 |
| Reported terms | 78/84 | 84/84 |
| Total matches | 84/84 | 84/84 |
| Alternatives object | 84/84 | 84/84 |

Tags and URLs can identify a field when terms span more than one field. Descriptions and saved notes contribute content. Source app matches can appear as metadata. Search excerpts can include the description, readable Markdown, and bounded text before and after a late match. Brief browsing without a query shows a compact description or body excerpt. Scrollable uses a Rust Markdown parser for excerpts.

The reference returned an empty alternatives object in every tested case. These tests did not exercise enabled semantic alternatives, every field discriminator, or native source provenance. Scrollable reports its own supported search field list.

## Saved comments in Preview 74

In separate disposable vaults, Build 144 and both Scrollable previews started with a synthetic note and no comments. The comment-only query returned zero results in all three. After adding two comments, the comparison ran eight queries in CLI Find with and without context and in MCP Find at all three detail levels. It compared rank, match mode, match field, and excerpt. Queries covered the comment alone, a prefix, combinations with title or body, two comments on the same capture, a title-only query, and a missing term.

| Surface | Preview 73 matches | Preview 74 matches |
| --- | ---: | ---: |
| CLI Find | 2/16 | 16/16 |
| MCP Find | 3/24 | 24/24 |

Build 144 labeled a comment match Content. Queried excerpts preserved the comment's Markdown and separated saved comments with a blank line. An unqueried MCP brief excerpt still contained the note body alone. Scrollable matches these behaviors and backfills searchable comments during the schema 24 migration. Rust tests cover comment edits and deletes, migration, and index repair. Highlight-only matches, internal substrings, and the full search field list need separate comparisons.
