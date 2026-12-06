# Search ranking QA

On 3 December 2026, the supplied Resurf helper was run with `find --words-only --vault` explicitly selecting the synthetic `rank-ref/vault`. Scrollable `find` was run against the corresponding synthetic `rank-sc` vault. Both `celad` and `celadon` returned this order:

1. Celadon ceramic (title match)
2. Surface finish (newer body match)
3. Glaze study (older body match)

Scrollable now ranks captures matching all query terms in the FTS title field ahead of other matches. Within each group it sorts by creation time descending, then insertion sequence descending. Search still uses the existing FTS prefix matching and author-name matching; this is not a claim of full Resurf relevance parity. Explicit newest, oldest, title, and shuffle orders remain available. A `relevance` sort without a query behaves like newest.

The store uses the same order for list pages and `list_ids`, so native select-all follows the displayed search. Native search defaults to Relevance; choosing Newest First or another sort is explicit. CLI `find`, compatibility `capture search`, and MCP searches use relevance when no sort is supplied. Cursor and offset pagination keep this ordering; concurrent library edits can still shift offsets.

Regression tests cover title and body matches, both query prefixes, explicit sorts, pagination, select-all IDs, CLI, and MCP. The comparison uses synthetic data and an explicit reference vault; no proprietary assets are in this repository.

## Search by capture description and source app

On the same Mac, Build 144 found a synthetic note by words unique to its description and source app. A query combining terms from the note body and description also found the capture. Preview 55 missed the description-only query. The updated Rust index matched Build 144 on five controlled queries, including a metadata prefix, a source app, terms across fields, a body term and an absent term.

The candidate opened a disposable vault written by packaged Preview 55 and backfilled the two metadata fields during the schema 21 to 22 migration. The Rust regression checks replacement and clearing of indexed metadata. Preview 55 refused to open an upgraded vault. The exact semantic rank, response snippets and the other reference search fields remain separate checks.

Rust Anything 5.1.1 recorded those five public reference calls and replayed them against each helper. Build 144 passed its self-replay and the candidate passed 5/5 on ordered titles. Native Library ID lookup and MCP Find also returned the migrated note. The separately downloaded Preview 56 helper repeated the source-app query successfully. [Rust Anything release](https://github.com/erkamyaman/rust-anything/releases/tag/v5.1.1)

## Space names in CLI and MCP Find

Build 144 and a local Rust build read four synthetic notes with distinct title, tag, ordinary Space name, and body matches. The fixture ran in two opposite save orders. Both apps returned the same ordered titles, match modes, and field labels for exact words, prefixes, interior substrings, mixed-field terms, a quoted Space name, a Space-scoped query, and an absent term. Each surface matched 14 of 14 projections.

For an unquoted single term, Scrollable places tag matches and ordinary Space name matches after the title group. The observed mixed-field queries followed newest-first order when no title contained every term. A Space name match reports Words and Space. The quoted Space name in this fixture reported Metadata. The shared Find snapshot uses the same Space-name predicate for counts, paging, refinements, alternatives, and distinguishing word hits from meaning-only hits. The focused regression also exercises a candidate present in both the Space-name and meaning results.

The comparison leaves exact ordering within a title group, other multi-field combinations, complete response parity, and the native Quick Search overlay open.

## Active rationale search in Preview 292

Build 144 created two synthetic notes through its public helper in copies of the empty backup. One note included `Rationaletoken body control.` as its original Markdown. The other had original Markdown `Bodytoken alpha.`, description `Summarytoken`, and a separate backup-format `userNote` reading `Rationaletoken amber arrangement. I dislike crowded cobalt gradients.` Reference Get verified that the last field stayed distinct from the original body. Neither app opened the active user library.

The comparison set three creation orders within a single second, with the rationale capture older, newer, or tied. Build 144 and Scrollable both labeled the rationale hit **Content** and built the snippet from the rationale, description, then body. Both returned the rationale for the quoted `"amber"` query. Their ordinary query handling returned no hits for unquoted `amber` in this fixture. The synthetic control included exact, prefix, interior, quoted, two-term, and absent queries.

Preview 291 reversed the two same-second results in three cases when the rationale capture was older. The grouped CLI and MCP Find now use original imported milliseconds within the existing relevance groups. The native Library sort keeps its existing behavior. The updated helper matched Build 144 on 39/39 ordered projections on both CLI and MCP, including results, rank, match mode, field, and snippet. `capture search` matched 21/21 projections on the same fixtures. A CLI cursor test checks both pages at the subsecond boundary. A cursor issued before the change may need restarting if the order changed. This test uses lexical search. The separate semantic ranking discrepancy remains open.
