# Native meaning search

Use **Search by Meaning…** from Scrollable’s menu. The window searches active captures, including saved article text, PDF text, and image OCR where present. It can filter by liked or disliked captures and pass the ordered results to the existing **Send to Agent** sheet. That sheet can create an MCP handoff for the same vault. CLI and MCP Find add meaning matches when the current vault opts in. Words Only keeps lexical results.

Long PDFs contribute windows from across the saved text, including the end. The ranker separates short pages at the blank lines written by the extractor. For long documents, windows are sampled within the stored text limit. A phrase can fall between windows. On large libraries, the sentence shortlist considers both individual PDF passages and their combined similarity.

Preview 111 also samples saved reader articles beyond their 3,840-character opening. It considers each article window as a passage and keeps the original opening text. The sampler returns up to 24 windows of 480 characters within the first 2 MiB. Longer articles can have gaps between windows. Sentence shortlisting considers individual article windows alongside their combined score. Changing a capture's source URL excludes the cached article from ranking unless the saved reader copy matches the new URL.

Apple’s NaturalLanguage framework supplies local word and sentence embeddings. Short recognized words use word similarity against capture terms. Longer queries use sentence similarity against the title, tags and Spaces, up to eight opening passages per text field, and additional PDF passages. The source body, personal note, and saved article each have a separate opening passage budget. Both kinds of search use cosine similarity and the native window returns up to 24 captures. Sentence vectors are cached by vault, model revision, and content. If the embedding is unavailable, the window states that it is showing keyword results and applies the same preference filter.

In **Settings → Experiments**, **Similarity threshold** adjusts which results qualify in native meaning search. A higher value makes search more selective. The 0.75 default preserves the previous cutoff, and the control ranges from 0.50 to 0.95. Library keeps its exact word matches when the setting changes. CLI and MCP retain the default ranker settings. [Paired threshold QA](semantic-corpus.md#preview-70-similarity-threshold)

The publisher describes concept search without exact terms, word search over extracted content, and best-match ordering. The independent build-144 CLI test reported semantic search as `not_ready`, even after a public index rebuild. Its result sequences establish a lexical baseline. Enabled reference ranking remains unmeasured. [Publisher search description](https://resurf.so/) · [Publisher sort guide](https://resurf.so/guides/sort) · [Independent corpus QA](semantic-corpus.md)

## Measurements

On this Apple silicon Mac, macOS 27.2 (26B123), English sentence embeddings were available at revision 1 with 512 dimensions, and English word embeddings had 300 dimensions. Probed French, German, Spanish, Japanese, and Simplified Chinese returned no word or sentence model. No model download was requested. The language recognizer classified “bicycle,” “bike,” and “woodland” as Dutch and “sea” as Spanish. The native search falls back to the installed English embedding for short ambiguous queries only when the local English vocabulary covers their words.

The in-process harness imported the six unchanged notes from [the shared corpus](../../tests/fixtures/semantic-corpus.json) into a disposable Scrollable vault and used the same query order as the independent reference test. It exercised the actor called by the native window and a forced missing-model path.

| Query | Scrollable keyword fallback | Scrollable native meaning |
| --- | --- | --- |
| ocean | Harbor crossing | Harbor crossing |
| bicycle | Careful repair | Careful repair |
| sea | None | Harbor crossing |
| bike | None | Careful repair, Railway commute |
| woodland | None | Forest paths |
| volcano | None | None |

A multiword bicycle paraphrase ranked Careful repair first across two search actor instances. The harness also verified preference updates, preference filtering during fallback, and an MCP handoff that resolved the returned capture ID. No UI interaction or external client launch was performed.

## Reproduce

With the current macOS sources and a built local Scrollable helper, compile the Swift fixture with all `mac/*.swift` sources except `ScrollableApp.swift`. Place the fixture executable inside a disposable bundle’s `Contents/MacOS` and symlink the built helper at `Contents/Helpers/scrollable`. Run the executable with `tests/fixtures/semantic-corpus.json` and a fresh disposable directory as its two arguments. The runner source is [semantic_native_fixtures.swift](../../tests/semantic_native_fixtures.swift).


## MCP meaning search

In **Settings → MCP → Advanced**, turn on **Allow CLI and MCP search by meaning** for the current vault. The setting defaults off and is read on every MCP request. Once enabled, the connected client can discover and call `scrollable_find_meaning`. Existing servers need no new launch flag. Clients that cache tool discovery may need to refresh their tool list.

The tool takes a required `query` and optional `preference`, `scope`, `limit`, and `offset`. Preferences are `neutral`, `like`, and `dislike`; scopes are `all` (active captures), `inbox`, `later`, `archive`, `trash`, and `favorites`. It returns up to 50 summaries per call and exposes the first 200 ranks. Follow the returned capture URI or call `scrollable_get` for full text and attachments. Read `data.mode` to distinguish `semantic` from `keyword`, and use `page.nextOffset` to continue. `page.truncated` indicates that positive matches extend past the rank cap. Semantic ties sort by capture ID for a fixed vault. Offsets are recomputed on each query, so intervening edits can change subsequent pages.

Rust applies vault filters before ranking and streams bounded text fields from a single read snapshot to one bundled helper per search. The helper shares the native window’s Apple embedding ranker. Rust owns the vault, MCP messages, and result hydration. The helper uses no network and starts no storage subprocess. Sentence embeddings are cached across searches by vault path, model revision, capture ID, and input fingerprint. For more than 512 matching captures, when the query has usable word vectors, native and MCP sentence search score all filtered captures with word centroids and rerank up to 256 candidates with sentence embeddings. MCP reports this as `page.shortlisted: true`. Totals describe the reranked shortlist, which can miss results that a full sentence scan would rank. Short word searches score the whole filtered corpus and memoize at most 8,192 term scores per request. There is no persistent nearest-neighbor index.

An opted-in standalone Rust binary or a native build without a usable helper/model returns labeled lexical results. With the setting off, the tool is hidden and direct calls return `scope_denied`. The dedicated integration test runs standalone checks with `cargo test --locked --test mcp_meaning`; the native leg also needs `SCROLLABLE_TEST_MEANING_HELPER` pointing to a built `scrollable-meaning` helper. Set `SCROLLABLE_TEST_REQUIRE_SEMANTIC=1` to require semantic mode in the native test.


## 12,000-capture MCP benchmark

Apple silicon Mac, macOS 27.2 (26B123), optimized Rust CLI and Swift helper, real Apple English embeddings. The synthetic vault contained 11,999 small notes with unique text and one liked bicycle note inserted last. Each implementation used one persistent `scrollable mcp --vault …` process for all requests, one native helper per semantic request, and its own empty feature cache at start. The first pass warms the shared document cache as it runs, so its third query is not an independent cold-cache trial. Latencies are single observations, measured at the JSON-RPC boundary.

| Request | Previous first / repeat | Shortlisted first / repeat | Top result after tuning |
| --- | ---: | ---: | --- |
| `bike` | 0.277 / 0.282 s | 0.141 / 0.134 s | Favored chain repair |
| `a bicycle with a broken chain` | 87.000 / 7.371 s | 2.636 / 0.905 s | Favored chain repair |
| `a quiet courtyard filled with daylight` | 7.094 / 7.464 s | 0.915 / 0.928 s | Synthetic Building 596 |
| `bike`, preference like | 0.021 s | 0.038 s | Favored chain repair |

The courtyard top result changed within the synthetic building category. Exact semantic rank parity with the full scan is not implied. The lexical tool took approximately 1–3 ms for the same three queries and returned no matches. The explicit lexical lookup for `bicycle` with preference like found the known target in about 1 ms.

Peak RSS sampled every 50 ms was 7.6 MiB Rust and 162.5 MiB Swift before tuning, and 7.8 MiB Rust and 47.4 MiB Swift after tuning. Fast lexical and some filtered calls completed between samples. RSS is per process; these are observed peaks, not allocation or physical-footprint measurements. Concurrent vault edits can change subsequent requests. This benchmark does not measure recall or tail latency on real libraries.
