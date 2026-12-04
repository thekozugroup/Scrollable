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

The disposable vault and its generated reference index were removed after measurement.

## Build 144 experiment availability

On December 3, 2026 the supplied reference opened from a read-only mount and showed 0 active items in its synthetic Library. Settings → Experiments offered the Text + images model, listed at 440M parameters and 388 MB. Its status required a model download before the library could be read. The switch for Use in library search was off and disabled.

Two later attempts used normal macOS launch, first from the read-only image and then from a signature-verified local copy. macOS translocated the application. Accessibility requests timed out before the download controls could be reached again. The model, library and experiment settings stayed at their initial values. The local copy and its Launch Services registration were removed.

An additional native launch and an explicit-vault CLI preflight also timed out. All task-started reference app and helper processes from these attempts exited. macOS system policy held the read-only image during ordinary eject attempts. The earlier table remains the measured lexical and disabled-state baseline. The enabled semantic comparison is open.
