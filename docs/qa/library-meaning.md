# Integrated Library meaning search QA

Library word search is the default. **Settings → Experiments → Use in library search** enables local ranking. The Library requests a ranked-ID list once per search generation. Page requests, counts and Select All reuse that list with the same SQL filters. Best Match puts lexical hits first in their existing order and appends semantic-only hits in ranked order. Alternate sort options apply to the combined result. An unavailable ranker falls back to words. Direct CLI and MCP search settings are independent.

## Reproduce the native cancellation check

Run `scripts/test-preview-mac.sh --library-meaning-only /absolute/path/to/built/scrollable`, or omit the flag to include it in the full runner. The runner creates a disposable bundle and vault. It uses the real Rust helper and a synthetic ranker that waits for cancellation on the first query. The fixture checks a semantic-only hit on the second query, verifies the first worker PID exits within two seconds, and turns off meaning to check word-only results. No GUI or Apple embedding setup is needed for this fixture.

## Packaged-layout measurement

The arm64 Mac ran an optimized Rust helper and the optimized native Apple embedding helper side by side under a disposable app's `Contents/Helpers`. The Swift fixture build redirected its feature cache to scratch. The vault contained 12,000 synthetic notes with six repeating topics and distinct titles and bodies. A fresh subprocess ran each RPC. The query was `travel across the sea`, with no additional filters. All 200 returned ranked IDs were semantic-only.

| Operation | Wall time |
| --- | ---: |
| Cold rank and first 60-item Library page, empty feature cache | 2.48 s |
| Warm rank and first page, median of three runs | 0.91 s |
| Page two plus Select All, reusing ranked IDs | 17 ms |
| Ranking child gone after terminating its RPC parent | 4.6 ms in the final run |

Warm still scans the eligible text and reranks a bounded shortlist. Page and Select All reuse IDs, with no helper invocation or corpus rescan for ranking. The cancellation timing was one observed run, not a timeout guarantee. This is a synthetic local measurement without UI debounce, rendering, or a model download.

## Recovered build 144 input

The exact six recovered Markdown bodies were checked against their recorded SHA-256 values. The synthetic destination kept the missing title fields empty. The main Library request returned no hits for `ocean`, `sea`, and `volcano`; **Careful repair** for `bicycle`; **Careful repair**, then **Railway commute** for `bike`; and **Forest paths** for `woodland`. Labels identify the first lines of the note bodies. Only `bicycle` had a word match. This matches Preview 14's recovered-input helper run. The extra two `bike` results remain the difference from the existing build 144 observation. The fixture and reference results are in commit `9b8cff4` on `main` (`tests/fixtures/semantic-corpus-build144-native.json` and `docs/qa/semantic-corpus.md`).
