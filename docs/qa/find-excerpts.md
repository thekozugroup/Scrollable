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

### Scarlet and violet in Preview 95

An independent 21-swatch fixture used RGB PNGs with one solid fill each. Build 144 CLI Submit imported all 21 files with empty palettes. The reference input used the same RGB values as one stored color swatch per image in a disposable backup copy, followed by the public index rebuild. Scrollable used its normal image-derived palette. Every query applied the same fixture tag.

Build 144 returned the same ordered color matches for `scarlet`, `red`, and `red scarlet`. It did the same for `violet`, `purple`, and `purple violet`. Quoted `"scarlet"` matched the capture title. Preview 95 uses the existing Red and Purple anchors for the two aliases. Quoted terms still search text. The separate explicit hex filter keeps its existing distance calculation.

CLI and MCP agreed internally for all 48 queries in each app. Scrollable matched the reference's ordered titles for 34/48 CLI and 34/48 MCP cases after the change, up from 33/48 on each surface in Preview 94. Eleven results differed in membership and three differed only in order. Rust Anything 5.1.1 replayed six projected CLI cases. The reference passed 6/6, Preview 94 passed 2/6, and Preview 95 passed 4/6. The projections check only ordered titles and match fields.

The fill colors were Signal Red `#E62939`, Scarlet `#EB4B28`, Coral `#EB6A62`, Deep Red `#9C162F`, Brick `#9D4A42`, Sienna `#9F5738`, Umber `#68463B`, Sand `#BE9E77`, Lavender `#B497D9`, Lilac `#D0A7DC`, Plum `#753E78`, Violet `#7130D5`, Powder Blue `#A0C1DB`, Light Sky `#87CEEB`, Blue Gray `#74929D`, Lake `#217BC8`, Navy `#142B67`, Rain `#BAD9E5`, Mint `#86D3B5`, Gray `#9A9A9A` and Ivory `#FBF4DD`.

The 48 queries included those 21 hex values and `red`, `orange`, `pink`, `rose`, `brown`, `maroon`, `beige`, `blue`, `navy`, `sky`, `cyan`, `violet`, `purple`, `indigo`, `gray`, `grey`, `white`, `cream`, `silver`, `green`, `teal`, `yellow`, `black`, `red scarlet`, `"red"`, `"powder-blue"`, and `red purple`.

The remaining ordered differences were `red`, `orange`, `brown`, `maroon`, `navy`, `sky`, `cyan`, `indigo`, `cream`, `teal`, `red scarlet`, `#9C162F`, `#74929D`, and `#BAD9E5`. The result covers prepared solid swatches. Palette derivation in Build 144 and named-color ranking for natural images need separate comparisons.

### Literal text and separators

A separate 15-note fixture varied the same terms across spaces, periods, hyphens, plus signs, underscores and slashes. Build 144 treated unquoted commas and semicolons as term separators. It treated the other punctuation as literal within the term. Quoted `"swatch core"` matched only the note containing that exact contiguous text. Unquoted `swatch core` matched all seven notes, including the one containing `swatchcore`. Composed and decomposed accents differed in the lexical results. These observations define a follow-up corpus for replacing the current token-prefix behavior.

## Literal matching in Preview 77

Twenty synthetic notes covered substrings inside words, punctuation between words, straight and curly quotation marks, accents in composed and decomposed forms, mixed case, terms split across title and body, a long excerpt, and one- or two-character queries. The same 51 queries ran through CLI Find and all three MCP detail levels. The comparison checked ordered titles, rank, match mode, reported field, excerpt, and interpreted terms.

| Surface | Ordered results, Preview 76 / 77 | Rank, mode, field, excerpt, Preview 76 / 77 | Interpreted terms, Preview 76 / 77 |
| --- | ---: | ---: | ---: |
| CLI Find | 20/51 · 51/51 | 14/51 · 51/51 | 40/51 · 51/51 |
| MCP Find | 60/153 · 153/153 | 42/153 · 153/153 | 120/153 · 153/153 |

Schema 26 rebuilds the SQLite indexes for captures and saved reader text. Ordinary terms use a trigram index. One- and two-character terms scan saved fields. Filter and relevance ordering share the same rules. The migration retained a real Preview 76 synthetic vault's note, cached reader text, and highlight, all of which became searchable by internal substrings. Rebuilding the index preserved those matches. The corpus does not cover all Unicode scripts, every indexed field, or semantic alternatives. [SQLite trigram tokenizer](https://sqlite.org/fts5.html#the_trigram_tokenizer)

## Line endings in Preview 163

Ten synthetic note bodies used LF, CRLF, bare CR, or mixed line endings. Explicit titles kept the test match in the body. The comparison checked the exact excerpt and `Content` field through CLI Find, CLI Search, and MCP Find. All three surfaces improved from one to six matching cases. The matching cases cover plain CRLF, mixed paragraph separators, inline emphasis and links, bare CR, an LF list followed by a paragraph, and an LF code fence.

Build 144 kept CRLF list prefixes, extra blank lines, and the hard-break backslash in the remaining cases. A CRLF code fence also produced extra blank lines around the code in Build 144. Scrollable renders Markdown through the Rust parser and preserves the source endings in the rendered excerpt. The regression checks cover mixed endings inside a fence as well as the three public search routes. This change has no storage migration.

## Extended line-ending replay in Preview 169

The installed Build 144 helper searched disposable vaults containing synthetic notes with LF, CRLF, bare CR and mixed endings. The comparison checked the exact excerpt and the reported `Content` field. Each of CLI Find, CLI Search, and MCP Find produced the following results.

| Fixture | Cases | Preview 168 | Preview 169 |
| --- | ---: | ---: | ---: |
| Eleven basic Markdown structures at three line endings | 33 | 11 | 28 |
| Mixed endings, inline syntax, indentation and fenced code | 33 | 6 | 17 |
| Whitespace-only lines, fences and quoted nested lists | 12 | 2 | 5 |
| Total per surface | 78 | 19 | 50 |

The shared Rust renderer retains CR list and heading markers, nested item breaks, escaped hard breaks, and extra CR paragraph gaps in the measured cases. Uniform CRLF fences without a language label retain the observed extra line breaks. The regression fixture verifies that the original saved Markdown survives byte for byte. Preview 169 preserved every match from Preview 168 in these fixtures. Mixed fences, quoted lists, indented blocks and some inline syntax still differ. Rust Anything 5.1.1 independently replayed the 33 basic CLI Find projections. Build 144 matched 33, Preview 168 matched 11, and Preview 169 matched 28.

## Quote markers in Preview 202

Separate disposable Build 144 and Scrollable vaults held 27 synthetic notes covering nine Markdown structures with LF, CRLF and bare CR. Scrollable matched Build 144 on exact excerpt and `Content` field in 21 of 27 cases on each of CLI Find, CLI Search and MCP Find, up from 11 in Preview 201. All 11 previous matches held. The ten added matches cover consecutive, styled, lazy-continuation, nested and indented quote lines after CRLF and bare CR. LF quote markers still disappear. A separate check verifies that the marker on the first line of a note disappears in all three endings. The tests also read back the original Markdown byte for byte.

Quoted lists, marker-only CR quote lines and a bare-CR fence account for the six remaining differences in this fixture.

## Quoted lists in Preview 243

CLI Find, CLI Search and MCP Find now preserve separate lines for nested items inside Markdown quotes. The body retains its original bytes. Excerpts with LF omit quote and list markers. The measured CRLF and bare-CR excerpts preserve both markers and flatten the nested indentation. All three surfaces matched the retained Build 144 fixture in 24 of 27 cases, up from 21 in Preview 242, with every previous match preserved. Two marker-only quote cases and one bare-CR fence remain open. The live Build 144 note seeding attempt stalled, so the comparison used the retained reference responses.

## CR quote separators and fences in Preview 244

The shared excerpt renderer preserves standalone Markdown quote separators between paragraphs after CRLF or bare CR. It also recognizes unlabelled code fences in notes that use bare CR throughout. The renderer preserves line endings and leaves the stored Markdown byte for byte. Each of CLI Find, CLI Search and MCP Find matched 27/27 exact field and excerpt pairs measured in Build 144, up from 24/27 in Preview 243. This comparison uses the retained fixture. Mixed-ending Markdown outside that fixture remains open.
