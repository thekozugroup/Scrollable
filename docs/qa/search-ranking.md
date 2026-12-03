# Search ranking QA

On 3 December 2026, the supplied Resurf helper was run with `find --words-only --vault` explicitly selecting the synthetic `rank-ref/vault`. Scrollable `find` was run against the corresponding synthetic `rank-sc` vault. Both `celad` and `celadon` returned this order:

1. Celadon ceramic (title match)
2. Surface finish (newer body match)
3. Glaze study (older body match)

Scrollable now ranks captures matching all query terms in the FTS title field ahead of other matches. Within each group it sorts by creation time descending, then insertion sequence descending. Search still uses the existing FTS prefix matching and author-name matching; this is not a claim of full Resurf relevance parity. Explicit newest, oldest, title, and shuffle orders remain available. A `relevance` sort without a query behaves like newest.

The store uses the same order for list pages and `list_ids`, so native select-all follows the displayed search. Native search defaults to Relevance; choosing Newest First or another sort is explicit. CLI `find`, compatibility `capture search`, and MCP searches use relevance when no sort is supplied. Cursor and offset pagination keep this ordering; concurrent library edits can still shift offsets.

Regression tests cover title and body matches, both query prefixes, explicit sorts, pagination, select-all IDs, CLI, and MCP. The comparison uses synthetic data and an explicit reference vault; no proprietary assets are in this repository.
