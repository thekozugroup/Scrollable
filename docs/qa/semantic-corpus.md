# Semantic search corpus QA

On 3 December 2026, the supplied Resurf build 144 helper was run against an explicit disposable copy of the synthetic pass6 vault. Six notes were created through its public `note` command; the fixture already contained one unrelated synthetic QA note. Their stable titles, bodies, query labels, and intended relationships are in [semantic-corpus.json](../../tests/fixtures/semantic-corpus.json). `related_title` expresses the test author's intended relationship, not a reference relevance judgment.

For each query, `find QUERY --json` and `find QUERY --words-only --json` were run before and after the public `index rebuild`. The rebuild reported seven indexed captures. No app UI, private code, provider call, or real library was used.

| Query | Category | Default results | Words-only results |
| --- | --- | --- | --- |
| `ocean` | Direct | Harbor crossing | Harbor crossing |
| `bicycle` | Direct | Careful repair | Careful repair |
| `sea` | Related to ocean | None | None |
| `bike` | Related to bicycle | None | None |
| `woodland` | Related to forest | None | None |
| `volcano` | Unrelated control | None | None |

Results were identical before and after rebuilding. Every default query reported `interpretation.meaning.status: not_ready` and `found: 0`; its message directed the user to enable search by meaning in the app's Similar tab or Settings → Experiments. Every words-only query reported `status: words_only` and `found: 0`. The public CLI index rebuild did not enable semantic search. The `found` field concerns meaning results, so zero does not mean the direct lexical results were absent.

This establishes the disabled-state and lexical baseline only. It does **not** establish expected semantic matches, ranking, thresholds, confidence, false positives, or behavior after model/index setup. The fixture relationships are candidate queries for a future measured run, not required semantic assertions. A meaningful enabled-state comparison requires app-side setup and indexing on the disposable copy; the parent owns GUI work. No claim is made that indexing definitely succeeds on this machine or that app-side setup is the only possible supported route.

A parent notification was attempted as soon as `not_ready` appeared, but the chat messaging tool cannot send to the native ancestor. The task-owned vault and its generated reference automation index were removed after the measurements. Other active reference processes were not touched.
