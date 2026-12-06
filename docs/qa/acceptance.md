# Build 144 acceptance sample

These 52 checks sample four behaviors in each of the 13 areas in the [coverage ledger](../coverage.md). They provide a repeatable checkpoint percentage while the full feature inventory remains open. A check passes only after the observable behavior has been exercised in both apps. Passing one check gives no credit for the other three checks in its area. All checks have equal weight. The sample percentage is not an estimate of total engineering effort, screen similarity, or complete product parity.

The historical one-Mac sample uses 47 checks. It excludes four physical iCloud comparisons and the trial and license check from the original 52. The earlier one-Mac series used 48 checks, including that final screen. The table preserves earlier results for voice capture, AI enrichment, and other workflows outside the current core milestone. The [working log](../../working.md#current-parity-checkpoints) tracks the current milestone separately. Scrollable's shared-folder sync has separate local replica evidence. Local-library opening and folder validation remain in scope.

| Area | Check 1 | Check 2 | Check 3 | Check 4 |
| --- | --- | --- | --- | --- |
| First launch | PASS — open an 820 × 580 welcome window | Open — Preview 304 verified shortcut, dismissal and Next. Build 144 menu opened the trial page and the tutorial interaction remains unverified. | PASS — skip AI setup without credentials | Outside current scope — trial and license screen |
| Library navigation | PASS — same five main sidebar destinations, in order | PASS — 220-point sidebar in a 1280 × 800 window | PASS — select Inbox and see its first capture in a reader beside the list | PASS — navigate back and forward using both keyboard shortcuts |
| Capture | PASS — the main picker offers Note, Quote, Link, Media and Record | PASS — save a note and increment Library and Inbox counts | PASS — save a link with redirected source and offline content | PASS — save three ordered photos from the same public X post as one named stack |
| Menu bar and voice | PASS — invoke global capture with ⌘⇧C from TextEdit | PASS — select, review, save and verify a synthetic screen region | Save a recording after microphone approval | Recover after microphone denial |
| Organization | PASS — file one capture into two spaces in the native interface | PASS — Later offers the same four weekday presets and custom date | PASS — a deleted capture appears in Trash and leaves Inbox | PASS — restore the same capture in both apps and confirm memberships |
| Library presentation | PASS — Masonry is the initial library layout | PASS — Display offers Grid, Masonry, Justified and List | PASS — Display exposes tile size, names, file type and gap | PASS — compare filled image grids at two window sizes |
| Retrieval | PASS — exact text search returns the known synthetic note | PASS — the CLI can filter a synthetic note by tag and space | PASS — compare ordering for a partial word with three known results | Compared — a fresh index reproduced five of six results for the exact fixed corpus. `bike` still has one extra hit. The separate complete-note corpus matched all eleven result counts. |
| Readers | PASS — show the saved note body in the library or reader | PASS — recover the same selection in a long PDF after reopening | PASS — retain a Unicode text highlight after editing its source | PASS — seek in a movie and compare playback after reopening |
| AI | Configure all five providers in their native settings | PASS — submit reviewed source to a live provider | PASS — accept title, tag and Space suggestions independently | PASS — recover from a real provider failure without losing saved data |
| Agents | PASS — read-only discovery includes find, get and read | PASS — get returns the full known note body | PASS — read opens an original-style capture URI in its selected vault | PASS — match all write permission and revocation paths |
| Transfer and backup | PASS — create a local backup from the app or its vault service | PASS — compare a reference CSV import with a round-trip export | PASS — restore a backup containing several media types | Import an older reference library without modifying it |
| Physical iCloud sync | Outside current run — first delivery between Macs | Outside current run — reconcile offline changes between Macs | Outside current run — recover an interrupted attachment transfer between Macs | Outside current run — switch Apple Accounts across Macs |
| Platform and distribution | PASS — both app executables contain arm64 and x86_64 slices | PASS — share a PDF from Apple Preview and verify the managed original | Invoke a working WidgetKit widget | Compared — both discovered current versions. Scrollable verified the native download and extraction. A usable restart remains open. |

## Evidence

- [Live screen-region save and pixel readback](capture-region.md)

- [Apple Preview host Share and PDF hash verification](share-host.md)

- [Global capture from TextEdit and picker dismissal](capture-comparison.md)

- [Build 144 redirected link and offline reader](web-reader-redirect.md) and [downloaded Preview 7 reader](redirect-release7.md)
- [Paired grouped public X capture](reference-social.md) and [local multi-file capture](posts.md)
- [Unicode note highlight recovery](text-highlight.md)
- [PDF highlight recovery](pdf-native.md)
- [Local provider comparison](local-provider.md)
- [Mixed-media backup and restore](mixed-backup.md)
- [Native screens, capture, reminders and recovery](native.md)
- [Six-image reference CSV round trip](csv-roundtrip.md)
- [Onboarding observations](../onboarding.md)
- [Agent protocol and differential tests](../agent-qa.md)
- [Reference write operations](agent-writes.md) and [live access matrix](reference-live-scopes.md)
- [Reference movie reopen behavior](movie-resume.md) and [semantic corpus](semantic-corpus.md)
- [CLI comparisons against synthetic vaults](cli.md)
- [Title and body search ranking](search-ranking.md)
- [Live update discovery and native download](updates.md#preview-29-to-preview-30-native-download-and-launch)
- [Vault-wide selection, filtering and stacks](library-organization.md)
- [Source, release and artifact verification](../../working.md)

Full-area closure additionally requires resolving the remaining in-scope comparisons in the coverage ledger. This sample omits some provider and device workflows covered there.
