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

## Build 144 experiment availability

A separate read-only mount of the supplied build 144 disk image was opened on 3 December 2026. The prior synthetic-only reference Library showed 0 active items. Settings → Experiments showed the Text + images model as “440M parameters · 388 MB,” with a Download button and “Your library Not read yet Download the model first.” The “Use in library search” switch was off and disabled. No download, experiment change or corpus mutation was made: the UI did not expose a task-local model location, so preserving existing model state precluded the download in this check.

The earlier disabled-state table remains the only measured build 144 corpus result. Enabled semantic ranks cannot be compared to Preview 7 from this run. The task-started reference app was quit and the task-owned read-only mount detached; no model or experiment setting was changed.

## Enabled-run continuation

The user authorized the official model download provided the new model could be identified and removed afterward. Before download, the app container scan found no embedding or Gemma model paths; available local storage was approximately 1.2 TiB. The task-owned read-only disk image was mounted again, but the app launched through macOS app translocation and the computer-use accessibility interface timed out twice. No model download, corpus write or setting change was performed, and enabled ranks remain unmeasured.

The task-started app process was stopped. Detaching the task-owned disk image was blocked by macOS `syspolicyd`; the read-only mount remains at the task scratch mountpoint and must be ejected normally once that process releases it. No cloud model location was used or changed.

A further normal-launch retry verified the supplied bundle with `codesign --verify --deep --strict`, copied it using `ditto` into task-local scratch, and verified the copy's signature. The copy retained a quarantine attribute. CUA launched the absolute copy path, but macOS translocated it and both the initial request and subsequent absolute-path accessibility request timed out. No model or setting was changed. The task-owned app was stopped, its Launch Services registration was removed, and its 248,704 KiB allocated copy was deleted. Normal disk-image detach remained blocked by `syspolicyd`. The extra requested Sort and Display labels were not observable in this attempt.

On a later cleanup check, no Resurf process was listed. Both normal `hdiutil detach` and `diskutil eject` failed; Disk Utility identified `/usr/libexec/syspolicyd` as the dissenter. The task-owned read-only image therefore remains mounted at `/private/tmp/ai-development/scrollable-1796330919976023000-66881-0/pass8/meaning-original/mount` as `/dev/disk7s1`, backed by the supplied Downloads disk image. Retry normal eject after the system releases it; no forced unmount or system process termination was attempted. The reported 248,732 KiB under the scratch mount includes the mounted image contents and is not a measured retained copy or reclaimable space.
