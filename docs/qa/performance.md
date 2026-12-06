# Paired performance checkpoints

## Preview 315 single-result lexical Find

On the same Apple silicon Mac, both packaged helpers queried disposable copies of the retained synthetic fixture and returned the same one capture ID for `Synthetic`. Each path ran five warm-ups and 30 alternating measured requests per helper. CLI timing includes a fresh process and JSON parsing. MCP timing uses persistent stdio sessions and includes request serialization and reply parsing. CLI used words-only mode. MCP used words-only for Build 144 and the default lexical mode for Scrollable.

| Path | Build 144 median | Build 144 p95 | Preview 315 median | Preview 315 p95 |
| --- | ---: | ---: | ---: | ---: |
| CLI Find | 16.61 ms | 18.59 ms | 7.07 ms | 7.95 ms |
| Persistent MCP Find | 3.21 ms | 3.74 ms | 0.47 ms | 0.61 ms |

This measures a warm, single-result lexical workload. Large mixed-media libraries, visual ranking and native rendering need separate paired measurements.

## CLI baseline on December 4, 2026

Development Mac with Apple silicon and macOS 27.2. Resurf 2.16.0 build 144 and Scrollable Preview 58 each used a disposable local vault containing one identical synthetic note and one identical text attachment. Each row ran 5 warm-ups and 30 measured fresh CLI processes per helper. The harness alternated which helper ran first and timed subprocess launch, output capture and Python JSON parsing. Each operation returned the expected item count during warm-up. Times are milliseconds. The 95th percentile uses the 29th ordered sample out of 30.

| Workflow | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| Word search, two matching captures | 17.79 | 19.38 | 6.27 | 7.01 |
| Get one note with content | 14.56 | 16.40 | 5.96 | 6.69 |
| List a page of two captures | 12.69 | 13.89 | 5.95 | 6.81 |

These measurements include process startup and the products’ different result envelopes. They cover a warm-filesystem, two-item CLI workload. Large-vault timings and native interaction latency need separate paired fixtures.

## Persistent MCP baseline on December 4, 2026

Same Mac, builds, vaults, inputs and warm-up/sample counts as above. Each helper stayed running over stdio. Timings span JSON-RPC request serialization, tool execution and parsing of the two-hit response. Resurf used `words_only: true`. Scrollable used its standard lexical Find tool.

| Workflow | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| MCP Find, two matching captures | 3.38 | 3.77 | 0.30 | 0.38 |

One initialization measured 50.82 ms for the reference and 5.00 ms for Scrollable. Startup needs repeated samples before a stable comparison.

## 1,500-note baseline on December 4, 2026

Both helpers received the same 1,500 synthetic notes through their public submit commands. The Build 144 seed vault also contained two unrelated notes. Its rebuilt index covered 1,502 captures. The fixed search term appeared in 30 generated notes. Both helpers reported 30 total lexical hits. Build 144 returned 24 on the first page when asked for 30, so the timing used a page of 20 to compare equal response counts. The list row returned 50 from each helper. The warm-up and sample counts match the smaller benchmark.

| Workflow | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| CLI word search, 20 returned | 67.93 ms | 71.42 ms | 7.44 ms | 8.06 ms |
| CLI list, 50 returned | 63.47 ms | 66.03 ms | 13.59 ms | 14.31 ms |
| Persistent MCP Find, 20 returned | 59.44 ms | 67.99 ms | 1.01 ms | 1.19 ms |

The figures cover steady-state lexical queries and end-to-end response handling. Native input and rendering latency, semantic search and mixed-media workloads remain separate comparisons.

## MCP detail levels with eight notes

Build 144, Preview 60 and the Preview 61 release helper searched disposable vaults containing eight matching synthetic notes. Each request asked for five results, and all three helpers returned five. Persistent stdio sessions completed five warm-ups and 30 measured requests per mode in alternating order. Elapsed time includes sending the JSON-RPC request and parsing its reply. Wire size includes both MCP representations of the result.

| MCP Find mode | Build 144 median | Preview 60 median | Preview 61 median | Preview 60 reply | Preview 61 reply |
| --- | ---: | ---: | ---: | ---: | ---: |
| Brief | 5.94 ms | 0.40 ms | 0.39 ms | 10,752 bytes | 7,192 bytes |
| Summary | 9.12 ms | 0.41 ms | 0.95 ms | 10,756 bytes | 9,846 bytes |
| Context | 13.13 ms | 0.47 ms | 1.10 ms | 10,936 bytes | 16,164 bytes |

Preview 61's context includes saved content and annotation detail. Preview 60's modes all returned the same raw capture body and only added annotations for context. These are measurements for the eight-note fixture.

## First-page refinements with 1,000 notes

Build 144 and the Preview 62 release helper each received 1,000 identical synthetic notes through their public CLI. Thirty measured requests followed five warm-ups in persistent MCP sessions. The requests alternated the first helper and timed the full stdio exchange and JSON parse. Both returned ten captures per request and counted tags across every match.

| Lexical query | Build 144 median | Build 144 p95 | Scrollable median | Scrollable p95 |
| --- | ---: | ---: | ---: | ---: |
| 50 matching notes | 43.55 ms | 50.16 ms | 0.87 ms | 1.06 ms |
| 1,000 matching notes | 86.22 ms | 88.86 ms | 2.37 ms | 2.48 ms |

## Validating a cursor over 6,000 matches

Preview 63 and the Preview 64 release helper queried the same local vault of 6,000 synthetic notes. Persistent MCP requests returned twenty results each. The first page included refinements. Continuation reused each version's cursor. Five warm-ups preceded 30 timed requests per version and page. Timings include the JSON-RPC exchange and parsing.

| MCP Find page | Preview 63 median | Preview 64 median | Preview 63 p95 | Preview 64 p95 |
| --- | ---: | ---: | ---: | ---: |
| First | 12.61 ms | 15.39 ms | 12.89 ms | 16.47 ms |
| Continuation | 11.23 ms | 13.19 ms | 11.65 ms | 13.39 ms |

## PDF Find context in Preview 65

The same disposable nine-capture vault included one PDF with 200,000 bytes of extracted Unicode text. Each persistent connection returned one PDF per request. Five warm-ups preceded 30 timed requests. Times include the JSON-RPC exchange and parsing.

| Helper | Median | p95 |
| --- | ---: | ---: |
| Build 144 | 6.42 ms | 6.71 ms |
| Preview 64 | 3.85 ms | 4.27 ms |
| Preview 65 | 1.82 ms | 2.23 ms |

Build 144 and Preview 65 both returned a 33,334-byte excerpt and a separate resource URI. Preview 64 returned the imported 200,000-byte search body, so its request had a larger response. [Find context QA](mcp-attachment-metadata.md#find-context-in-preview-65)

## Find source provenance in Preview 66

A disposable vault contained notes submitted by the public Build 144 helper. The persistent MCP Find used one known lexical query, returned one summary, and measured the complete JSON-RPC exchange. Five warm-ups preceded 30 timed requests. Preview 66 and Build 144 returned the preserved source provenance. Preview 65 returned the older, smaller source object.

| Helper | Median | p95 |
| --- | ---: | ---: |
| Build 144 | 4.77 ms | 5.28 ms |
| Preview 65 | 0.70 ms | 0.86 ms |
| Preview 66 | 0.70 ms | 0.79 ms |

This run measures one result from a small vault. It does not establish native interaction or large-library rendering performance.

## Imported attachment reads in Preview 67

The paired resource benchmark opened the same 2,782-byte PNG over three persistent MCP connections. Each series used five warm-ups and 30 timed requests. Its second run followed the packaged smoke tests.

| Helper | Median | p95 |
| --- | ---: | ---: |
| Build 144 saved Resurf URI | 0.353 ms | 0.437 ms |
| Preview 66 native Scrollable URI | 0.105 ms | 0.218 ms |
| Preview 67 saved Resurf URI | 0.416 ms | 0.604 ms |

The saved-link route looks up the import receipt and verifies SHA-256. The native index-based link uses the existing managed-file read. A concurrent packaging run measured 0.710 ms in Build 144 and 0.770 ms in Preview 67. [Resource comparison](reference-handoff.md#imported-attachment-links-in-preview-67)

## Agent Markdown with offline reader text in Preview 68

Three persistent MCP helpers each opened the same imported link. Five warm-ups preceded 30 timed requests. Scrollable omitted the fixture's absolute paths and matched the reference's reader Markdown and metadata sections in the projection.

| Helper | Median | p95 | Markdown bytes |
| --- | ---: | ---: | ---: |
| Build 144 | 1.34 ms | 1.60 ms | 22,603 |
| Preview 67 | 0.06 ms | 0.10 ms | 273 |
| Preview 68 | 0.44 ms | 0.55 ms | 21,461 |

The earlier build omitted the saved reader sections on this trashed link. The measurement covers one capture and includes the JSON-RPC exchange. [Capture comparison](agent-handoffs.md#capture-and-selection-media-context-in-preview-68)

## Warm reopen of a saved image Smart Space

Build 144 and Scrollable Preview 72 reopened the saved **Like this** Smart Space in a three-image library on the same Mac. One end-to-end observation for each app ran from the automated sidebar click through receipt of its accessibility snapshot. Build 144 took 500 ms and Preview 72 took 651 ms. Both snapshots contained the same two results in the same order. These timings include input and accessibility overhead. A repeated native latency benchmark and isolated ranking times remain open. [Fixture and results](similar-inspector.md#image-ranks-and-saved-like-this-filters)

## Find excerpts in Preview 73

One lexical query returned one note from each disposable 15-note vault. Each product used a persistent stdio MCP process. The test alternated the starting product, ran five warm-ups and 30 measurements per mode, and timed JSON-RPC serialization through response parsing. A release-mode universal app build was running concurrently. Times are milliseconds. The p95 is the 29th ordered sample.

| Request | Build 144 median / p95 | Preview 72 median / p95 | Preview 73 median / p95 |
| --- | ---: | ---: | ---: |
| Brief | 3.903 / 4.200 | 0.376 / 0.477 | 0.395 / 0.475 |
| Summary | 4.614 / 4.946 | 0.832 / 0.963 | 0.824 / 0.917 |
| Context | 5.400 / 5.911 | 0.882 / 0.951 | 0.846 / 0.974 |

The candidate timing uses the optimized arm64 helper from the release build. Larger pages, long-document throughput, and cold-start latency are separate measurements. [Projection evidence](find-excerpts.md)

## Saved comment Find in Preview 74

Each packaged helper used a separate, equivalent one-note vault and a persistent stdio MCP process. The note had two comments. Ten warm-ups preceded 51 measured context requests for each query and build. The test timed request serialization through response parsing. Each cell reports median / 95th percentile in milliseconds.

| Query | Build 144 | Preview 73 | Preview 74 |
| --- | ---: | ---: | ---: |
| Body term, one result in all builds | 4.463 / 4.878 | 0.588 / 0.750 | 0.624 / 0.748 |
| Comment term, one result in Build 144 and Preview 74 | 4.482 / 4.802 | 0.114 / 0.129 (zero results) | 0.600 / 0.686 |

The body query measures the effect of returning comment text in an ordinary Find excerpt. These values describe warm one-result queries. [Projection evidence](find-excerpts.md#saved-comments-in-preview-74)

## Saved highlight Find in Preview 75

Each helper used its own copy of a one-note vault with two ordinary comments and two highlights. The test kept the MCP process open and timed serialization through response parsing for 51 context requests per term, after ten warm-ups. Values report median / 95th percentile in milliseconds.

| Query | Build 144 | Preview 74 | Preview 75 |
| --- | ---: | ---: | ---: |
| Ordinary comment term, one result | 4.920 / 5.234 | 0.657 / 0.819 | 0.635 / 0.773 |
| Highlight quote term | 5.023 / 5.428 | 0.121 / 0.138 (zero results) | 0.634 / 0.720 |

These are warm one-capture workloads. [Projection evidence](find-excerpts.md#saved-highlights-in-preview-75)

## Color Find in Preview 76

Each packaged helper used a disposable vault with 19 solid-color PNGs and one text note. An open stdio MCP process handled 51 timed context requests after ten warm-ups per query. Timings include serialization and response parsing. Values report median / 95th percentile in milliseconds.

| Query | Build 144 | Preview 75 | Preview 76 |
| --- | ---: | ---: | ---: |
| Hex plus filename, one result in Build 144 and Preview 76 | 5.241 / 5.523 | 0.127 / 0.138 (zero results) | 0.660 / 0.774 |
| Named color plus filename, three results in Build 144 and Preview 76 | 8.848 / 9.169 | 0.618 / 0.728 (one result) | 0.795 / 0.881 |
| Quoted text, one result | 5.142 / 5.528 | 0.620 / 0.671 | 0.627 / 0.681 |

The comparison measures warm searches. It leaves cold image decoding and large-library performance open. [Projection evidence](find-excerpts.md#color-queries-in-preview-76)

## Literal Find on 1,500 synthetic notes

All three helpers received the same 1,500 generated notes. The Build 144 vault retained 20 short qualification notes and each Scrollable vault had one bootstrap note. After an index rebuild, a persistent stdio process ran five warm-ups and 30 timed MCP brief queries per term. The optimized native Scrollable helper and Build 144 both ran on the same Mac. A universal build ran during the measurements. Values are median / 95th percentile in milliseconds.

| Query | Build 144 | Preview 76 | Preview 77 |
| --- | ---: | ---: | ---: |
| Full term, 20 results returned | 63.184 / 73.014 | 0.946 / 1.065 | 0.990 / 1.165 |
| Internal substring, 20 results returned in Build 144 and Preview 77 | 61.384 / 79.125 | 0.353 / 0.444 (zero results) | 0.913 / 1.022 |
| Quoted phrase, 20 results returned | 118.169 / 135.164 | 3.793 / 4.042 | 4.938 / 5.114 |
| Two-character term, zero matches in generated notes | 54.350 / 56.736 (two qualification notes) | 0.315 / 0.378 | 2.300 / 2.392 |

The index rebuild took 0.565 s in Build 144, 0.010 s in Preview 76, and 0.014 s in Preview 77. On the identical Scrollable fixtures, SQLite attributed 442,368 bytes to lexical indexes in Preview 76 and 901,120 bytes in Preview 77. The short-term scan cost is visible even with zero generated matches. [Projection evidence](find-excerpts.md#literal-matching-in-preview-77)

## Native Yellow search action

The accessibility harness entered `yel`, waited for the Yellow action, clicked it, and waited for the applied chip. Six iterations ran in Build 144 and six in Preview 78, each with an empty Library. Median elapsed time was 342 ms in Build 144 and 509 ms in Preview 78. The timing includes accessibility traversal, automation, and the candidate's scheduled refresh. In a separate Preview 78 run with three PNGs and a text note, waiting for the sole yellow card took 707 ms median. [Native search evidence](smart-spaces.md#named-color-actions)

## Submitted Library text search in Preview 79

For six trials, the accessibility harness timed Return to the applied chip in the empty Build 144 Library at a median of 278 ms. In Preview 79, six trials from Return through the applied chip and two filtered cards took a median of 504 ms. These runs used different Library sizes and completion conditions. They include automation and accessibility polling. [Native search evidence](smart-spaces.md#submitted-library-text-search)

## CLI Markdown Get in Preview 80

Two synthetic Build 144 notes were imported into a disposable Scrollable vault. The same ordered two-note `capture get --format md --include content` command took a median of 12.69 ms in Build 144 and 5.67 ms with the GitHub-downloaded Preview 80 helper on Apple silicon. Nine alternating trials per helper followed one warm-up per helper. Timing includes process launch, vault access, and Markdown output. [Paired CLI evidence](cli.md#markdown-capture-reads)

## CLI Markdown List and Find in Preview 81

The GitHub-downloaded helper read the same three synthetic notes and returned the same ordered result IDs as Build 144. Markdown List took 13.15 ms in Build 144 and 5.95 ms in Preview 81. Markdown `find ink --words-only` took 15.64 ms and 6.30 ms. Each timing is the median of nine alternating trials after one warm-up per helper. It includes process launch and output. A separate 12,000-note native-vault test of JSON List at limit 20 measured 12.06 ms in Preview 80 and 11.92 ms in Preview 81. [Paired CLI evidence](cli.md#markdown-list-and-find)

## Ranked Find alternatives in Preview 82

In a 12,000-note synthetic Scrollable vault, a JSON Find with a matching type filter took 25.41 ms in Preview 81 and 25.29 ms in the optimized Preview 82 helper. An excluding filter took 6.42 ms in Preview 81 and 32.85 ms in Preview 82. The latter request also counts the matches before filters and renders three ranked samples. Both tests use the median of nine alternating trials and include process launch. [Paired behavior](cli.md#ranked-find-alternatives)
