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

## Saved highlights in Preview 75

A disposable copy of a synthetic Build 144 note backup isolated quotation text from the note body. Without the highlight, a search for its quotation returned zero. With the saved quotation present, the same query returned one match labeled Content. Build 144 also found text attached to the highlight. Its queried excerpt appended all annotation notes in saved order, then all highlight quotations in saved order. The fixture included a bare quote, a quote with a note, and two ordinary comments.

The CLI ran ten queries with and without context. MCP ran the same queries at all three detail levels. The comparison covered rank, match mode, match field, and excerpt. It included full words, a prefix, a combined comment and detached quote, a missing term, and title and body queries.

| Surface | Preview 74 matches | Preview 75 matches |
| --- | ---: | ---: |
| CLI Find | 2/20 | 20/20 |
| MCP Find | 3/30 | 30/30 |

A vault written by the released Preview 74 helper upgraded from schema 24 and returned its previously unindexed highlight text and quotation. Deleting the highlight cleared its match while preserving the title match. The fixed sample is unchanged. Build 144 also found an internal substring in a highlight quotation. Scrollable still uses word-prefix matching, and the comparison did not establish parity for full annotation detail objects.

### Follow-up on internal substrings

In a separate synthetic vault, Build 144 found an internal substring of a title and a different capture body. It also matched across a period and preserved accents in lexical matching. After adding six solid-color PNGs, unquoted `yellow` returned two yellow-toned images labeled Color. Quoted `"yellow"` returned four notes containing that word in their title or body, including within a larger word. The exact hash-prefixed hex query returned one image, while the same hex digits without the hash returned zero. Named colors `red`, `blue`, `navy`, `gray`, and `grey` also returned color matches. Adding `fixture-3` to `yellow` narrowed the result to the one image with that filename. Rebuilding the reference index preserved the earlier lexical observations. The complete named-color vocabulary, color distance thresholds, and handling of multiple color terms need further comparison.

## Color queries in Preview 76

Build 144 treated confirmed names and hash-prefixed three- and six-digit hex values as color constraints. Quotes kept color terms literal. An unquoted color could be combined with a filename term or another color. Results with a color constraint reported words, Color, and no snippet.

The calibration fixture used 19 synthetic solid-color PNGs and one note containing color words. CLI Find ran 48 queries. MCP Find ran the same queries in brief, summary, and context. The comparison checked ordered titles, ranks, match mode, field, and excerpt.

| Surface | Preview 75 matches | Preview 76 matches |
| --- | ---: | ---: |
| CLI Find | 7/48 | 47/48 |
| MCP Find | 21/144 | 141/144 |

An independent second fixture used 19 other swatches. Preview 76 matched the ordered captures for 29/42 named and hex queries, up from 0/42. Differences included some reds, browns, pale blues, and violets. Scrollable uses its own sRGB anchors and Oklab hue, chroma, and distance thresholds. The native color control and explicit MCP color field keep their existing hex behavior. Punctuation matching still differs for `yellow.swatch`, and native Library keyboard routing for named text queries remains open. [Oklab specification](https://www.w3.org/TR/css-color-4/#ok-lab)

### Literal text and separators

A separate 15-note fixture varied the same terms across spaces, periods, hyphens, plus signs, underscores and slashes. Build 144 treated unquoted commas and semicolons as term separators. It treated the other punctuation as literal within the term. Quoted `"swatch core"` matched only the note containing that exact contiguous text. Unquoted `swatch core` matched all seven notes, including the one containing `swatchcore`. Composed and decomposed accents differed in the lexical results. These observations define a follow-up corpus for replacing the current token-prefix behavior.
