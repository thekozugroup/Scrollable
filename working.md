# Scrollable working log

Build Scrollable in independent Swift and Rust. Compare screen design and workflow behavior against Resurf 2.16.0 (144) with the Scrollable logo. Prioritize capture, organization, search, visual style similarity, and agent access through the CLI and MCP. Record likes and dislikes as explicit user preferences. Trial, signup, billing, subscription, license activation and paid-account screens are outside visual scope. Notch extensions, Dynamic Island-style behavior, and notch-specific gesture comparisons are outside the release scope. The optional Copy Hint placement shipped in Preview 83.

The release milestone covers the core inspiration workflow. Save and organize images, links, files and notes. Each capture has one general note and an explicit preference. The same capture can belong to several project Spaces and carries its note and preference into each Space. Per-placement notes are deferred. Search source content and general notes by meaning. Rank similar images with a preference filter. Copy the stable Space ID into a connected agent and query that project through MCP. The native handoff composer and browser extensions are outside the current scope. Continue the visual comparisons for the retained screens.

## Current parity checkpoints

The fixed acceptance sample counts paired Build 144 behavior checks. The historical 47-check one-Mac sample excludes four physical iCloud checks and the trial and license screen. It still includes workflows deferred from the current core milestone. The earlier 48-check and 52-check counts remain available for comparison. The CLI row tracks the 31 help leaves in the reference inventory. The native sample covers first launch, navigation, capture, organization, presentation, and readers, including former voice checks. These counts measure tested behaviors. Full screen coverage, CLI response details, and MCP schema equivalence remain open. [Acceptance sample](docs/qa/acceptance.md) · [CLI inventory](docs/reference-cli-inventory.md) · [Paired performance measurements](docs/qa/performance.md)

| Area | Last verified | Next verification |
| --- | --- | --- |
| Core inspiration workflow | Preview 328, 5/5 · 100% | Keep the 50-image, shared-note and stable Space ID replay in release verification. Compare repeated native imports and drops with Build 144 |
| Historical one-Mac sample | 39/47 · 83% | Retained for comparison with earlier previews |
| Earlier one-Mac sample | 39/48 · 81% | Retained for comparison with earlier previews |
| Historical full sample | 39/52 · 75% | Retained for comparison with earlier previews |
| App interface and native workflows | Historical paired sample, 24/27 · 89% | Compare filtered Similar, dark Quick Search cards, and remaining Library states |
| MCP | 4/4 · 100%. Actual Codex resolved a copied Space ID on Preview 313 | Replay project queries in Claude Desktop and Antigravity and check remaining response differences |
| CLI command availability | 31/31 · 100% | Resolve remaining response and ranking differences |
| Retrieval | 3/4 · 75% paired. Preview 314 also passed 72 Space-scoped image rank comparisons between CLI and MCP | Resolve the meaning-search mismatch and repeat the paired native style comparison |
| Optional AI enrichment | Preview 310, 3/4 · 75% | Historical comparison. AI enrichment was removed from the Preview 311 app |
| Transfer and backup | 3/4 · 75% | Compare a genuine Resurf 1.x vault |
| Distribution | 2/4 · 50% | Live WidgetKit and signed updater restart |
| Physical iCloud sync | Outside current run | Shared-folder replication has local test coverage. Physical iCloud delivery remains unverified |

Prioritize feature implementation and paired acceptance checks until the bulk of the core Build 144 work is complete. Use short, targeted regression checks during implementation. Measure image retrieval relevance during development so model choices can follow the results. Run the broader performance comparison against Build 144 after the remaining major workflows are in place. [Performance evidence](docs/qa/performance.md)

### Retrieval follow-up

- [ ] Evaluate spherical e-means as a separate experiment after the Build 144 parity work. Normalize the existing visual embeddings and keep the encoder fixed for the first comparison. Learn multiple style prototypes from explicit likes and dislikes separately. Use them to rerank similar captures and select representative examples for MCP. Use direct cosine similarity when preference feedback is sparse. [Faiss spherical e-means](https://github.com/facebookresearch/faiss/blob/main/contrib/e_means/README.md#spherical-e-means)
- Include the current Apple Vision feature-print distance as a baseline. Clustering groups the vectors produced by the encoder. Test whether the groups capture visual style across subjects before using them for ranking or examples. [E-Means paper](https://arxiv.org/abs/2611.09501)
- Compare direct cosine similarity, one average per preference, and multiple prototypes on held-out examples. Include pairs that share a style across different subjects and pairs that share a subject across different styles. Measure nDCG@10, coverage of distinct liked styles, disliked examples in the top 10, warm p95 latency, and rebuild time on Apple silicon. Set thresholds against the baselines before running the comparison. Ship clustering if the results improve style ranking within the agreed latency budget. If the encoder primarily groups by subject, evaluate a style-focused encoder separately.

## December 3, 2026

- Created the public Scrollable repository and assigned separate reference-analysis, storage, UI, and MCP work. Reference analysis supplies behavior specifications only. The app repository contains original source and synthetic test data.
- The first acceptance test follows a capture from the native app into a space, records a preference, retrieves it through MCP, and checks its state after restart.
- The reference matrix will distinguish observed behavior in build 144 from current publisher documentation. A passing component test does not establish screen parity.
- Open checks include first launch, capture, inbox, library, spaces, search, readers, settings, agent access, and recovery from trash. Final parity is unverified.

## Sources

- [Resurf product and screen references](https://resurf.so/)
- [Resurf guides](https://resurf.so/guides)
- [Agent setup](https://resurf.so/guides/connect-agents)

- Published the initial scope in `30af371` and the reference matrix in `f44397a`. Bundle metadata confirms 2.16.0 (144); its CLI identifies itself as 2.0.0. First launch displays a separate 820 × 580 pt welcome window.
- Updated and verified the signed Craft Anything installation from 0.6.0 to 0.6.1. A new stdio MCP process returned 0.6.1 during initialization.
- Added a Rust vault, SQLite full-text index, managed attachments, capture preferences, RPC, and a read-only-by-default stdio MCP interface. Initial tests cover persistence, permission scopes, file rollback, paging, and concurrent updates. Native end-to-end verification is pending.

- Recorded build 144's first-run flow, inspected the empty library and Display popover, set the disposable reference library to local-only, and exported its empty backup. The original's default view was Masonry, with Grid, Justified, and List alternatives and a 220-point sidebar.
- Integrated native onboarding, media readers, screenshot OCR, menu-bar capture, agent permission controls, and a Chromium capture draft. First packaged-app QA found a trap when SwiftUI proposed an infinite width to masonry layout. Added a finite-width fallback and continued runtime testing.

- Commit `ac9a2f8` published the native app, local vault backup, annotations, settings, readers, and capture extension. The repaired app passed the [native capture-to-MCP test](docs/qa/native.md). A 12,000-capture fixture passed indexed full-text retrieval, preference filtering, count, and a deep page read.

- Captured the same empty Starred state in both apps. Scrollable uses the same 220-point sidebar and navigation order; the screenshot review also found differences in titlebar, default geometry, typography and controls.
- Verified the supplied backup can seed an isolated vendor vault. The build-144 MCP server exposes three read tools. Inspected its read/write discovery and compared actual agent behavior in [agent QA](docs/agent-qa.md).

- Added and exercised the five-action capture picker and main-pane editor after observing them in build 144. The second synthetic capture used Quote; the reader displayed its saved body. Marked it Dislike and verified the original Like survived an app restart. The packaged app's Settings → MCP → Test connection completed successfully.
- The first screen comparison identified the extra native title row and blue sidebar selection. Revised Scrollable's toolbar, selection color, and window sizing; retained the initial comparison as a record of the defect.

- Commit `96a7829` added reference-driven capture screens, local search, CSV transfer, and screen QA notes. Implemented local replicas, conflict handling, bulk organization, and agent-side attachment and comment handling in the following checkpoint.
- Tested two local replicas for independent edits, trash, annotations, attachment transfer and retry. With 12,001 captures and one 64 MiB attachment, initial replication took 104.5 seconds; five warmed unchanged checks took 553 ms combined on the development Mac. Actual iCloud delivery remains unverified.
- Confirmed both Apple Rust target toolchains are installed. Public preview packaging targets Apple silicon and Intel with ad-hoc signatures; there is no Developer ID signing identity on the build host.

## Preview 1 checkpoint

[Download the universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.1). The release was built from `7858544`. Its ZIP is 6,664,747 bytes with SHA-256 `36306c5f0bbf120c51d51429103c8c07d2636da8a9195ba00e9e6d59883d9af2`. The public download matched the packaged archive byte for byte.

| Preview milestone | Evidence |
| --- | --- |
| Publish original source | Public repository and release tag |
| Capture and organize on macOS | Created a space and saved a tagged note in the packaged app |
| Retrieve preferences through MCP | Read back the liked note and its tags, saved a disliked quote, verified persistence after restart |
| Exercise storage at scale | 12,000 synthetic captures, filtered search and deep pagination |
| Compare agent retrieval with build 144 | Both helpers found and read the same synthetic note in isolated vaults |
| Verify the universal bundle | Inspected both slices in the app and helper, checked bundle signatures and ran the helper on Apple silicon |
| Verify the published preview | Downloaded the public ZIP, compared bytes and rechecked the extracted signature |

Preview checkpoints progressed from **5/7 (71%)** to **6/7 (86%)** to **7/7 (100%)**. At release, 28 Rust tests passed with the reference differential enabled. The scale replication benchmark is opt-in and was run separately. Physical Intel execution and Apple notarization remain unverified.

**Full-area parity is 0/13 (0%).** Each area in the [coverage ledger](docs/coverage.md) still has at least one open comparison. This measure counts completed areas, not lines of code or partial implementations. Source and preview feature sets may differ after the release commit.

On the released build, the Starred window measured 1280 × 800 points and the sidebar reported 220 points. Compared the Inbox, selected capture, Trash and restore flows. The original showed a 640-point reader automatically at this width. Scrollable required selecting a row, then showed its metadata inspector. The original displayed an Undo action after deletion and reported 30 days remaining in Trash. In Scrollable, Restore from Trash removed the synthetic quote from Trash and its Dislike survived the deletion. Later presets and remaining differences are tracked in [native QA](docs/qa/native.md).

Craft Anything 0.6.1 was used for limited reference inspection. Rust Anything was reviewed but was not used to generate or translate the implementation. The storage, index, CLI and MCP server are independently written Rust.

## Post-preview parity checkpoint

The [fixed acceptance sample](docs/qa/acceptance.md) has **18/52 checks passed (35%)** across the 13 areas. Unmarked checks require more evidence or implementation. Preview 1 remains 7/7. Area closure remains 0/13.

A packaged development build opened the selected Inbox quote and its full body automatically with ⌘2. Its Library and Inbox sidebar badges read two and one. Pressing the second Later shortcut placed that quote in Later and returned the Inbox badge to zero. ⌘6 opened Spaces, and ⌘3 opened Starred. Display initially selected Masonry and exposed the four layouts and both sliders. Switching to List disabled tile size and spacing. The original was observed separately in the same session. Inbox reader proportions and the styling of both apps still differ.

The Rust suite passed 39 tests with the live reference read fixture enabled. Scoped author metadata, membership deltas, CLI aliases, cursor validation and full-library selection have tests. The ad-hoc-signed Share extension passed bundle and synthetic handoff checks. Actual Share-menu invocation remains open.

## Preview 2 release

Published [preview 2](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.2) from `ad409cb`, following implementation commit `84638da`. The 7,287,419-byte universal archive has SHA-256 `9c695d9b950158ff643b15bc0fa3494d674655c04cfed23a45a254775d3d8f1c`. Verified the app, helper and Share extension architectures, matched the downloaded archive byte for byte, and rechecked its signatures. A synthetic schema-3 vault migrated to schema 5, preserved its ID, title, kind, body, preference, triage and tags, and passed SQLite integrity checking.

A three-note query identified a ranking difference. For `celad` and `celadon`, build 144 ranked a title match first and two body matches afterward. Preview 2 returned all three in creation order. The reference command bar also offered type filters, capture actions and all six navigation destinations. The inventory and work following the tag retain these as open checks until both implementations are exercised.

## Capture, search and import checkpoint

The [fixed acceptance sample](docs/qa/acceptance.md) has **21/52 matched behaviors (40%)**. All 13 broad areas still have open checks. The original word-only search and the corrected local CLI agreed on both full and partial terms in the three-note corpus. Title hits precede body hits. Explicit chronological sorts and stable pagination have regressions. See [rank evidence](docs/qa/search-ranking.md).

Completed Scrollable onboarding without provider credentials. A fresh screenshot identified a 32-point excess in the welcome window height. The repaired packaged build measured **1640 × 1160 pixels** at 2×, matching the original. Opening the library returned it to **2560 × 1600 pixels**. The final Scrollable step opens a local folder. The original shows a trial and licensing decision.

In the packaged command bar, typing `star` and pressing Down, Return opened Starred. The five results also appeared with their correct accessibility labels after fixing row identity. ⌘4 opened Search tags over the existing library. Selecting the synthetic typography tag reduced the result count from two to one. Keyboard back and forward navigated between Starred and Inbox in Scrollable. Forward navigation in the original was not independently confirmed in the final attempt.

The new [Resurf vault importer](docs/resurf-vault-import.md) imported six synthetic build-144 records into a disposable library, skipped all six on retry and preserved the source hashes. Unsupported records are reported in the preview. Further work includes real Share-menu invocation, two-device delivery, media and permission workflows, and visual comparison of nonempty libraries. Resurf 1.0 migration remains open.

## Preview 3 release

[Preview 3](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.3) was built from `f3338e7`. The public download matched the packaged ZIP byte for byte. Its size is 7,540,261 bytes and its SHA-256 is `576551c9e41744e0f3330050544d031c659557c9ab489aa0c0f6eafc28f13701`. The app, helper and embedded extension contain arm64 and x86_64 slices. The extracted signatures passed deep, strict verification. The packaged helper previewed the synthetic build-144 vault and reproduced the three-title search order.

**Preview distribution: 7/7 (100%). Fixed reference sample: 21/52 (40%). Fully verified areas: 0/13 (0%).** The tagged Rust suite passed 44 regular tests with the actual reference differential enabled. Formatting and Clippy with warnings treated as errors passed. The expensive replica benchmark is opt-in and was run at an earlier checkpoint.

The next checks are matched populated library and reader screenshots, capture-to-reader tests for multiple media types, and a real host-app Share action. Live AI accounts and real two-Mac propagation need suitable environments. Reference and test apps were stopped, the reference image was detached, temporary build and test copies were removed, and QA preferences pointing at the disposable vault were cleared. Private reference screenshots and synthetic fixtures were retained locally for the active parity goal.

## Capture, layout and agent resource checkpoint

The published preview remains at 21/52 (40%) on the reference sample, 7/7 (100%) on distribution checks and 0/13 fully verified areas. The reference file picker produced six separate captures for six synthetic images. The native review now preserves that default and offers explicit grouping. A local harness saved six separate captures and reopened an ordered PDF, image and text post. The Rust store, backup, replica and agent attachment reads preserve the group. In the populated reference Grid, four columns fit at 1280 points. Scrollable previously displayed six. A fixture now covers the measured four-column geometry. The second window size and full visual comparison are pending.

MCP can now discover and read local skill and capture resources. The Share extension stages one image or regular file for review and recovers a pending draft on reopening. A synthetic harness exercised save, cancel and retry. Finder invocation remains open. AI-provider accounts, device sync and update installation still require separate verification. [Posts](docs/qa/posts.md) · [Agent resources](docs/qa/agent-handoffs.md) · [Share QA](mac-share/README.md)

## Preview 4 implementation and QA

After `2c9425a`, **Copy Agent Handoff Link** now stores an ordered selection in the current vault. Agents can read a link for 30 days and retrieve current likes, dislikes, spaces, tags and source text. Local tests exercised expiry, cross-vault rejection and changed preferences. File resources return bounded text or binary contents, and newly imported attachments preserve their original display names through backup and replication. The successful handoff payload from build 144 remains an open comparison.

Data settings now offer Skip, Update and Copy for CSV duplicates, plus controls for capture IDs and creating spaces. Rows without IDs create new captures on every import. Updating a row can preserve an existing note, attachment, comments and omitted preferences. Regression tests cover these options, counted previews and concurrent retries. Hosted asset download and a live reference import/export are pending. [Publisher import guide](https://resurf.so/guides/import)

The reference image Grid measured 224 × 168-point covers at x = 256, 512, 768 and 1024 in a 1280 × 800-point window. The first row began at y = 84.5 and the second at 312.5. The original six filenames appear below the covers. A native window fixture confirmed the revised library header occupies y = 0–52, matching the reference. A separate PDFKit fixture reopened the selected text on page 71 of an 80-page document in Scrollable. Successful reference PDF restoration and a second window width remain open.

All **51 Rust tests** passed with build 144's live MCP differential enabled. The opt-in replica benchmark was excluded from this run. Rust format, Clippy with warnings as errors and native Swift type-checking passed. The fixed sample remains **21/52 (40%)** and **0/13** entire feature areas have closed.

Build-144 follow-up closed two sampled checks. ⌘[ and ⌘] returned to Inbox and Starred with the correct enabled history states. The original exported six synthetic images, Scrollable imported and exported them, and Resurf previewed all six as valid and skipped all six existing IDs. All six primary images matched byte for byte. Source `05a940a` counted only new rows as valid in its UI. The next change corrects that difference. **Fixed sample 23/52 (44%), distribution 7/7 (100%), fully verified areas 0/13.** [CSV evidence](docs/qa/csv-roundtrip.md) · [Navigation](docs/qa/native.md)

## Preview 4 release

[Preview 4](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.4) was built from `aac8d16`. Its public ZIP is 7,997,114 bytes, SHA-256 `dd28f925e8d5cc9a4086007c776232ae4251978dd2323239f3dc4c59f3cd4d66`. The re-downloaded ZIP matched byte for byte. The universal app, helper and Share extension passed deep, strict signature verification. The downloaded helper reported six valid CSV rows with six duplicate IDs.

**Reference sample 24/52 (46%). Preview distribution 7/7 (100%). Fully verified areas 0/13.** Source `d923ebc` corrected the CSV preview count. Source `aac8d16` aligned Grid at 1280 × 800 and 1728 × 1009. Across the measured image spans the largest difference was one physical pixel. Remaining work includes other layouts and readers, source-specific capture behaviors, native Share invocation, live AI, real device sync, and complete agent/CLI responses. [Grid measurements](docs/qa/native.md) · [Acceptance sample](docs/qa/acceptance.md)

Rust Anything 5.1.1 recorded and replayed four build-144 CLI cases. Ordered IDs and titles matched on 4/4. Full outputs matched on 0/4. This checkpoint does not claim source-level or CLI-schema equivalence. [Method and differences](docs/reference-method.md)

## Organization checkpoint

Build 144 and the published Preview 4 were tested with the same synthetic capture ID. Both native interfaces filed Amber.png into QA Layout and QA Type and restored both memberships after a trip through Trash. **Fixed sample 26/52 (50%). Distribution 7/7 (100%). Fully verified areas 0/13.** The reference sidebar immediately displayed the two counts. This difference prompted a correction in Scrollable. [Native comparison](docs/qa/native.md)

## Preview 5 behavior checkpoint

**29/52 fixed acceptance checks match (56%). All 13 areas still have open comparisons.** The two apps recovered the same highlight from page 71, reopened mixed-media backups with matching file hashes and sent reviewed synthetic sources to a real local Ollama server. The new package also displayed both native space counts correctly. [PDF](docs/qa/pdf-native.md) · [Backup](docs/qa/mixed-backup.md) · [Local provider](docs/qa/local-provider.md)

An independent analyst catalogued 31 CLI help leaves, 20 named capabilities, eight MCP tools in write mode, and the three read-only tools. A separate implementer used that behavioral inventory to add vault-free capability discovery and pin/unpin commands to the Rust helper. Rust Anything compared the observed outputs of the two executables. The four expanded read projections matched. Raw responses still differed in all four cases. [CLI inventory](docs/reference-cli-inventory.md) · [MCP inventory](docs/reference-mcp-inventory.md) · [Replay](docs/qa/cli.md)

**30/52 fixed checks match (58%).** Both apps retried a real local provider outage and retained the note. The packaged candidate also opened Check for Updates and reported its running version against the live public release feed. Rust Anything replayed a pin, repeat pin, unpin and repeat unpin; both helpers retained the note, tag and space across all four writes. [AI retry](docs/qa/local-provider.md) · [Pin replay](docs/qa/organization-replay.md)

## Preview 5 release

[Download Preview 5](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.5). The universal macOS ZIP was built from `a2eb5c0`. Its published size is 8,561,266 bytes and its SHA-256 is `810a8e2f8549e4bf819947b4ce40095ca356639f03f70fa740d393163c90dd81`. The downloaded archive matched byte for byte. Its app, Rust helper, Share extension and widget each contain arm64 and x86_64. The extracted app passed deep, strict signature verification on all architectures. The downloaded helper reported its capabilities.

**Fixed build-144 acceptance sample 30/52 (58%). Preview distribution 7/7 (100%). Entire feature areas fully verified 0/13.** All 59 regular Rust tests passed with the live build-144 MCP comparison enabled. Formatting, Clippy with warnings as errors, and the native preview fixtures passed. The replica stress benchmark remains opt-in.

The first Apple Preview share exposed a sandbox issue locating the containing app. After the fix, the Share extension opened a Scrollable draft, Save increased the local library count, and the saved PDF hash matched the source. The original also appeared in Preview's Share picker. Its invocation was observed, but the corresponding library record was not verified, leaving that reference check open. [Host Share test](mac-share/README.md)

Remaining comparisons include the complete MCP write and revocation contract, semantic ranking, remaining readers and capture sources, the system widget timeline, online provider coverage, and actual offline edits synchronized between two Macs. The release is ad-hoc signed.

## Mixed-vault import checkpoint

The build-144 import fixture contains nine captures. Scrollable now imports all nine, preserves both Markdown notes and all six original attachment files, and skips all nine on retry. The previous importer accepted one record. The public fixture tests also cover conflicts and invalid paths. A genuine 1.x vault comparison remains open. The fixed sample stays at 30/52 (58%). [Vault import QA](docs/resurf-vault-import.md)

The implementation handoff records observable inputs, outputs and changes to vault state. Rust Anything recorded and replayed behavior against Scrollable’s independent Rust and native Swift implementation. [Protocol and replay evidence](docs/reference-method.md)

## Agent permissions, reading and search

Commit `19085ac` contains the verified mixed-vault import. On one long-lived reference MCP connection, all eight settings combinations were observed. Scrollable checked all six write tools under eight live combinations and eight startup ceilings. Both implementations denied mixed comment and metadata updates unless Add and Organize were enabled. The original Trash-only baseline sampled a subset of calls. The final revocation and restoration through the original settings window still need confirmation. **30/52 fixed reference checks (58%). All 13 feature areas have outstanding comparisons.** [Original scope matrix](docs/qa/reference-live-scopes.md) · [Scrollable contract](docs/qa/mcp-write-contract.md)

Capture URIs, selection handoffs and native Markdown exports now include the like/dislike choice, source and separately stored reader article alongside the user's own note. A 12,000-capture synthetic benchmark returned the liked target inserted last. A first phrase lookup took 2.64 seconds, down from 87.0 seconds, and a repeated lookup took 0.91 seconds. Large sentence searches rerank a shortlist, which can change results. Rust Anything matched five normalized CLI cases including exit status. Full response bytes differed in all five. [Context handoffs](docs/qa/agent-handoffs.md) · [Search benchmark](docs/qa/semantic-native.md) · [CLI comparison](docs/qa/cli-envelope.md)

Build 144's movie player reopened at zero after a paused seek from five to fifteen seconds. Scrollable now restarts playback and its native fixture exercises autoplay, paused skips and bounds. The candidate needs a foreground comparison. The separate article cache passed native offline storage checks. Original offline extraction remains open. [Movie](docs/qa/movie-resume.md) · [Reader](docs/qa/web-reader-redirect.md)

The installed Craft Anything CLI and MCP both reported 0.6.1, matching the publisher release. The Rust Anything release archive matched its published SHA-256, and its executable reported 5.1.1. The original and candidate final onboarding screens were compared at 820 × 580 points. Both put the rail at x = 529 and used a 340-point preview card. The primary action remains about 40 points lower in Scrollable, and the actions differ. [Tool verification](docs/qa/tooling-and-migration.md) · [Onboarding measurements](docs/onboarding.md)

Source `4c367b9` passed 74 Rust tests with the live reference MCP, mixed backup and native meaning helper enabled. One replica stress test is opt-in and was excluded. Formatting and Clippy with warnings treated as errors passed. The native capture/export fixture confirmed a disliked link retained both its personal note and saved article. The movie fixture compiled with warnings treated as errors for the macOS 14 deployment target and exercised paused seeking and fresh reopening.

## Preview 6 release

[Download Preview 6](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.6). The public tag resolves to `42ad722`. The re-downloaded ZIP matched the local archive, measured 8,987,616 bytes and had SHA-256 `a9445ac15f8f793debbea2c78ba1565e528e860336426f081301fdbc2d216fff`. The downloaded app passed deep, strict signature verification on all architectures. The main app, Rust storage/MCP helper, native meaning helper, Share extension and widget each contained Apple silicon and Intel slices.

The unmodified downloaded bundle answered a semantic query for “sea” using a liked capture whose cached article contained “ocean”. The note contained neither word. Its capture URI and selection handoff both returned the preference, source URL, personal note and article. Native preview fixtures passed for capture and export, the movie player, semantic ranking, PDF selection, offline links and updates. Distribution checks remain 7/7. The fixed build-144 sample remains 30/52 (58%), with all 13 feature areas still open.

Next foreground checks are restoring the reference’s initial Trash-only settings on the still-running connection, comparing the new movie and offline-reader screens, and measuring semantic rankings with the original index enabled. Other outstanding work includes a genuine v1 vault, the WidgetKit timeline, live online providers and physical two-Mac synchronization.

## Preview 7 reference measurements

The public build-144 helper and its MCP server returned the same complete agent guide. The CLI also read synthetic capture URIs as Markdown and as a request-ID-bearing JSON result. The public MCP image probes measured image dimensions, MIME types, mixed-batch behavior and byte limits for Get and Read. A noisy image repeated twenty times exceeded the aggregate Get budget. The original kept all twenty metadata items and warned for each omitted image. [Image probes](docs/qa/reference-image-context.md)

A separate public CLI probe of Spaces observed case-insensitive name matching and idempotent creation. The asset submission probe accepted separate files, retained successfully saved items in a partial batch and rejected an assets-only array. The fixed acceptance sample remains 30/52 (58%). GUI comparison and the final original MCP revocation still require an unlocked Mac. [Spaces](docs/qa/reference-spaces.md) · [Submission](docs/qa/reference-submit.md)

## Preview 7 development checkpoint

**31 of 52 fixed build-144 checks pass (60%). All 13 full feature areas still have open comparisons.** Resurf and Scrollable autoplayed a saved movie from zero, stayed paused after seeking to 15 seconds, and restarted playback from zero after the reader closed and reopened. The candidate fixture mounted the production SwiftUI reader and observed its AVPlayer. Pause and seek used its player API because the hidden window did not expose the buttons. Physical controls and fullscreen remain open. [Movie comparison](docs/qa/movie-resume.md) · [Acceptance sample](docs/qa/acceptance.md)

The offscreen native Settings comparison exercised General → MCP → General. Twelve panes appear in the observed order. The commercial Account pane is absent. The MCP screen exposes the assistant picker, access switches and setup disclosures. Focus and live click comparisons remain open. [Settings evidence](docs/qa/mcp-settings.md)

The first library page now reads captures, counts and sidebar metadata in one Rust RPC and one SQLite snapshot. On this Mac, with 12,000 synthetic notes, 12 paired warm runs of the same debug helper measured a median 31.8 ms for the seven previous RPC calls and 8.6 ms for the single call. Both returned the same 60 captures, total and scope counts. The fixture also checks empty Space appearance and filtered results. These timings cover local helper processes, excluding window rendering. [Scale fixture](tests/library_scale.rs)

The new command-line submission path preserved partial receipts across retries and returned a conflict for the same request ID with changed content. MCP image reads recovered the exact original PNG and PDF bytes, including a trashed image and the registered PDF thumbnail. Newly imported PDF thumbnails matched the reference dimensions at every tested size. [Submission comparison](docs/qa/reference-submit.md) · [Image comparison](docs/qa/image-context.md)

**32 of 52 fixed checks pass (62%).** On the original MCP process, switching Organize off restored the starting Trash-only settings. Discovery immediately dropped the revoked writes. Direct calls rejected Create, Submit, Comment, Update and Organize, including comment-only and mixed-field updates. Trash and Restore succeeded. Readback preserved the note, pin, tags, Spaces and comments. All eight access combinations now have a completed comparison. [Original scope matrix](docs/qa/reference-live-scopes.md) · [Candidate regression](docs/qa/mcp-write-contract.md)

After that check the synthetic movie and redirect link were returned to recoverable Trash in the reference app. Its Library and Inbox were empty and Trash contained 11 captures. The disconnected agent sheet showed Claude, Codex in ChatGPT, Copy as Markdown and More options. The expanded sheet disclosed text-copy fallback, offered local Markdown and file export, and kept opening the selected assistant as a separate action. No external assistant was opened.

Preview 7 adds modified/opened sorting, independent review of generated titles, tags and Spaces, per-action AI instructions, CLI link and handoff reads, and an opt-in clipboard hint with a configurable shortcut. A real CSV regression surfaced while testing modified-time sorting. The import/export and replica paths now preserve modification times exactly, including millisecond precision. Open history remains local to each Mac. Update all peers before enabling sync with this build. [Sort and transfer details](docs/qa/sort-history.md) · [Capture settings](docs/qa/copy-hint.md)

The native note selection menu saved a highlight on emoji and combining accents at UTF-16 range {23, 15}. After prepending a paragraph and reopening the note, the stored quote highlighted range {46, 15}. The candidate declined ambiguous, missing, and split-grapheme matches. The original helper supports comments but did not expose anchor creation in this probe. The original post-edit test remains open. [Native fixture](tests/text_highlight.swift)

## Preview 7 release

The source checkpoint is `e2bd37d`. The release candidate passed 86 Rust tests, including original read-only MCP probes, the nine-capture reference import and the packaged semantic helper. The opt-in replica stress benchmark was excluded from this run. Rustfmt, Clippy with warnings as errors, the full native macOS fixture suite and deep strict code-signature verification passed. All six packaged executables have both Apple silicon and Intel slices.

The packaged agent smoke test created two synthetic inspirations and recovered each by Space and preference. It verified a resized JPEG and the original file through MCP, then compared the ordered selection handoff in MCP and CLI. The original native media review also saved two imported PNGs separately, matching Scrollable's default. Its grouped-post path is still open. [Reproduce packaged agent QA](scripts/test-packaged-agent.py) · [Native media comparison](docs/qa/posts.md)

[Preview 7 on GitHub](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.7) points to `516c235`. The re-downloaded ZIP matched the published asset digest and the local archive byte for byte. It measured 9,386,823 bytes with SHA-256 `8ca1954070e0170f194dd8a9eecfbf96b54dc552f9305687caf8d6c330c094f7`. The downloaded copy passed deep strict signature verification and the complete packaged agent smoke test. The schema 10 → 12 upgrade preserved two IDs, both preferences, memberships, tags, star state, notes, annotations and exact original PNG bytes, including after opening the migrated vault twice. SQLite integrity checks passed. Distribution verification is 7/7.

**33 of 52 fixed checks pass (63%).** After highlighting a Unicode passage in a new build-144 note, the tester inserted a paragraph before it. The same passage was visibly highlighted after reopening. Scrollable's native fixture also retained and relocated its highlighted quote. The reference GUI did not establish byte-level Unicode normalization. The synthetic note was returned to recoverable Trash. [Original observation](docs/qa/text-highlight.md) · [Candidate regression](tests/text_highlight.swift)

After publication, Rust Anything 5.1.1 replayed the downloaded Preview 7 helper against the same reference fixture. Four of four read scenarios matched on the documented observable fields. All four raw outputs differed between products. Build 144 also sometimes differed from itself on `meta.durationMs` during repeated Find calls. The runner now reports raw equality without requiring timing bytes to repeat, and still requires all four reference behavior replays to match. A separate replay matched the entire pin, repeat-pin, unpin and repeat-unpin sequence. [CLI replay](scripts/replay-cli-parity.py) · [Organization replay](scripts/replay-organization-parity.py)

Source commit `6e8ff79` (after the published tag) preserves the source modification timestamp to millisecond precision on new Resurf imports. Importing the same record again leaves later local edits intact. The mixed build-144 fixture and full Rust suite passed. Preview 7 already preserves modification time during Scrollable CSV and replica transfer; this follow-up addresses the Resurf directory importer.

**34 of 52 fixed checks pass (65%).** Both native apps displayed the synthetic article after its requested URL redirected, the server stopped, and the capture was closed and reopened. The offline live-page view failed as expected. The Reader tab still showed the saved paragraph. The reference reused a previously saved link and remained running. The candidate saved a fresh link in the published build. An independent candidate test retrieved the saved article from a fresh process. [Build 144](docs/qa/web-reader-redirect.md) · [Preview 7](docs/qa/redirect-release7.md)

The task-owned reference app and MCP helpers exited. The supplied DMG was detached. The loopback server, old candidate, replay vaults, compiler outputs and downloaded copies were removed. The original switches were restored to Add off, Organize off, Trash on. Fourteen synthetic captures remain recoverable in the reference Trash. The canonical app and private screen evidence are retained locally.

## Preview 8 development

The fixed reference sample begins this checkpoint at **34/52 (65%)**. Schema 13 adds independent Space sync to the Rust vault. Empty Spaces, appearance and area assignment now propagate without needing a capture. A rename received during an offline note edit preserves the renamed membership and the note. A deleted and recreated Space receives a distinct identity. Missing metadata defers the capture until delivery. Two macOS vaults originally synchronized with the published Preview 7 helper migrated to the same identities. A backup restored their notes, annotations, preferences, ordered memberships and attachment bytes. These are local replica checks. The physical two-Mac iCloud checks remain open. [Space behavior](docs/qa/space-appearance.md) · [Upgrade and backup evidence](docs/qa/space-upgrade.md)

Storage checkpoint `6b31fd4` is on public main. The 101-test Rust suite passed with the nine-capture build-144 import fixture and packaged semantic helper enabled. The separate 12,001-capture stress run included a 64 MiB attachment. Initial publication took 117.36 seconds, and five unchanged sync calls together took 0.58 seconds. A fresh differential MCP probe was stopped after 90 seconds without a response from the supplied reference helper. The earlier reference comparisons still stand. [Scale test](tests/replica.rs) · [Space upgrade](docs/qa/space-upgrade.md)

The native sidebar accepts a Space dropped on an Area. Both drag and context-menu moves use the stable Space identity. The footer again has separate Sort and Display controls. In the 1280 × 800-point Starred comparison, both sidebar edges landed at x = 224 and both toolbar dividers at y = 52. The empty-state centers differed by one point vertically. Copy, icon artwork and top-right controls still differ. [Screen measurements](docs/qa/visual-comparison.md) · [Sort behavior](docs/qa/display-sort.md)

## Preview 8 release

[Preview 8](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.8) was built from commit `6c60ca4`. The re-downloaded 9,585,833-byte ZIP matched the local archive and the GitHub digest `126bcc6b705d92d4d26e77dc8b61ecd0bb8d6e38494475265e72ba55bce7064f`. All six executables contained arm64 and x86_64 slices. The supplied bundle passed strict signature checks on both architectures. The native fixture suite passed. The downloaded app then passed the packaged agent and two-vault replica tests, including delete/recreate with the same Space name. The distribution checklist is 7/7. The app is ad-hoc signed. [Packaged replica test](scripts/test-packaged-replica.py) · [Packaged agent test](scripts/test-packaged-agent.py)

**34/52 fixed build-144 checks pass (65%).** The reference CLI timed out during the first live Find preflight. Rust Anything 5.1.1 matched all five expanded CLI cases against published Preview 7. Three new build-144 field projections matched retained hashes. The historical empty-query hash differed and includes the query string. This round supplies no new live build-144 acceptance pass. [CLI results](docs/qa/cli.md)

A 12,000-capture candidate fixture returned all 500 active likes and 500 active dislikes in one Space, across 11 cursor pages each. A 1,000-item selection retained the requested order and reflected post-selection edits when read by an agent. The 1,001-item request returned a limit error. [MCP regression](docs/qa/agent-handoffs.md)

## Ordered stacks in source

After Preview 8, schema 14 adds ordered membership and optional names to device-local stacks. The existing capture-to-stack map is preserved. New operations append in caller order, remove an individual member, ungroup while keeping captures, or move all members to recoverable Trash. The stack disappears when fewer than two members remain. Two actual Preview 8 vaults migrated successfully, with their previous stack IDs, captures and preferences intact. The current publisher guide supplies the expected interaction. Build 144 click-through is still open. [Reference behavior](docs/qa/reference-stacks.md) · [Upgrade tests](docs/qa/stack-upgrade.md)

Only one physical Mac is available. Sync QA will use local replicas for now. The four physical iCloud checks remain open. Current source tests also cover ordered stack drag and paste, rejection of a capture selection from a different vault, and routing the global region-capture shortcut. Keyboard routing was synthetic and did not capture the desktop. The final onboarding action is within one point of build 144 vertically in the matched render. Scrollable uses that action to open the chosen vault. [Stack interactions](docs/qa/library-organization.md) · [Onboarding evidence](docs/onboarding.md)

## Preview 9 release

[Preview 9](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.9) contains ordered stacks, multi-capture drop onto Spaces, the global region shortcut, and the revised onboarding finish screen. The binaries were built from `f34c986`; release tag `d6cea4a` contains the same source, build scripts, tests, and manifests. The intervening commit changes documentation only. All six packaged executables passed architecture and signature checks. The Rust suite passed 108 tests, including the published Preview 8 migration and packaged semantic helper. The opt-in stress test ran during Preview 8 verification. The full native test runner passed with the private onboarding reference supplied. The separate native Settings check also passed.

The downloaded 9,810,660-byte archive matched the local ZIP and GitHub asset digest `8b36e2d8f47df47d2817d7cb868da93f7482c77f8cb2d2a6aa063bb3e32f160f`. The downloaded app passed strict signature verification, agent context and replica smoke tests, and an upgrade from the actual packaged Preview 8 helper to the downloaded Preview 9 helper. The upgrade preserved memberships, names after editing, unrelated captures and full backup data. [Migration checks](docs/qa/stack-upgrade.md) · [Native organization](docs/qa/library-organization.md)

The packaged helper also reproduced the recorded update-date ordering. With A saved before B, ascending returned A then B. Editing A reversed the ascending order. Descending returned the reverse in both states. Distribution checks remain 7/7, and the fixed build-144 comparison remains 34/52. [Date sorting](docs/qa/sort-history.md)

## Source changes after Preview 9

Voice recording now supports pause, resume, Command-Return to save, and discard on close. A failed save retains the finalized audio for retry. A test switched vaults after starting the recording and forced the first save to fail. Retry saved the exact audio bytes to the original vault and Space. The test used synthetic audio and left microphone permissions untouched. [Voice fixture](docs/qa/voice-capture.md)

The native sync coordinator previously trusted a configured folder path after a different directory replaced it. A real local replica test reproduced publication of a synthetic capture to the replacement. The coordinator now records the selected directory identity and verifies it before starting sync. Temporary unavailability can recover. A replacement requires explicit selection. Existing path-only preferences need the folder selected again. The test covers directory replacement on this Mac. The separate Apple account transition is open. [Folder identity test and limits](docs/qa/sync-folder-identity.md)

A new read-only mount restored live access to build 144. Rust Anything 5.1.1 replayed Find, empty Find, List and Get against the downloaded Preview 9 helper. All four matched on the compared fields; all four raw outputs differed. Both products agreed on pin, repeat pin, unpin and repeat unpin. The direct MCP Find, Get and Read regression also passed. In a separate three-note probe, both CLIs returned the notes in opposite chronological sequences for ascending and descending. Image and PDF filters excluded all three notes. No positive image or PDF type check was made in that probe. [CLI replay](docs/qa/cli.md) · [Organization replay](docs/qa/organization-replay.md)

## Area sync and capture checks

The fixed build-144 sample remains **34/52 (65%)**. The native Library picker in build 144 exposed Note, Quote, Link, Media and Record in that order. Escape dismissed it without creating a capture. Sending the shortcut to TextEdit did not establish delivery through the global hotkey. Resurf was offered for both one and two synthetic HTTPS links in the system sharing-service query. The temporary Scrollable registration did not appear in that query, so the result of sharing these links remains open.

Schema 15 lets empty Areas sync independently of their Spaces. Deleting an Area keeps its Spaces and captures. Recreating an Area with the same name starts it empty, including on a peer which joins later. A published Preview 9 helper supplied schema 14 records for the upgrade test. A new peer recovered the assigned Area before the publisher upgraded and received the empty Area after the publisher upgraded. Tests also cover delayed metadata, conflicting names for one identity, and simultaneous reassignments. Local replica tests used one Mac. [Area migration fixture](tests/area_upgrade.rs) · [Replica checks](tests/area_replica.rs) · [Capture comparison](docs/qa/capture-comparison.md)

## Preview 10 release

[Preview 10](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.10) is built from release commit `a21adb3`. The fixed sample is now **35/52 (67%)**. A session-level ⌘⇧C from TextEdit opened capture in both products. Build 144 presented a standalone dialog with six capture actions, Search and Open App. Preview 10 presented its Library popover. Both Library pickers dismissed on Escape. [Paired native checks](docs/qa/capture-comparison.md)

The public 9,921,731-byte ZIP was downloaded and matched its uploaded bytes and GitHub SHA-256 `34df88651693839e73a605b390c07dfb81fe27eb1c0ba08d9e9a0186f066399a`. All six executables in the downloaded app passed universal architecture and strict signature checks. Downloaded-package tests passed for ordered agent context, like/dislike filters, original attachments, Area and Space sync, and upgrades from the actual Preview 8 and Preview 9 helpers. The Rust suite passed 117 tests, with the Preview 9 Area upgrade and the scale test run separately. The 12,001-capture test, including a 64 MiB attachment, took 108.93 s for initial sync and 0.60 s for five unchanged calls. Native fixtures passed for Area deletion, voice retry, sync folder replacement and the measured onboarding action position. Settings → MCP routing also passed.

A separate synthetic PNG imported into Inbox and matched the image filter in both apps. Both excluded it from note and PDF results. The four read replays matched on the tested fields and differed on all four raw responses. In particular, Preview 10 returned a display name in the CLI `spaceIds` field. [Replay details](docs/qa/cli.md)

## Preview 11 release

[Preview 11](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.11) ships from `7ca6a37`. The fixed sample remains **35/52 (67%)**. From TextEdit, the signed app opened a standalone 380 × 213 point panel with a three-column, two-row action grid and two footer actions. Escape dismissed it. N opened a note, and cancelling left the synthetic Library empty. Library ⌘N still opens its own five-action popover. [Native results](docs/qa/capture-comparison.md)

Captures expose ordered local Space IDs alongside their display names. An agent read an ID, the Space was renamed, then the agent used the original ID to find and assign the renamed Space. Both create-space policies passed. Neither produced a duplicate Space. Public triage readback returns `archived`. The four expanded read projections and the pin lifecycle matched build 144. All four raw read responses differed. [CLI results](docs/qa/cli.md) · [Pin replay](docs/qa/organization-replay.md)

The downloaded 9,996,227-byte ZIP matched the local artifact and GitHub digest `bcbc5fd79da38e6f1dbb7aa90bcdba40c1be68595e3c961e11b182db121c3a6d`. All six executable signatures and architecture slices verified. Packaged tests passed for agent context, stable Space IDs after rename, local replicas and migrations from released Previews 8 and 9. The main Rust run passed 124 tests. The Preview 9 migration also passed separately. The 12,001-capture scale test last ran at Preview 10. The full native fixture runner, including capture panel layout and routing, passed. Settings → MCP passed separately. Distribution is an ad-hoc-signed preview.

A separate mouse click and a native AXPress each opened a new note in Preview 11. Cancelling both left zero captures. AXPress returned error -25200 even though the action took effect. The remaining 17 fixed checks include screenshot capture, microphone approval and recovery, enabled semantic search, physical iCloud delivery and updater installation. [Capture evidence](docs/qa/capture-comparison.md) · [Full sample](docs/qa/acceptance.md)

## Region capture and stack promotion

Build 144 showed a screen recording permission card. Released Preview 11 entered region selection, but dragging over the synthetic window did not produce a saved image. The paired region-save check stays open. Scrollable now captures the destination at the start, offers an explicit Media review with an editable source, and retains failed items for retry. Synthetic tests cover cancellation, grant after denial, save failure, source edits, and group versus separate imports. [Region comparison](docs/qa/capture-region.md)

In build 144, creating an unnamed stack and promoting it both completed immediately. The resulting Space was named New space and contained the two notes. Scrollable now follows the same unnamed workflow. A new Send Stack to Agent action resolves active members in stack order. The packaged-helper check exercised like/dislike filtering after promotion and excluded a trashed member before promotion. [Reference behavior](docs/qa/reference-stacks.md) · [Packaged agent check](scripts/test-packaged-agent.py)

Both native apps exposed five providers. Build 144 presented individual Connect actions. Scrollable now shows five rows and verifies an explicitly submitted credential before storing it. The comparison did not use real cloud credentials. The voice permission fixture covered restricted and denied states, retry after approval, and cancel while a request was pending. [Provider settings](docs/qa/provider-settings.md) · [Voice fixture](tests/voice_capture_fixture.swift)

## Preview 12 release

[Download Preview 12](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.12). The universal app was built from release commit `4931e13`. The downloaded ZIP was 10,112,327 bytes and matched GitHub's SHA-256 `abf1c0d72306f20f0105e7a4a621937b365c7f6e6a84c898d40442f39a26c9d3`. All six executables contained both architectures and passed strict signature verification. The app is ad-hoc signed.

The main Rust run passed 127 tests. The release passed native fixtures, Settings → MCP routing, packaged agent and two-vault replica tests, and migrations from the actual Preview 8 and Preview 9 helpers. The agent read a stack in order, queried the promoted Space by preference, and recovered its original attachment. The scale fixture last ran on Preview 10. Rust Anything 5.1.1 matched all four projected read responses and the pin lifecycle against build 144. All four raw read responses differed. [Read comparison](docs/qa/cli.md) · [Pin lifecycle](docs/qa/organization-replay.md)

**35/52 fixed build-144 checks pass (67%) at release.** The signed Preview 12 app received the onboarding global shortcut, acknowledged it and advanced. Its Note action also opened through accessibility and returned success. Region capture with access disabled offered Check Again and Cancel. A saved live screenshot and physical microphone recording remain open. [Onboarding](docs/onboarding.md) · [Global capture](docs/qa/capture-comparison.md) · [Region capture](docs/qa/capture-region.md)

Build 144 promoted a named stack using its exact name and allowed two separate Spaces with the same default name. Preview 12 rejects a promotion that collides with an existing Space label. Ordered agent selection and preference retrieval work for unique labels. Comparing duplicate-label behavior across storage, sync, native navigation, transfer and MCP is the next organization checkpoint. [Stack evidence](docs/qa/reference-stacks.md)

## Host sharing and Space identity

**36/52 fixed build-144 checks pass (69%).** Sharing a synthetic PDF from Apple Preview created a Library capture in both products. Resurf saved directly. Published Scrollable Preview 5 required confirming a draft. In both cases, the saved PDF matched the source bytes. The fixed host-sharing result covers the saved PDF. The confirmation behavior differs. [Host results](docs/qa/share-host.md)

Source merge `f827618` includes native Space selection (`69ac366`), transfer (`12d01d9`) and Rust storage, CLI, sync and MCP (`70429d2`). Schema 16 preserves two distinct Spaces named **New space** and their ordered memberships. Data from a schema 15 replica round-tripped on this Mac. The older peer displayed a suffix to distinguish the two labels. A schema 16 database requires a newer helper. [Storage and sync regression](tests/duplicate_spaces.rs) · [Transfer regression](tests/space_transfer.rs)

## Live screen region comparison

**37/52 fixed build-144 checks pass (71%).** With screen recording access available, Resurf 2.16.0 and signed Scrollable Preview 12 both reviewed and saved the same synthetic region after Command-Shift-2. Both PNGs measured 1202 × 202 pixels and contained the expected two labels and colors. Their encoded files differed. The reference Library returned to zero and the candidate used a disposable vault. [Saved-region checks](docs/qa/capture-region.md)

Source for the next preview adds a direct single-PDF Share handoff with replay-safe storage receipts (`472b565`), MCP original file MIME, bounded checksums and byte counts (`6b5fe5d`), and an interactive onboarding tutorial with Try it and optional launch at login (`189617f`, `6d63001`). The synthetic checks leave system login settings untouched. [PDF Share](docs/qa/share-host.md) · [Attachment fields](docs/qa/mcp-attachment-metadata.md) · [Capture tutorial](docs/qa/capture-tutorial.md)

## Preview 13 release

[Download Preview 13](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.13). The tag points to build source `676db86`. The public 10,259,224-byte ZIP matched the local archive and GitHub SHA-256 `93f6d01d02004d71a9dfc87fb2c4a6e239fe4342360534be0ad956c9c0a37555`. All six downloaded executables passed universal architecture and strict signature checks. The downloaded app passed the agent, local replica and released Preview 8/9 migration tests. The signed Preview 12 to 13 migration preserved the source file hash, ordered memberships and stable identities. Preview 12 refused the upgraded database and left its bytes unchanged. [Upgrade evidence](docs/qa/space-upgrade.md)

The fixed build-144 sample remains **37/52 (71%)**. In the signed Preview 13 app, two promoted Spaces could share a label and open independently. During onboarding, Try it opened Quick Capture and the first note survived opening the Library. The original tutorial interaction remains open. Apple Preview did not offer the task-local Preview 13 Share extension in its picker. The public host-sharing pass uses the earlier published Preview 5. [Native stacks](docs/qa/reference-stacks.md) · [Tutorial](docs/qa/capture-tutorial.md) · [Host Share](docs/qa/share-host.md)

The main Rust suite passed 132 tests. The native suite, including the Share receipt, capture tutorial, synthetic login transitions, duplicate Space draft identity and Settings → MCP routing, passed. The 12,001-capture local replica fixture with a 64 MiB file took 104.80 s for initial sync and 0.58 s for five subsequent unchanged calls. The dedicated Preview 9 migration initially expected the superseded schema number. Test commit `6167426` verified schema 16 and the actual legacy Space ID. Strict Clippy passes on main after an equivalent lookup simplification in `b472f53`.

For a known PNG and PDF, MCP returned the same original byte count, MIME type, SHA-256 and link MIME type as build 144. Rust Anything matched the four projected read results and pin transitions. The raw read envelopes differed in all four cases. Open comparisons include enabled semantic ranking, grouped posts from a real source, live microphone flows, the widget, updater installation and physical iCloud delivery. [MCP attachments](docs/qa/mcp-attachment-metadata.md) · [Fixed sample](docs/qa/acceptance.md)

## Widget selection and original file metadata

The published Preview 13 widget drew only from the oldest 100 captures. Rust commit `b059741` samples across the vault using age, recent opens, pinning and available covers. The native widget now rotates every three hours and can show opted-in cover previews. An old title-only snapshot remained readable. The app refused linked or out-of-vault cover names in the fixture. A gallery invocation and a build-144 selection comparison remain open. [Widget design and QA](mac-widget/README.md) · [Candidate selection tests](tests/widget_candidates.rs)

Rust commit `a319c9c` added MCP original file records with measured metadata. Preview 13 remains the last packaged release at this checkpoint. Legacy installer links returned HTTP 429. The native 2.x fixture does not establish the 1.x storage format. The fixed sample remains **37/52 (71%)**. [MCP metadata](docs/qa/mcp-attachment-metadata.md) · [Legacy migration evidence](docs/qa/tooling-and-migration.md)

## Preview 14 release

[Download Preview 14](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.14). Source commit `90c2b51` includes Safari capture drafts (`e316a89`), encoded image dimensions in MCP Get (`37742d0`), keyboard and draft-back handling in global capture (`28d154f`), opt-in voice transcription (`76d6cf5`) and widget covers (`d2aff4c`). The public 10,438,319-byte archive matched its local bytes and GitHub SHA-256 `177a8f5b4170a25f6805e6f2e2660cdce3a5e287f25ae8444a563b32b8ae718a`. All seven executables passed universal architecture and strict signature checks, with four bundle manifests at build 14. Distribution remains ad-hoc signed.

The main Rust run passed 136 tests. The native suite, Safari routing fixtures, Settings → MCP and Clippy passed. The downloaded app passed preference-filtered MCP handoffs, replica sync and upgrades from the actual Preview 8 and Preview 9 helpers. In five fresh processes its widget RPC selected 16 captures from a 12,000-note library in 6.9–8.1 ms, median 7.3 ms. These measurements cover selection and Inbox counting. Cover rendering and OS timeline delivery have separate checks. [Widget](mac-widget/README.md) · [Release verification](scripts/verify-preview-mac.py)

For PNG, JPEG and PDF originals, the signed helper matched build 144 on bytes, MIME type, size, checksum, filename and resource-link MIME. Encoded PNG and JPEG dimensions matched. Four projected CLI reads and the pin lifecycle also matched. Four raw read responses differed. [MCP metadata comparison](docs/qa/mcp-attachment-metadata.md) · [CLI replay](docs/qa/cli.md)

**37/52 fixed build-144 checks pass (71%).** In the enabled reference semantic experiment, `woodland` returned Forest paths. Preview 13 also returned Forest paths and produced additional related-word hits on its fixture. The six native notes differed in how titles and bodies were stored. A loopback provider fixture showed that Scrollable can apply title, tag or Space separately. Resurf displayed a proposed title and tag before an acceptance click, and its per-capture confirmation behavior remains open. [Semantic results and limitations](docs/qa/semantic-corpus.md) · [Provider results](docs/qa/local-provider.md)

### Exact semantic inputs and extension availability

The native backup yielded the six synthetic notes used for the build 144 model test. Each original Markdown file matched its recorded SHA-256. The signed Preview 14 ranking helper returned the same ordered result for five of six queries. For `bike`, build 144 returned nothing and Preview 14 returned Careful repair and Railway commute. Library stayed empty and all 27 reference Trash items stayed recoverable. The fixed sample remains **37/52 (71%)**. [Exact corpus replay](docs/qa/semantic-corpus.md)

In Apple Preview, the macOS Sharing editor showed Scrollable switched off. Safari accepted the embedded extension registration but omitted Save to Scrollable from Settings. The Safari and single-PDF fixtures pass. A live Safari save and the Preview 14 direct PDF handoff remain open. [Safari host](browser/QA.md) · [Apple Preview](docs/qa/share-host.md)

## Library search and agent handoffs

Build 144 copied two selected synthetic notes in their displayed order and appended the optional question. Its MCP client was disconnected, so the composer offered Markdown and file export. Capture-level MCP reads and both original Markdown files worked against its native backup. A successful reference multi-capture MCP link remains open. [Reference handoff](docs/qa/reference-handoff.md)

Commits `2f77ffa`, `71ceb33`, `a84e5e7` and `e3b3131` add ordered highlights, comments and anchors to MCP and exported Markdown, managed file links in MCP, and a choice of Markdown or an MCP link in client drafts. The packaged candidate preserved selection order and two original-file links. Copied and exported Markdown place the question after the selected material. Clipboard and client launch behavior were tested through injected recipients. [Agent results](docs/qa/agent-handoffs.md)

Commits `7bb9a20` and `f89de4d` add opt-in semantic results to the main Library. Word hits retain their order in Best Match. Ranked semantic-only hits follow under the same filters. A 12,000-note measurement took 2.48 s for a cold search and 0.91 s warm. Page two and Select All together took 17 ms after ranking. The exact six-note corpus still differs on `bike`. [Library benchmark and cancellation QA](docs/qa/library-meaning.md)

## Preview 15 release

[Download Preview 15](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.15). The public tag points to `aff1357`. The downloaded archive matched the uploaded bytes, measured 10,511,083 bytes, and matched GitHub SHA-256 `2c9bee5b27c072ea9a13279a54647ea2e851c3b03be8c72d4212beb306bedf28`. The seven executables contain arm64 and x86_64 slices and passed strict signature checks. This is an ad-hoc-signed local-build preview.

The release passed 139 Rust tests, strict Clippy and the full native fixture suite. The two separately run Rust checks passed. Local replication of 12,001 captures with one 64 MiB attachment took 105.94 s initially and 0.59 s across five subsequent unchanged calls. The re-downloaded app passed the MCP agent, local replica and published Preview 8 and 9 migration checks. Settings → MCP rendering and navigation passed. The packaging toolchain reported a debug-symbol stripping warning in rust-objcopy. Architecture, signature and runtime smoke checks succeeded on the resulting archive. [Release verifier](scripts/verify-preview-mac.py) · [Native tests](scripts/test-preview-mac.sh)

**37/52 fixed build-144 checks pass (71%).** Rust Anything 5.1.1 matched the four projected reads and pin lifecycle. The four complete read envelopes differed. WidgetKit registered both apps, but the gallery, timeline and deep link were not exercised. Physical iCloud delivery still requires a second Mac. [CLI](docs/qa/cli.md) · [Widget gallery](docs/qa/widget-gallery.md) · [All 52 checks](docs/qa/acceptance.md)

After the release, source commit `2c77aa5` added Markdown note originals. Three notes entered through build 144's CLI imported with the same bytes and checksums, including CRLF and repeated final newlines. The source suite passed 141 tests and strict Clippy. This change is available from source after the Preview 15 tag. [Original note comparison](docs/qa/reference-handoff.md)

The signed Preview 15 native Library reproduced the search results for `woodland`, `bike` and `volcano`. Disabling semantic expansion removed both `bike` hits and retained the literal `bicycle` match. Each note body matched the recovered file bytes. Scrollable required a nonempty title, so the test used neutral numeric titles. From the capture context menu, Copy as Markdown included the saved highlight and UTF-16 range. [Native QA and exact conditions](docs/qa/preview15-native.md)

## Preview 16 release

[Download Preview 16](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.16). The tag points to `1567c97`. The re-downloaded universal ZIP matched the local upload and GitHub's 10,703,294-byte asset with SHA-256 `5654f03c674faf7051a9ba24dfd264b47413bdef3009830e1f153a44b1b8141d`. All seven executables passed strict signature and architecture verification. The preview uses ad-hoc signing.

New receipts offer tagging, adding a comment, filing to an existing or new Space, pinning, reminders, opening the capture and moving a new capture to Trash. Undo checks the version of the capture. The native fixtures exercised the receipt using a real Rust vault and verified stale undo rejection, captured text preservation, and same-vault enforcement. Build 144 showed **Saved to Inbox** after a global capture, persisted through edits, and stored typed plain text in the inspector's dedicated note field. Scrollable currently stores this text as a comment. [Build 144 receipt](docs/qa/reference-receipt.md)

Build 144's public CLI and submit reused link IDs for exact URLs, host/scheme case variants and tested tracking parameters. Both merged new tags and Spaces. Scrollable now uses the same normalization in native link capture and preserves the first title, body, and cached article. Build 144's direct CLI could replace the title. Tests verified race-safe reuse, transaction rollback, native receipt delivery and cached article readback after the loopback source stopped. [Duplicate link evidence](docs/qa/link-duplicate.md)

Other changes include byte-preserving Markdown notes over MCP, Stack member keyboard focus, and protection against sync completions from an older configuration. The Rust suite passed 144 tests with two opt-in fixtures. The separately run published Preview 8 and 9 migration checks passed. The signed package passed agent and local-replica checks. Apple Account switching and physical iCloud remain open. [Note originals](docs/qa/reference-handoff.md) · [Sync check](docs/qa/sync-folder-identity.md)

The fixed build-144 sample remains **37/52 (71%)**. The bounded candidate voice attempt saved zero captures. It established neither permission denial nor recording, and used the authorized candidate allowance. The macOS Sharing settings stayed unchanged. The production updater downloaded and verified Preview 15 from Preview 14. Gatekeeper rejected the ad-hoc-signed build. Ordinary in-app installation remains open. [Voice](docs/qa/voice-capture.md) · [Updater](docs/qa/updates.md) · [Fixed sample](docs/qa/acceptance.md)

## Preview 17 release

[Download Preview 17](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.17). The tag points to `e627ed2`. The public 10,914,280-byte ZIP matched the uploaded archive and GitHub SHA-256 `2d072985029f84076b5e0943fd867c680c7a83877f3aa5addf621e1c50ef4824`. All seven executables passed strict signature and architecture verification. Distribution remains ad-hoc signed.

Preview 17 stores a dedicated capture note separately from the original body and comments. It is available in search, agent context, CSV, backup and updated replicas. Build 144 exported its receipt note as `userNote`; the importer now preserves it. In signed Preview 17, a note entered through the receipt appeared in the inspector, and an inspector edit changed the note while preserving the original body. The downloaded app passed the agent and local-replica checks. A real Preview 16 vault upgraded to schema 17 and kept its body, managed file bytes, Space IDs and comment. The Preview 16 helper refused the upgraded database without changing its bytes. Published Preview 8 and 9 migration fixtures passed. [Note storage](docs/qa/user-note.md) · [Reference export](docs/qa/reference-receipt.md) · [Native receipt](docs/qa/preview17-native.md)

The Chromium extension can inspect a supported X post and route validated photo URLs to the native link-or-photos review. The app opened a synthetic route in the signed package and canceled with no added captures. Rust verified that saved files are individual captures in Stack order and that repeat bytes are reused. Browser fixtures passed. The installed Chrome headless attempt exposed no extension, which is consistent with Google's removal of that command-line flag. The live browser-to-Rust download and the original grouped social workflow remain open. Social identity and Stack membership are local to a vault or its database backup. [Social capture](docs/qa/posts.md) · [Browser QA](browser/QA.md)

The selected APFS folder stayed authorized after normal eject and remount. Replacing its volume at the same mount point blocked sync until explicit reselection. Physical propagation and Apple Account changes are open. Both official Resurf 1.x download links again returned HTTP 429. The fixed sample remains **37/52 (71%)**. [Remount checks](docs/qa/sync-folder-identity.md) · [Legacy migration](docs/qa/tooling-and-migration.md) · [Fixed sample](docs/qa/acceptance.md)

The Preview 17 Rust suite passed 149 tests, with the Preview 9 migration run separately and the scale fixture last measured at Preview 15. Strict Clippy and the complete macOS fixture suite passed using the release tag's source and packaged Rust helper. The Swift fixture runner reports one deprecation warning from its macOS Share enumeration probe. Rust Anything 5.1.1 matched the four projected CLI reads and pin lifecycle against build 144. The four full read responses differed. [Native fixtures](scripts/test-preview-mac.sh) · [CLI reads](docs/qa/cli.md#preview-17-signed-candidate-replay) · [Pin lifecycle](docs/qa/organization-replay.md#preview-17-signed-candidate)

## Preview 18 release

[Download Preview 18](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.18). The public tag points to `a8b9396`. The 10,901,216-byte ZIP matched the upload and GitHub SHA-256 `8a64de71086f0422a4c97af8595688c3c34d912ba16e065b9dfd4e8efeb6fb9b`. All seven macOS executables contain arm64 and x86_64 slices and passed strict signature checks. The bundle is ad-hoc signed.

`scrollable_create` and `scrollable_update` accept like, dislike, and neutral. The downloaded helper created a liked note, rejected an update with Add alone, and changed the preference with Organize. A stale version was rejected. Filtering returned the note only under its new preference, and its original body was unchanged. The downloaded release also passed the agent handoff, local replica, and published Preview 9 migration checks. The source passed 150 Rust tests and strict Clippy, including the 12,000-capture preference and handoff test. A native fixture exercised Settings → MCP and back. [MCP write contract](docs/qa/mcp-write-contract.md) · [Packaged agent test](scripts/test-packaged-agent.py)

Chrome for Testing 158 loaded the extension in a disposable profile. Its real toolbar popup generated the expected app link. In a separate native test, the downloaded app opened that route with the synthetic title and URL. Cancel left zero captures. Save created one Inbox capture with the exact URL. macOS Sharing stayed unchanged. Build 144's completed onboarding exposed no supported replay, so the first-run shortcut comparison remains open. The fixed sample stays at **37/52 (71%)**. [Browser QA](browser/QA.md) · [Onboarding](docs/onboarding.md) · [Fixed sample](docs/qa/acceptance.md)

The local debug-build scale fixture replicated 12,001 captures and one 64 MiB attachment in 110.31 s. Five unchanged exchanges took 0.57 s total. The account-binding prototype passed a controlled Swift 6 fixture with a fake transport. Physical iCloud delivery and account switching remain open.

After Preview 18, the semantic MCP search gained a Space filter by name or stable ID. The source tests exercised the same filter with the packaged macOS ranker and keyword fallback. Both paths combined Space with preference before retrieval. This is available from source and leaves the fixed Resurf comparison unchanged. [Agent guide](docs/agent-guide.md)

Native shared-folder sync now verifies the selected folder inside the Rust helper and anchors directory creation and object publication to a retained directory descriptor. Fixtures covered replacement before the helper call and during publication. A guarded debug run replicated the same 12,001 captures in 117.69 s. Five unchanged exchanges took 0.73 s total. The source change protects the tested write destinations. Replica reads and channel history have separate gaps. [Guarded sync evidence](docs/qa/sync-folder-identity.md)

The public 440M EmbeddingGemma 2 model ran locally on all six recovered synthetic bodies. With the published model-card prefixes and a direct cosine cutoff of 0.75, the two build-144 hits were missing. The largest score was 0.713. The replay remains evidence about the public model and its selected preprocessing. [Embedding replay](docs/qa/embeddinggemma-public-replay.md)

The next fixed checks require a fresh reference onboarding profile, a bounded live microphone save in each app, a visible WidgetKit gallery, live provider configurations, an actual 1.x vault, and two physical Macs for iCloud delivery and account testing. The updater verified the published Preview 18 archive from a Preview 17 version check. Normal installation requires a signed and notarized release. [Fixed checks](docs/qa/acceptance.md) · [Voice](docs/qa/voice-capture.md) · [Widget](docs/qa/widget-gallery.md) · [Updater](docs/qa/updates.md)

## Preview 19 release

[Download Preview 19](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.19). The public tag points to `6efc060`. The 10,923,494-byte ZIP matched the upload and GitHub SHA-256 `5ef33e76e106c98251490651bcdefa06d0a5093f6c882b8eb826958934992d1a`. All seven universal executables passed strict signature checks. The downloaded build passed the guarded folder replacement and recovery, Space-filtered meaning, agent handoff, and local replica tests. Distribution uses ad-hoc signing.

The source passed 154 regular Rust tests, strict Clippy, all macOS preview fixtures, and the four Chromium and Safari fixtures. The native suite exercised the guarded handoff race and carries the existing Share enumeration deprecation warning. The official GitHub download replaced the local Preview 18 bundle, and its three embedded extensions registered at the canonical path. macOS rejected an explicit x86_64 helper launch on this Apple silicon host with `Bad CPU type in executable`. Both slices passed signature verification. Only Apple silicon execution was verified.

**38 of 52 fixed checks now pass (73%).** In both native apps, saving photos from one public X post created one `@NASAHubble` stack with three ordered JPEG captures and their common source URL. Scrollable received the reviewed photo route explicitly. A follow-up confirmed the original CDN rendition matched all three reference dimensions. Chromium source now requests that rendition. Browser discovery on the live post and the reference's single-Link entry flow remain open in Scrollable. [Paired comparison](docs/qa/reference-social.md) · [Fixed sample](docs/qa/acceptance.md)

The Chromium discovery code returned all three original-rendition URLs in numeric order when run on the anonymous X response as inert HTML. The four browser fixtures passed after the update. Active-tab behavior on X and the native pasted-link entry remain open. [Browser QA](browser/QA.md)

## Preview 20 release

[Download Preview 20](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.20). The tag points to `4189e21`. The 11,004,782-byte archive matched the upload and GitHub SHA-256 `536da88fcc691e3bafcdc874aef7822403b4d805c328fe24e57605e8937b0de3`. All seven arm64 and x86_64 executables passed strict signature checks. The re-downloaded bundle passed the MCP and local replica checks and replaced the local Preview 19 bundle. The preview uses ad-hoc signing.

**38/52 paired checks (73%).** The existing grouped-photo check now also covers the native entry path. Both apps accepted the same X permalink in the Library Link editor. Preview 20 found three photos and displayed the choice without a browser extension. Cancel kept the draft and saved nothing. Saving created one Stack with the same post URL, order and original image dimensions. Scrollable kept the test tag on the three photos and the synthetic body was read back on the first capture. The new General settings picker exposed all three choices. [Native comparison](docs/qa/reference-social.md) · [Fixed sample](docs/qa/acceptance.md)

The source passed 155 regular Rust tests, strict Clippy, the complete macOS preview fixture suite, the anonymous HTML replay, and the four browser fixtures. The Share fixture emitted its existing API deprecation warning. The production updater also downloaded the archive from Preview 19 and verified its digest. The grouped-photo save uses the existing Rust transaction and preserves metadata from the Link draft. Advanced receipt behavior and media discovery beyond public X photos remain open. [Capture storage and QA](docs/qa/posts.md) · [Updater](docs/qa/updates.md)

A second paired run compared the media-choice screens. Build 144 showed a roughly 380 × 172-point standalone Link panel. Preview 20 used a native macOS alert and returned to the draft on Cancel. Both ran with an unchecked Remember my choice box and saved nothing. The candidate alert's pixel capture was blank. Its control accessibility and cancellation were verified. [Screen comparison](docs/qa/reference-social.md#media-choice-screen-comparison)

## Preview 21 release

[Download Preview 21](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.21). The tag points to `bb80110`. The 11,010,502-byte archive matched the upload and GitHub SHA-256 `0f4cbd30f7d87615408d2194dbdfc6543de99d3b3d1cd70ac872ccfb7b012f5d`. The production updater downloaded and verified it from Preview 20. All seven universal executables passed strict signature verification. The downloaded bundle passed packaged agent and local replica checks. Distribution still uses ad-hoc signing.

### Capture receipts

Commit `96a804b` adds the note word count and points a mixed reused/new photo receipt at the first new capture. The downloaded app's Library receipt showed **Note · 3 words** and the expected controls for the synthetic reference body. Its timeout elapsed before the tag interaction. In the standalone receipt reached via onboarding, tag, separate capture note, pin and reminder-menu dismissal behaved as observed in build 144. Vault readback confirmed that the original body survived every action. Inline suggestions and exact geometry remain open. [Receipt QA](docs/qa/reference-receipt.md) · [Photo QA](docs/qa/posts.md)

### MCP and checkpoint

Commit `1b7af31` makes plain MCP Get requests with 0 or 51 IDs return the same structured `invalid_input` status observed in build 144. Both accepted 50 repeated IDs. Source passed 156 regular Rust tests, strict Clippy, the native capture and agent fixtures, and the four browser fixtures. The fixed build-144 sample remains **38/52 (73%)**. The latest widget retry reached extension registration only. Both official legacy installer links continued to return HTTP 429. Physical iCloud, live microphone, signed updater installation, onboarding, semantic ranking and provider gaps remain in the ledger. [MCP QA](docs/qa/reference-image-context.md#get-item-count-without-previews) · [Widget QA](docs/qa/widget-gallery.md) · [Fixed sample](docs/qa/acceptance.md) · [Coverage](docs/coverage.md)

### Local artifacts

The re-downloaded application replaced the canonical Preview 20 app. The Preview 21 QA app exited. Its temporary extension registrations, synthetic vaults, archive copies, superseded app and build caches were removed. The local build and QA scratch measured 2,017,504 KiB before removal. The canonical Preview 21 app uses 35,780 KiB and private QA evidence uses 3,360 KiB. The existing orchestration run remains open for parity work.

### Semantic ranking follow-up

On the recovered six-note corpus, the unwanted `bike` result scored 0.343158 and the desired `woodland` result scored 0.128517. A single cutoff cannot preserve the desired result while removing the unwanted one. The probe used the candidate ranker and an isolated cache. Both were removed after the measurement. [Corpus scores](docs/qa/semantic-corpus.md#preview-21-score-inspection)

### CLI replay

Rust Anything 5.1.1 compared the downloaded Preview 21 helper with build 144. The four expanded Find, List and Get projections matched. All four raw responses differed, and build 144 matched its own raw recording in two cases. The run used disposable synthetic vaults. [CLI replay](docs/qa/cli.md#preview-21-replay)

## CLI note creation

Build 144 and the Scrollable source build accepted the same multiline Markdown through `capture create --stdin`. They agreed on the derived heading, description, source app and URL, tag, existing Space, Inbox state, and original Markdown returned by Get. Both rejected an unknown Space with exit 3 and `not_found`. The Rust CLI now shares the MCP note validation and write transaction. The complete Rust suite passed 157 tests, and strict Clippy passed. The fixed sample remains **38/52 (73%)**. [CLI creation QA](docs/qa/cli.md#markdown-note-creation)

## Preview 22 release

[Download Preview 22](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.22). The tag points to `d33e357` and includes CLI creation commit `22f59a0`. The production updater found the release from Preview 21 and reported Preview 22 current. The 11,019,502-byte download matched the upload and the published SHA-256 `ad98db20f1f04ca8d8c1974e51b2414cae0a8fb6aad7d68dde42cf723ccca607`. All seven universal executables passed strict signature validation. The downloaded app passed CLI note creation, packaged MCP and local replica tests. Signing is ad hoc.

The complete native fixture suite also passed with the downloaded Preview 21 helper, including all six local folder phases, simulated voice permission and save, WidgetKit snapshots, onboarding, and browser reader recovery. The suite emitted the existing Share enumeration deprecation warning. These fixtures exercise local behavior. The fixed build-144 sample remains **38/52 (73%)**. [Fixed sample](docs/qa/acceptance.md) · [Remaining gaps](docs/coverage.md)

The verified Preview 22 bundle replaced the canonical Preview 21 bundle and occupies 35,796 KiB. The 1,874,160 KiB release scratch, including the old bundle, compiler outputs and disposable vaults, was removed. The prior Preview 21 native QA scratch was also removed. The active Babysitter state and private QA evidence remain.

## Native social choice

The app now shows a standalone utility panel for single-post media selection. Both apps expose Back and Close separately. On the Scrollable build, Back preserved the draft, Close discarded it, Command–Return saved three photos as one Stack, and Command–L saved one separate link. The three images kept the test tag. The candidate uses a 420-point window with a native title bar and footer Back button. Build 144 uses a narrower Link panel with Back in the header. The fixed sample remains **38/52 (73%)**. [Screen and action comparison](docs/qa/reference-social.md#standalone-scrollable-media-choice)

## CLI versioned updates

CLI Get now exposes the local capture revision. Update accepts description, source application, quote attribution and `--if-version`. Both helpers returned `conflict` and exit 5 for a stale revision. In the synthetic reference vault, version remained 1 after metadata and pin writes. Scrollable advances its local revision on writes and preserves the full capture when a patch is rejected. The complete Rust suite passed 158 tests, and strict Clippy passed. [Versioned update QA](docs/qa/cli.md#versioned-capture-updates)

## Preview 23 release

[Download Preview 23](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.23). Tag `f836e6b` includes the native social panel (`0cf5172`) and CLI update (`6c1d740`). The 11,044,539-byte archive matched the upload and GitHub SHA-256 `79457a1609bb6cb5dbbc97398cd9d0445c08536c235334bffaaea61f8de7a3ab`. The production updater discovered it from Preview 22 and verified the archive. The downloaded bundle passed strict signature checks for seven universal executables, packaged MCP, local replicas, and a CLI metadata update followed by a rejected stale write. Signing remains ad hoc. The fixed sample remains **38/52 (73%)**. [Fixed sample](docs/qa/acceptance.md)

The verified Preview 23 bundle replaced Preview 22 and occupies 35,896 KiB. The temporary GUI app exited and its extension registrations were removed. The build and QA scratch measured 1,882,904 KiB before removal, including disposable vaults, compiler outputs and the superseded bundle. The project retained the active orchestration journal and existing private QA evidence.

## Preview 24 release

[Download Preview 24](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.24). Tag `78d8a99` includes grouped receipt commit `bc053ed`. The 11,081,599-byte archive matched the upload and GitHub SHA-256 `c7c7642bddb11679388d2842902cb4e553b33569441b8c4d66ede600802f2d6e`. The production updater downloaded it from Preview 23 and verified the digest. All seven universal executables passed strict signature checks. The downloaded bundle passed packaged MCP and local replica tests. Signing remains ad hoc.

Both apps showed **3 saved to Inbox**, stored the receipt tag on all three photos and selected all three in Inbox from the receipt. Scrollable applies receipt edits to newly saved IDs in one Rust transaction. The native fixture exercised undo and a batch with one reused photo. A Rust test confirmed rollback if any member's revision changed. The suite passed 159 Rust tests and strict Clippy. Opening a receipt from during Scrollable onboarding returned to the tutorial, and skipping onboarding cleared the pending selection. Batch pin, reminder and undo remain open in the reference app. The fixed sample remains **38/52 (73%)**. [Paired receipt QA](docs/qa/reference-social.md#preview-24-grouped-receipt) · [Fixed sample](docs/qa/acceptance.md)

The verified Preview 24 bundle replaced Preview 23 and occupies 36,056 KiB. The temporary app stopped, its extension registrations were removed, and 1,902,860 KiB of scratch was removed. The active orchestration journal and private QA evidence remain.

## Grouped receipt follow-up

Build 144 pinned all three photos from the receipt. Starred counted three, and Command–Z in Inbox left them pinned. The reminder menu was opened and canceled. The Scrollable onboarding fixture passed three cases for a pending receipt selection. It retained the selection when opening the current vault, cleared it when opening a different vault, and retained it after a failed open. Foreground verification of the revised onboarding handoff and paired reminder scheduling remain open. **38/52 fixed checks pass (73%).** [Paired receipt QA](docs/qa/reference-social.md#group-pin-and-onboarding-follow-up)

## Preview 25 release

[Download Preview 25](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.25). Tag `e3e3828` includes the onboarding handoff (`4b8cc1e`), grouped CLI history sorting and import (`d8e3365`), and MCP link reads (`faa21e6`). The 11,082,918-byte ZIP matched the upload, GitHub digest and production updater download from Preview 24. SHA-256 is `665280740b867d7e5b2f68eafce2b9f54230ca3fbd2a38dba1c66fb42ee822a8`. All seven universal executables passed strict signature validation. The preview is ad-hoc signed.

The downloaded helper passed packaged MCP and local replica checks. It returned the same 50 original Markdown bytes as build 144 through MCP resource and tool reads. CLI Find and List matched capture order across all 24 timestamp cases. The Rust suite passed 161 tests with three opt-in cases ignored, strict Clippy passed, and the four browser fixtures passed. Craft Anything 0.6.1 and Rust Anything 5.1.1 remain the latest stable releases. [MCP links](docs/qa/reference-handoff.md#reading-imported-links) · [Date order](docs/qa/sort-history.md#resurf-2160-cli-follow-up)

In a fresh test bundle, **Skip to library** opened Inbox with all three photos selected after opening their receipt. All three were pinned. The fixed sample remains **38/52 (73%)**. Notification Center and desktop controls still did not expose the live WidgetKit gallery. [Grouped receipt](docs/qa/reference-social.md#group-pin-and-onboarding-follow-up) · [WidgetKit](docs/qa/widget-gallery.md#preview-24-follow-up) · [Fixed sample](docs/qa/acceptance.md)

The complete macOS fixture suite passed, including the onboarding receipt regression, six local folder phases, simulated voice recovery, WidgetKit snapshots and updater staging. The Share enumeration emitted its existing deprecation warning. The GitHub download replaced the canonical bundle and occupies 36,052 KiB. Its three extensions registered at that path. CleanOS verified removal of the release scratch, whose `du` reading before removal was 1,958,588 KiB. Available space on the data volume increased by 1,897,624 KiB over that interval.

## Guarded sync and reference updater follow-up

Build 144 **Check now** reported that version 2.16.0 was current. Scrollable discovered and verified Preview 25 from Preview 24. Installation remains open, so the fixed sample stays **38/52 (73%)**. [Update checks](docs/qa/updates.md#build-144-and-preview-25-discovery)

The current source anchors incoming capture, Space, Area and blob reads to opened replica directories during guarded macOS sync. The swap test verifies that a scan continues to read its original directory. A separate local peer imported a capture, its verified attachment, a Space and an Area. The Rust suite passed 163 tests and strict Clippy passed. The 12,001-capture debug exchange passed separately. Same-path channel reuse and physical iCloud checks remain open. [Replica evidence](docs/qa/sync-folder-identity.md#guarded-replica-reads-after-preview-25)

## Smart Spaces

Both native apps saved a search as a Smart Space, restored its criteria after leaving the view, and offered Save or Revert after an edit. Scrollable combined a query with an Area and returned the newly captured match after navigation. The Rust suite passed 165 tests and strict Clippy passed. Schema 18 stores Smart Spaces in the local vault and its backups. Local replica exchange copies captures independently of view definitions. More reference filters and sidebar appearance remain open. **38/52 fixed checks pass (73%)**. [Smart Space comparison](docs/qa/smart-spaces.md)

## Preview 26 release

[Download Preview 26](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.26). Tag `35ae750` includes Smart Spaces (`e80fb8f`) and guarded replica reads (`9fba5e9`). The 11,285,674-byte ZIP matched the upload, GitHub digest, and the production updater download from Preview 25. SHA-256 is `c66664e86c340b2881f34c4d334426729f6f448481a3ac4fa33cb6b546628876`. All seven universal executables passed strict signature validation. The preview is ad-hoc signed.

The downloaded build passed packaged MCP and local-replica tests. A disposable vault created by the actual Preview 25 helper upgraded from schema 17 to 18, preserving capture identity, preference, Space membership and exact attachment bytes. Backup and restore retained the Smart Space definition. Older Scrollable builds cannot open an upgraded vault. Rust Anything 5.1.1 matched all four projected reads and all four pin transitions. The four complete read responses differed. [Fixed checks](docs/qa/acceptance.md) · [Smart Spaces](docs/qa/smart-spaces.md)

The complete macOS fixture suite and four browser fixtures passed. The downloaded canonical bundle measured 36,984 KiB and its three extensions registered. CleanOS removed the release scratch and its superseded app, test apps, vaults and compiler outputs. `du` measured 2,056,644 KiB before removal.

## Saved status and date criteria

The current source adds Untagged, Unopened, Has Note, Has Comments, Has Reminder, Today and an inclusive calendar range. In a foreground fixture, Has Comments plus the date range selected the one commented capture. Return saved the view, and a fresh helper read returned the same filters. The 15 focused Rust tests and strict Clippy passed. A reference-only receipt rename attempt saved a synthetic note without showing a receipt. The fixed sample remains **38/52 (73%)**. [Saved filters](docs/qa/smart-spaces.md#status-presence-and-date-filters-after-preview-26)

## Preview 27 release

[Download Preview 27](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.27). Tag `d310af2` includes `0f5f235` for saved status and date filters. The 11,360,191-byte ZIP matched the upload, GitHub and the production updater download from Preview 26. SHA-256 is `35703459c9dbb86ff402ebd0d23ddd148b1e28ae597ff7c33ca4c76d8f2ab40c`. All seven universal executables passed strict signature validation. The downloaded helper passed the packaged MCP and local replica checks. It reapplied the saved foreground fixture to list, count and selection. The Rust suite passed 166 tests and the native capture fixtures passed. The canonical bundle occupies 37,296 KiB and uses ad-hoc signing. The fixed sample remains **38/52 (73%)**.

The three extensions registered at the canonical bundle. CleanOS verified removal of Preview 27 build and test scratch, which measured 1,951,684 KiB before cleanup.

## Receipt title editing


The source app now edits a single capture's title directly from its receipt. The foreground test opened the editor by click and with Up while the receipt input had focus. Return committed the edit and Escape canceled without dismissing the receipt. The native fixture passed undo and stale-edit checks against the versioned Rust write. Build 144's release notes describe the shortcut, but its live rename and cancellation remain open. **38/52 fixed checks pass (73%)**. [Receipt QA](docs/qa/reference-receipt.md#title-editing)

## Inline images in notes

The native note and Markdown editor accepts a pasted or dropped image and offers Small, Medium and Full width. The editor derives the default note title from the first text line. The Rust save commits the marker and file together. Four focused tests exercised validation, replacement, backup and restore, Scrollable CSV export and import, replica exchange, and preservation of an imported Markdown original. The native fixture verified paste, undo and redo, size rendering, managed-file boundaries, and a Unicode highlight that survived a note edit and reopening. The full Rust suite passed 170 tests with three opt-in cases ignored. Strict Clippy passed.

The build 144 note editor and slash menu were inspected in an unsaved draft. A pasted synthetic HTML image appeared in the accessibility tree, but the width controls did not appear. The draft was cleared. The publisher lists paste, drop and three width choices. A native bitmap paste, drop, width selection and saved-note reopen still need a paired run. Scrollable currently supports one managed image per note. **38/52 fixed checks pass (73%)**. [Build 144 release notes](https://resurf.so/changelogs)

The installed Craft Anything CLI and its direct MCP handshake reported 0.6.1, matching the publisher release. The MCP connection exposed in this chat reported 0.6.0. Rust Anything 5.1.1 remains the latest publisher release and prior comparisons used it for behavioral replay. [Craft Anything release](https://github.com/storytold/craft-anything/releases/tag/v0.6.1) · [Rust Anything release](https://github.com/erkamyaman/rust-anything/releases/tag/v5.1.1)

## Preview 28 release

[Download Preview 28](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.28). Tag `4ecfa22` includes inline images (`e31e326`) and receipt title editing (`cd71a7b`). The 11,617,278-byte ZIP matched the upload, GitHub digest, and production updater download from Preview 27. SHA-256 is `32cf94c344c7d6e53562005a36cc9a82b71680941cb0fbc7f25a8f22cffb1fe8`. All seven universal executables passed strict signature validation. The app uses ad-hoc signing.

The downloaded helper passed packaged MCP and local-replica tests. MCP Get returned the note and its image URI. MCP Read returned the exact managed PNG. The full macOS fixture suite completed, including the native highlight test. A separate native rerun verified image undo and redo. All four browser fixtures passed. Rust Anything matched four normalized CLI reads and the pin lifecycle for a native build 144 fixture. All four raw read responses differed. Using a CSV-created candidate first exposed a separate creation timestamp difference. CSV import retained seconds and the native import retained the original milliseconds.

SystemUIServer and Notification Center access timed out, leaving the live widget check open. The fixed sample remains **38/52 (73%)**. The next paired checks need a visible widget gallery, a fresh build 144 onboarding profile, or a provider run that exposes independent suggestion acceptance. Physical iCloud checks require a second Mac. Notarized distribution requires Developer ID credentials. [Fixed checks](docs/qa/acceptance.md) · [WidgetKit](docs/qa/widget-gallery.md) · [AI suggestions](docs/qa/local-provider.md)

The downloaded canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 37,912 KiB, and all three extensions registered there. CleanOS verified removal of the Preview 28 scratch tree. Its `du` measurement before cleanup was 2,805,648 KiB. The ongoing Babysitter journal occupies 68 KiB. The prior 601-byte Share test PDF still has an open mapping in the user's existing Preview process.

## Search capture type choices

With zero active captures in build 144, opening Search listed Note, Quote, Color, and Link as its first type actions. Selecting Note added a removable Type, Note control and showed the no-matches view. Clearing filters restored the starting state. The Scrollable source surfaces those four choices when the current view has no captures. In a populated view it orders the available types by count before the text and type filters, with alphabetical ties. The query, Space, Area and type selection use the existing vault filters. A populated foreground comparison and closer search layout remain open. **38/52 fixed checks pass (73%)**. [Build 144 release notes](https://resurf.so/changelogs)

The native model fixture loaded the type choices and filtered its visible results to one image. The Rust fixture checked the ordering with a one-item page, no text matches, and an out-of-scope capture. The full Rust run passed 171 tests with three opt-in cases ignored. Strict Clippy and the final macOS typecheck passed.

In a foreground comparison, both apps had two synthetic notes and one quote. Build 144 listed Note, Quote, Color, and Link, including the latter two defaults with no matching captures. The first Scrollable build offered Note and Quote. The revised build adds the missing defaults after populated types and keeps the selected type visible and removable after Escape dismisses Search. In both apps, selecting Quote and dismissing Search left one capture. Removing the filter restored three. Scrollable uses a horizontal button row. Build 144 uses the search panel's action list and a separate active filter. This check covers type selection and clearing. The fixed sample remains **38/52 (73%)**. The three reference fixtures were moved to recoverable Trash.

## Preview 29 release

[Download Preview 29](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.29). Tag `5fa5136` includes frequency-sorted type choices (`f6dcbee`) and filter retention after Escape (`f49d444`). The 11,670,159-byte archive matched the uploaded ZIP, GitHub metadata, and the production updater download from Preview 28. SHA-256 is `c4d89a0e6c98301202f590c7cb09a909a9c1d8ed67258b800111c7bdc31faa9b`. Immediately after publishing, the updater feed did not offer the release. A later read found it and verified the download. The seven universal executables passed strict signature validation. Packaged MCP and local replica checks passed. The app uses ad-hoc signing.

The live build-144 quote receipt exposed no title editor after pressing Up in the filing field. The fourth synthetic capture was moved to recoverable Trash. Build 144 ended with zero active captures and 45 Trash entries. The fixed sample remains **38/52 (73%)**. [Receipt evidence](docs/qa/reference-receipt.md#title-editing) · [Fixed checks](docs/qa/acceptance.md)

The downloaded canonical bundle occupies 38,240 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`. All three extensions registered there. CleanOS verified removal of the build, fixture vault, and archive scratch tree, whose `du` reading was 881,212 KiB before cleanup.

## Inline image paste in Preview 29

In the foreground, copying a synthetic 480 × 240 PNG in Finder and pressing Command–V in the Scrollable Note editor inserted the image. The size menu exposed Small, Medium, and Full. After choosing Medium, Preview showed the attachment. Saving derived the title from the first text line after the image. Reopening the note showed the attachment and text. The Rust helper returned the Medium marker and managed PNG. The stored PNG retained the 480 × 240 dimensions.

In build 144's Library Note editor, the same Finder file paste enabled Save but did not visibly render the image or expose size controls. The Preview selection and Copy commands yielded no paired bitmap result. Both reference drafts were cleared, and no reference capture was saved. This run verifies Scrollable's Finder paste, Medium selection, save, and reopen. Direct bitmap paste, drag-and-drop, and paired width geometry remain open. **38/52 fixed checks pass (73%)**.

The released receipt reported 11 words for a four-word note with an image. Current source excludes standalone managed image markers from the word count. The native media and agent suite passed, including a real PNG with four words and a real PNG with no words. CleanOS verified removal of the isolated app state, vault and test outputs. The locally retained PNG fixture is `qa-private/fixtures/preview29-inline-qa-prism.png`, 1,654 bytes. Preview still holds a mapping to the closed document. Its SHA-256 is `83e19c1f2cb913c80e61ffff0856e314e12f0534296ef716055647c0c239e648`.

## Reference note properties and color controls

The publisher describes note properties under the title. In build 144, pasting a leading Markdown block with `Project` and `Rating` produced ordinary editor content, including a level-two heading. The plain note's opened editor, inspector, Markdown shortcuts, and capture actions exposed no property editor. The synthetic note was moved to recoverable Trash. The Library returned to zero active captures. The reference toolbar exposed a Color filter, but clicking it in an empty Library did not display color options. Property entry and the populated color filter remain open. [Release history](https://resurf.so/changelogs)

## Repeated color sampling

The publisher documents an **Already saved** receipt when a screen color is sampled again. Scrollable's menu bar and global picker now use the same Rust operation. It normalizes the sampled hex value, looks for the oldest active matching Color capture, and reuses it without changing title, pin, or other metadata. The transaction makes simultaneous samples share one capture. A color found only in Trash can be captured again. The sampler discards its result if the active vault changes before it saves. The confirmed Rust tests covered invalid input, modified titles, Trash and concurrency. A paired live eyedropper comparison remains open. **38/52 fixed checks pass (73%)**. [Publisher capture guide](https://resurf.so/guides/screenshots)

The full Rust suite passed 173 tests, with three opt-in tests ignored. Strict Clippy passed. The native media and agent fixtures passed, including reuse of one capture ID, the **Already saved** receipt, and no write after switching vaults.

## Preview 30 release

[Download Preview 30](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.30). Tag `efb9516` includes repeat-color capture (`ee5be1e`) and the inline-image receipt count fix (`b21f43e`). GitHub and the production updater returned the same 11,672,749-byte archive as the upload. SHA-256 is `608b48474b0102c33552356d0e125b36b1583d72211282ba3ff3c93ec25717f8`. The ad-hoc-signed archive passed strict verification for seven universal executables. The downloaded helper passed the packaged MCP and local replica suites. The fixed sample remains **38/52 (73%)**.

The downloaded canonical bundle occupies 38,244 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`. The Share, WidgetKit and Safari extensions registered there. CleanOS verified removal of the 2,095,204 KiB build and QA scratch tree.

## Saved color cards and reader

The current source displays the sampled sRGB value on the Library card and in its reader. The reader shows the hex value and offers Copy Hex. Renaming a Color capture leaves its swatch unchanged because the value is read from its saved body. A disposable foreground fixture showed the renamed Copper swatch, `#B46E42`, and Copy Hex's **Copied** state. The native media fixture verified the three sRGB components, rejected malformed values, and kept the swatch after renaming. Packaged MCP and local replica fixtures passed with the Preview 30 helper.

In Resurf build 144 the app-targeted Command–Shift–C test did not open the global picker. Search exposed a Color type filter, while a text search for `color` did not offer an eyedropper command. No reference capture was created. The live reference swatch layout, actual clipboard readback, and populated color filtering remain open. **38/52 fixed checks pass (73%)**. [Publisher capture guide](https://resurf.so/guides/screenshots)

## Preview 31 release

[Download Preview 31](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.31). Tag `7c403fd` packages the saved-color cards and reader from `209844c`. The 11,715,881-byte ZIP matched the uploaded bytes, GitHub's digest, and the production updater download from Preview 30. SHA-256 is `aef258ecaee087f05ccb3d91ad44166c78a2e0d7ac890b6d923ea96a300e06d3`. All seven universal executables passed strict signature verification. The app uses ad-hoc signing.

The downloaded helper passed packaged MCP and replica suites. The native media fixture passed. Rust Anything 5.1.1 replayed four paired reads against build 144 after importing a synthetic native vault. The four projected candidate responses matched. All four raw candidate responses differed, and the reference matched three of its four raw recordings. The fixed sample remains **38/52 (73%)**. [Fixed checks](docs/qa/acceptance.md)

The native Preview 29 updater found and downloaded Preview 30. Finder and Apple Archive Utility preserved quarantine. Finder started the extracted process, but a usable Library window was never observed, and Gatekeeper assessment rejected the app. No security settings were changed. Build 144 Settings lists Quick Capture, Screenshot and Voice shortcuts, but no dedicated Color shortcut. The app-targeted Quick Capture key did not open its global panel. [Updater QA](docs/qa/updates.md#preview-29-to-preview-30-native-download-and-launch)

The canonical app and all three registered extensions are under `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (38,456 KiB allocated). CleanOS verified removal of the Preview 31 build and QA tree, measured at 1,061,156 KiB before cleanup.

## Imported image color palettes

Rust now keeps the bounded color JSON from new native imports in the vault and exposes it to agents through MCP Get and Read. In the paired synthetic backup, all six palettes matched build 144 on JSON MIME type, reported size and original bytes. The test covers backup, local replicas, unchanged retry, changed-source rejection and CSV's original image. Existing imports keep their prior captured data. The full Rust suite passed 174 tests with three opt-in tests ignored. Strict Clippy passed. **38/52 fixed checks pass (73%)**. [Palette QA](docs/qa/mcp-attachment-metadata.md#imported-image-palettes)

## Preview 32 release

[Download Preview 32](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.32). Tag `e5969ee` includes imported palettes (`913ce8d`). The 11,719,141-byte ZIP matched the upload, GitHub's digest and the production updater download from Preview 31. SHA-256 is `da9a80896d777682a145d1ae9ed138cd25cf3f005f675bb39061515fc6ef1a83`. The downloaded universal app passed strict verification for seven executables. The downloaded helper passed packaged MCP and local replica checks and matched all six reference palette readings. The app uses ad-hoc signing. The canonical app occupied 38,476 KiB and registered all three extensions.

The packaged Preview 31 search helper reproduced the existing single-word results. In five extra phrase probes it returned all six bodies, even for the negative control. Reference CLI search still reports meaning not ready for the isolated material. A fresh paired phrase comparison remains open. **38/52 fixed checks pass (73%)**. [Semantic corpus QA](docs/qa/semantic-corpus.md#preview-31-phrase-follow-up)

## Imported OCR and PDF text

Current source keeps native backup OCR and extracted PDF text as managed attachments. If a file capture carried no separate note, its extracted text also feeds the existing search index. MCP Get advertises the original text resource and Read supplies its bytes as text. Build 144 and Scrollable returned the same 2,789-byte synthetic PDF text and the same empty image OCR text. A separate nonempty OCR fixture passed search, MCP Read, backup and local replication. [Derived text QA](docs/qa/mcp-attachment-metadata.md#imported-ocr-and-pdf-text)

## Acceptance gates after the Preview 32 checks

The fixed sample remains **38/52 (73%)**. The two remaining onboarding checks need a disposable first-run build 144 profile and a final-screen decision about the reference trial and license actions. Data settings showed no library switch. A fresh semantic run needs the build 144 index to read the exact recovered corpus. The reference controls reported the meaning model absent and threshold 0.75, while the CLI reported `not_ready` for the isolated backup.

Physical sync and account isolation still need a second Mac. The four cloud provider setup checks within the single provider acceptance row need test credentials, and the paired AI suggestion check needs a reference flow that exposes independent acceptance per capture. Both official legacy installer links returned HTTP 429. Widget invocation and the paired microphone cases remain open. The native updater reached Finder extraction but a usable restart remains unverified.

## Preview 33 release

[Download Preview 33](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.33). Tag `88b3473` includes MCP and search for imported OCR and extracted PDF text (`23267e8`). The 11,727,374-byte ZIP matched the upload, GitHub's digest and the production updater download from Preview 32. SHA-256 is `552acb04ebeab7344039442fcf8ba233e00ecb109f1bce7b76cb0610b1b64aeb`.

The download passed strict verification for seven universal executables, packaged MCP, local replica exchange, and the paired extracted-text read. The source passed 174 Rust tests and strict Clippy. The separately downloaded Preview 9 helper passed the older-history migration check. The ad-hoc signed canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 38,496 KiB. All three extensions registered there.

The downloaded app also opened its native Library. At the same 1280 × 800 point size, both apps showed the five main destinations, central empty-state action and footer controls. The toolbar groups, empty artwork and sidebar geometry still differed. **38/52 fixed checks pass (73%)**. [Screen comparison](docs/qa/visual-comparison.md#preview-33-empty-library)

## Library AI Actions entry point

Build 144's empty Library offers AI Actions. Its setup panel opens AI settings. Scrollable now offers the toolbar control without a capture and opens AI settings directly. The selected-capture action still opens the existing review sheet. The intermediary reference panel remains a visual difference. [AI Actions QA](docs/qa/local-provider.md#empty-library-control)

The isolated native run opened Settings → AI from an empty Library and showed both enable switches off. No provider request ran. Swift typechecking passed. The two opt-in 12,001-capture replica tests passed with a 64 MiB attachment. Initial publication took 108.88 seconds without a folder guard and 118.08 seconds with it. Five unchanged checks took 0.59 and 0.73 seconds, respectively.

CleanOS verified removal of the Preview 32/33 release and test tree after the final native check. It also verified removal of the Preview 31 tree. The task removed an older empty capture-test vault. The canonical Preview 33 app and private synthetic QA evidence are retained. The active Babysitter journal remains available for the parity milestone. Two earlier scratch paths remain referenced by pre-existing macOS processes: the Share test PDF by Preview and a 96-byte browser localization file by Notification Center.

## Library search by color

Resurf 2.16.0 (144) was populated with two synthetic PNGs. Search offered a color action for `#E63D2F`. Selecting it narrowed the Library to the coral PNG and selected Best match. Escape left the chip active. Removing it restored both images and Newest first. Both synthetic captures were moved to recoverable Trash.

Scrollable now offers hex search in the Library and in the Filters menu. The active chip can be removed and saved to a Smart Space. Rust combines the color with existing filters before paging and ranks the closest results. It uses saved swatches, preserved import palettes, or an ImageIO thumbnail of the managed original on macOS. MCP Find accepts the same color constraint. On a fresh connection the implementation reads managed images as needed. Multi-image posts use the primary attachment. The exact reference palette algorithm and its tolerance remain unverified. **38/52 fixed checks pass (73%)**. [Comparison](docs/qa/smart-spaces.md#hex-color-filters)

## Preview 34 release

[Download Preview 34](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.34). Tag `0afe81c` includes color search (`6afc335`) and the empty-Library AI Actions route (`96d41e7`). The 11,828,530-byte ZIP matched the upload, GitHub digest and production updater download. SHA-256 is `09a4ec03c2e6e5143c513344112402269c9951979d475816a38a44461b78d109`. All seven ad-hoc-signed universal executables passed strict verification. The downloaded MCP and local replica tests passed.

Preview 34 matched the observed reference apply, filter retention and clear behavior for coral. The toolbar's hex entry filtered Navy. Saving it as a Smart Space reopened the same filtered result, and packaged MCP returned only Coral for the coral hex. The Rust run passed 177 tests with three opt-in cases ignored. The final focused fixtures and strict Clippy passed. A cold debug helper returned a 60-item page and full count for 250 managed 160 × 100 PNGs in 78 ms on this Mac. Larger or higher-resolution image searches have not been measured.

The downloaded local app occupies 39,008 KiB and all three extensions registered. CleanOS removed and verified the color-filter build and QA tree. The fixed acceptance sample remains **38/52 (73%)**. [Color QA](docs/qa/smart-spaces.md#hex-color-filters)

## Meaning-search result filtering

Build 144 indexed six complete synthetic notes at its default similarity threshold. The native Library returned one result for each of four related phrases and none for the negative phrase control. Preview 34's native ranker returned all six notes on each phrase. The updated ranker checks minimum Apple embedding scores and admits borderline sentence results when the note has supporting word evidence. The production Swift helper returned the same result counts across all eleven probes on the exact six backed-up note bodies. Replaying the earlier truncated corpus still matched five of six observations, with one extra `bike` result. The fixed sample remains **38/52 (73%)**. [Paired search QA](docs/qa/semantic-corpus.md#build-144-live-rerun-with-six-complete-notes)

## Preview 35 release

[Download Preview 35](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.35). Tag `cb2fbc0` includes meaning-search filtering (`75ef8d3`), synchronized extension versions (`7f48b27`) and restored onboarding shortcut feedback. The 11,827,571-byte ZIP matched the upload, GitHub digest and production updater download. SHA-256 is `bb997ae1480d5f76a9b74faddab7eac5aa20df00e00e985dde7c3d89e8f60122`. All seven universal executables passed strict ad-hoc signature verification. The downloaded app replaced the canonical local bundle and all three extensions registered.

The 177-test Rust run and strict Clippy passed. The downloaded app's MCP and local replica smoke tests passed. Rust Anything 5.1.1 matched all four projected CLI reads with build 144 on the named synthetic note. All four raw outputs differed. The full backup probe reported four rejected captures, including a video with registered preview files, two anchored annotations, and a link with reader sidecars and product metadata.

## Video backup import

The Rust importer now keeps the build 144 MP4 and three registered video preview sidecars. The mixed synthetic backup imported 51 of 54 entries, up from 50 in Preview 35. MCP matched the four source file digests and returned the exact preview bytes and MIME types. The native Library and widget snapshot use the imported thumbnail. The two annotated captures and link with reader sidecars remain open. [Import coverage](docs/resurf-vault-import.md#resurf-2x-folder)

## Preview 36 release

[Download Preview 36](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.36). Tag `e91ae76` includes video backup import (`5bd04a8`). The 11,835,147-byte ZIP matched the upload, GitHub digest and production updater download. SHA-256 is `ab178e4ad02b65a5f9e32fe778405674ccbb443a2365e4b2567d8784a07a87a3`. The downloaded app passed strict verification for seven universal executables and packaged MCP and local replica checks. The Rust run passed 178 tests with three opt-in cases ignored. The full native fixture suite also passed with the Preview 35 helper after fixing that runner's display-sort bundle path (`4fc962e`).

## Imported annotations and offline links

The Rust importer now retains note and PDF highlight text and PDF page numbers. The native readers resolved the exact imported Unicode note passage and page 71 PDF passage. Ambiguous quotes remain visible without a jump target. The native vault importer also retained the link's exact 1,123-byte offline article after restoring the capture from Trash. Preview and import accepted all 54 records in this synthetic backup. A retry skipped all 54. The fixed acceptance sample remains **38/52 (73%)**. [Import behavior and limits](docs/resurf-vault-import.md#resurf-2x-folder)

## Preview 37 release

[Download Preview 37](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.37). Tag `041a4ec` contains the annotation and offline link importer (`eb13489`). The 11,844,659-byte ZIP matched the upload, GitHub digest and production updater download. SHA-256 is `211006529f9b33ab6efb74d6310f8987ec4ebec8329d26aa5cae87d4e4db0fe3`. The downloaded app passed strict signatures for all seven universal executables and packaged MCP and local replica checks. Its helper previewed and imported all 54 synthetic records, skipped all 54 on retry and returned the original offline text through MCP. Rust passed 179 tests with three opt-in cases ignored. Strict Clippy, the focused native PDF and note regressions, and native resolution of both imported highlights passed. The downloaded app opened a disposable empty Library and displayed all five capture choices in its native picker. This local launch used the verified extracted bundle.

CleanOS verified removal of the release, QA and isolated launch scratch. The canonical Preview 37 app occupies 39,076 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`, and all three extensions registered. A 2,428 KiB private fixture containing the four original import cases remains at `/Users/michaelwong/Developer/Scrollable/qa-private/fixtures/build144-reader-import-cases.zip`. The earlier 68 KiB Babysitter journal remains active. Two older 8 KiB scratch directories remain mapped by Preview and Notification Center, as recorded above.

The fixed **38/52 (73%)** sample still has open onboarding, meaning search, microphone, provider, legacy import, widget, updater restart and physical iCloud checks. Local replica tests cover the single-Mac path. The downloadable app remains an ad-hoc signed preview.

## Words and Meaning in Library search

Build 144 exposes Words and Meaning toggles after a semantic result appears. Scrollable now offers the controls in its native Library with separate result counts. Rust excludes word matches from the meaning-only subset and applies the same active filters and rank order across pages. A new query restores both sources. These controls do not change the fixed corpus or its one remaining `bike` difference. [Search controls and comparison](docs/qa/semantic-corpus.md#words-and-meaning-controls)

## Preview 38 release

[Download Preview 38](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.38). Tag `fe67848` includes Library source filters (`c93c592`). The 11,874,576-byte ZIP matched the upload, GitHub digest and production updater download. SHA-256 is `52f6a59121e144595b93c57f3c99fb68c9fbc0a3eec36f68bff6902653cec690`. All seven universal executables passed strict ad-hoc signature verification. Downloaded MCP and local replica checks passed. Rust passed 179 tests with three opt-in cases ignored. Strict Clippy and the native Library regression passed.

In downloaded Preview 38, a disposable two-note vault showed `1 by words, 1 by meaning` for `bike`. Words-only and meaning-only each displayed the expected capture. The canonical app occupies 39,204 KiB and all three extensions registered. CleanOS verified removal of the Preview 38 compiler outputs, archives and test vault. The fixed acceptance sample is still **38/52 (73%)**. [Search comparison](docs/qa/semantic-corpus.md#words-and-meaning-controls)

## Video hover previews

Build 144 Appearance showed Scrub and Play for video covers, with Scrub selected. Scrollable adds both modes, reads imported preview strips on hover and generates frames from standalone managed videos with AVFoundation. The native movie fixture passed frame generation, strip cropping, malformed metadata rejection and reader playback. The same reference session verified that Up opens the saved movie title field, Return commits, and Escape abandons a second edit. The synthetic movie was moved to recoverable Trash and the reference Library returned to zero active captures. [Video QA](docs/qa/movie-resume.md#library-video-previews) · [Receipt QA](docs/qa/reference-receipt.md#title-editing)

## Preview 39 release

[Download Preview 39](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.39). Tag `0802e33` includes Library video hover previews (`e32beb7`). The 11,959,103-byte archive from GitHub matched the locally published archive, the updater download, and GitHub's SHA-256 `bbe5718dd3cc9d6eab6e2a26ecaafc700a326112fc7e762abe93405c2110ec07`.

The extracted download passed strict ad-hoc signature and architecture checks for all seven universal executables. The canonical local app passed packaged MCP and replica checks. The native movie fixture verified frame generation, strip validation and reader reopening. All three extensions registered under `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (39,604 KiB allocated). CleanOS removed and verified the Preview 39 release, build and QA scratch. **38/52 fixed checks pass (73%)**. Foreground pointer comparison of the two hover modes remains open.

## Library click preference

Build 144 opened a note on one click and selected it on Command-click. Scrollable now defaults to **Single click** and offers **Double click** in Appearance. Foreground packaged checks passed for default opening, Command-click multiselection, single-click selection in Double click mode, and double-click opening. The fixed acceptance sample remains **38/52 (73%)**. [Library click QA](docs/qa/library-organization.md#library-card-opening)

## Preview 40 release

[Download Preview 40](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.40). Tag `b1ce9a4` includes the Library click preference. The 11,970,433-byte download matched the uploaded archive, GitHub metadata, and the production updater download from Preview 39. SHA-256 is `08204d0dde12e60374665b56a231335b75e89ba64b0ae0e41003165a5f435400`.

The downloaded app passed strict signature and architecture checks for all seven universal executables. Packaged MCP and local replica checks passed. The native display fixture passed click routing, sort, and search checks. The ad-hoc-signed canonical bundle occupies 39,660 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`. All three extensions registered there. CleanOS verified removal of the release scratch, test app processes, compilers, archives, and disposable vaults. A pre-existing Preview process still maps the earlier synthetic Share PDF in its 8 KiB scratch directory.

The fixed acceptance sample remains **38/52 (73%)**. Next comparisons include the rest of Appearance, the first-run tutorial, WidgetKit invocation, meaning search, and live voice. Physical iCloud remains unverified on this single Mac. Legacy import still requires a genuine legacy archive, and the four cloud-provider checks require test credentials. The installed Craft Anything CLI is 0.6.1. The MCP session in this chat still reports 0.6.0. Rust Anything 5.1.1 supplied the earlier behavioral replays.

## Library layout and card appearance

Scrollable now exposes default layout, Use everywhere, list density, card size and spacing, and independent title visibility for Justified. The packaged foreground run verified the shared settings in both directions, per-view override retention and reset, and the Compact list choice. The fixed acceptance sample remains **38/52 (73%)**. [Appearance QA](docs/qa/library-organization.md#library-appearance-settings)

## Preview 41 release

[Download Preview 41](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.41). Tag `9a6de28` includes the new Appearance controls. The 12,007,255-byte download matched the published archive and GitHub's SHA-256 `b6ad05fe47ac84325140546e9ba0e8c93d91ef820dd966f460337f1a20120776`.

The downloaded app passed strict ad-hoc signature checks for seven universal executables, packaged MCP, and local replica exchange. The native Display fixture passed. All three extensions registered from the canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (39,916 KiB allocated). CleanOS verified removal of the Preview 41 build, archives, compiler caches, and test vaults. Compact row measurements, reference double-click interaction, and the remaining Appearance controls are open.

## Meaning-search calibration check

Measured the two stored `bike` runs with Apple's English word and sentence embeddings. Both cases had the same best word score. The complete note, which both apps should return, had the lower sentence score. A cutoff on these features would lose that valid result first, so the ranker stays unchanged. The fixed sample remains **38/52 (73%)**. CleanOS verified removal of the measurement scratch. [Score results](docs/qa/semantic-corpus.md#single-word-score-follow-up)

## Preview 41 agent replay and legacy download recheck

Rust Anything 5.1.1 replayed four public CLI reads against build 144 and the downloaded Preview 41 helper. The synthetic source imported one note with its original ID. The matching find, empty find, one-item list, and Get matched on all documented comparison fields. All four raw response envelopes differed. The reference replay matched its own recording in all four cases. CleanOS verified removal of the downloaded test tool, vault copies and replay scratch. [Replay method](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

Both official legacy installer routes again returned HTTP 429. Direct legacy import still needs a genuine fixture or installer. [Publisher migration guide](https://resurf.so/blog/migrate-from-resurf-1)

## Inbox, Later, and Archive layout

Build 144 offers List and Masonry in its Inbox layout popover. Scrollable now offers the two modes in Inbox, Later, and Archive. The packaged test switched both directions, retained the Inbox override across navigation, and confirmed the reader displayed the correct synthetic capture in each view. The fixed acceptance sample remains **38/52 (73%)**. [Inbox layout QA](docs/qa/library-organization.md#inbox-layout)

## Preview 42 release

[Download Preview 42](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.42). Tag `673bc63` includes Inbox layout controls. The 12,019,713-byte download matched the upload and GitHub's SHA-256 `4036d7856895bf8913778eb8ed176ca4ab49640a5a460a1911d7bb1a4be3932a`.

The downloaded app passed strict ad-hoc signature checks for seven universal executables, packaged MCP and local replica checks. The native Display fixture passed. All three extensions registered from the canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (40,016 KiB allocated). CleanOS verified removal of the Preview 42 build, test processes, archives and disposable vaults. The reference's populated triage layout behavior and the candidate's Finder updater restart remain open checks.

## Link cover workflow

Build 144 exposed upload, refresh and website screenshot actions. Taking a screenshot made it selectable. Scrollable stores page, screenshot and custom covers independently in Rust and exposes them through Library cards, the inspector, Appearance and MCP. The packaged native Link editor saved a page image and the inspector added and selected a website screenshot. The loopback fixture also checked actual screenshot pixels and offline readback. Rust passed 182 tests with three ignored, including cover replacement, stale URL rejection, backup, local replica exchange and MCP. A vault created by Preview 42 upgraded from schema 18 to 19 and preserved the test note. Preview 42 rejected the upgraded vault as expected. Update replica peers together. The fixed sample remains **38/52 (73%)**. [Cover QA](docs/qa/web-reader-redirect.md#link-cover-workflow)

## Preview 43 release

[Download Preview 43](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.43). Tag `ebfb7ba` includes managed link covers and schema 19. The 12,161,953-byte download matched the published archive and GitHub's SHA-256 `2543168fb196cd757503212a211a967100c5142486552ca9172ad3ed66644380`.

The downloaded app passed strict ad-hoc verification for seven universal executables and the packaged MCP and local replica suites. All three extensions registered at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (40,596 KiB allocated). CleanOS verified removal of the Rust and native build and QA trees. The loopback listener stopped. Custom upload through the system picker, cross-origin page artwork, script-rendered covers, and native import of original covers remain open.

## Native link cover import

Build 144 exported two synthetic link records containing screenshot, page image, custom cover and favicon PNGs. Preview 43 rejected both. The new importer accepted both and skipped them on repeat import. MCP returned byte-identical copies of all five PNGs. The import preserved the saved screenshot selection, Trash state, and supplied filenames. Build 144 showed the custom cover above the saved screenshot and cleared the custom artwork on Use default. Scrollable now follows that behavior. The native/loopback cover fixture and 15 targeted Rust tests passed, including both real exports. The fixed sample remains **38/52 (73%)**. [Cover import evidence](docs/qa/web-reader-redirect.md#native-backup-cover-import)

## Preview 44 release

[Download Preview 44](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.44). Tag `344e267` includes cover import and native picker fixes. The 12,229,191-byte archive matched the upload and GitHub's SHA-256 `fce94b1a72a9f6fa77d15e7a2365a863992a956ac863066597c53522b65c6975`.

The extracted download passed strict ad-hoc verification for all seven universal executables, packaged MCP and local replica checks, and import of both genuine Build 144 fixtures. The packaged foreground app saved the uploaded cover through the native picker and cleared it with **Use default**. All three extensions registered under `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (40,964 KiB allocated). CleanOS verified removal of the test processes, backup copies, compiler outputs and scratch. The minimized 356 KiB private archive `qa-private/fixtures/build144-link-covers.zip` is retained for regression. Other source formats and cross-origin or script-rendered artwork remain open.

## Library overview and AI setup

Build 144 shows a Library overview with no selection and opens a setup panel from **AI actions**. Packaged Scrollable build 45 now offers the overview, vault location, a native backup action, and an AI setup panel. It showed one capture and 93 bytes for the single-image fixture. The manual backup passed SQLite `quick_check` and updated its timestamp. The focused AI action continued to open capture-specific review. No provider was called. The Rust suite passed 186 tests with three ignored, and strict Clippy passed. **38/52 fixed checks pass (73%)**. [Library overview](docs/qa/library-organization.md#library-overview-inspector) · [AI setup](docs/qa/local-provider.md#empty-library-control)

## WidgetKit simulator

Build 144 rendered 12 Medium timeline entries in Apple's WidgetKit Simulator. Scrollable Preview 44 was discoverable by app name, but its extension did not return a descriptor. macOS recorded an ad-hoc signature validation error. Available signing identities remained at zero. Gallery placement, Scrollable rendering and deep link are open. [Simulator evidence](docs/qa/widget-gallery.md#preview-44-simulator-comparison)

## Cross-origin artwork

The same two-port loopback link produced a Page image in Build 144 and no Page image in Scrollable. The reference ran the fixture's script but reported an empty screenshot. Scrollable saved a screenshot with scripts disabled. The synthetic reference item went back to Trash. The fixed sample remains **38/52 (73%)**. [Paired link QA](docs/qa/web-reader-redirect.md#cross-origin-artwork-and-script-fixture)

## Preview 45 release

[Download Preview 45](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.45). Tag `cfef2bf` adds the Library overview and AI setup panel. The 12,325,543-byte archive matched the upload, independent GitHub download and production updater download from Preview 44. SHA-256 is `1505add9e4b9b3354d83d69b6900b109f28ceb42374afad93e06fb7651ad1098`. The downloaded bundle passed strict ad-hoc verification for seven universal executables and packaged MCP and local replica checks.

All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (41,420 KiB allocated). CleanOS verified removal of the Preview 45 build, test app, disposable vaults, backup, archives and scratch. The two prior scratch directories mapped by Apple Preview and Notification Center remain retained. Physical iCloud, live microphone, cloud providers, legacy import, signed update restart, semantic ranking, and the remaining screen comparisons are open. [Fixed sample](docs/qa/acceptance.md)

## Reviewed external artwork

**Refresh cover** now shows the destination when an image is hosted on another origin. In a foreground development build, Cancel left the fixture unchanged and the loopback server recorded no image request. **Load Image** fetched the PNG and made Page image selectable. The Rust vault returned the saved page-image attachment. The Swift reader fixture passed. The reference app fetches this artwork automatically. **38/52 fixed checks pass (73%)**. [Artwork evidence](docs/qa/web-reader-redirect.md#cross-origin-artwork-and-script-fixture)

## Reference AI title adoption

Build 144 automatically displayed the synthetic title while marking its origin. Opening the title editor and pressing Return stored an explicit title and removed the AI marker. The original sentence and keyword stayed visible and no Space was assigned. The Ollama fixture received one compatibility request and one synthetic capture request. Tags and Space acceptance remain open. The reference provider settings were restored and the synthetic note went to recoverable Trash. [AI evidence](docs/qa/local-provider.md#build-144-title-adoption)

## Preview 46 release

[Download Preview 46](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.46). Tag `76c64a8` adds reviewed external artwork. The 12,349,362-byte archive matched the upload, independent download and updater download from Preview 45. SHA-256 is `9ff73932ea7aa17aaa310dd17f5557d1d1a6c8574921d8a844338e34243a0478`. All seven universal executables passed strict ad-hoc verification and the downloaded helper passed packaged MCP and replica tests.

All three extensions registered under `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (41,600 KiB allocated). CleanOS verified removal of the release workspace and both loopback listeners stopped. The fixed sample remains **38/52 (73%)**. [Acceptance sample](docs/qa/acceptance.md)

## Saved AI suggestions

Preview 47 stores pending AI suggestions in the Rust vault. Foreground QA used one synthetic Ollama completion, reopened the review, and applied the suggested tag, Space, and title individually. The body remained byte-identical and the proposed summary stayed separate. Rust rejected stale writes and confirmed atomicity when a requested Space was missing. The full Rust suite passed 188 tests with three ignored, and strict Clippy passed. A vault created by Preview 46 upgraded from schema 19 to 20 and retained the original note. Preview 46 refused the upgraded vault. Pending suggestions survived a local backup and stayed private to the original vault during a replica exchange. **38/52 fixed checks pass (73%)**. [AI evidence](docs/qa/local-provider.md#preview-47-saved-review)

## Exact semantic corpus seed

The public Build 144 CLI stored all six recovered Markdown bodies byte for byte. It derived titles during submission. Clearing them through the public update command produced six exact body hashes and six null titles on Get. Words-only returned one match for `bicycle` and zero for the other five queries. Meaning search still reported `not_ready`. The fresh enabled comparison needs an isolated reference GUI with access to this seed. [Semantic evidence](docs/qa/semantic-corpus.md#exact-corpus-seeded-through-the-public-cli)

## Preview 47 release

[Download Preview 47](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.47). Tag `3f3399f` includes saved AI reviews and vault schema 20. The 12,402,699-byte ZIP matched the upload, GitHub download and production updater download. SHA-256 is `c9f51d649c4738da0d4eb1849e4a9785f6e4bbedda9b2fe1b1e6539713489e5c`. Strict ad-hoc verification passed for all seven universal executables. The downloaded helper passed packaged MCP and local replica checks.

All three extensions registered at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (41,768 KiB allocated). CleanOS verified removal of the build, fixture vaults, and release scratch. The Ollama fixture listener stopped. Scrollable persists reviewed suggestions and applies checked fields. Build 144's automatic actions and separate keyword and Space acceptance still need paired evidence. **38/52 fixed checks pass (73%)**. [Acceptance sample](docs/qa/acceptance.md)

## Automatic suggestions on save

Build 144 automatically requested suggestions for the synthetic note in the earlier Ollama run. Preview 48 now offers **Suggest as you capture**. One of three native synthetic notes triggered a request. It was the sole note saved with the exact active model approved. Its suggestions opened from the local vault and its title and body remained intact. The two controls, before opt-in and after a model change, generated zero requests. Schema 21 tracks automatic attempts across process restarts. A Preview 47 vault upgraded to schema 21 and retained the original review. The earlier helper rejected the upgraded schema. Rust passed 189 tests with three ignored, and strict Clippy passed. **38/52 fixed checks pass (73%)**. [AI-on-save evidence](docs/qa/local-provider.md#preview-48-suggestions-on-save)

## Preview 48 release

[Download Preview 48](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.48). Tag `e03fb3a` adds opt-in AI suggestions on save. The 12,451,200-byte ZIP matched the upload, GitHub download, and updater download from Preview 47. SHA-256 is `6f9f970e6e47956511465c35fffb1524548602e409889807434440ebf6c75786`. The downloaded app passed strict ad-hoc verification for seven universal executables. The helper passed packaged MCP and local replica checks.

All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (41,924 KiB allocated). CleanOS verified removal of the build, isolated app, fixture vaults, and release scratch. The loopback server stopped. Build 144 keyword and Space acceptance remain open. The publisher confirms that the reference GUI does not expose a vault-location setting, so the seeded semantic rerun still needs an isolated session. **38/52 fixed checks pass (73%)**. [Acceptance sample](docs/qa/acceptance.md) · [Semantic comparison](docs/qa/semantic-corpus.md#exact-corpus-seeded-through-the-public-cli)

## Inline suggestion acceptance

Build 144 displayed the proposed keyword below Tags. Creating the matching tag through its picker changed the keyword to a tag while the title stayed provisional. The Space picker contained no ordinary destination, so choosing an AI-suggested Space remains open in Build 144. Scrollable's new inspector applied one keyword, a Space, and a title through three independent actions. It retained the original body, a second pending keyword and the separate summary. The same Rust operation still supports applying all suggested tags from the review sheet. Rust passed 189 tests with three ignored and strict Clippy passed. **38/52 fixed checks pass (73%)**. [Reference keyword QA](docs/qa/local-provider.md#build-144-keyword-acceptance) · [Scrollable inspector QA](docs/qa/local-provider.md#preview-49-inline-review)

## Preview 49 release

[Download Preview 49](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.49). Tag `66feba0` adds direct inspector suggestions. The 12,505,076-byte ZIP matched the upload, GitHub download, and updater download from Preview 48. SHA-256 is `6f2a9f292931513e6c18d145ada3f1cdb4e1700f00a9dbaccf63af11e2d458ba`. The downloaded app passed strict ad-hoc verification for seven universal executables and the helper passed packaged MCP and local replica checks.

All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,160 KiB allocated). CleanOS verified removal of the build, isolated app, test vaults, and release scratch. The loopback fixture stopped. The fixed paired sample remains **38/52 (73%)**. [Acceptance sample](docs/qa/acceptance.md)

## Paired AI suggestion acceptance

**39/52 fixed checks pass (75%).** Build 144 independently accepted a suggested ordinary Space, converted one of two suggested keywords, and adopted the AI title. The same three independent changes passed in Preview 49. Build 144 inserted the adopted title as a note heading. Scrollable stores it in the title field. Both retained the original paragraph and second pending keyword. No cloud provider was contacted. Build 144's synthetic note is in recoverable Trash, and its Space and tag remain as QA evidence. The temporary provider was disconnected, the initial AI switch was restored, and CleanOS verified removal of the loopback fixture and scratch. [Paired evidence](docs/qa/local-provider.md#build-144-space-keyword-and-title-acceptance)

## Preview 50 release and exact search replay

[Download Preview 50](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.50). Tag `29ea63e` opens the six common Library sort choices directly. The foreground package reordered three synthetic notes, reset to Newest first on navigation, and applied Recently Opened from More sort options. The Swift sort fixture passed native routing, search, shuffle, undo and the Display shortcut.

The 12,523,311-byte archive matched the uploaded bytes, the separate GitHub download, and the production updater download from Preview 49. SHA-256 is `c13a7fd81db4a10f08a60c815b04c9de80f38025359bc8c0d22a76e361b8debb`. The extracted app passed strict verification for seven universal executables, packaged MCP, and local replica exchange. All three extensions registered from the canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,316 KiB allocated).

A fresh Build 144 index rechecked all six exact note inputs after a backup verified their Markdown hashes and absent title fields. Five results matched Scrollable. The remaining extra Scrollable match is Careful repair for `bike`. The reference model was removed, search returned to Off, the reference Library returned to zero active captures, and the notes remain in recoverable Trash. CleanOS verified removal of the build, isolated app, previous canonical copy, test vaults, loopback fixture, and scratch.

**39/52 fixed checks pass (75%).** First-run isolation, legacy input, live microphone, cloud provider setup, WidgetKit, signed restart, and two-Mac iCloud remain open. [Sort QA](docs/qa/display-sort.md#build-144-direct-sort-controls) · [Meaning search QA](docs/qa/semantic-corpus.md#fresh-build-144-index-with-the-exact-recovered-bodies) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 51 note editor

[Download Preview 51](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.51). Tag `2a54aaf` adds ten native slash commands. Build 144 offered the same block actions and inserted a level-three heading in its editor. Scrollable's keyboard and pointer paths inserted Markdown for headings and task lists. A fresh Rust helper recovered the exact stored note. The native highlight, inline image, undo and caret checks passed. Scrollable still shows Markdown markers on a derived capture title, and the rich editor remains a screen difference. [Note editor QA](docs/qa/text-highlight.md#note-slash-commands)

The 12,554,645-byte archive matched the GitHub download and published SHA-256 `d86f3f2198c8eecec6c84dd0bf61e4bc22d632afe36a2f9895a4842f54c9f3c6`. Seven universal executables passed strict signature checks. Packaged MCP, local replicas, 189 Rust tests with three ignored, and strict Clippy passed. All three extensions registered from the canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,448 KiB allocated). CleanOS verified removal of the build, test app, previous canonical copy, and disposable vaults.

**39/52 fixed checks pass (75%).** Build 144 legacy downloads still return HTTP 429. The WidgetKit review found working source wiring and a fallback timeline, while a properly signed runtime check remains open. [Legacy fixtures](docs/qa/tooling-and-migration.md#legacy-fixture-availability) · [WidgetKit](docs/qa/widget-gallery.md#descriptor-and-timeline-review)

## Preview 52 note titles and screen access

[Download Preview 52](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.52). Tag `f1bf9a4` uses the first H1 as the title for a native note with an empty Title field. In Build 144, a leading H1 became the title, while a leading H3 and a plain paragraph each stayed Untitled. The packaged Scrollable app showed the formatted H1 as plain text in its receipt and Library card. Rust returned the exact original Markdown with its formatting and Unicode. The native draft fixture covered the H3, plain paragraph and explicit-title controls. Onboarding offers the existing Screen Recording settings route after a failed request. The permission recovery fixture passed. The new onboarding button was not activated against live System Settings. [Note title QA](docs/qa/text-highlight.md#native-note-title) · [Onboarding QA](docs/onboarding.md#screen-access-recovery)

The 12,558,870-byte archive matched the GitHub digest and download. SHA-256 is `012988ec06f0b7de6398b9777abb4f9b7a33db8b1249c3b4e33d8b17ed1525ea`. The download passed strict verification for seven universal executables, packaged MCP and local replicas. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,468 KiB allocated). CleanOS verified removal of temporary builds, apps, the replay tool and synthetic Scrollable vaults.

Rust Anything 5.1.1 matched four historical CLI result digests with Preview 51 after both live Build 144 helper paths timed out. Build 144's fresh threshold sweep produced two `bike` hits at 0.70, one at 0.72 and 0.74, and none at 0.75. The reference threshold returned to 0.75, its model was removed, and its Library returned to zero active captures. **39/52 fixed checks pass (75%).** [CLI replay](docs/qa/cli.md#preview-51-historical-replay) · [Threshold sweep](docs/qa/semantic-corpus.md#build-144-threshold-sweep)

## Preview 53 two-Space AI review

[Download Preview 53](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.53). Tag `d875116` adds two AI-suggested Spaces per capture. Build 144 and packaged Preview 53 applied Saffron and Indigo separately while leaving title, body and keyword intact. Scrollable exercised the review sheet and inspector and verified the result through the Rust helper. A pending single-Space review from Preview 52 reopened and applied. Preview 52 cannot read a pending review with both suggestions. [AI QA](docs/qa/local-provider.md#two-independent-space-suggestions)

The 12,575,203-byte ZIP matched the GitHub download and its published SHA-256 `3f2df8ad36bc118521faa4869b888532fba680d23d75cb2a84e9f38f86fc1c1e`. The extracted download passed strict signatures for seven universal executables, packaged MCP and local replicas. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,532 KiB allocated). The five Swift provider fixtures, 191 Rust tests with three ignored, and strict Clippy passed.

Neither the additional Apple scoring probes nor the public EmbeddingGemma configurations matched both corpora. The public model's paragraph probe matched 11/11 complete-note results and 5/6 truncated-note results. Build 144 still excludes the extra truncated `bike` match. CleanOS verified removal of the model, runtime, test vaults, builds, and scratch. The loopback server stopped. **39/52 fixed checks pass (75%).** [Search evidence](docs/qa/embeddinggemma-public-replay.md#both-build-144-corpora)

## Preview 54 hosted CSV import

[Download Preview 54](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.54). Commit `7cef77e` adds an opt-in for hosted Markdown and files in native CSV import. Both Build 144 and Preview 54 imported the two available rows and reported the missing image. Scrollable's preview displayed the download origin. The packaged Rust helper matched both capture IDs, the 40 Markdown bytes, the 68 PNG bytes and the original PNG filename. The loopback fixture also verified redirect handling. [CSV evidence](docs/qa/csv-roundtrip.md#hosted-markdown-and-assets)

The 12,628,547-byte ZIP matched the published release digest and a separate GitHub download. SHA-256 is `fd9bce094f32e08c83e2a0e58ffa013513e0ecb60505d742b7fdcc9a2bd6b50c`. All seven universal executables passed strict verification. Packaged MCP, local replica sync, 194 Rust tests with three ignored, and strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,712 KiB allocated). CleanOS verified removal of the temporary builds, app copies, test vaults, and release scratch. The fixture server and test app stopped. The older synthetic Preview 14 Share fixture was also released and removed.

**39/52 fixed checks pass (75%).** Hosted CSV extends an already passing transfer area. The signed updater restart still requires a notarized build. A disposable Foundation probe on this Mac confirmed that replacing an existing ZIP retained the staged archive's quarantine metadata and changed the payload. [Acceptance sample](docs/qa/acceptance.md)

## Preview 55 cross-origin link covers

[Download Preview 55](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.55). Commit `2ebe282` adds an opt-in for automatic cross-origin page images. In the native fixture, enabling the setting made one image request and stored a 24 × 16 page image. Disabling it produced no image request. The default therefore differs from Build 144's automatic fetch. The existing per-image review remains available. [Cover QA](docs/qa/web-reader-redirect.md#cross-origin-artwork-and-script-fixture)

The 12,630,547-byte ZIP matched the separate download and GitHub SHA-256 `bcd25040fa15ffc6e5685f5df0393c1805d99f985e160ba2e7c05949529bb4c4`. Strict verification passed for all seven universal executables. Packaged MCP and local replicas passed. All three extensions registered from the canonical app. **39/52 fixed checks pass (75%).**

## Preview 56 source metadata search

[Download Preview 56](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.56). Commit `e1f0d3e` adds capture descriptions and source apps to Rust word search across Library, CLI and MCP. Rust Anything 5.1.1 recorded five Build 144 calls and replayed the ordered titles. The reference self-replay and candidate both passed 5/5. An existing vault created by Preview 55 upgraded from schema 21 to 22 and recovered its prior metadata. Preview 55 cannot open an upgraded vault. [Search QA](docs/qa/search-ranking.md#search-by-capture-description-and-source-app)

The 12,631,817-byte ZIP matched an independent download and GitHub SHA-256 `f78a9c1dab63fd2fbbec756deb445733fd628bb150b124741d567bf4c6774a4c`. All seven universal executables passed strict verification. Packaged MCP, local replicas, 195 Rust tests with three ignored, and strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,712 KiB allocated). CleanOS verified removal of the build, superseded local previews, replay tool, disposable vaults and release scratch.

**39/52 fixed checks pass (75%).** The five metadata queries extend lexical retrieval coverage. The meaning-search result difference remains. The open checks include the Build 144 onboarding tutorial and final screen, live microphone approval and denial, cloud provider configuration, a genuine 1.x vault, four physical iCloud workflows, live WidgetKit, and signed updater restart. The local-build preview remains ad-hoc signed. [Acceptance sample](docs/qa/acceptance.md)

## Preview 57 search index maintenance

[Download Preview 57](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.57). Commit `a018955` adds `index status` and `index rebuild` for a selected Scrollable vault. Paired Build 144 and Scrollable commands matched nine status fields after rebuild and returned the same synthetic note through Find. The Rust fixture verified rollback after an injected failure, then recovered keyword, reader and tag indexes while preserving captures. Status left database bytes unchanged. A 12,000-capture fixture detected and recovered one missing entry. The contentless index status checks row coverage. The full rebuild regenerates its terms. [Index QA](docs/qa/cli.md#index-status-and-rebuild)

The 12,646,280-byte archive matched an independent download and the GitHub SHA-256 `40d19dc3f98ca5144897df22a4c85f02f5198f7aaf7bfcc5e28b01030e965cae`. All seven universal executables, packaged index maintenance, MCP, and local replicas passed. The Build 144 live MCP Find, Get and Read comparison passed. Rust passed 196 tests with three ignored and strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,780 KiB allocated). CleanOS verified removal of the portable builds, old local app, reference and candidate synthetic vaults, and scratch directory.

**39/52 fixed checks pass (75%).** Index maintenance closes two CLI command gaps outside the fixed sample. The macOS screen and feature goal remains open. Build 144 also reports vault identity for `vault current`. Scrollable’s CLI still needs a verified equivalent. Native launch routing for a capture should stay tied to its selected vault. [Acceptance sample](docs/qa/acceptance.md) · [Reference CLI inventory](docs/reference-cli-inventory.md)

## Preview 58 vault identity

[Download Preview 58](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.58). Commit `34ee9f9` adds `vault current` with explicit path or environment selection. The paired check matched five Build 144 response fields, the request ID echo, and missing versus invalid vault errors. A folder rename preserved the stored ID and name in both apps. Scrollable resolves symlinks before reporting the path. A genuine Preview 57 fixture upgraded from schema 22 to 23, retained its note, and assigned one identity under four concurrent opens. A backup preserved the same logical ID. Preview 57 refused the upgraded vault without changing its database bytes. [Vault QA](docs/qa/cli.md#current-vault-identity)

The 12,674,454-byte archive matched an independent download and GitHub's SHA-256 `9ae0e31b442d22d3203445e6b78530dc01351285bdf01ef659ddc9625946a663`. Seven universal executables, packaged vault identity, MCP, and local replicas passed. The suite passed 197 Rust tests with three ignored. The final CLI suite and strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (42,876 KiB allocated). CleanOS verified removal of the build, superseded app, reference and candidate test vaults, archives and scratch directory.

**39/52 fixed checks pass (75%).** Vault identity closes a CLI gap outside the fixed sample. Build 144’s `capture open` and `capture reveal` both return `interaction_required` in non-interactive mode without `--allow-ui`. With `--allow-ui`, a missing capture returns `not_found`. Scrollable’s existing app URL still uses the active vault, so the CLI needs a vault-bound delivery path and a two-vault native comparison. [Acceptance sample](docs/qa/acceptance.md) · [Reference CLI inventory](docs/reference-cli-inventory.md)

## Preview 59 vault-aware open, reveal, and performance baseline

[Download Preview 59](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.59). Commits `e097865` and `18bc509` add CLI open and reveal and bind reader delivery to the bundled app and selected database. The native reader opened the correct title and body from the second library when both contained the same capture ID. Dismissing it returned to the original library. Finder selected the managed primary file and its bytes matched. Scrollable uses the shared attachments directory for folder reveal. Rust Anything matched 4/4 projected open and reveal errors against Build 144. [CLI QA](docs/qa/cli.md#capture-open-and-reveal)

The 12,735,735-byte archive matched an independent download and GitHub SHA-256 `cfa23c4c0bfe53652d813d5586f896027e116584a86f504576b8cc6129a750ee`. All seven universal executables, packaged MCP and local replicas passed. Rust passed 198 tests with three ignored, and final strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (43,104 KiB allocated). CleanOS verified removal of the temporary apps, test libraries, replay tool, release archives and build scratch.

**39/52 fixed checks pass (75%). CLI availability is 29/31 (94%).** On the two-item performance baseline, Scrollable Preview 58 median CLI word search took 6.27 ms against 17.79 ms in Build 144. Persistent MCP Find took 0.30 ms against 3.38 ms. Larger libraries and screen responsiveness remain unmeasured. [Performance](docs/qa/performance.md) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 60 CLI installation and larger-library measurements

[Download Preview 60](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.60). Build commit `b42cfb8` adds the CLI link installer with dry-run and PATH conflict reporting, plus zsh, Bash and fish completions. Rust Anything 5.1.1 recorded 12 projected installer behaviors. Build 144 and the packaged Scrollable helper each replayed 12/12. All three shells passed runtime completion checks. [Installer comparison](docs/qa/cli.md#install-commands)

The public 12,802,910-byte archive matched the local build byte for byte. SHA-256 is `52f2a216d1d41cc984969459a7695983e6e4b8ff25c461e32ea7c9523c32dad2`. Seven universal executables, strict signatures, packaged MCP and local replica checks passed. Rust passed 200 tests with three ignored, and strict Clippy passed. All three extensions registered from `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` (43,240 KiB allocated). CleanOS verified removal of this checkpoint’s disposable tools, homes, vaults, replay cases, builds and download copies. Private QA fixtures and screen evidence remain local while pairing continues.

**CLI command availability is 31/31 (100%). The fixed sample stays at 39/52 (75%).** With 1,500 synthetic notes, Scrollable's median CLI word search took 7.44 ms versus 67.93 ms in Build 144. Median persistent MCP word search took 1.01 ms versus 59.44 ms. Native input and rendering still need paired timings. The official legacy installer endpoints returned HTTP 429, leaving the genuine legacy fixture open. [Performance](docs/qa/performance.md#1500-note-baseline-on-december-4-2026) · [Acceptance sample](docs/qa/acceptance.md)

The next source checkpoint adds size-aware Find pages to the Rust CLI and MCP server. The paired synthetic corpus matched all results across six CLI and three MCP cursor walks. Exact page boundaries and MCP presentation levels still differ. [Find QA](docs/qa/cli.md#find-response-size-and-cursor-continuity)

## Preview 61 MCP Find detail levels

[Download Preview 61](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.61). Source commits `d9be11e`, `ca6bb1f` and `f3deac3` add distinct brief, summary and context results and update coverage for stable Space identity. Build 144 and the packaged helper returned all eight synthetic notes in all three modes. Context defaulted to five results and continued with three. Three over- or under-limit requests matched in error code and limit details. Find refinements, vendor provenance, and the exact payload remain open. [MCP Find comparison](docs/reference-mcp-inventory.md#resurf_find)

The 12,813,107-byte public archive matched the local ZIP byte for byte and verified all seven universal executables. SHA-256 is `c24b6e3a6eea59d2fcfe727af2826b1c0799216f77541310af08d9e9e07f873e`. Packaged agent and replica smoke tests passed. Rust passed 203 tests with three ignored. Formatting and strict Clippy passed. The canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,272 KiB and exposes all three registered extensions. CleanOS verified removal of the checkpoint’s build outputs, disposable vaults, comparison scripts and duplicate archives.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI command availability 31/31 (100%), MCP sample 4/4 (100%).** On five-result Find requests, Preview 61 context took a median 1.10 ms versus 13.13 ms in Build 144. Brief replies fell from 10,752 bytes in Preview 60 to 7,192 bytes in Preview 61. The native tutorial and finish remain open, along with physical microphone and two-Mac sync checks. [Performance](docs/qa/performance.md#mcp-detail-levels-with-eight-notes) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 62 Find refinements and tutorial feedback

[Download Preview 62](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.62). Source commit `475a549` adds first-page Find refinements across all matching captures and uses SQLite to aggregate the counts. The same MCP cursor can continue at a new page size or detail level. A Preview 61 cursor resumed with its original parameters. Thirteen paired scenarios matched on the measured result or error fields. Commit `7d279ee` verifies the packaged missing-Space error. Reference provenance, nonempty alternatives, and full result equality remain open. [MCP comparison](docs/reference-mcp-inventory.md#resurf_find)

The tutorial's **Try it** button opens Quick Capture. Only the registered global shortcut event sets the acknowledgment. A native offscreen fixture verified that acknowledgment appears after the event. The button was not activated in that fixture and the Build 144 first-run interaction remains unverified. [Tutorial QA](docs/qa/capture-tutorial.md#preview-62-feedback)

The 12,838,285-byte public archive matched the built ZIP and its seven universal executables passed verification. SHA-256 is `c86b4f86c2b6e9d9faf12890682b4a36ba863b512bc6fd9a4abbe7baf737d8fc`. Packaged MCP and replica checks passed. Rust passed 204 tests with three ignored, and strict Clippy passed. CleanOS removed and verified the scratch tree. The canonical bundle at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,320 KiB and registers all three extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI command availability 31/31 (100%), MCP sample 4/4 (100%).** A ten-result brief search with refinements over 1,000 matching notes had a median of 2.37 ms in Scrollable and 86.22 ms in Build 144. Next comparisons include native first-run, the remaining semantic corpus mismatch and the pending MCP provenance fields. [Performance](docs/qa/performance.md#first-page-refinements-with-1000-notes) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 63 Find revision and Markdown provenance

[Download Preview 63](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.63). Commit `7c89879` carries the local revision with structured Find results and links saved note context to its Markdown URI. The paired fixture checked source URL, source app, context byte count, and Find/Get revision agreement before and after an edit. In Scrollable, reading the context URI returned the exact body and a stale `if_version` returned `conflict`. Build 144 reported version 1 before and after its edit. Device names, source-domain and origin metadata, and vendor URI IDs remain different. [Find comparison](docs/reference-mcp-inventory.md#resurf_find)

The native semantic fixture now checks both hash-verified Build 144 corpora. The packaged Preview 63 helper still matches 11/11 complete-note expectations and 5/6 truncated-note expectations. A neighborhood substitution probe did not consistently separate the bicycle cases, so the ranking stays unchanged. [Semantic evidence](docs/qa/semantic-corpus.md#preview-63-regression-coverage)

The 12,852,952-byte archive matched the public download and verified all seven universal executables. SHA-256 is `3ac9dba8103e0bec829b96032ce3b0b4c9b918c883e741611807ce509fb51031`. Packaged agent and replica tests, 204 Rust tests, strict Clippy, and the native semantic fixture passed. Three Rust cases were ignored. CleanOS verified removal of this checkpoint’s scratch. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,376 KiB and has three registered extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Native first-run isolation, legacy import, signed distribution, physical voice, semantic ranking, and two-Mac iCloud checks remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 64 cursor consistency across edits

[Download Preview 64](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.64). Commit `e2b96e5` adds ordered-result validation for CLI Find and List and for MCP Find. New cursors report `conflict` when the matching capture IDs or their order change. Continuation works after edits that preserve the ordered matches. Preview 63 cursors resume with their original inputs. Changes to a capture's description or source app now update its modification time.

The Build 144 comparison matched 46/46 projected CLI and MCP outcomes, including equal-count replacement and Updated sort after a metadata edit. The downloaded helper passed the packaged verification suite. On a 6,000-match local fixture, median MCP continuation took 13.19 ms in Preview 64 and 11.23 ms in Preview 63. [Cursor behavior](docs/qa/cli.md#changes-between-pages) · [Performance](docs/qa/performance.md#validating-a-cursor-over-6000-matches)

The 12,857,525-byte public archive matched the local ZIP. SHA-256 is `1dca8419298240db66db0769453bb5927f71140427daab08b767fe0f8b5ceba0`. All seven universal executables, 206 Rust tests, strict Clippy, and packaged agent and replica checks passed. Three Rust tests were ignored. CleanOS verified removal of the checkpoint scratch. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,408 KiB and exposes all three registered extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** First-run behavior, remaining native support checks, semantic rank, and platform capabilities remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 65 Find context for saved notes and media

[Download Preview 65](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.65). Commit `5f38000` exposes OCR and extracted PDF text in CLI and MCP Find, includes saved capture notes in summaries, and distinguishes comments from highlights in context. The Rust helper links text to readable managed resources and marks truncated or unavailable sections. Native backup import preserves a supplied source app on new imports.

The Build 144 comparison matched 17 projected results across CLI and MCP. The 14 media comparisons checked the available and truncated flags, excerpt text, byte count, listed file role and original resource bytes for six images and one PDF. The other three checked a separate saved note, comment and highlight. A 200,000-byte PDF text fixture had a median persistent MCP Find time of 1.82 ms in Preview 65, 3.85 ms in Preview 64 and 6.42 ms in Build 144. Build 144 and Preview 65 returned the same 33,334-byte excerpt. Preview 64 returned the entire indexed body. Source domains, historical origin, device metadata and vendor identifiers remain open. [Find QA](docs/qa/mcp-attachment-metadata.md#find-context-in-preview-65) · [Performance](docs/qa/performance.md#pdf-find-context-in-preview-65)

The 12,897,846-byte release ZIP matched an independent download and GitHub SHA-256 `917cfc4c98ca0cab02a655e49257bd072e3fff3515d9a356cc1e5d37367e9909`. All seven universal executables passed strict verification. Packaged MCP and local replicas passed. Rust passed 206 tests with three ignored. Formatting and strict Clippy passed. CleanOS verified removal of the checkpoint’s test vaults, build scratch and superseded local bundle. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,496 KiB and registers all three extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** The offscreen finish action remained within one point of the preserved Build 144 control. The production folder route passed the valid, invalid and changed-vault checks. First-run interaction, finish-screen differences and semantic rank remain open. [Onboarding](docs/onboarding.md#preview-65-offscreen-check) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 66 imported source provenance

[Download Preview 66](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.66). Commit `b9d408b` preserves the origin and other source metadata from supported Resurf 2.x backups. CLI and MCP Find and Get return those historical fields alongside the current source URL, domain and app. A matching re-import backfills a missing historical snapshot without replacing local fields or advancing the capture revision. Full backups preserve the receipt. Native Scrollable captures and replica or CSV destinations have separate provenance gaps. [Import behavior](docs/resurf-vault-import.md#resurf-2x-folder)

The packaged comparison matched 80 Build 144 CLI and MCP projections across five URL forms and four edit states. Six imported file snapshots and four further CLI updates matched their measured source objects. Rust Anything 5.1.1 matched 4/4 expanded read projections and 0/4 raw results. The packaged single-result MCP Find median was 0.70 ms for both Preview 65 and Preview 66 and 4.77 ms for Build 144. A separate probe measured Build 144 errors for malformed and missing handoff IDs. [MCP comparison](docs/reference-mcp-inventory.md#resurf_find) · [Performance](docs/qa/performance.md#find-source-provenance-in-preview-66) · [Handoff probe](docs/qa/reference-handoff.md#missing-link-behavior)

The 12,905,932-byte archive matched the independent download and GitHub SHA-256 `efc57d12de60ad7befa15fc58382d2526b27d698154d35b3f1fc8237566c4037`. Seven universal executables, 206 Rust tests, strict Clippy, and packaged MCP and local replica checks passed. Three tests were ignored. CleanOS verified removal of scratch, the replay runner and the superseded local bundle. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,512 KiB and registers all three extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Live onboarding and voice, meaning ranking, authentic handoff contents, signed platform checks, legacy import and two-Mac iCloud remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 67 saved attachment links

[Download Preview 67](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.67). Commit `185bded` reads imported Resurf file IDs through both MCP routes. A saved ID resolves only within its selected vault. The current managed file must match the checksum recorded at import. New link imports preserve their registered offline reader files as separate resources. Full vault backups carry both file IDs and bytes. An unchanged re-import can recover the mapping for bytes already present.

Build 144 and Scrollable matched 32 resource reads and 32 tool payloads from two synthetic backup sets, including original images, PDFs, note originals, artwork, OCR, and reader HTML, Markdown, plain text and JSON metadata. The paired MCP requests also covered malformed and unknown resource IDs and a 128-pixel image preview. Build 144's extra image status text was outside the payload comparison. On one 2,782-byte image, the median saved-link read was 0.416 ms in Preview 67 and 0.353 ms in Build 144. Preview 66's native indexed URI took 0.105 ms. [Resource comparison](docs/qa/reference-handoff.md#imported-attachment-links-in-preview-67) · [Performance](docs/qa/performance.md#imported-attachment-reads-in-preview-67)

The 12,927,261-byte ZIP matched the independent download and GitHub SHA-256 `d36760d5d7a0dcd20ab143bf7808ed49b3d8f2557b0e1c79899041806ab74c76`. Seven universal executables, 206 Rust tests, strict Clippy, and packaged MCP and local replica checks passed. Three Rust tests were ignored. CleanOS verified removal of test vaults, build scratch and the superseded local bundle. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,564 KiB and registers all three extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Vendor handoff contents still need a genuine Build 144 handoff. Fresh replicas use native Scrollable URIs for the transferred files. Live onboarding, voice, meaning ranking, signed platform checks, legacy import and two-Mac iCloud remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 68 media context in capture and selection Markdown

[Download Preview 68](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.68). Commit `d4829c8` includes file roles, MIME and bytes, readable local file URIs, saved palette colors, labeled OCR and PDF text, and cached reader Markdown and metadata. CLI and both MCP read routes share the capture renderer. Its bounded text excerpts link to their full managed resource when available.

Eleven Build 144 capture projections matched across two disposable backups. Each product's CLI and MCP resource reads agreed. Scrollable's CLI, MCP tool and resource reads also agreed on two ordered Scrollable selections. The Build 144 helper recorded a local test connection in the disposable vault. A native, vendor-created selection remains unverified. The capture benchmark returned 21,461 Markdown bytes with a 0.44 ms median in Preview 68 and 22,603 bytes with a 1.34 ms median in Build 144. Preview 67 returned 273 bytes on that link. [Capture and selection QA](docs/qa/agent-handoffs.md#capture-and-selection-media-context-in-preview-68) · [Performance](docs/qa/performance.md#agent-markdown-with-offline-reader-text-in-preview-68)

The 12,935,202-byte ZIP matched the independent download and GitHub SHA-256 `2b46af5f11b0f84a947f2837edbac597a8ac8f4f84a47fcb3fc6b924e74928a9`. Seven universal executables, 206 Rust tests, strict Clippy and packaged MCP and local replicas passed. Three tests were ignored. CleanOS verified removal of owned test vaults, temporary builds and the superseded local bundle. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,580 KiB and registers all three extensions.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Live onboarding, voice, meaning ranking, genuine handoff contents, signed platform checks, legacy import and two-Mac sync remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 69 Library keyboard zoom

[Download Preview 69](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.69). Commit `e64a6a0` matches the 12% keyboard multiplier and its reciprocal, uses the 60% to 220% range in Library and Appearance, and retains the current size when a step would exceed either limit. Both packaged apps reached 112%, 125.44%, and 100% with keyboard input. The wall fixture checked the exact arithmetic and boundary cases. Trackpad pinch, zoomed card geometry, and native input latency remain open. [Paired zoom QA](docs/qa/native.md#library-keyboard-zoom)

The 12,936,364-byte universal ZIP matched the independent GitHub download and published SHA-256 `045773c80f19d239a1134c8168d0e8543713d997f65ee860423c52c7cdf11dc7`. All seven executables passed strict package verification. Packaged MCP and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 43,584 KiB and registers all three extensions. CleanOS verified removal of the temporary bundle, vault, build files, release copies, and superseded local preview.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Keyboard zoom is outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 70 native meaning threshold

[Download Preview 70](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.70). Commit `fc51488` adds a native similarity threshold with Build 144's 0.50–0.95 range and 0.75 default. The live Scrollable Library returned one exact word hit and one meaning hit for `woodland` at 0.75. It kept the exact hit at 0.95 and recovered the meaning hit when restored to 0.75. The native fixture verified threshold refresh, persistence, and race-safe cancellation.

The default retained 11/11 complete-note and 5/6 truncated-note result counts. Build 144 excludes the truncated `bike` hit at 0.75. Scrollable still returns it at 0.95 and drops the expected `woodland` hit at that stricter setting. The slider adjusts Apple's ranking scores. Paired numerical calibration stays open. [Paired threshold QA](docs/qa/semantic-corpus.md#preview-70-similarity-threshold)

The 12,951,570-byte archive matched a separate GitHub download and the published SHA-256 `9ae8974e8207345f237adcfc8271299d0c19619e4f857b7a7e6efd14b698d668`. All seven universal executables passed strict verification. Rust passed 206 tests with three ignored. Strict Clippy, native semantic MCP, packaged MCP, and local replica tests passed. The canonical app occupies 43,660 KiB and registers all three extensions. CleanOS verified removal of the owned build files, cache entries, vaults, superseded bundle, and duplicate release files. Free space increased by 2,131,876 KiB between the immediately preceding and following checks.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** The new control is outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 71 Similar captures inspector

[Download Preview 71](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.71). Commit `446096a` adds the Similar tab, its keyboard shortcut and visibility control, related capture opening, and the temporary **Like this** Library filter. Both apps found one related hiker note, opened it in the reader, and surfaced one Library result. Scrollable ranked an identical image first and selected both image matches for Library actions. Persistent related smart views, reference image ranks, broader multimodal comparison, and paired native performance remain open. [Paired inspector QA](docs/qa/similar-inspector.md)

The 13,070,677-byte release ZIP matched a separate GitHub download and published SHA-256 `c01f4d7cf665db212de4795f26d4cb98decdc805ec1a5c70b8a73e2bbdfe56ab`. All seven universal executables passed strict verification. Rust passed 207 tests with three ignored. Strict Clippy, Swift corpus, packaged MCP, and local replica checks passed. The canonical app occupies 44,136 KiB and registers all three extensions. CleanOS verified removal of the test bundle, vaults, caches, build outputs, duplicate downloads, and superseded bundle. Free space increased by 2,536,572 KiB between the immediately preceding and following measurements.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** These Similar inspector comparisons fall outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 72 saved Like This Smart Spaces

[Download Preview 72](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.72). Commit `408a80e` saves a stable anchor ID and recomputes the results on open and Library refresh. Build 144 and Scrollable ranked the shifted illustration before the checkerboard, excluded the anchor, and reopened the same ordered results in a saved view. Trashing the anchor left the view empty in both apps. A single warm UI reopen took 500 ms in Build 144 and 651 ms in Scrollable, including automation and accessibility overhead. The reference model was removed and Library returned to zero active captures. The empty test Smart Space `QA Like This 1204` remains in the reference sidebar. [Paired QA](docs/qa/similar-inspector.md#image-ranks-and-saved-like-this-filters) · [Performance](docs/qa/performance.md#warm-reopen-of-a-saved-image-smart-space)

The 13,081,339-byte release matched a separate GitHub download and published SHA-256 `e279f80b2b29bf38b644449b633ea2d61d14f8cc86c3c8c646c6616cfe9de656`. All seven universal executables passed strict verification. Rust passed 207 tests with three ignored. Strict Clippy, native Library search, packaged MCP, and local replica checks passed. The canonical app occupies 44,172 KiB and registers all three extensions. The task-owned build, download, cache, and vault paths are gone. Free space increased by 2,096,476 KiB between the immediately preceding and following measurements.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** These Smart Space comparisons fall outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 73 lexical Find projections

[Download Preview 73](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.73). Commit `8517aec` improves match labels and excerpts in CLI and MCP Find. The packaged helper matched all 84 projected rank, mode, field, and excerpt results against Build 144 across brief, summary, and context. Preview 72 matched 15. Reported terms and total counts also matched in all cases. Alternatives remained empty, and full payloads and enabled semantic modes stay open. [Find QA](docs/qa/find-excerpts.md)

For the one-hit warm MCP context benchmark, median latency was 0.846 ms in Preview 73, 0.882 ms in Preview 72, and 5.400 ms in Build 144. A universal build ran in the background, and the workload used 15 synthetic notes. [Performance](docs/qa/performance.md#find-excerpts-in-preview-73)

The 13,364,596-byte release matched a separate GitHub download and published SHA-256 `b982262b201e3f19842a6e62b9179056079cd03e4eafb27eb0692814572aab95`. All seven universal executables passed strict verification. Rust passed 208 tests with three ignored. Strict Clippy, packaged MCP, and local replica checks passed. The canonical app occupies 44,836 KiB and registers all three extensions. The task-owned synthetic vaults, build, benchmark code, and duplicate downloads were removed. Free space increased by 2,048,616 KiB between the immediately preceding and following checks.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** These additional Find projections are outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 74 saved comments in search

[Download Preview 74](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.74). Commit `ffe6205` adds saved comments to the Rust lexical index used by the Library, CLI, and MCP. The packaged helper matched 16/16 CLI and 24/24 MCP comment-search projections against Build 144. It preserved comment Markdown in queried excerpts. Build 144 median warm MCP comment search took 4.482 ms versus 0.600 ms in Preview 74. The equivalent body query took 4.463 ms in Build 144 and 0.624 ms in Preview 74. Highlights and internal substrings remain open. [Find QA](docs/qa/find-excerpts.md#saved-comments-in-preview-74) · [Performance](docs/qa/performance.md#saved-comment-find-in-preview-74)

The independent GitHub download matched the uploaded 13,375,637-byte universal ZIP and published SHA-256 `0b169b43cf2368d738c56540a7a73c6c5e40634e0cdd515408f310896c6912b0`. All seven universal executables passed strict verification. Rust passed 209 tests with three ignored. Strict Clippy, packaged MCP, and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 44,868 KiB and has three registered extensions. CleanOS verified removal of the synthetic vaults, build outputs, test scripts, duplicate downloads, and superseded bundle. Available space increased by 2,015,420 KiB between the checks immediately before and after removal.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Comment search is outside the fixed sample. Spherical e-means remains queued after Build 144 parity. [Acceptance sample](docs/qa/acceptance.md)

## Preview 75 saved highlights in search

[Download Preview 75](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.75). Commit `132013b` indexes highlight quotations and attached notes for the Library, CLI and MCP. The packaged helper matched 20/20 CLI and 30/30 MCP Find projections against Build 144. A synthetic vault written by Preview 74 kept the original annotation and found it by quotation after migration. Deleting the highlight removed its match. Median warm MCP highlight search took 0.634 ms in Preview 75 and 5.023 ms in Build 144. [Find QA](docs/qa/find-excerpts.md#saved-highlights-in-preview-75) · [Performance](docs/qa/performance.md#saved-highlight-find-in-preview-75)

The independent GitHub download matched the uploaded 13,376,012-byte ZIP and published SHA-256 `803b486bf3897be338a893d2720e21aa1afbf6c99ef6a6d841f46a8aaaabefe4`. All seven universal executables passed strict verification. Rust passed 209 tests with three ignored. Strict Clippy, packaged MCP and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 44,868 KiB and has three registered extensions. CleanOS verified removal of the test vaults, build outputs, release copies and superseded bundle. Available space increased by 2,270,848 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Highlight search is outside the fixed sample. The follow-up verified that Build 144 treats an unquoted named color as an image filter even when combined with a filename term. Its quoted form searches literal text. Internal-substring matching and the exact color behavior remain open. The publisher's legacy endpoints still returned HTTP 429. [Query comparison](docs/qa/find-excerpts.md#follow-up-on-internal-substrings) · [Legacy fixtures](docs/qa/tooling-and-migration.md#legacy-fixture-availability) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 76 color queries in CLI and MCP

[Download Preview 76](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.76). Commit `82f11a7` adds named and hex color queries to CLI and MCP Find. It combines them with filename text or other color terms and preserves quoted terms for lexical search. The packaged tool matched 47/48 CLI and 141/144 MCP results on the first swatch fixture, up from 7/48 and 21/144. A separate swatch fixture matched 29/42 ordered CLI results, up from 0/42. The warm named-color request returned three results in both apps and took 0.795 ms median in Scrollable versus 8.848 ms in Build 144. [Find QA](docs/qa/find-excerpts.md#color-queries-in-preview-76) · [Performance](docs/qa/performance.md#color-find-in-preview-76)

The independent GitHub download matched the uploaded 13,394,042-byte ZIP and published SHA-256 `b06adf1e7c57617368f6bfd4895d3fc9cbef4f9fa1caa9fa14c3872af8d07a13`. All seven universal executables passed strict verification. Rust passed 209 tests with three ignored. Strict Clippy, packaged MCP and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 44,916 KiB and has three registered extensions. CleanOS verified removal of test vaults, swatches, compile products, scripts, duplicate downloads and the superseded bundle. Available space increased by 2,447,184 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** These queries fall outside the fixed sample. The next search comparison uses the measured case, accent, punctuation, phrase and internal-substring corpus. Native Library named-color routing and exact color ranking remain open. [Literal query evidence](docs/qa/find-excerpts.md#literal-text-and-separators) · [Acceptance sample](docs/qa/acceptance.md)

## Preview 77 literal search

[Download Preview 77](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.77). Commit `55f684d` supports internal substrings, literal punctuation, and contiguous quoted phrases in Library, CLI, and MCP. The packaged helper matched 51/51 CLI and 153/153 MCP projections against Build 144. The native Library RPC and Select All returned the same ordered IDs for three representative queries. A Preview 76 vault upgraded with its capture, reader text, and highlight intact. On the 1,500-note workload, an internal query returning 20 results took a median 0.913 ms versus 61.384 ms in Build 144. The lexical index grew from 432 KiB to 880 KiB on equivalent Scrollable fixtures. [Find QA](docs/qa/find-excerpts.md#literal-matching-in-preview-77) · [Performance](docs/qa/performance.md#literal-find-on-1500-synthetic-notes)

The independent GitHub download matched the uploaded 13,392,015-byte ZIP and published SHA-256 `cc8e6009bf20bfb6b9003c474feb2b3c1b7ed7ed66363926fe3076870e8e2f76`. All seven universal executables passed strict verification. Rust passed 210 tests with three ignored. Strict Clippy, packaged MCP and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 44,904 KiB and has three registered extensions. CleanOS verified removal of test vaults, scripts, build products, release copies and the superseded app. Available space increased by 2,312,624 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** The new literal cases fall outside the fixed sample. Native input and rendering, color ranking, semantic alternatives, and first-run interaction remain open. E-Means remains queued after parity. [Acceptance sample](docs/qa/acceptance.md)

## Preview 78 native color actions

[Download Preview 78](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.78). Commits `3fa3f98` and `30794f8` add native named and hex color suggestions, Return on a canonical suggestion, a removable color chip, and persisted named-color Smart Space filters. Build 144 and the packaged Preview 78 accepted the tested prefix and retained the active chip after Escape. The candidate also selected the expected PNGs from a four-item fixture and restored all four when cleared. Median Yellow action time in an empty Library was 342 ms in Build 144 and 509 ms in Preview 78. [Native QA](docs/qa/smart-spaces.md#named-color-actions) · [Performance](docs/qa/performance.md#native-yellow-search-action)

The independent download matched the uploaded 13,427,031-byte ZIP and published SHA-256 `4f6ea3a01943cd3d76a15cbc8e6852ec1effff003c79599275fad1950706539e`. All seven universal executables passed strict verification. Rust passed 211 tests with three ignored. Strict Clippy, packaged MCP, and local replica checks passed. The canonical app at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app` occupies 45,072 KiB. Its three extensions remain registered after removing the temporary app registrations. CleanOS verified removal of the test app, vaults, build files, scripts, release copies and superseded bundle. Available space increased by 2,103,816 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** The native color action falls outside the fixed sample. The command palette's exact row order and text-query persistence, multiple active color chips, and exact ranking remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 79 submitted Library search

[Download Preview 79](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.79). Commit `646c0b6` separates draft search text from applied criteria. Paired native checks covered Return, Escape, adding a second term and clearing the unsaved term on navigation. The packaged candidate also narrowed a three-note fixture, saved a two-term Smart Space and combined a text criterion with Yellow. Build 144's empty Library reached the applied chip in 278 ms median. The candidate reached the chip and two filtered cards in 504 ms median. Both timing runs used six trials with different fixtures and completion conditions. [Native search QA](docs/qa/smart-spaces.md#submitted-library-text-search) · [Timing](docs/qa/performance.md#submitted-library-text-search-in-preview-79)

The 13,478,689-byte GitHub download matched the uploaded archive and published SHA-256 `3c92ef9ba57a821ebf974d5f846c8f7dd9189d7dd8534f3ca03a30ea95f83e10`. Seven universal executables passed strict ad-hoc signature and architecture verification. Rust passed 211 tests with three ignored. Strict Clippy, packaged MCP and local replica smoke tests passed. The canonical app occupies 45,348 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`, with all three extensions registered at that path. CleanOS verified removal of the task's disposable builds, vaults, automation, release copies and superseded app. Available space increased by 2,485,608 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** The submitted-query checks fall outside the fixed sample. First-run and voice comparisons, the remaining meaning-search mismatch, full command-palette ordering and exact CLI/MCP responses remain open. Both publisher legacy links returned HTTP 429 with a Vercel challenge during a read-only follow-up. A genuine legacy fixture is still needed for paired migration QA. The e-means evaluation remains scheduled after Build 144 parity. [Acceptance sample](docs/qa/acceptance.md) · [Legacy migration evidence](docs/qa/tooling-and-migration.md#legacy-installer-acquisition-follow-up)

The isolated meaning helper replay matched the recorded Build 144 counts for all 11 complete-note queries and five of six truncated-note queries. The truncated `bike` mismatch reproduced. CleanOS verified removal of the fixture build and caches. [Meaning search replay](docs/qa/semantic-corpus.md#preview-79-isolated-replay)

## Preview 80 Markdown capture reads

[Download Preview 80](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.80). Commit `4219749` adds `--md` and `--format md` to `capture get` and `get`. Seven paired cases matched on Markdown content and exit codes after accounting for product-specific deep links, resource schemes, attachment paths, and comment IDs and provenance. The tested two-note read took 12.69 ms in Build 144 and 5.67 ms in the downloaded Scrollable helper at the median of nine alternating trials per app. [CLI QA](docs/qa/cli.md#markdown-capture-reads) · [Performance](docs/qa/performance.md#cli-markdown-get-in-preview-80)

The 13,487,123-byte release archive matched the independent GitHub download and the published SHA-256 `fee61fbd553a0b0aecb70e9432bd6060f8a2b0a7eb3ed51be97b63896b00ae94`. Seven universal executables passed strict ad-hoc signature and architecture verification. Rust passed 212 tests with three ignored. Strict Clippy, packaged MCP and local replica smoke tests passed. The canonical app occupies 45,384 KiB at `/Users/michaelwong/Developer/Scrollable/dist/Scrollable.app`. All three extensions registered there. CleanOS verified removal of task builds, scripts, vaults, release copies, and the superseded app. Available space increased by 2,075,644 KiB between the checks immediately before and after cleanup.

**Fixed sample 39/52 (75%), native workflows 24/28 (86%), CLI availability 31/31 (100%), MCP sample 4/4 (100%).** Markdown Get falls outside the fixed sample. Grouped Find and List Markdown, the reference-created MCP handoff, and remaining native and distribution checks are open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 81 Markdown List and Find

[Download Preview 81](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.81). Commits `89ca6b5` and `93ccd28` add Markdown List and Find with excerpts, filters, refinements, and optional context. All 16 paired projections, continuations, and exit codes matched. Grouped creation sorting uses the saved original subsecond timestamp for imported captures. A replay confirmed a nonempty Build 144 `alternatives.withoutFilters` object in the CLI and all three MCP formats. Scrollable shows the alternative count in CLI Markdown. Ranked samples for structured CLI and MCP, and Build 144's active-only text search restriction, remain open. [CLI QA](docs/qa/cli.md#markdown-list-and-find) · [MCP evidence](docs/reference-mcp-inventory.md#resurf_find)

The downloaded helper took 5.95 ms for Markdown List and 6.30 ms for Markdown Find. Build 144 took 13.15 ms and 15.64 ms. On 12,000 native notes, the existing indexed List route measured 11.92 ms, compared with 12.06 ms in Preview 80. [Performance](docs/qa/performance.md#cli-markdown-list-and-find-in-preview-81)

The independent 13,508,777-byte release download matched SHA-256 `2199a00c2f3d52a886078a9a1fe70ac7b09b2c01e589cc7bd12cccebc8b8f162`. Seven universal executables passed strict signature and architecture verification. Rust passed 214 tests with three ignored. Strict Clippy, packaged MCP, and local replica checks passed. All three extensions registered at the canonical app, which occupies 45,420 KiB. CleanOS verified removal of the disposable builds, scripts, vaults, archives, and superseded app. Available space increased by 2,466,412 KiB across the cleanup checks. **Fixed sample 39/52 (75%).** E-Means remains scheduled after parity. [Acceptance sample](docs/qa/acceptance.md)

## Preview 82 ranked Find alternatives

[Download Preview 82](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.82). Commit `94f690f` adds structured `withoutFilters` alternatives to CLI and MCP Find. The downloaded helper matched ten CLI and nine MCP projections against Build 144. The primary page stays empty. Samples preserve the query, vault, lifecycle scope, and Scrollable preference filter. Browse-only count and sample size matched, with different sample ordering. [CLI evidence](docs/qa/cli.md#ranked-find-alternatives) · [MCP evidence](docs/reference-mcp-inventory.md#resurf_find)

The 13,522,267-byte GitHub download matched SHA-256 `b11a096127ebba7c4816d6e19f7c10f466fbc5dfa2b54be38d2906154d6dbcf8`. Seven universal executables passed strict ad-hoc verification. Rust passed 215 tests with three ignored. Strict Clippy, packaged MCP, and local replica checks passed. The canonical app occupies 45,452 KiB and its three extensions registered. CleanOS verified removal of the disposable builds, vaults, scripts, release files, and superseded local app. Available space increased by 2,046,220 KiB between cleanup checks.

**Fixed sample 39/52 (75%).** The new Find cases fall outside that sample. Prioritize native first-run, capture, and agent handoff implementation and paired verification. Defer broad performance testing until the bulk of feature work is complete. Live widget, signed updater, and physical iCloud checks still need the required signing or devices. E-Means remains scheduled after parity. [Acceptance sample](docs/qa/acceptance.md)

## Preview 83 native Copy Hint placement

[Download Preview 83](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.83). Commit `f1b09b9` adds Notch and Floating popup placements. Accepted Copy Hint files and images go to Inbox with a Space selected. The fixture exercised the borderless Notch panel, placement geometry, clipboard eligibility, and a file save through the downloaded Rust helper. It verified the exact managed bytes and Inbox placement. The fixture directly invoked the accept action. [Copy Hint QA](docs/qa/copy-hint.md#preview-83-placement-and-inbox-routing)

Build 144 showed a 419 × 32 point notch hint for a synthetic text copy. The reference vault backup confirmed the saved Inbox note and its full text. The clipboard and Notch preference were restored, and the synthetic note was moved to recoverable Trash. The Library returned to zero active items. Floating popup bounds, same-payload live shortcut comparison, and Drop to Capture remain open.

The 13,537,819-byte public archive matched the independent download and SHA-256 `bba6b6f7a6769659ea3a3b7648cbe7a55bf1d74d1bac2f6b27620874daae285f`. Seven universal executables passed strict ad-hoc verification. Packaged MCP and local replica smoke checks passed. All three extensions registered at the 45,520 KiB canonical app. CleanOS removed the temporary harnesses, builds, backup, vaults, archives, and superseded app. Available space increased by 1,563,892 KiB between cleanup checks. **Fixed sample 39/52 (75%).** This Copy Hint check is outside the sample. [Acceptance sample](docs/qa/acceptance.md)

## Core scope and visual style baseline

Leave notch extensions, Dynamic Island-style behavior, and related parity checks out of the release scope. A packaged Copy Hint follow-up surfaced no hint or new capture. The fixture restored the clipboard and stopped the temporary app. Keep work on the core library, CLI and MCP.

The native image relevance fixture uses the Preview 83 Rust helper and nine synthetic images that vary subject and style independently. Apple Vision placed a different-subject, same-style image first for 5/9 anchors. The other 4/9 placed the same subject in a different style first. Source exclusion, exact-copy ordering and Trash filtering passed. Build a held-out design corpus, then compare style ranking and add direct image retrieval to CLI and MCP. The fixed acceptance count remains **39/52 (75%)**. Broad benchmarks remain deferred. [Image similarity evidence](docs/qa/similar-inspector.md#visual-style-baseline)

## Preview 84 image similarity for agents

[Download Preview 84](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.84). Commit `bd56334` brings Apple Vision image comparison to the read-only CLI `capture similar` and MCP `scrollable_find_similar_images`. Both filter candidates by explicit preference and return capture URIs with distances. The native and packaged CLI ranks matched on the style fixture. The filtered CLI and MCP output matched for likes and dislikes. Tests also verified cross-vault isolation, Trash filtering, and rejection of a managed image path replaced by a symlink. The Build 144 CLI rejected the analogous command and its read-only MCP list contained Find, Get and Read. This extension leaves the fixed parity sample at **39/52 (75%)**.

Rust passed 216 tests with three ignored. Strict Clippy, packaged agent and local replica checks passed. The broader style relevance comparison and successful reference-created MCP handoff remain open. [Image similarity QA](docs/qa/similar-inspector.md#cli-and-mcp-image-similarity-in-preview-84)

The independent 13,606,271-byte GitHub download matched SHA-256 `610363f897e0e729f3a1e6a7f30a857e1685bee7da3d96fd8e9b50721858abb1`. All seven universal executables passed strict signature and architecture verification. The downloaded app passed agent, image relevance and local replica smoke checks. The canonical Preview 84 app occupies 45,724 KiB and all three extensions registered there. CleanOS verified removal of the disposable vaults, builds, scripts, archives and superseded bundle. Available space increased by 2,384,944 KiB between the cleanup checks.

## Preview 85 Find lifecycle parity

[Download Preview 85](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.85). Commit `65da99d` matches Build 144's rejection of nonblank Find queries for deleted and all-state captures. Empty text still allows browsing. Commit `0decafc` applies imported subsecond creation order to MCP Find. The downloaded helper matched 14 CLI and nine MCP projections, and both apps returned the same six deleted IDs in order. The all-state fixture returned the same nine IDs, with one exactly tied descending pair ordered differently. The fixed sample remains **39/52 (75%)**. [CLI evidence](docs/qa/cli.md#find-lifecycle-in-preview-85) · [MCP evidence](docs/reference-mcp-inventory.md#resurf_find)

The candidate's rebuilt meaning helper replayed both saved corpora after checking all 12 input hashes. It matched 11/11 recorded complete-note counts and 5/6 truncated-note counts. `bike` still returns one extra truncated note. The existing ranker remains in place. [Semantic replay](docs/qa/semantic-corpus.md#preview-85-replay)

Rust passed 218 tests with three ignored. Strict Clippy passed, followed by targeted CLI, MCP and sort checks after the ordering change. The independent 13,609,191-byte GitHub download matched SHA-256 `e4f12fd2a2d8835acebfa35f798a26a6e326cee779444b24256ab69db058b28d`. All seven universal executables passed architecture and strict signature checks. Packaged agent and local replica smoke tests passed. The canonical app occupies 45,724 KiB and its three extensions registered. CleanOS verified removal of task builds, fixtures, logs, archives, and the superseded app. Available space increased by 2,186,968 KiB across the cleanup checks.

## Preview 86 native file handoff

[Download Preview 86](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.86). Commit `f241afe` aligns the folder picker, saved dates, and export receipt with Build 144 behavior. The downloaded build's two-note GUI export preserved order, note text, saved dates, and the question in both receipts. The Scrollable receipt resolved its own Markdown and manifest via relative paths and matched the CLI vault ID. Scrollable keeps its context and manifest filenames and includes the question in its Markdown. Commit `decab56` verifies that the imported PDF's derived files stay out of the exported originals. [Reference export](docs/qa/reference-handoff.md#native-file-handoff-comparison) · [Preview 86 evidence](docs/qa/agent-handoffs.md#file-handoff-in-preview-86)

Build 144's in-app MCP Server Test passed read-only access. The standalone helper could not read the same active vault from the shell. No client was configured and the composer still showed disconnected. The live reference MCP link stays open. The local file handoff falls outside the fixed sample, which remains **39/52 (75%)**.

Rust passed 218 tests with three ignored. Strict Clippy and native media and agent fixtures passed. The independent 13,630,003-byte GitHub download matched SHA-256 `b77efc81910171b8c1e24be9b3aaacd177c71ff610d54b12f730ef93242b064e`. All seven universal executables passed strict signature and architecture verification. The packaged agent and local-replica smoke checks passed. The canonical app occupies 45,792 KiB and all three extensions registered. CleanOS verified removal of task builds, exports, logs, vaults, archives and the superseded bundle. Available space increased by 2,231,368 KiB across the cleanup checks.

## Preview 87 populated Library List

[Download Preview 87](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.87). Commit `3a1310e` applies the measured 76-point Comfortable and 44-point Compact spacing. Both apps showed a note preview, title, relative saved age and actions. The candidate menu opened and row activation showed the expected note. The downloaded app exposed both density options and persisted the chosen density. The fixed sample stays **39/52 (75%)**. The populated List check documents new evidence outside that sample. [List evidence](docs/qa/library-organization.md#populated-list-in-preview-87)

Rust passed 218 tests with three ignored. Strict Clippy and List geometry fixtures passed. The independent 13,692,276-byte GitHub download matched SHA-256 `4f7ef98aca56b56b8d1b89c3cc02485ffda5731b917ce24b4eae779402f7c39e`. All seven universal executables passed strict signature and architecture verification, and packaged agent and local-replica smoke checks passed. The canonical app occupies 46,208 KiB and all three extensions registered. CleanOS verified removal of task builds, vaults, logs, archives and the superseded app. Available space increased by 2,129,096 KiB across the cleanup checks.

## Preview 88 composition similarity

[Download Preview 88](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.88). Commit `edbc18b` adds the Composition mode. Composition is an opt-in image comparison in the native reader, CLI and MCP. The held-out alternating-palette design cards yielded 18 of 18 possible top-three same-layout matches with Composition, eight with Vision, and six with a palette histogram. The one-palette layout stress variant yielded 18 with Composition and the palette histogram and seven with Vision. The comparison covers generated layout families. Broader visual-style testing and E-Means remain open. This extension leaves the fixed Build 144 sample at **39/52 (75%)**. [Scoring evidence](docs/qa/similar-inspector.md#composition-relevance-in-preview-88)

Rust passed 218 tests with three ignored. Strict Clippy and the native style fixture passed. The independent 13,732,610-byte GitHub download matched SHA-256 `a80b0d3d2afdf1ca3ee90d77c415c3f097309ee8881b4cb97a4abd1f7e311586`. All seven universal executables passed strict signature and architecture checks. The downloaded build passed packaged MCP and local replica smoke checks. The canonical app occupies 46,332 KiB and all three extensions registered. CleanOS verified removal of the build products, scripts, synthetic vaults, release copies and superseded bundle. Available space increased by 2,556,000 KiB across the cleanup checks.


## Preview 89 creation-time ties

[Download Preview 89](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.89). Commit `1c0c356` sorts exactly tied imported capture dates by ascending ID in CLI Find and List and MCP Find. The downloaded helper matched all 36 ordered Build 144 projections. The Rust regression verifies one-item pages on both sides of an exact tie. Rust Anything 5.1.1 matched all four projected public CLI cases after the replay treated opaque cursors by presence. All four complete response payloads still differed. [Creation-time evidence](docs/qa/cli.md#imported-creation-time-ties)

On nine public-domain Met paintings crossing artist and subject, Vision returned a same-subject image first in nine cases and Composition in six. Each returned zero same-artist images first. Keep Composition as an opt-in layout comparison. A larger graphic-design corpus with human similarity judgments is the next relevance check. E-Means follows the core parity milestone. [Image relevance evidence](docs/qa/similar-inspector.md#paintings-with-crossed-artist-and-subject-labels)

Rust passed 218 tests with three ignored and strict Clippy passed. The independent 13,736,249-byte ZIP matched SHA-256 `54032784219e0a014af7bca7fa28042037503d608e394d57e9a72d2462cc36b2`. All seven universal executables passed strict signature and architecture verification. Packaged agent and local replica checks passed. Rust 1.98.1 produced the signed preview after the 1.97.1 release build hit the host linker's alignment error. The successful build reported a debug-stripping warning. The canonical app occupies 46,620 KiB and all three extensions registered. CleanOS verified removal of this checkpoint's builds, vaults, downloads, temporary Rust Anything install, and superseded local bundle. Available space increased by 1,941,132 KiB across the cleanup checks.

Craft Anything's installed CLI and configured MCP launch both reported the latest `0.6.1`. The existing chat connection still reported `0.6.0`. The new comparisons used the public Build 144 interfaces. [Tooling](docs/qa/tooling-and-migration.md)

**Fixed Build 144 sample 39/52 (75%).** CLI availability remains **31/31 (100%)**, sampled MCP **4/4 (100%)**, and sampled native workflows **24/28 (86%)**. The new creation-order cases are outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)


## Preview 90 Library Composition

[Download Preview 90](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.90). Commits `af2fa54` and `dd11b7f` carry the selected image comparison from Similar into the main Library and saved Smart Spaces. The native fixture confirmed that a reopened Composition filter returns the direct Composition ranking and that legacy filters use Visual. The Rust fixtures verified validation, vault reopen, and backup. The native fixture exercised the Library model with the independently downloaded Rust helper. Foreground button and screen comparison for this added mode remains open. [Native and backup evidence](docs/qa/similar-inspector.md#library-composition-in-preview-90)

Rust passed 218 tests with three ignored and strict Clippy passed. The independent 13,749,779-byte ZIP matched SHA-256 `0bb242404da2027cc1b698f2d8c0155140b721130d5d08c3086c821ce526472f`. All seven universal executables passed strict signature and architecture checks. Packaged MCP and local replica checks passed. The 46,668 KiB canonical app registered all three extensions. CleanOS verified removal of the temporary build, test vaults, caches, release copies, and superseded local app. Available space increased by 1,818,148 KiB across the cleanup checks.

**Fixed Build 144 sample 39/52 (75%), app interface and native workflows 24/28 (86%), MCP sample 4/4 (100%), CLI availability 31/31 (100%).** The related-image mode adds no fixed-sample credit. The installed Build 144 GUI had no vault switch control and the bundled helper returned `vault_invalid` for the native path it advertised. A successful reference-created MCP selection link still needs an isolated native session. First-run and microphone comparisons, the meaning-search mismatch, broader style relevance, and signed or physical-device checks remain open. [Acceptance sample](docs/qa/acceptance.md) · [Reference connection check](docs/qa/reference-handoff.md#preview-89-isolation-follow-up)


## Preview 91 MCP history order

[Download Preview 91](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.91). Commit `85e75cc` applies the grouped CLI history ordering to MCP Find. The independently downloaded helper matched 12/12 Build 144 cursor walks across Updated, Opened, both directions and three lifecycle scopes. Preview 90 matched 6/12. The result fingerprint rejects a cursor when the ordered results change. The fixed acceptance sample remains 39/52 (75%). [Paired MCP checks](docs/qa/sort-history.md#mcp-history-sorting-in-preview-91)

Rust passed 218 tests with three ignored and strict Clippy passed. The 13,749,822-byte public ZIP matched SHA-256 `936de37e7a4f994bf70a322f7f6b95d7e44a6bb3042580b23dbaf30bd20ead37`. All seven universal executables passed strict signature and architecture checks. Packaged agent and local replica checks passed.

## Preview 92 Smart Space sidebar colors

[Download Preview 92](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.92). Commit `a4ed662` adds a Smart Space sidebar palette, default color, and persistence in Rust. Build 144 showed a name editor and 20 swatches. In Scrollable's native fixture, a chosen tint persisted and reset without changing the active search. The palette colors and editor layout are Scrollable's own. The independently downloaded helper migrated a real Preview 91 vault and retained its existing filters. An upgraded schema 27 vault requires Preview 92 or later. [Paired UI and migration evidence](docs/qa/smart-spaces.md#sidebar-appearance-in-preview-92)

Rust passed 219 tests with three ignored and strict Clippy passed. The independent 13,779,565-byte ZIP matched SHA-256 `e266be8d28e91d8440b93824596d6dee6c70667948532c971265bfc9e772830d`. All seven universal executables passed strict signature and architecture verification. Packaged agent and local replica checks passed. The downloaded helper also repeated all 12 Build 144 history matches. The canonical app occupies 46,820 KiB and its three extensions registered. CleanOS verified removal of the owned test builds, vaults, scripts, fixtures, release copies and superseded local apps. Available space increased by 1,921,572 KiB across the combined checkpoint cleanup.

**Fixed Build 144 sample 39/52 (75%), app interface and native workflows 24/28 (86%), MCP sample 4/4 (100%), CLI availability 31/31 (100%).** Both new checks fall outside the fixed sample. The successful native reference MCP handoff, first-run and physical voice behavior, and broader image style relevance remain open. [Acceptance sample](docs/qa/acceptance.md)


## Preview 93 versioned MCP submissions

[Download Preview 93](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.93). Commit `af46a82` adds versioned text and link batch receipts to MCP. An identical request replays the stored ordered results through MCP or CLI in the same vault. Add-only callers cannot change an existing link's tags or Spaces through submission. Notes retain supplied descriptions, citation URLs, tags and existing Spaces.

The downloaded helper matched seven Build 144 CLI receipt projections and five capture fields. The paired comparison covers partial and complete batches, stable replay, changed-request conflicts and invalid input. The Build 144 MCP probe returned `scope_denied` because Add was disabled. This comparison uses Build 144 CLI output as the behavioral reference. Direct MCP receipt and asset parity remain open. [Evidence](docs/qa/reference-submit.md#versioned-submissions-over-mcp-in-preview-93)

Rust passed 220 tests with three ignored and strict Clippy passed. The independently downloaded 13,804,569-byte ZIP matched SHA-256 `4b98a3795b5dc8675bc16e027ff1e2aaa8d750cefdbfa7303fc6d2e3ce589228`. All seven universal executables passed strict architecture and signature checks. Packaged agent and local replica smoke checks passed. The canonical app occupies 46,872 KiB and all three extensions registered. CleanOS verified removal of checkpoint builds, test vaults, scripts, release copies and the superseded local app. Available space increased by 1,695,560 KiB across cleanup.

**Fixed Build 144 sample 39/52 (75%), native app 24/28 (86%), MCP sample 4/4 (100%), CLI availability 31/31 (100%).** Submission receipt checks fall outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 94 Library author filters

[Download Preview 94](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.94). Commit `70b60e8` adds the Author chooser for Library and Smart Spaces. In the foreground native fixture, the alias Ceramicist found Avery Clay and selecting it narrowed four captures to the two authored works. The saved Smart Space reopened with the same results and author chip. Build 144 exposed Author and its search field. The populated reference author comparison remains open. The fixed acceptance sample remains **39/52 (75%)**. [Author filter evidence](docs/qa/smart-spaces.md#author-filter-in-preview-94)

Rust passed 221 tests with three ignored, and strict Clippy passed. The independently downloaded 13,873,592-byte ZIP matched SHA-256 `ed8cabcd36079542fd91b13cb0701f13a90d96c03a198baaa52842d53c457a01`. All seven universal executables passed signature and architecture checks. Packaged agent and local replica smoke tests passed. The release build reported a debug-stripping warning. The canonical app occupies 47,284 KiB and all three extensions registered. CleanOS verified removal of the task build, fixture vault, release copies and superseded bundle. Available space increased by 1,831,428 KiB across the cleanup checks.

### Graphic design relevance

A reviewer labeled 12 Library of Congress posters across three layout styles and four themes before scoring. Vision ranked a different-theme same-style poster first for 5/12 queries. Composition did so for 3/12 and recovered 12/36 same-style targets in the top three, compared with Vision's 10/36. The downloaded Preview 94 helper matched all 24 direct rankings through both CLI and MCP. Four additional preference comparisons returned the same explicitly liked or disliked capture through both surfaces. Vision remains the default and Composition stays optional. This candidate-only relevance test leaves the fixed sample at **39/52 (75%)**. [Poster inputs and evidence](docs/qa/similar-inspector.md#cross-theme-poster-relevance-in-preview-94)

## Preview 95 color-search aliases

[Download Preview 95](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.95). Commit `38e1ac4` recognizes Scarlet as Red and Violet as Purple in CLI and MCP Find. Quoted terms still match saved text. The downloaded helper matched 34/48 ordered projections on each surface against Build 144, up from 33/48. Rust Anything 5.1.1 replayed six projected CLI cases. The reference passed 6/6, Preview 94 passed 2/6, and Preview 95 source passed 4/6. The fixed sample remains **39/52 (75%)**. [Swatches and replay evidence](docs/qa/find-excerpts.md#scarlet-and-violet-in-preview-95)

The targeted Rust test suites passed 42 checks and strict Clippy passed. The independently downloaded 13,872,087-byte ZIP matched SHA-256 `78957da2e88aaca6ea6fcf7d2e72f5a7f8cd584df409b2a5f9b39117b800786d`. All seven universal executables passed signature and architecture checks. Packaged agent and local replica checks passed. The release build reported a debug-stripping warning. The canonical app occupies 47,280 KiB and all three extensions registered. CleanOS verified removal of the checkpoint builds, test vaults, scripts, temporary Rust Anything install, release copies, superseded bundle and the generated index from the disposable reference vault. Available space increased by 1,295,092 KiB across the cleanup checks.

### Native reference follow-up

Build 144 indexed all 12 posters and returned two same-style, different-theme matches in the top three across 12 anchors. Vision returned ten and Composition returned twelve. Three reference anchors showed the empty state. Every displayed reference match carried the same-day label. This comparison measures the native result lists on one collection. Reference inclusion rules and the effect of recency remain open. [Ordered reference results](docs/qa/similar-inspector.md#build-144-native-replay)

The populated Build 144 Author picker found the test quote's author and applied the chip. Its Save as smart space action opened the naming dialog. The test canceled and cleared the filter. All twelve poster captures moved to recoverable Trash, leaving the original synthetic quote active. The model and index were removed, and the fixed acceptance sample stays **39/52 (75%)**. [Author verification](docs/qa/smart-spaces.md#author-filter-in-preview-94)

## Preview 96 native Similar result count

[Download Preview 96](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.96). Commit `33bc555` lets the native Similar inspector, Like This Library filter, and saved Smart Space return up to five still images. The foreground Swift fixture showed five matches for the same Spare our trees poster that returned five in Build 144. Both Scrollable modes showed five, and the saved Composition view reopened with the same order. The downloaded helper passed native fixture checks for the top three in CLI and MCP and explicit preference filtering. The fixed acceptance sample remains **39/52 (75%)**. [Native result check](docs/qa/similar-inspector.md#five-native-still-image-results-in-preview-96)

The independently downloaded 13,872,264-byte ZIP matched SHA-256 `3a38299a81e413e8c17573a362889728decc6b905170e9ed63db37003e4a5a96`. All seven universal executables passed signature and architecture checks. Packaged agent and local replica checks passed. The release build reported a debug-stripping warning. The canonical app occupies 47,280 KiB and all three extensions registered. CleanOS verified removal of build outputs, fixture apps and vaults, compiler caches, release copies, and the superseded app. Available space increased by 1,351,060 KiB across cleanup.

## Preview 97 creation date editing

[Download Preview 97](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.97). Commit `9cf0136` adds a Created calendar to Info and persists edits in Rust. Both apps saved a calendar-day change. The foreground Scrollable fixture showed the changed date and reordered the grid after navigation. The downloaded CLI and MCP read the edited date. The Rust regression verifies date filtering, stale and repeated writes, imported date order, backup, and local replication. [Date editing evidence](docs/qa/similar-inspector.md#creation-date-editing-in-preview-97)

Backdating a close match and a checkerboard control by one month in Build 144 removed each same-day label. Both stayed in the same positions. The model and index were removed and the four test images moved to recoverable Trash. The fixed sample remains **39/52 (75%)**. [Controlled reference comparison](docs/qa/similar-inspector.md#save-date-and-similar-labels-in-build-144)

Targeted Rust suites passed 43 tests with two ignored. Strict Clippy passed. The independently downloaded 13,906,337-byte ZIP matched SHA-256 `7bc9281cfd430a965c04c7e952ef562c86f3364f274ba39fc341a6f663592163`. All seven universal executables passed signature and architecture checks. Packaged agent and local replica checks passed. The release build reported a debug-stripping warning. The canonical app occupies 47,400 KiB and all three extensions registered. CleanOS verified removal of build outputs, fixture apps and vaults, compiler caches, release copies, and the superseded app. Available space increased by 1,520,076 KiB across cleanup.

## Preview 98 same-day Similar labels

[Download Preview 98](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.98). Commit `186932d` labels Similar results that share the anchor's saved calendar day. The foreground fixture showed the label in Visual and Composition. The nearest Visual match kept its position after backdating and appeared without the label. The native regression and downloaded helper repeated the ordered ranking checks. The paired date-label evidence leaves the fixed sample at **39/52 (75%)**. [Native verification](docs/qa/similar-inspector.md#same-day-labels-in-preview-98)

Thirty targeted Rust tests and strict Clippy passed. The independently downloaded 13,915,666-byte ZIP matched SHA-256 `fb844f528eec60698c0c29fcbb6a6ce18a193be7c8bb142228f8a4a0c2c2b44b`. All seven universal executables passed signature and architecture checks. Packaged agent and local replica smoke tests passed. The release build reported a debug-stripping warning. The canonical app occupies 47,440 KiB and all three extensions registered. CleanOS verified removal of builds, fixture apps and vaults, caches, release copies, and the superseded app. Available space increased by 1,501,728 KiB across cleanup.

## Preview 99 structured agent exports and style review

[Download Preview 99](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.99). Commits `b93ea65`, `aaecb82` and `9d9d9e5` export ordered JSON records with saved timestamps, capture links, exact bodies, saved notes and cached articles. The native fixture checked both a two-capture attachment export and a 17-capture export spanning two read batches. A missing capture in the second batch left no destination folder or staging files. Build 144's disconnected composer offered Markdown and file export for the existing synthetic quote. A successful reference MCP selection link remains open. [Structured export](docs/qa/agent-handoffs.md#structured-source-records-in-preview-99) · [Reference options](docs/qa/reference-handoff.md#preview-99-connection-follow-up)

A second reviewer agreed on 10 of the 12 archival poster labels. Under the second set, Composition recovered 12 of 32 possible cross-theme style matches in the first three results. Vision recovered six and the recorded Build 144 results recovered four. Composition had the highest style nDCG@3 under both label sets. Keep the existing modes while gathering a second design collection. E-means remains after the core release work. [Independent labels and scores](docs/qa/similar-inspector.md#second-poster-review-in-preview-99)

The independently downloaded 13,909,258-byte ZIP matched SHA-256 `0799b80c690078c7192e8fa2dab4831bbb28b15bcebf65fb3748615fb83f3b1b`. Native media fixtures, packaged MCP, local replica tests, and strict signatures for all seven universal executables passed. All three extensions registered from the 47,168 KiB canonical app. CleanOS verified removal of the checkpoint's 1,028,264 KiB scratch tree, including builds, vaults, images, scripts, release copies, and the superseded app. The original milestone journal remains active at 68 KiB pending the unresolved comparisons.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The export and independent scoring fall outside the fixed sample. First-run and microphone behavior, the genuine native selection link, full CLI response and semantic ranking equivalence, physical sync, and signed distribution still need evidence. [Acceptance sample](docs/qa/acceptance.md)

## Preview 100 ranked CLI Search and poster holdout

[Download Preview 100](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.100). Commits `0d56527` and `827bb5a` add `--words-only`, ranked excerpts, and Markdown and pretty output to `capture search`. The downloaded helper matched 16 JSON projections, 12 formatted result checks, and two invalid limits against Build 144. Rust Anything 5.1.1 replay improved from 0/8 in Preview 99 to 8/8 in the downloaded release. The default page stays at 50 and callers can continue using Scrollable cursors. The two products differ in reported totals, and enabled meaning on this command remains open. [CLI evidence](docs/qa/cli.md#ranked-search-in-preview-100)

Two reviewers independently labeled a disjoint 19-image Poster Parade holdout and agreed on 17 labels. Composition found 13/54 and 12/49 cross-theme style matches in the top three under the two label sets. Vision found 11/54 and 9/49. The candidate helper reproduced all 38 direct rankings through CLI and MCP, plus four explicit preference-filter checks. The small difference in absolute retrieval quality keeps both modes available. [Holdout evidence](docs/qa/similar-inspector.md#poster-parade-holdout)

Fifty-five targeted Rust tests and strict Clippy passed. The independently downloaded 13,917,489-byte ZIP matched SHA-256 `efa6000bb29bfcb48ac8d5aff8ed1011a748df172695fa49600843b46210b9d2`. All seven universal executables passed signature and architecture verification. Packaged MCP and local replica checks passed. All three extensions registered from the 47,200 KiB canonical app. CleanOS verified removal of both build targets, test vaults, image and replay files, ZIP copies and the superseded app. Free space increased 1,565,096 KiB across cleanup. The installed Craft Anything CLI and direct MCP handshake reported 0.6.1, the current stable release.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** Search format and style-relevance tests add evidence outside the fixed sample. Full semantic ranking and a successful genuine reference selection link remain open. Build 144's queryless fallback followed the measured filesystem enumeration. Scrollable uses creation order. The next core work is the enabled meaning and successful agent handoff comparison. E-means and broad performance QA stay after core work. [Acceptance sample](docs/qa/acceptance.md)

## Preview 101 meaning in CLI and MCP Find

[Download Preview 101](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.101). Commit `3f26555` connects CLI Search, CLI Find and MCP Find to the existing local Apple ranker when the current vault allows it. Word matches appear first in relevance order. Semantic matches include attribution and a count across pages. Words-only requests bypass the ranker. Candidate text streams from one SQLite read snapshot. The native settings fixture passed and the downloaded helper verified opt-in, attribution, word priority, words-only, and revocation using actual Apple embeddings. [Meaning search evidence](docs/qa/semantic-corpus.md#combined-cli-and-mcp-meaning-in-preview-101)

All three Scrollable surfaces agreed on the 17 fixture queries. They matched Build 144's recorded counts on 11/11 complete-corpus queries and 5/6 truncated-corpus queries. The extra truncated `bike` hit remains. A live Build 144 helper and the downloaded Scrollable helper matched eight disabled or words-only CLI projections and four MCP projections. Live enabled reference CLI/MCP and a native selection link still need an isolated reference session with a connected client and a vault the helper can read. [Reference handoff](docs/qa/reference-handoff.md#preview-99-connection-follow-up)

Sixty targeted Rust tests and strict Clippy passed. The independently downloaded 13,941,330-byte archive matched SHA-256 `64cd4196a3d259c7176691946d86ea4d1882676b1a7a5c9001f0d8a8972cbf43`. All seven executables passed strict universal verification. Packaged agent and local replica smoke tests passed. The 47,244 KiB canonical app registered its three extensions. CleanOS verified removal of the owned builds, temporary vaults, scripts, caches, archive copies, and the superseded app. Available space increased by 1,809,640 KiB across cleanup.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The new search surfaces extend coverage outside the fixed sample. The `bike` discrepancy and successful reference selection handoff remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 102 grouped media search

[Download Preview 102](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.102). Commit `0817e51` adds bounded image OCR, PDF text, and text attachments to the body of new grouped Media Capture posts in review order. The native fixture passed literal retrieval through the Library store, CLI Find, and MCP Find. It also verified the semantic document projection, preservation of the originals when extraction fails, and a UTF-8 boundary at the combined text limit.

The packaged Apple ranker returned the same synthetic grouped-post meaning hit through the native Library route, CLI Find, CLI Search, and MCP Find. Words Only returned no hit. The packaged and reference helpers matched all nine paired word-search projections for a standalone PDF, including a term on page 71 and a no-match control. This comparison does not establish Build 144 grouped-post behavior. Direct PDF Share and the bare CLI file command still save files without extracting text. Meaning search only considers opening passages.

The independent 13,952,607-byte release download matched SHA-256 `3098506ca63c75954b45889a44e8b7346a6353a5f72fcb5697ad1cc6e606d758`. Seven executables passed strict universal and ad-hoc signature verification. Packaged MCP and local replica smoke tests passed. All three extensions registered from the canonical `dist/Scrollable.app` bundle, which occupies 47,260 KiB. CleanOS verified removal of the owned builds, caches, scratch vaults, scripts, archive copies, and superseded bundle.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The new checks fall outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 103 file and PDF Share search

[Download Preview 103](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.103). Commit `6d3b69a` applies the app's local PDF and image extraction to newly staged CLI files and file submissions. The direct PDF Share handler uses the same submission route. Rust persists the original and its extracted text together. `file --no-enrich` skips extraction. An unavailable extractor, timeout, malformed PDF, or locked PDF can leave the original searchable by its metadata alone. Existing captures stay as saved.

The native fixture passed one-save concurrency, routing after a blocked save, byte equality, and receipt replay after Trash. It verified the PDF body, Library word search, CLI Search, and the bare-file option. The packaged helper found a term on page 71 of an 80-page PDF through CLI Find, CLI Search, and MCP Find. In isolated Build 144 vaults the same PDF saved through default file capture, `--no-enrich`, and asset submission. All three returned zero word hits for the sample text. Only default file capture generated a thumbnail. Scrollable adds text retrieval in these routes. The system Apple Preview Share selection remains unverified, and later-page meaning retrieval still needs its own check.

Thirty-eight targeted Rust tests, strict Clippy, the native PDF Share fixture, the image preview fixture, and packaged agent and replica checks passed. The independently downloaded 14,062,128-byte archive matched SHA-256 `869640bd1f3c66a45a28cb9eb2bd06ae477699bfb6150ed3ba2f7e2c7625552a`. Seven universal executables passed strict signature verification. All three extensions registered at the canonical `dist/Scrollable.app` bundle, which occupies 47,684 KiB. CleanOS verified removal of the owned builds, caches, scratch vaults, logs, archive copies, and superseded app.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** These file and Share checks fall outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 104 later PDF meaning search

[Download Preview 104](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.104). Commit `2e42bf6` adds bounded PDF text windows to both Rust semantic document projections. Windows extend to the end of the saved text. The shared Swift ranker separates short pages, and the large-vault shortlist also considers individual PDF passages. Text between sampled windows can still be missed. Other capture kinds retain their prior input to the ranker.

The independently downloaded helper returned a synthetic 80-page PDF for single-word and sentence paraphrases present only on page 80. Library ranking, CLI Find and Search, MCP Find, and the dedicated meaning tool returned the capture. Words Only excluded it. The sentence case also passed with 517 captures and MCP confirmed that shortlisting ran. The Swift fixture passed with Apple embeddings and preserved the prior note-corpus counts of 11/11 and 5/6. The isolated Build 144 helper returned `not_ready` for meaning search. It confirmed literal PDF hits only. [Meaning search QA](docs/qa/semantic-native.md)

Eight targeted Rust tests, strict Clippy, the native fixture, and packaged MCP and replica smoke checks passed. The 14,070,035-byte public archive matched SHA-256 `5267e62afc28cca5269c1a153656d6b220df2ff5b2bc5bfb209bac2d641958a2`. Seven universal executables passed strict ad-hoc signature verification. The 47,556 KiB canonical app registered all three extensions. CleanOS verified removal of the owned scratch builds, caches, fixture vaults, logs, archive copies, and superseded app.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The PDF checks fall outside that sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 105 installed CLI and interface style retrieval

[Download Preview 105](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.105). Commit `2fd15b4` resolves the installed CLI symlink before looking up the bundled ranker. Preview 104 returned `unavailable` on that route. A fresh temporary install of the downloaded 105 CLI verified both visual modes and opted-in meaning search through CLI and MCP.

The interface corpus crossed four subjects, three layouts, and two palettes. Composition returned a different-subject, same-layout result in the top three for 24/24 anchors and Visual did so for 22/24. Requiring a different palette reduced those counts to 0/24 and 9/24, respectively. Weight and contrast probes did not establish a general improvement. Keep both scoring modes and use independently judged examples for the next comparison. Native and CLI matched 48/48 top-five lists. CLI and MCP matched 144/144 lists, including 96 preference-filtered cases. Build 144's public CLI rejected `capture similar`; an enabled native reference replay on these screenshots remains open. [Interface retrieval QA](docs/qa/similar-inspector.md#interface-layout-and-palette-holdout)

Three targeted Rust tests ran with Apple embeddings, and strict Clippy passed. The independent 14,070,046-byte public archive matched SHA-256 `0f1fa0c518c094dea4a298b082e8e07a62739dafd4154a887a0cf73fe966a4e2`. Seven universal executables passed strict signature verification. Packaged MCP and replica smoke checks passed. The canonical app occupies 47,556 KiB and registered all three extensions. CleanOS verified removal of the scratch fixtures, builds, logs, caches, downloaded copies, and superseded app.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The new style and installed CLI checks fall outside the sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 106 Library behind the capture tutorial

[Download Preview 106](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.106). Commit `ced53e1` restores the observed first-run window sequence. Get started leaves the 820 × 580 point tutorial focused and shows a separate Library behind it. The backdrop closes when the checked vault-open route completes. The backdrop ignores pending drafts and reader links. The existing interactive Library receives them once after setup. [First-run observations](docs/onboarding.md)

The isolated foreground candidate showed an 820 × 580 tutorial in front of a 1280-point Library window. Try it opened Quick Capture and Escape returned to the tutorial. Both Skip to library and the full path through screen access, AI skip, library location, and Open library reached the interactive disposable vault. The window inventory confirmed a single Library window after finishing. The fixtures also checked backdrop lifecycle, shortcut acknowledgment, failed-vault recovery, receipt continuity and the finish action position. The finish-action center was within one point of the recorded reference. The reference tutorial interaction and commercial finish screen remain outside this new evidence.

The meaning probe reproduced the tied Apple word similarity of 0.343 for `bike` and `bicycle` in both stored bicycle passages. The tested sentence and nearby-word measurements did not justify changing the expected results. The truncated-corpus mismatch remains open. [Meaning evidence](docs/qa/semantic-corpus.md#candidate-score-comparison-across-both-corpora)

The 14,080,269-byte public archive matched the independent download and SHA-256 `e8b1a16f63b0dec9018cf27d107235a964f3fe298745a302ca0b29f16297789b`. Seven universal executables passed strict signature verification. Packaged MCP and local replica checks passed. The canonical app occupies 47,624 KiB and registered all three extensions. CleanOS verified removal of the owned builds, caches, scripts, logs, test vaults, archives, and superseded app.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The backdrop comparison adds first-run evidence outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 107 CLI file inventory and requested content

[Download Preview 107](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.107). Commit `f8f76c0` counts original notes and saved sidecars in CLI List and Get summaries. Get exposes all registered file roles and adds metadata from the shared vault file reader. `--include content` returns note text. Extracted media text remains available with `--include context`. The existing Scrollable capture and attachment URIs still resolve.

The independently downloaded helper matched Build 144 across 19 projected cases for the same note, PDF and image. The comparison checked ordered IDs, file counts and roles, MIME types, requested content, and context text across default, compact and explicit modes. The PDF original hash and page 71 extraction matched. The thumbnail bytes matched, and their PNG header measures 927 × 1199 while the reference metadata reports height 1200. Scrollable reports the measured dimensions. A two-file probe confirmed the shared checksum budget. [CLI behavior](docs/qa/cli.md)

Sixty-three targeted Rust tests, strict Clippy, and packaged MCP and replica smoke checks passed. The public 14,079,894-byte archive matched the independently downloaded copy and SHA-256 `7ff566ebd07a1e5a93b7f794ec222f9234f9779e886a61879b6cbd61ca9ed060`. Seven universal executables passed strict signature verification. The local canonical app occupies 47,624 KiB and registered all three extensions. CleanOS verified removal of the task's temporary builds, vaults, caches, scripts, downloads, and superseded bundle.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The file inventory cases add evidence outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 108 stable image search for agents

[Download Preview 108](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.108). Commit `3e46890` gives CLI and MCP image ranking a single SQLite read of capture IDs and managed filenames. It closes the database statement before native image decoding. The integration test collected 67 liked candidates, then removed one from the active library using a separate connection. The retained list stayed intact and the next search excluded the removed candidate. Final result validation still excludes captures that become ineligible while ranking.

Forty-five targeted Rust tests and strict Clippy passed. The downloaded CLI and MCP helper matched the Swift fixture's Library rankings in Visual and Composition modes and returned the same liked and disliked captures. On nine synthetic illustrations, Visual ranked the same style with a different subject first in five cases. That measurement covers the Scrollable fixture. Paired Build 144 visual ranking and independent cross-palette judgments remain open. [Visual retrieval QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The independent 14,087,284-byte release download matched SHA-256 `38337365e5ccb1f1bc4dc962530581fc13ca1aeed9832670de847957a493153d`. Seven universal executables passed strict signature verification. The downloaded app passed agent and local-replica smoke checks. The 47,640 KiB canonical app registered all three extensions. CleanOS verified removal of the owned builds, caches, fixtures, logs, duplicate archives, and superseded bundle. Private reference QA evidence remains local.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** These tests add Scrollable-only evidence outside the fixed sample. The next agent comparison is source metadata from the native file picker. The next screen checks are the onboarding tutorial and finish flow. [Acceptance sample](docs/qa/acceptance.md) · [Native file-picker evidence](docs/qa/posts.md)

## Preview 109 original file-picker sources

[Download Preview 109](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.109). Commit `2590254` stores the original basename for individual files saved through native Media Capture. CLI List, Find and Get and MCP Find and Get matched the Build 144 file source kind and basename on the same synthetic PNG bytes. The reference also returned an `inApp` source metadata envelope. The native fixture used the downloaded helper and verified the filename across a title edit, the saved bytes, and separate treatment of grouped posts and screenshots. A separate check replaced the managed file and confirmed that the original source name survived and was readable from a restored backup. [File-picker comparison](docs/qa/posts.md#file-source-in-cli-and-mcp)

A Preview 108 vault upgraded from schema 27 to 28, retained its capture, and did not acquire invented provenance. Sixty-three targeted Rust tests, strict Clippy, native media and agent selection fixtures, and the packaged MCP and replica smoke checks passed. CSV and local replica tests preserved the new field. Update peers before sending the new provenance in a replica revision.

The independently downloaded 14,091,357-byte ZIP matched SHA-256 `b7ae194e8cc8cd7de19a96a3b308aace328410f42102a4b94b2c6dd67aa47e29`. Seven universal executables passed strict signature verification. The canonical app occupies 47,640 KiB and registered all three extensions. CleanOS verified removal of the build, disposable vaults, profiles, caches, logs, duplicate archives, and the superseded app. Private reference evidence remains local.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The five paired file-source comparisons fall outside the fixed sample. Remaining work includes the reference onboarding shortcut and finish flow, the selection link, and independently judged visual ranking across palettes. [Acceptance sample](docs/qa/acceptance.md)

## Preview 110 Library selection shortcuts

[Download Preview 110](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.110). Commits `045f93a`, `8814eda`, and `756d4d9` add Library selection mode and selected-capture keyboard actions. The foreground candidate used Shift–Command–S to enter selection mode, selected two synthetic notes with ordinary clicks, pinned and tagged both, added both to the same Space, scheduled both for Tomorrow, and exited selection mode with Escape. R renamed a third note. Rust readback confirmed the exact same due time on the two selections, the original text in all three notes, and no batch changes to the third. The action sequence follows the publisher's macOS shortcuts. [Library selection QA](docs/qa/library-organization.md#library-selection-keys)

The installed Build 144 Trash screen showed a dedicated batch selection and Restore Selection. Restoring four existing synthetic images moved them out of Trash. The reference process then repeatedly exited with a duplicate capture key while initializing the populated view. Reopening without saved windows still exited. The restored records remain active in the reference QA vault. Full layout and live key-by-key comparisons need a usable reference session.

Fifty-three targeted Rust tests, strict Clippy, and native Swift type-checking passed. The independently downloaded 14,126,138-byte ZIP matched SHA-256 `7796297c869d5295fc5596ba885e26fc690d69f0b4984c562feae812a7a20fa6`. Seven universal executables passed strict signature verification. Packaged agent and local replica smoke checks passed. The canonical app occupies 47,840 KiB and registered all three extensions. The task app exited, and CleanOS removed its build, preferences, test vault, caches, archive copies, and the superseded bundle.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The published shortcut check adds evidence outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 111 meaning search across long saved articles

[Download Preview 111](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.111). Commit `363de83` samples up to 24 bounded passages across saved reader text that exceeds the 3,840-character opening. The shared ranker considers individual article passages when shortlisting and scoring. A changed source URL excludes stale reader text. Very long saved articles can have gaps between sampled windows. [Meaning search QA](docs/qa/semantic-native.md)

The native actor and downloaded helper found a synthetic article for `bike` using a late passage about a bicycle. Library, CLI Find and Search, MCP Find, and MCP Find Meaning agreed. Preview 110 and Words Only returned no such match. An opening-only control stayed absent. In a 517-capture fixture, `bike chain maintenance` recovered the article through the sentence shortlist. One longer paraphrase still missed it. A disposable Build 144 helper reported `not_ready` for meaning search. The native Swift fixture matched 11/11 recorded complete-note counts and 5/6 truncated-note counts. A fresh score probe reproduced the tied 0.343158 word similarity for `bike` and `bicycle`. The evidence did not support changing the cutoff, and the truncated-note discrepancy stays open. [Reference corpora](docs/qa/semantic-corpus.md)

Forty-five targeted Rust tests, strict Clippy, the native semantic fixture, and packaged MCP and local replica smoke checks passed. The independently downloaded 14,128,050-byte archive matched SHA-256 `d5aac9524b29e90ca62ec7962b8ce5e305bb249526f5ee40bb5a6d407852102e`. All seven universal executables passed strict signature verification. The 47,856 KiB canonical app registered all three extensions. CleanOS verified removal of the owned builds, caches, synthetic vaults, probes, archive copies, and superseded app.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The article checks add Scrollable-only evidence outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

## Preview 112 shared native and agent image ranking

[Download Preview 112](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.112). Commit `ae44c4e` moves native image ranking onto the same managed image decoder, feature caches, and stable candidate snapshot as the CLI and MCP. On the downloaded build, app and agent rankings agreed in Visual and Composition. Both agent routes agreed on explicit like and dislike filters. The native fixture verified the saved Like This filter, a correct match beyond the first 24 candidates, and exclusion of trashed and symlinked files. A concurrent replacement review found that the agent routes could still return an old score for a replacement image. [Image QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The 19-poster replay found that duotone reduced the default Visual nDCG@5 from 0.223 to 0.182 under the first review and from 0.164 to 0.141 under the second. Composition stayed at 0.227 and 0.238 across all tested palettes. A contrast-normalized Vision probe improved duotone retrieval, with mixed results against Composition across reviewers. Both production scoring modes remain available with their current defaults. [Recolored poster results](docs/qa/similar-inspector.md#recolored-poster-replay)

Forty-five targeted Rust tests, strict Clippy, the native image fixture, and packaged MCP and local-replica tests passed. The independently downloaded 14,147,324-byte archive matched SHA-256 `59c75168397037a76db83c2be10d7a983bc15e5d23deaa9abd309d5b5e1118d3`. Seven universal executables passed strict verification. Rust Anything 5.1.1 replayed public Build 144 Find, empty Find, List, and Get on one synthetic note. Preview 112 matched 4/4 behavior projections and 0/4 full wire responses. Build 144 also varied on raw self-replay. The installed Craft Anything MCP reported 0.6.1, matching the publisher release.

The fixed sample is unchanged. Native image and Rust Anything checks add coverage outside that sample. The installed Build 144 GUI remains unavailable for the remaining paired screen checks after its duplicate-key crash. Its public CLI still works with a disposable backed-up vault. A fresh macOS user without iCloud is a proposed isolation path for the GUI. [Fixed sample](docs/qa/acceptance.md) · [Reference profile preflight](docs/onboarding.md#first-run-isolation-preflight)

## Preview 113 image replacement during ranking

[Download Preview 113](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.113). Commit `03f1718` makes CLI and MCP exclude a scored image if its managed original was replaced before the response. A controlled regression replaced one ranked candidate and verified that the unchanged candidate remained. Three targeted Rust tests, strict Clippy, and Swift ranker type-checking passed. The downloaded native and agent fixture agreed on both modes and explicit preferences. Packaged MCP and one-Mac replica smoke tests passed. Rust Anything repeated the four Build 144 CLI projections on the downloaded helper with the same 4/4 behavior and 0/4 full-response agreement. [Image QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The independently downloaded archive was 14,149,171 bytes and matched SHA-256 `70e3dc9e3e417cabfd18f84566615aef7522bd54ae1e5361f8403c7eac1fc596`. All seven universal executables passed strict verification. The canonical app occupies 47,888 KiB and registered all three extensions. CleanOS removed both previews' owned builds, caches, probes, synthetic vaults, temporary tooling, ZIP copies and the superseded local app. The measured available space increased by 1,360,248 KiB during cleanup. The 68 KiB active orchestration journal and private comparison evidence remain. macOS Notification Center still maps the 96-byte localization from the earlier browser probe, which occupies an 8 KiB scratch directory.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The added tests exercise Scrollable beyond the fixed sample. The release still uses ad-hoc signing. Broader performance and spherical e-means evaluation follow the core parity milestone. [Acceptance sample](docs/qa/acceptance.md) · [Performance baseline](docs/qa/performance.md)

## Preview 114 CLI and MCP batch Get

[Download Preview 114](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.114). Commit `350d667` matches Build 144 batch errors for mixed, all-missing and fail-fast Get requests. Both explicit CLI JSON flags exit 6 for a mixed batch. MCP surfaces the same errors with and without image previews and adds a capture URI, dates, type, pin and deletion indicators, and a comment count. Existing epoch values and body fields remain available. After a local edit, `updatedAt` reflects the local destination and `sourceUpdatedAt` continues to identify the imported timestamp. [CLI evidence](docs/qa/cli.md#batch-get-errors-in-preview-114) · [MCP Get evidence](docs/reference-mcp-inventory.md#resurf_get)

The independently downloaded helper matched Build 144's status, exact error fields, and ordered item IDs and statuses in 14 CLI and 17 MCP cases. Three MCP cases included an actual PNG. Twenty-seven metadata values from two notes and one file matched the measured projection. Rust Anything 5.1.1 matched four of four public CLI behavior projections and zero of four complete wire responses. Seventy-one targeted Rust tests, strict Clippy, and packaged MCP and local-replica smoke checks passed.

The 14,153,387-byte downloaded archive matched SHA-256 `b09021e34050d7faf493dabda2c4ba1d6c5b5a3b0e086d3bae223afa47074bf9`. All seven universal executables passed strict verification. The canonical app occupies 47,888 KiB and registered all three extensions. CleanOS verified removal of the disposable vaults, downloaded tooling, scripts, archives, caches, build tree and superseded app. Available space increased by 903,624 KiB across that cleanup.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** The new cases fall outside the fixed sample. An additional live reference probe established which original text files Get hydrates by default and how the reference reports truncated context. Default text context and full envelope differences remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 115 default managed text context in MCP Get

[Download Preview 115](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.115). Commit `dad6f40` returns default text context for notes, supported original text files, OCR, extracted PDF text, reader Markdown and metadata, and video preview metadata. The managed file ID connects to the file inventory and a readable URI when eligible. The shared excerpt logic preserves Unicode grapheme boundaries. Invalid UTF-8, unavailable files and validation budgets are visible in the result. The native rankers and existing CLI response formats retain their behavior. [MCP Get comparison](docs/reference-mcp-inventory.md#default-text-context-in-preview-115)

The downloaded helper matched 40 Build 144 context projections, including exact text and truncation, plus a batch containing the same Unicode capture 50 times. Rust Anything 5.1.1 matched four of four public CLI projections. Full wire output still differs. Seventy-nine targeted Rust tests, strict Clippy, and packaged MCP and one-Mac replica checks passed.

The 14,161,152-byte independently downloaded archive matched SHA-256 `946f9ae23f706b5fdf65199978958fc2409c8fc7ce618e62d12173f47208972e`. All seven universal executables passed strict verification. The 47,904 KiB canonical app registered three extensions. CleanOS verified removal of the task's code build output, disposable vaults, logs, replay tools, archives and previous local app. Available space increased by 1,012,568 KiB during cleanup.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** This release adds evidence outside the fixed sample. Reference metadata, live selection handoff, remaining screen comparisons, and distribution and physical sync checks remain open. [Acceptance sample](docs/qa/acceptance.md)

## Preview 116 annotation and capture state in Get

[Download Preview 116](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.116). Commit `8205944` includes highlights in the structured CLI and MCP Get annotation count and returns their distinct highlight flag, quote and PDF page. Compact CLI Get omits the array while retaining its count. MCP Get and CLI Get with context expose the local revision and lifecycle state. Verified imported timestamps are reported while the imported state remains current. [Paired Get checks](docs/reference-mcp-inventory.md#capture-metadata-and-annotations-in-preview-116)

The independently downloaded release matched 51 selected Build 144 projections across 17 captures and three modes. Seventy-four targeted Rust tests, strict Clippy, packaged MCP and local replica checks passed. Rust Anything 5.1.1 matched four of four public CLI projections. Full wire responses still differ.

The 14,166,227-byte archive matched SHA-256 `7d7ed25f1a898a0b44181da8ed1c82a717a7f3690434997d8f333ebf19e2af7d`. Seven universal executables passed strict verification. The 47,920 KiB canonical app registered its three extensions. CleanOS verified removal of the owned release builds, vaults, replay tooling, archive copies and superseded app. The independent native-reference guest task remains active for separate screen verification.

**Fixed Build 144 sample 39/52 (75%), native workflows 24/28 (86%), sampled MCP 4/4 (100%), CLI command availability 31/31 (100%), retrieval 3/4 (75%).** These Get checks add coverage outside the fixed sample. [Acceptance sample](docs/qa/acceptance.md)

Canceled the separate macOS guest download at the user's request. The VM did not boot. Verified that Tart had no guest registration in the task directory, stopped both owned processes and removed the download, copied app bundles and scratch. Available space increased by 28,661,252 KiB during the cancellation and cleanup. Continue on the current Mac. [Reference isolation notes](docs/onboarding.md#first-run-isolation-preflight)

## Preview 117 capture identifiers and one-Mac acceptance

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.117). MCP Get accepts supported capture links and preserves mixed-batch ordering. Invalid input returns a structured tool error. The packaged helper matched 36 selected Build 144 MCP identifier and validation projections and 12 CLI literal-identifier projections. Rust Anything replay matched four CLI behavior projections. The four raw JSON responses still differ. The universal bundle, packaged agent workflow, and local replica smoke passed.

The one-Mac sample is **39/48 (81%)**. The original sample remains **39/52 (75%)**. The four physical iCloud checks are outside the current acceptance run. Resurf exited before switching from Trash to Library during this review. Side-by-side comparisons use the retained reference screens where available. [Screen review](docs/qa/visual-comparison.md#one-mac-review)

The 14,177,369-byte archive has SHA-256 `60bf7a19a3e148ed0cd1f042231cd832b73eda12deb888f5ba67e8671f8e5975`.

## Preview 118 welcome and shared-folder sync

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.118). Scrollable's welcome screen now uses its own packaged app icon. The screen rendered at 1640 × 1160 pixels in both appearances. The light render was reviewed against the preserved same-size Build 144 image. Both Scrollable setup actions remained readable. [Visual review](docs/qa/visual-comparison.md#one-mac-review)

Settings now explains how to use a dedicated iCloud Drive folder for replica transport. The status indicates completion of the local exchange. The production coordinator passed the four local configure, replacement, retry and reselection phases. Live iCloud delivery remains outside this run. [Sync evidence](docs/qa/sync-folder-identity.md)

The 14,167,219-byte archive has SHA-256 `4bf75af438cd1b4178dcc6079187eeb9ec3048a41104ecff94da0337a72de75c`. The one-Mac fixed sample remains 39/48. The applied visual change and local replica checks do not add passes to that sample.

## Preview 119 capture lessons and provider verification

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.119). The tutorial now exposes all seven lessons through its page controls. The capture tutorial fixture checked every label, both navigation endpoints, the existing shortcut acknowledgment and the Library backdrop. Foreground key handling and VoiceOver output remain open. [Tutorial evidence](docs/qa/capture-tutorial.md)

The optional AI setup page reuses the Providers settings flow. Connect verifies the selected model before saving a hosted key. The provider fixture exercised all five providers with synthetic inputs and verified that a failed connection does not save the key. A 1640 × 1160-pixel onboarding render showed all five Connect controls and the option to skip. Live hosted credentials and sheet interaction on the onboarding page were outside this check. The one-Mac sample remains 39/48 (81%).

The 14,151,266-byte download from source commit `d054dc9` matched SHA-256 `04ce4393c4423cfd0bab3adf462fff197ef48e03afb08bd545b2b56af412b37d`. Seven universal executables passed verification. The packaged agent and local replica smoke tests passed.

## Preview 120 foreground onboarding keyboard navigation

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.120). A foreground test reproduced missing arrow-key navigation in Preview 119. The repaired native build moved keyboard focus and selection together between lesson buttons and stopped at both endpoints. The same session verified the previous build's Ollama connection sheet opens and cancels, and that skipping setup reaches the selected local library. The tests used disposable vaults and submitted no provider requests. The one-Mac sample remains 39/48 (81%) pending paired Build 144 interaction. [Tutorial and provider evidence](docs/qa/capture-tutorial.md#foreground-keyboard-and-provider-checks)

The installed Resurf 2.16.0 (144) again showed its prior Trash state, then quit before Library navigation. This attempt made no changes to the reference vault. The retained screenshots still provide the reference for states already captured. [Visual comparison](docs/qa/visual-comparison.md#one-mac-review)

The 14,153,321-byte download from source commit `16f7567` matched SHA-256 `c77dd21cbced18de8b98cacd9bcf4e5c767fa75538d6780665dad6c54967cc2e`. Seven universal executables verified, and the packaged agent and local replica smoke tests passed.

## Preview 121 preference-scoped image similarity

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.121). Library Like This previously selected its five nearest images before applying Like or Dislike. It now ranks images within the chosen preference, as CLI and MCP do. The same result limit, two distance functions and stable ordering are used. Unfiltered image results and text similarity keep their previous behavior. [Image similarity evidence](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The native fixture recovered the sole liked image outside the Visual top five and the sole disliked image outside the Composition top five. Clearing the filter restored the original Composition order. The bundled agent helper matched the preference results through CLI and MCP. The current sample stays at 39/48 (81%). The regression checks Scrollable's three surfaces and leaves Build 144's handling of preferences in a related-image view unverified.

The 14,154,286-byte download from source commit `59c36c9` matched SHA-256 `69281b515acd913327b81c75ff1b814144204ca2d0dd84a4dc5d0a10cae0a5c0`. Seven universal executables verified. The packaged agent and local replica smoke checks and all three Rust image similarity integration tests passed.

## Preview 122 image similarity after source changes

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.122). The native app, CLI and MCP now recheck the source and ranked captures together before displaying or returning image matches. Results scored against a source that was replaced or moved to Trash are discarded. The Rust fixture replaced the source through MCP and moved it to Trash during a CLI search. The native fixture verified that a search using a stale view of a trashed source returns no matches. Existing unfiltered and preference-scoped image ranking still passed in both modes. The one-Mac acceptance sample remains 39/48 (81%). This change has no new Build 144 evidence. [Image similarity evidence](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The 14,159,345-byte download from source commit `91766e0` matched SHA-256 `27c0f12173a710eed9c2ccc12cc531036f97e6f3d7068ad438f6a3d806264df2`. Seven universal executables verified. The packaged agent and local replica smoke checks, the native style fixture with the Preview 122 helper, and all three Rust image similarity tests passed.

## Preview 123 Library Peek navigation

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.123). Peek now follows the visible Library order with arrows and a filmstrip. Space and Escape dismiss it. Return opens the capture currently shown in Peek. Testing three synthetic notes confirmed the foreground keyboard and filmstrip behavior and verified that only opening the full reader wrote an open event. Build 144 comparison, hover entry and media behavior remain open. The one-Mac sample remains 39/48 (81%). [Library Peek QA](docs/qa/library-organization.md#library-peek-in-preview-123)

The 14,177,282-byte download from source commit `b937069` matched SHA-256 `3a6d309a8ca79e75e1e9a9f9ffad4158f51fbe2d7cbfaf3c57e010513f23e42f`. Seven universal executables verified and the packaged agent and local replica checks passed.

## Preview 124 Peek entry and media

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.124). Peek adds a hover button to Library cards and List rows. Space uses the hovered capture when the selection is empty. Videos loop muted, and audio shows a waveform without playback. The synthetic media fixture verified looping and waveform levels and retained the full-reader playback checks. Live Build 144 comparison remains open. The one-Mac sample stays at 39/48 (81%). [Peek QA](docs/qa/library-organization.md#peek-entry-and-media-in-preview-124)

In the foreground app, opening an audio Peek showed the waveform without playback controls. Right moved to the video, where the native player showed its 20-second duration. Escape returned to the original Library selection. The disposable vault had zero recorded opens. The available UI harness did not establish a sustained pointer hover, so pointer entry remains unverified in the foreground.

The 14,227,389-byte download from source commit `a315bd2` matched SHA-256 `15aa506dde0a31b79e337f77efe92b0d5320f1997f76ae7e9a9edb0de7a1cd2b`. Seven universal executables verified. Packaged agent and local replica checks passed.

## Preview 125 Open Beside

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.125). Option-click, Option–Return, and the capture menu open a reader beside the Library. Foreground testing confirmed all three entry points, selection switching, Escape, and the existing Inbox preview. A native fixture checked the width cutoff. Build 144 exited while opening its populated Library, so the paired comparison remains open. The one-Mac sample remains 39/48 (81%). [Reader QA](docs/qa/library-organization.md#open-beside-in-preview-125)

The independently downloaded 14,258,442-byte archive from source commit `a46316c` matched SHA-256 `fdfa4369ca816dd2fbe62a4cfa96504a217c3e3366a94668fca4754014218b35`. Seven universal executables passed signature and architecture checks. Packaged agent and local replica checks passed. The canonical app at `dist/Scrollable.app` occupies 48,592 KiB and registered its three extensions. CleanOS verified removal of the disposable build, caches, vaults, duplicate archives, and superseded bundle. Available space increased by 1,007,460 KiB between cleanup checks.

### Library file import provenance

The native Import Files picker now marks each selected file so the Rust store preserves the original basename for CLI and MCP. The native media and agent fixtures passed. A separate helper probe covered the picked basename after a title edit in CLI and MCP Find and Get. Build 144's separate Library import route remains unverified. This check adds no passes to the fixed sample. [File-source QA](docs/qa/posts.md)

## Preview 126 Library file imports

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.126). The release contains the Library file-source change from `4285515`. The independently downloaded 14,259,726-byte archive from `b389943` matched SHA-256 `11c6b7f5546a253b7b5f542474af7ec2134874b5fa830a058c818fa7cdbf9eb7`. Seven universal executables passed architecture and signature checks. Packaged agent and local replica smoke checks passed.

Rust Anything 5.1.1 matched all four Build 144 CLI behavior projections with the downloaded helper. Complete wire responses differed in all four cases. The old backup's triage differs from the reference helper. A fresh reference fixture agreed with its saved state through all four transitions. Build 144's Workspace menu offered no vault switch, and a synthetic Trash item offered Restore. The populated Library comparison remains open. [CLI evidence](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

The canonical local app occupies 48,592 KiB. All three extensions registered from that bundle. CleanOS verified removal of owned build outputs, caches, synthetic vaults, recordings, downloaded tool and ZIP copies, and the superseded app. Available space increased by 825,944 KiB during the release cleanup check. The one-Mac sample remains 39/48 (81%).

The installed Craft Anything executable and a fresh MCP handshake returned 0.6.1, the current publisher release. This Codex session's Craft Anything tool bridge still reported 0.6.0. Rust Anything 5.1.1 ran the public CLI replay on synthetic vaults. Context Mode kept repository reads targeted. TokenEconomizer reported that it had no repository facts ready to inject.

## Preview 127 main reader navigation

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.127). Full captures opened from Library use the main pane. The native foreground run verified both reader keyboard routes, Go menu navigation, Escape, text focus protection, Library endpoints, and traversal in an expanded Stack. The display fixture passed. The reader followed the loaded visible order, including when a Stack hid a member. Live Build 144 comparison and traversal beyond loaded results remain open. The paired one-Mac sample remains 39/48 (81%). [Reader QA](docs/qa/library-organization.md#main-reader-navigation-in-preview-127)

The poster cutoff probe used all 132 directed pairs in each Scrollable image mode. The leave-one-anchor-out threshold reproduced 3/12 complete result sets for Visual and 1/12 for Composition. The result does not support using a cutoff in either production ranking mode. [Visual retrieval QA](docs/qa/similar-inspector.md#result-cutoff-against-build-144)

The independently downloaded 14,280,918-byte archive from `4475e3c` matched SHA-256 `689f0cba677ef401e2bccf6f090707d5584cc1fa222950292275af2291ff95f7`. Seven universal executables passed architecture and signature checks. The packaged agent and replica smoke checks passed. The canonical app occupies 48,612 KiB and registered all three extensions. CleanOS verified removal of task-owned builds, ranker caches, poster inputs, vaults, duplicate archives, and the superseded bundle. Free space increased by 929,368 KiB during the cleanup check.

## Preview 128 reader pages and PDF quote copy

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.128). One Next action in the 124-capture test crossed a page whose 60 captures were hidden in a collapsed Stack. Previous returned to the original capture, and Next disabled at the last result. The Recently Opened test preserved forward and reverse order while writing open history. All four Rust library-scale tests passed. Live Build 144 paging remains open. [Reader paging QA](docs/qa/library-organization.md#reader-navigation-across-pages-in-preview-128)

Copy Quote placed the full saved PDF highlight on the clipboard while the reader stayed on page 1. The retained Build 144 check recorded the same quote recovery. These checks add no passes to the fixed 39/48 one-Mac sample. [PDF annotation QA](docs/qa/pdf-native.md)

The independently downloaded 14,319,044-byte archive from `7aa5e3e` matched SHA-256 `6472cd377b3a57ff7bb36f938490e5b3ac70bfa706b8e188a459fecad03bf502`. Seven universal executables passed architecture and signature checks. Packaged MCP and replica smoke checks passed. The canonical app occupies 48,764 KiB and registered all three extensions. CleanOS removed the task builds, vault, fixtures, caches, duplicate archives, and superseded bundle. Free space increased by 919,076 KiB during the cleanup check.

## Preview 129 saved links and pinch zoom

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.129). General → Links now offers Reader and Browser. The foreground fixture verified in-app Reader and Peek, the default browser's exact destination, and preservation of the ordinary note reader. Build 144 exposed the same two destinations and listed explicit browser shortcuts that remain open in Scrollable. The wall now accepts a pinch in Grid, Masonry, and Justified. Scale and bounds passed the native display fixture. Physical trackpad and live reference gesture checks remain open. The one-Mac sample remains 39/48 (81%). [Link QA](docs/qa/web-reader-redirect.md#default-destination-for-saved-links) · [Library zoom QA](docs/qa/native.md#library-keyboard-zoom)

The public Build 144 CLI and MCP agreed with an ascending calendar walk and within-month APFS enumeration in 16/16 queryless fallback probes across two valid layouts. Scrollable still picks samples by creation order. Two inconsistent synthetic layouts exposed limits to the observed rule. [CLI comparison](docs/qa/cli.md#ranked-find-alternatives)

The independently downloaded 14,352,516-byte archive from `286e859` matched SHA-256 `8ce6db7ba22edf57bae592b22ec33f5c475b34513289b75c7860e08708adcdd8`. Seven universal executables passed architecture and signature checks. The packaged MCP and replica smoke checks passed. The canonical app occupies 48,952 KiB and registered all three extensions. CleanOS verified removal of the task builds, loopback fixtures, temporary vaults, caches, duplicate archives, and superseded app. Available space increased by 1,042,840 KiB during cleanup.

## Preview 130 saved-link keyboard shortcuts

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.130). Commit `4241ee7` adds Command–Return and O in Library to open a selected link in the default browser even with Reader selected. The native run opened two exact loopback URLs in Chrome and recorded both opens. A note and multiple selections caused no additional browser requests. Typing O into Library search entered text. Build 144 Settings lists the same shortcuts. Live dispatch in Build 144 remains open, so the one-Mac acceptance sample stays at 39/48 (81%). [Link QA](docs/qa/web-reader-redirect.md#explicit-browser-shortcuts-in-preview-130)

The independently downloaded 14,354,081-byte archive matched SHA-256 `2d638cbe4bb919a4da2e5c3a2c5c3dda33597f9ae1fac5ab634c6b628b66997c`. All seven universal executables passed architecture and strict signature checks. Packaged MCP and local-replica smoke checks passed. The canonical app occupies 48,952 KiB and all three extensions registered from that bundle without changing the Sharing switch. CleanOS verified removal of the task's sandbox, caches, archives, synthetic vault, and superseded preview. The test app and loopback server stopped.

## Preview 131 queryless Find alternatives

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.131). Commit `f128723` preserves the original order of complete dated Resurf imports for CLI and MCP Find alternatives. Two synthetic APFS layouts produced 16/16 matches with Build 144, covering the empty primary page, alternative count, and ordered sample IDs. The candidate test covers mixed native records, missing order metadata, import preview, and backfill on unchanged re-import. The 65 targeted Rust tests, the updated regression, and strict Clippy passed. The fixed one-Mac sample remains 39/48 (81%). [CLI and MCP QA](docs/qa/cli.md#imported-browse-samples-in-preview-131)

The independently downloaded 14,391,358-byte archive matched SHA-256 `64e0a12af7488dc22187854a61e93a933b70aef3675744f21c156b54c1992fd5`. Seven universal executables passed strict signature and architecture checks. Packaged MCP, local replica, and all 16 paired projections passed again. The canonical app occupies 49,024 KiB and all three extensions registered from it. CleanOS verified removal of the synthetic vaults, probe, compiler outputs, duplicate archives, and superseded app.

## Preview 132 imported annotation context

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.132). Commit `02efff1` preserves bounded source annotation metadata for new Resurf imports. The PDF and Unicode note highlights matched Build 144 in ten CLI and MCP Get and Find projections. Compact CLI Get matched both count and omission checks. Local IDs remain valid for edits and deletion. Targeted Rust tests and strict Clippy passed. The import regression verified the backup round trip, deletion, and removal of the old displayed update time after a text edit and revert. Older imports and replica-only destinations lack the source hints. The one-Mac sample remains 39/48 (81%). [Annotation QA](docs/reference-mcp-inventory.md#imported-annotation-anchors-in-preview-132)

The independently downloaded 14,400,430-byte archive matched SHA-256 `1c3e14e750ad05146560f3f611dd0ecd65f50fb5aebfef57ada33ee0ef9412fd`. Seven universal executables passed strict signature and architecture checks. Packaged MCP, local replica and all twelve paired projections passed. All three extensions registered from the 49,060 KiB canonical app. CleanOS verified removal of the owned test vaults, source build, compiler caches, archive copies, probe and superseded app.

## Preview 133 imported note highlights

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.133). Commit `42dc5e0` restores imported note highlights in the native reader. A retained Build 144 backup and the public helper agree on the marker ID, quote and surrounding text. The native fixture paints only the marked occurrence of a repeated Unicode quote, hides the marker and preserves the saved Markdown. It also checks ambiguous context and reopens a locally created highlight after a note edit. The live reference duplicate-quote workflow and PDF rectangle matching remain open. The one-Mac sample stays at 39/48 (81%). [Reader QA](docs/qa/text-highlight.md#imported-highlights-in-preview-133)

Thirty-six targeted Rust tests and strict Clippy passed. The independently downloaded 14,435,326-byte archive matched SHA-256 `a85f46b7c20006333df7a010ad567aba71a8ec4a1f000efc6bbe0f9b65d827d4`. Seven universal executables passed verification. The downloaded helper passed the anchor comparison, native fixture, MCP and local-replica smoke checks. The 49,152 KiB canonical bundle registered all three extensions. CleanOS verified removal of the build, test vaults, compiler caches, archive copies and superseded package.

## Preview 134 imported PDF highlight geometry

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.134). Commit `92184d2` resolves repeated PDF quotes with source rectangles on matching unrotated page geometry. The normalized lower-left rectangle from the synthetic Build 144 page 71 exactly matched PDFKit. Scrollable verifies the imported original before opening those bytes for geometric matching. The native fixture resolved the intended duplicate and rejected a rotated page, invalid rectangles, a missing checksum, and a different PDF at the same path. The 36 targeted Rust tests and strict Clippy passed. Live reference duplicate-quote behavior and other page geometries remain open. The one-Mac sample stays at 39/48 (81%). [PDF QA](docs/qa/pdf-native.md#imported-pdf-highlights-in-preview-134)

The independently downloaded 14,460,193-byte archive matched SHA-256 `67abd534bf59a64d194da928faa3bc19acc422dd4e1983cb5006dc94d3598a3d`. Seven universal executables passed strict verification. The downloaded helper passed the PDF fixture, source rectangle and digest comparison, packaged MCP and local-replica checks. All three extensions registered from the 49,232 KiB canonical app. CleanOS verified removal of the temporary build, fixtures, caches, archive copies and superseded app.

## Preview 135 filtered visual similarity

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.135). Commit `1a34837` applies Library filters to still-image candidates before taking the nearest five. Tag, Starred and Words queries separately found a synthetic image outside the original top five. Clearing the filters restored the original ranking. The native fixture also checked saved filters and preference ranking against the bundled CLI and MCP. Seven targeted Rust tests and strict Clippy passed. Meaning search still runs after image ranking. Live Build 144 filter composition remains open. The fixed one-Mac sample stays at 39/48 (81%). Both official legacy-download URLs returned HTTP 429. The host reported zero valid signing identities. [Similarity QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates) · [Migration evidence](docs/qa/tooling-and-migration.md)

The independently downloaded 14,462,713-byte archive matched SHA-256 `dbf1385738c0b33d0aa57a43d9a4bfbe7e2d24c1c5a06aca1c3c5c2ab451d495`. All seven universal executables passed verification. The downloaded helper passed the native ranking fixture, packaged MCP and local-replica checks. All three extensions registered from the 49,232 KiB canonical app. CleanOS verified removal of the build, test inputs and vaults, caches, duplicate archives and superseded app.

## Preview 136 Meaning and Like This

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.136). Commit `0c6d55f` applies Words and Meaning eligibility before visual ranking for Like This images. A controlled fixture recovered a meaning-only image outside the unfiltered top five in All and Meaning. Words hid the result while still reporting one meaning candidate. Changing and restoring the threshold removed and restored the result. The separate native cancellation and keyword-fallback fixture, nine targeted Rust tests, and strict Clippy passed. Live Build 144 combined ranking and the fixed meaning corpus mismatch remain open. The one-Mac sample remains 39/48 (81%). [Similarity QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

The independently downloaded 14,467,208-byte archive matched SHA-256 `912eae001dcfbfdb5bc26f9cad2f3714bc1f2bb825a3cbaad27ddf619cd7be75`. Seven universal executables passed verification. The downloaded helper passed the two native Meaning fixtures, MCP, and local-replica checks. All three extensions registered from the 49,236 KiB canonical app. CleanOS verified removal of the build, test vaults, caches, duplicate archives and superseded app.

## Preview 137 onboarding and source file IDs

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.137). Commit `f5a1a5f` makes tutorial arrows move from the focused lesson after Tab and prevents a stale folder validation from replacing a newer library choice. The downloaded app reproduced the keyboard fix in the foreground. The native fixture also passed the failed-open, valid-open, receipt and stale-request checks. The finish action center differed from the retained reference by 0.1 points horizontally and 0.9 points vertically. [Tutorial QA](docs/qa/capture-tutorial.md#preview-137-focused-page-navigation) · [Finish QA](docs/onboarding.md#preview-137-library-selection-during-validation)

MCP Get matched the Build 144 source ID and checksum for all seven imported originals, including one PDF and one trashed PNG. Scrollable publishes the imported ID as `sourceId` and keeps its local ID and URI for reads. Five targeted Rust tests and strict Clippy passed. Rust Anything 5.1.1 matched four of four public CLI behavior projections. All four complete responses differed. The installed Craft Anything CLI and the publisher release agreed on 0.6.1. [MCP QA](docs/qa/image-context.md#source-file-ids-in-preview-137) · [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

Build 144 reopened to Trash. Selecting populated Library again caused a duplicate capture key fatal error. This leaves populated Library screen comparisons open on the current reference vault. The fixed one-Mac sample stays 39/48 (81%).

The independently downloaded 14,472,756-byte archive matched SHA-256 `c356becd1a9319913e5e5f13ccbd3f04f65f28e60fc72002c47c89dc08c196c1`. All seven universal executables passed verification. The downloaded helper passed the paired MCP batch, packaged MCP and local replica checks. The 49,268 KiB canonical bundle registered all three extensions. CleanOS removed and verified the 1,152,600 KiB task scratch, including both archive copies, the old app, compiler outputs, Rust Anything and the disposable vaults. The active Babysitter run occupies 68 KiB. Notification Center continues to hold one resource in the previously recorded 8 KiB Chromium scratch tree.

## Preview 138 Trash selection and restore

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.138). Commit `9deee98` puts Select All and Restore Selection on the Trash selection bar and Restore All in the Trash inspector. Build 144 selected all 105 discarded captures from the bar. The downloaded preview restored 65 synthetic captures through each restore path in independent vaults, including five beyond the first page. Both runs preserved an active control. Swift type-check, 27 Rust tests, strict Clippy, packaged MCP, and local replica checks passed. [Trash QA](docs/qa/library-organization.md#trash-selection-in-preview-138)

Build 144 also exposes Empty Trash, a second-click confirmation for batch permanent deletion, and a 30-day retention period. Confirmation was observed without committing the deletion. Implementing that workflow requires durable deletion records across replicas, retryable cleanup of managed files, and rules for importing an ID that was previously deleted. The fixed one-Mac sample remains 39/48 (81%).

The independently downloaded 14,492,323-byte archive matched SHA-256 `cf228b49795c0a255b3e588f757806d16439e0e8c6e40ed3a516c0c5ac4e7229`. Seven universal executables passed strict verification. The 49,344 KiB canonical app registered all three extensions. CleanOS verified removal of the 1,066,400 KiB task scratch, including the temporary app, build caches, scripts, archives, and test vaults.

## Preview 139 permanent Trash deletion

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.139). Commit `5759d43` adds single and batch permanent deletion plus Empty Trash. The reference's Empty Trash control armed a second click without changing the 105 discarded captures. In the downloaded preview, changing an armed selection preserved all three synthetic captures. Confirming one selection removed just its capture. Confirming Empty Trash removed the last two and preserved the active control. [Trash QA](docs/qa/library-organization.md#permanent-trash-deletion-in-preview-139)

Schema 29 stores deletion records and retries cleanup of managed files. A batch with an active capture rolls back. A failed unlink recovered on reopen. CSV import with preserved IDs skips retired captures. Local replicas apply deletion records before replay, including an offline restore and a fresh peer. Fifty-seven targeted Rust tests passed, along with strict Clippy, native type-check, packaged MCP and local replica smoke. Upgrade all peers before permanent deletion. Existing backups and published history can retain older copies. Automatic 30-day expiry and shared-history reclamation remain open. The fixed one-Mac sample remains 39/48 (81%).

The independently downloaded 14,558,598-byte archive matched SHA-256 `2021ed4037c97da1dae2bfebf5dfdd92dd521359b53561b972bcba06a2763554`. Seven universal executables passed verification. The 49,528 KiB canonical bundle registered all three extensions. CleanOS verified removal of the build, temporary app and vaults, scripts, and archive copies.

## Preview 140 Trash retention

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.140). Commit `80a6426` adds a 30-day Trash deadline and per-card countdown. Build 144 showed **30 days left**. The independently downloaded preview showed **30 days left** and **1 day left** for two disposable captures. Library refresh removed a third expired capture, recorded the deletion and preserved the active control. [Trash QA](docs/qa/library-organization.md#trash-retention-in-preview-140)

Schema 30 gives existing Trash a full window from migration because the prior schema does not establish the current trash transition time. New Resurf vault imports use the source deletion time. Upgraded replica peers share deadlines, including one that differs from the local default. The regression run covered cutoff, restore and re-trash, migration, and replica replay. Fifty-nine targeted Rust cases passed, as did strict Clippy, packaged MCP and local replica checks. Upgrade peers before exchanging new trashed revisions. Shared-history reclamation remains open. The fixed one-Mac sample stays at 39/48 (81%).

The independently downloaded 14,575,844-byte archive matched SHA-256 `431a555e0e21e969f87590e3b585c27d4dcf2d5eef0163f88ae9e9e584e26103`. Seven universal executables passed strict verification. The 49,672 KiB canonical bundle registered all three extensions. CleanOS verified removal of the temporary builds, test vaults, scripts, archive copies, and superseded local app.

## Preview 141 Trash expiry outside the Library

[Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.141). Commit `4ad46a9` enforces expired Trash deadlines in CLI, MCP, and shared-folder sync. The same MCP connection read a synthetic capture before expiry and returned `not_found` after its deadline. The downloaded helper also returned `not_found` through CLI Get. Sync published all three due deletion records, and a fresh local peer preserved the active control. A separate regression confirmed that an available peer restore is applied before automatic expiry. [Trash QA](docs/qa/library-organization.md#trash-expiry-without-a-library-window-in-preview-141)

The targeted run passed 108 Rust tests and strict Clippy. The separate restore regression passed afterward. Shared-folder reclamation remains open because old revisions share attachment blobs and a local lock cannot fence offline peer writers. No physical iCloud verification was added. The fixed one-Mac sample remains 39/48 (81%).

The independently downloaded 14,577,268-byte archive matched SHA-256 `beab7b652725ac3e66c167c98d6c3bc9f77f02eec265522bbc362e4e483b79df`. Seven universal executables passed strict verification. Packaged MCP, local replica, and the downloaded-headless expiry checks passed. The 49,672 KiB canonical bundle registered all three extensions. CleanOS removed and verified the task scratch, including compiler output, temporary data and archive copies.

## Preview 142 Composition ties and print holdout

Commit `4e1d24a` moves an exact original ahead of equal-distance Composition results before applying the result limit. The downloaded preview put the exact copy first in CLI and MCP on a six-way tie. All 24 ordered CLI and MCP lists agreed on the independent 12-print holdout. Visual led Composition on this collection, including cross-palette matches. Vision remains the default. The holdout adds no Build 144 ranks and the paired one-Mac sample remains 39/48 (81%). [Image retrieval QA](docs/qa/similar-inspector.md#independent-print-holdout-and-exact-copy-ties-in-preview-142) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.142)

Eight targeted Rust tests, packaged agent checks and local replica smoke passed. The independently downloaded 14,595,658-byte archive matched SHA-256 `3675fcf253dac15a4df0482c9068d4a478a4bc2d4eca741a318a3a65a1d24d79`. Seven universal executables passed strict verification. The 49,772 KiB canonical app registered all three extensions. CleanOS verified removal of the task's build, caches, print inputs, scripts, duplicate archives and superseded local app.

## Preview 143 Library Peek paging

Commit `29b6994` continues Peek past the first Library page. The downloaded app passed separate Right Arrow and Next Capture checks, skipped a page hidden by a collapsed Stack, disabled Next at the final item, and preserved the Library selection and open history. The full reader still crossed the hidden page. Live Build 144 paging remains open. The fixed one-Mac sample stays at 39/48 (81%). [Native paging QA](docs/qa/library-organization.md#peek-navigation-across-library-pages) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.143)

The independently downloaded 14,600,559-byte archive matched SHA-256 `4c99d4acaa1331b74447ebacc7f0be12070ba446e6b9d6a7ae675b68a1340a64`. Seven universal executables passed strict verification, and the packaged agent and local replica checks passed. The 49,772 KiB canonical app registered all three extensions. CleanOS verified removal of both temporary app bundles, the build and caches, test vaults, scripts, archives and the superseded local bundle.

## Preview 144 imported agent metadata and file reads

Commit `f0ee6e9` preserves the declared note path and exposes the live screenshot cover choice in Get. Read checks explicit sizes for imported files even when the payload is text or a binary resource. The downloaded helper matched Build 144's content metadata and file counts in 15/15 CLI and 15/15 MCP Get cases. All 22 paired file and capture read projections matched. Unchanged re-import backfilled an older receipt without replacing a locally edited title. The fixed sample remains 39/48 (81%). [MCP evidence](docs/reference-mcp-inventory.md#imported-get-content-metadata-in-preview-144) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.144)

Thirteen integration tests passed, including the three opt-in tests with their Build 144 backups supplied. Strict Clippy and the downloaded agent and local replica smoke checks passed. The independently downloaded 14,601,993-byte archive matched SHA-256 `0338756ae2adfd8789223c47e451044e6ae6ee655037fef334e1353dcf29fa91`. Seven universal executables passed strict verification. The 49,788 KiB canonical app registered all three extensions. CleanOS verified removal of the task scratch, including test vaults, builds, caches, scripts, duplicate archives, and the superseded local app.

## Preview 145 link-cover defaults

Commit `5f0a6b2` matches the recorded Build 144 default for page images on another website. A native save made one loopback image request with the default and zero with the preference off. In the downloaded app, Refresh cover stored one image with the default. With downloads off, Cancel dismissed the confirmation with zero image requests. The provider comparison opened and canceled all five connection sheets in both apps. The semantic context probe found that a correction for `bike` would depend on the window or remove valid hits. The fixed one-Mac sample stays at 39/48 (81%). [Link-cover QA](docs/qa/web-reader-redirect.md#link-cover-defaults-in-preview-145) · [Provider QA](docs/qa/provider-settings.md#connection-sheets-on-one-mac) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.145)

The independently downloaded 14,602,634-byte archive matched SHA-256 `a60a43000b24ac6b1c927eba6d9ab6051c3719199dd09dbb028fd857d8cd622c`. Seven universal executables passed strict verification. Packaged agent and replica smoke passed. The 49,788 KiB canonical app registered all three extensions. CleanOS verified removal of the task's temporary apps, vaults, builds, caches, scripts, archive copies, and superseded local bundle.

## Preview 146 Read validation and imported Space appearance

Commit `284b412` aligns MCP Read discovery, argument errors, and file size checks. The downloaded helper matched 17 paired Build 144 response shapes. Native backup import now keeps the color and icon of newly created Spaces. The downloaded helper matched both Space records from the mixed backup. The integration fixture verified that retry, backup, and local replicas preserve a locally edited icon. Empty Space import and successful native reference handoff contents remain open. The fixed one-Mac sample remains 39/48 (81%). [MCP evidence](docs/reference-mcp-inventory.md#resurf_read) · [Import evidence](docs/resurf-vault-import.md#evidence-and-regression) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.146)

Forty-eight targeted Rust tests, strict Clippy, packaged agent and local replica checks passed. The independently downloaded 14,608,062-byte archive matched SHA-256 `0195ae076afe6423d5b26ca46b1ba2ee3adcecd22278404f2f67578091f2aa3b`. Seven universal executables passed strict verification. The 49,808 KiB canonical app registered all three extensions. CleanOS verified removal of compiled outputs, synthetic vaults, scripts, duplicate archives and the superseded local app.

## Preview 147 empty Space import

Commit `511d5dd` restores ordinary Spaces even when a Resurf vault contains zero captures. Build 144 created two empty Spaces in a copied backup. The downloaded Scrollable app previewed and restored both through Settings. CLI readback matched both names, icons, and colors. A second import skipped both and the original folder hashes stayed identical. The Rust fixture preserved a local rename and deletion on retry and verified local replica delivery. Smart Space rule import and populated author mapping remain open. The fixed one-Mac sample remains 39/48 (81%) because this check used a current 2.x vault. [Space QA](docs/qa/reference-spaces.md#empty-space-import-in-preview-147) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.147)

Forty targeted Rust tests, strict Clippy, packaged MCP and local replica checks passed. The independently downloaded 14,623,889-byte archive matched SHA-256 `95d86730403699fb12b0212490c668827da4760f35ddad9eac15d7e8bd02fd57`. Seven universal executables passed strict verification. The 49,840 KiB canonical app registered all three extensions. CleanOS verified removal of temporary apps, vaults, builds, caches, scripts, archive copies and the superseded local app.

## Preview 148 Smart Space import

Commit `d9a7259` restores supported Smart Space rules from Resurf backups. The downloaded helper imported the retained Build 144 view and preserved its text criteria, explicit date bounds, and Random seed. The downloaded Library showed one matching note, the saved text filter and Random sort. The boundary and unrelated controls were absent. Schema 31 remembers the import after local deletion and backup restore. Other active criteria are reported and skipped. The fixed one-Mac sample stays at 39/48 (81%). [Smart Space evidence](docs/qa/smart-spaces.md#build-144-backup-import-in-preview-148) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.148)

Forty-four targeted Rust tests, strict Clippy, packaged agent and local replica checks passed. The independently downloaded 14,636,459-byte archive matched SHA-256 `58f3d363d2aa09086bcb5bb3d0a0aedd33dfac9e1b8a08bf98c32219f0a98e83`. Seven universal executables passed verification. The 49,856 KiB canonical app registered all three extensions. CleanOS verified removal of temporary apps, builds, vaults, caches, scripts, archive copies and the superseded local app.


## Preview 149 author links and quote attribution

Commit `6f91f26` restores an authored quote from a Build 144 backup and matches its original author ID and attribution in structured CLI and MCP Find and Get. The native Library showed the restored author in its chooser, then displayed the quote and Author chip after selection. The regression check covers missing links, duplicate author names, source registry changes, and keeping a local unlink on retry. The fixed one-Mac sample stays at 39/48 (81%). [Import evidence](docs/resurf-vault-import.md#author-links-and-quote-attribution) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.149)

Fifty-eight targeted Rust tests, strict Clippy, and packaged agent and local replica checks passed. The downloaded 14,655,846-byte archive matched SHA-256 `225cee89b45256f5243b7921f561ee9458c19df16c1c65d0f2ad28759d742877`. Seven universal executables passed verification. The 49,924 KiB canonical app registered all three extensions. CleanOS verified removal of the checkpoint's compiler outputs, scripts, copied backup, fixture vaults, archives, and superseded app.


## Preview 150 cleared capture titles

Commits `25baf80` and `d95635b` allow a structured CLI update to clear a title and preserve the note body. On a disposable Build 144 note, empty and whitespace-only titles were cleared and a padded replacement was trimmed. The downloaded Scrollable helper matched 21 projections across CLI Update, Get, Find, List and Search and MCP Get and Find. A fresh local replica received the untitled note. The native app opened the disposable vault and showed one Library capture. Native presentation and MCP Update title clearing remain open. The fixed one-Mac sample stays at 39/48 (81%). [CLI evidence](docs/qa/cli.md#versioned-capture-updates) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.150)

Sixty-nine targeted Rust tests, strict Clippy, and packaged agent and local replica checks passed. The downloaded 14,657,043-byte archive matched SHA-256 `af31b677b608ab27738521d140b295459e88877d2ce1b80fcb152d288d51aa58`. Seven universal executables passed verification. The 49,924 KiB canonical app registered all three extensions. CleanOS verified removal of the checkpoint's builds, synthetic vaults, scripts, archive copies, and superseded app.

Build 144 launched and exposed the sidebar, then quit with a Swift assertion while switching to Library. That prevented the author-based Smart Space export. No reference preferences or vault files were manually changed. The public helper still served the isolated CLI and MCP comparisons.


### Remaining one-Mac checks

- **Native screens and workflows.** Unfiltered Library navigation can quit Build 144. Its filtered Author view reopened in Preview 167 QA. The supported first-run replay still needs a fresh reference profile. The live microphone save and denial paths have synthetic candidate evidence and remain unpaired. A successful reference MCP selection link remains open.
- **Retrieval.** The complete note corpus matches 11/11 observed Build 144 counts. The truncated corpus matches 5/6 and still has one extra `bike` hit. Existing visual probes measure style across subjects and palettes. Matching the reference threshold and validating style rankings across publishers remain open. The broader paired performance pass and e-means evaluation follow core parity. [Meaning corpus](docs/qa/semantic-corpus.md) · [Image relevance](docs/qa/similar-inspector.md)
- **Transfer and distribution.** Both publisher legacy installer routes still returned HTTP 429. Direct legacy fidelity needs an authentic fixture. Live WidgetKit and updater restart remain open for a Developer ID build. The public artifacts are source and the universal ad-hoc preview. [Legacy fixture search](docs/qa/tooling-and-migration.md) · [WidgetKit evidence](docs/qa/widget-gallery.md) · [Updater evidence](docs/qa/updates.md)
- **Providers and sync.** Live setup of all five providers still needs authorized test credentials for the four hosted services. The single-Mac test scope keeps physical iCloud delivery outside the fixed sample. Shared-folder replica exchange has local test coverage.


## Preview 151 large image previews and Unicode agent context

Commit `7dbce28` allows an imported file link to request a resized preview from a 9,454,721-byte original. The downloaded helper and Build 144 returned square JPEGs at 128, 1024 and 2048 pixels and rejected sizes 0 and 4096 for the same source. The packaged check rejects modified managed bytes. MCP Get returned the same 20,000 emoji graphemes and 500,000 excerpt bytes as Build 144. Scrollable retains a 4 MiB aggregate excerpt limit. These cases extend MCP coverage outside the fixed sample, which stays at 39/48 (81%). [Image evidence](docs/qa/reference-image-context.md#large-imported-originals-in-preview-151) · [Context evidence](docs/reference-mcp-inventory.md#default-text-context-in-preview-115) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.151)

Forty-eight targeted Rust tests, strict Clippy, packaged MCP and local replica checks passed. The independently downloaded 14,660,276-byte archive matched SHA-256 `a16243477864d0de3037f1cd2984a8a0791b8c9b3abbb561c914450ef9096873`. Seven universal executables passed strict verification. The 49,928 KiB canonical app registered all three extensions. CleanOS verified removal of the checkpoint's compiler outputs, copied fixture, archives, scripts and superseded app.

The public Build 144 Trash tool returns a structured receipt with `trashed`, `restored` or `unchanged` and includes the capture's revision. Preview 151 returns its original text capture response. Missing ID and stale revision error codes matched in the replay. Error details, discovery hints and the success receipt remain open.



## Preview 152 MCP Trash and Restore

Commit `5a2ccac` adds structured Trash receipts with `trashed`, `restored`, and `unchanged` outcomes. Repeating the current action leaves the stored revision and deadline intact. Stale revisions and malformed or unknown arguments return details. The raw capture remains available in the text block. The downloaded helper matched 18 Build 144 projections for discovery, permission denial, error details and the five-step lifecycle. The paired versions came from each helper's Get. The fixed one-Mac sample stays at 39/48 (81%). [Trash evidence](docs/qa/reference-live-scopes.md#trash-receipts-in-preview-152) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.152)

Fifty targeted Rust tests passed. Two slow replica tests were excluded. Strict Clippy, packaged agent and local replica checks passed. The independently downloaded 14,681,790-byte archive matched SHA-256 `15207903e4f2c6689056d2580734630efdd130fcce8a498b994cc804e14f16df`. Seven universal executables passed strict verification. The 49,976 KiB canonical app registered all three extensions. CleanOS verified removal of the checkpoint builds, fixture vaults, archive copies, scripts and replaced app.

Commit `9ff5dfe` compares an authorized screen-access render against the preserved Build 144 screenshot. Continue and the heading align within six points. The status marker is about 60 points higher in Scrollable. The illustrations and explanatory text differ. The test did not activate the control or request screen access. [Visual evidence](docs/qa/visual-comparison.md#screen-capture-access-on)



## Preview 153 onboarding screen access

Commit `bcbe6b5` confirms screenshot readiness on the granted page and announces authorization changes through AppKit. The native fixture enters with access off, simulates a grant and revocation, checks each announcement fires once, and verifies Continue without access still opens AI setup. Commit `ff8ac8c` extends the revocation and continuation coverage. The preserved Build 144 image and the candidate render place the heading and Continue button within six points. The preview illustration and status position differ. The fixture did not request system permission or listen to VoiceOver output. The fixed sample stays at 39/48 (81%). [Visual QA](docs/qa/visual-comparison.md#screen-capture-access-on) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.153)

The capture tutorial and screenshot-permission fixtures passed. The packaged agent and local replica checks passed. The downloaded 14,685,359-byte archive matched SHA-256 `2e7ec9cefa591eb3d69aec28a84f29d371524646fce3f2abe4e1086732c8b0fd`. Seven universal executables passed strict verification. The 49,972 KiB canonical app registered its three extensions. CleanOS verified removal of the checkpoint's builds, screenshots, archives and superseded app.



## Preview 154 Like This backup import and navigation

Commit `4f94520` restores a Build 144 Like This Smart Space and its original image anchor. A new native backup provided the actual saved rule. The downloaded app showed no results with the anchor in Trash, then recovered the named anchor and both images in the recorded Build 144 order after restoring all three fixtures. Back restored the prior anchor and results in separate Visual and Composition checks. The fixed one-Mac sample remains 39/48 (81%). [Import and native QA](docs/qa/smart-spaces.md#like-this-import-and-back-in-preview-154) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.154)

Seventeen targeted Rust checks, strict Clippy, packaged agent and local replica checks passed. The downloaded 14,684,560-byte archive matched SHA-256 `46b37dc74eb930b9debbf0f04dcd2c86604a4df4c9e48b384d46e0335bc711ec`. Seven universal executables passed strict verification. The 49,972 KiB canonical app registered all three extensions. CleanOS verified removal of the task build, reference archive, copied vaults, scripts, archives and superseded app.

## Preview 155 MCP title editing and versioned CLI updates

Commit `17d79ce` trims renamed titles and lets MCP Update clear a title with empty or whitespace-only input. The result and MCP Get omit the cleared title. The note body remains readable. The Build 144 MCP helper returned `scope_denied` for those writes with Organize disabled. The paired CLI accepted the same initial revision twice in Build 144. Scrollable advanced the revision on the first edit and rejected the second with `conflict`, exit 5. Scrollable keeps that protection. [MCP inventory](docs/reference-mcp-inventory.md#resurf_update) · [CLI evidence](docs/qa/cli.md#versioned-capture-updates)

On a synthetic note, Rust Anything 5.1.1 matched 4/4 expanded Find, List, and Get projections and 0/4 raw candidate envelopes. The reference matched 4/4 expanded projections and 1/4 raw envelopes on self-replay. The installed Craft Anything CLI and a fresh direct MCP handshake returned 0.6.1. The official legacy installer routes again returned HTTP 429. The fixed one-Mac sample remains 39/48 (81%). [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Migration evidence](docs/qa/tooling-and-migration.md)

Forty targeted Rust tests and strict Clippy passed. The downloaded 14,691,619-byte archive matched SHA-256 `87f9badb2096f5b8cbbd974bc1d5578895349804d3ddc0995f5ddcd4aa6dc444`. All seven universal executables passed strict verification. The downloaded helper passed packaged agent and local replica checks. The 49,972 KiB canonical app registered all three extensions. CleanOS verified removal of the task's builds, scratch vaults, scripts, archive copies, replay tool, and superseded app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.155)

The installed Build 144 app exposed Trash and then crashed on the Library navigation attempt. This blocks the live Library screen comparisons in the current reference profile. The clean-room interface uses its own artwork and controls. [Visual QA](docs/qa/visual-comparison.md#one-mac-review)

## Preview 156 duplicate images in a native backup

The native reference backup contained 112 capture records with 110 unique IDs. The public helper listed seven active rows with five unique IDs. Moving only the two older metadata-only folders out of a disposable copy made the helper list five active rows with five unique IDs. The installed vault was left intact. Native recovery from the Library assertion remains open. [Reference QA](docs/qa/library-organization.md#library-selection-keys)

Commit `095b675` imports the intact images after checking the duplicate declarations and verifying the newer files. The genuine backup went from 107 to 109 valid records. Both recovered images kept their IDs, newer dates, and original bytes. An exact retry skipped 109. The backup hashes stayed unchanged. A separate trashed link has an unregistered custom cover and remains flagged. Fifteen targeted Rust tests and strict Clippy passed. [Import evidence](docs/resurf-vault-import.md#image-records-duplicated-after-a-saved-date-move)

The downloaded 14,701,348-byte archive matched SHA-256 `b3ba6663ce3d8f654dce930d6e28ebc38aedefa3df6b8a45d936521410e6aa53`. The download passed signature and architecture checks for all seven executables, the real backup replay, MCP and local replica checks. The canonical app took 50,008 KiB and registered all three extensions. CleanOS verified removal of the task's archive, vault copies, compiler output, scratch scripts, and superseded app. The one-Mac acceptance sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.156)

## Preview 157 Like This history

Commit `7dc0e73` stores ordinary view filters in Back and Forward history. Smart Space visits reopen their saved rule. A foreground fixture with the production Library view verified a Composition-filtered Library, a saved note Smart Space, and an unfiltered Inbox through the sidebar and both directions of history. The reference interaction remains unverified. Eight Rust Smart Space and transfer tests passed. [Native evidence](docs/qa/smart-spaces.md#like-this-history-in-preview-157)

The downloaded 14,703,021-byte archive matched SHA-256 `243f265459436b80bf6a6e7e992b9ef575b6084e84201ce206ee75b3b98fecde`. All seven executable signatures and architectures passed. The downloaded helper passed MCP and local replica checks. The canonical app took 50,008 KiB and registered all three extensions. CleanOS verified removal of the task's fixture, disposable vault, compiler output, archive copies, and superseded bundle. The one-Mac sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.157)

## Preview 158 leftover artwork in a native backup

Commit `99143ae` accepts a link whose backup contains a regular `files/custom-cover.png` that the manifest no longer lists. Build 144 Get returned the link in Trash and two registered artworks. The downloaded Scrollable helper imported all 110 unique captures with zero errors and matched the link's Trash state and both registered images byte-for-byte. The leftover file stayed in the source, all source hashes matched, and retry skipped all 110. Unknown files, a symlink, and a directory at the exception path still fail validation. [Import evidence](docs/resurf-vault-import.md#leftover-link-cover-in-preview-158)

Commit `be1ada8` records a paired note-title differential. Build 144 strips inline Markdown decoration and truncates at 80 characters plus an ellipsis. Scrollable's grouped command retains some markup and uses a 120-character limit. Its legacy `note` command requires an explicit title. This remains an open CLI comparison and adds no fixed-sample credit. [Note title evidence](docs/qa/cli.md#markdown-note-creation)

Fifteen targeted Rust tests and strict Clippy passed. The independently downloaded 14,703,299-byte archive matched SHA-256 `80fe442e7b0eade4979b35294f922d0e0a43fc8b449be0bef624a0c907782894`. Seven executable signatures and architectures passed, along with the native backup replay, MCP, and local replica checks. The 50,008 KiB canonical app registered all three extensions. CleanOS verified removal of the task's vaults, archive, scripts, compiler output, and superseded app. The one-Mac sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.158)

## Preview 159 automatic Markdown note titles

Commit `14ef747` gives new editor notes, CLI `note` and `capture create`, and MCP `scrollable_create` one Rust title derivation. The downloaded helper matched Build 144 on 25 title cases through both CLI commands. Saved bodies matched the input bytes. Tests cover explicit blank titles, which remain blank, and preserve the note body in MCP. The native draft fixture passed. A paired native Build 144 screen check remains open. [CLI evidence](docs/qa/cli.md#markdown-note-creation)

A separate batch submission probe confirmed its different semantics. Build 144 treats an explicitly blank metadata title as a request to derive one. Preview 159's batch path also falls back but retains Markdown markers in the tested heading and fence. Batch title parity remains open.

Forty-five targeted Rust tests, strict Clippy, and the native draft fixture passed. The 14,736,000-byte public download matched SHA-256 `a7b2f76cc12f42d7970467a1ee929207d98ff05e8e23196d89df59a21e6ef4f4`. The archive passed signature and architecture checks for seven executables, the 25-case replay, MCP, and local replica checks. The canonical app took 50,076 KiB and registered all three extensions. CleanOS verified removal of the task's scripts, archive copies, vaults, compiler output, fixtures, and superseded bundle. The one-Mac sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.159)

## Preview 160 Markdown titles in versioned batches

Commit `5c28a82` uses shared title derivation for versioned CLI and MCP text batches. A blank metadata title requests derivation. The downloaded helper matched Build 144 on nine ordered outcomes, with eight exact saved note bodies and stable IDs on retry. A Preview 159 receipt also replayed in Preview 160 without retitling its capture. Reusing that request ID with changed content returned `idempotency_conflict`. [Batch evidence](docs/qa/reference-submit.md#markdown-note-titles-in-preview-160)

In a separate two-result probe, Build 144 Search at limit one returned a total of one with no cursor. Build 144 Find and both Scrollable commands returned the full total of two with continuation. This confirms the existing CLI Search paging difference. Live Build 144 onboarding and microphone checks remain open. [Search comparison](docs/qa/cli.md#ranked-search-in-preview-100) · [Acceptance ledger](docs/qa/acceptance.md)

Thirty-five targeted Rust tests and strict Clippy passed. The independently downloaded 14,722,272-byte archive matched SHA-256 `cc5b095b26f26c9c35c120325017433278dcd01595ae08ab56ae1ae1c29656ce`. Seven executable signatures and architectures passed, along with the batch replay, upgrade receipt check, MCP, and local replicas. The 50,060 KiB canonical app registered all three extensions. CleanOS verified removal of scratch vaults, scripts, compiler output, archives, and the superseded app. The one-Mac sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.160)

## Preview 161 capped CLI Search

Commit `b757b44` aligns capped Search with Build 144. The default is 20 hits. The total counts the items emitted and the capped result has no cursor. Start with `--offset 0` for Scrollable's paginated mode. The downloaded helper matched all 28 capped Search projections and paged all 27 fixture hits with consecutive ranks. Find continued to return a cursor. A Preview 160 Search cursor resumed at rank eight in the new helper. [CLI evidence](docs/qa/cli.md#search-limits-in-preview-161)

The raw note result also confirmed that Build 144 exposes a product-specific HTTPS `openUrl` alongside its custom URI. Scrollable exposes its local URI and additional capture fields. Enabled reference meaning, full capture metadata, and the paired native onboarding and microphone checks remain open.

Forty-seven targeted Rust tests and strict Clippy passed. The 14,722,302-byte public download matched SHA-256 `f2641e53833a6917a3bcbf171638f67802d129208a5eff34bc4cf9a26a96cb8f`. All seven executable signatures and architectures passed, as did Search replay, packaged MCP, and local replicas. The 50,060 KiB canonical app registered all three extensions. CleanOS verified removal of the fixture vaults, build outputs, archives, scripts, and superseded bundle. The one-Mac sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.161)

## Preview 162 untitled notes in Resurf imports

Commit `ece9626` preserves an absent title when importing a note. A Build 144 backup supplied a trashed note and the public CLI supplied a second active one. Both matched title absence, state, and original Markdown bytes. Active Find and Search marked the note as Content. Scrollable's result excerpt normalizes CRLF to LF. MCP Get omitted both titles and MCP Find matched Content. Replay preserved a title already saved by Preview 161. [Import evidence](docs/resurf-vault-import.md#untitled-notes-in-preview-162)

A foreground Scrollable fixture used the production Library view and the imported records. Its Library card and Inbox row exposed **Untitled**, and Inbox preview displayed the original body. The related Build 144 screen was outside this fixture. The fixed one-Mac sample remains 39/48 (81%).

Forty-four targeted Rust tests and strict Clippy passed. The independently downloaded 14,717,352-byte archive matched SHA-256 `0712c92019aa1a6f9202b0f6083a249b13fd39de5a71bf9a43b5acc178b86b30`. All seven executable signatures and architectures passed, along with the import replay, MCP, and local replicas. The canonical app took 50,060 KiB and registered all three extensions. CleanOS verified removal of the vault copies, build outputs, archive, scripts, fixture, and superseded bundle. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.162)

## Preview 163 word-search excerpts

Commit `11fa174` preserves source line endings in rendered search excerpts and keeps the paragraph break after a tight list. The downloaded helper improved from 1/10 to 6/10 paired `Content` and exact-snippet matches on each of CLI Find, CLI Search, and MCP Find. The four remaining cases cover CRLF code fences, hard breaks, list prefixes, and extra blank lines. Rust Anything 5.1.1 reproduced the CLI Find counts and matched 10/10 on reference self-replay. Craft Anything's bundled CLI, public release metadata, and MCP handshake agreed on 0.6.1. The one-Mac acceptance sample stays at 39/48 (81%). [Excerpt QA](docs/qa/find-excerpts.md#line-endings-in-preview-163)

Seventy-five targeted Rust tests and strict Clippy passed. The independently downloaded 14,720,941-byte archive matched SHA-256 `1cc44092caf0c92790476f8df4fb6cc480a50a587fedc96f97f7eee515ec1c9c`. All seven executables passed signature and architecture checks. Packaged MCP and local replicas passed. The canonical app took 50,060 KiB and registered all three extensions. CleanOS verified removal of both excerpt scratch trees, including the compiler output, fixture vaults, archive copies, replay tools, scripts, and superseded bundle. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.163)

## Preview 164 tag navigation from Trash

Commit `7c9fa4b` opens the active Library when a tag is selected from Trash. The normal Build 144 Tags pane opened a zero-result Library using a retained synthetic tag. This route reaches the Library with its normal controls. Other navigation still triggered Build 144's Swift assertion. A disposable Scrollable vault verified the active match, exclusion of the trashed match and untagged control, Back, Forward, tag clearing, and the existing Inbox behavior. The one-Mac acceptance sample remains 39/48 (81%). [Native Tags evidence](docs/qa/visual-comparison.md#tags-from-trash)

The independently downloaded 14,720,881-byte archive matched SHA-256 `073880520611e8c306074f57358810ecfe85c3b4c75a548b0cd26f163a432017`. All seven universal signatures and architectures passed, along with the packaged MCP and local replica checks. All three extensions registered from the 50,060 KiB canonical app. The test app exited, and CleanOS verified removal of the disposable vault, build outputs, archive copies, scripts, and superseded bundle. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.164)

## Preview 165 multiple Library tags

Commit `2e57398` keeps the picker open while toggling tags, matches all selected tags through the Rust store, and preserves them in navigation history and saved Smart Spaces. Build 144 independently toggled two tags in an empty filtered Library. Its populated native match rule remains unverified. Scrollable uses the documented CLI default of matching all selected tags. In the packaged native fixture, starting from Trash and toggling two tags showed only the active note with both tags. Back restored the two-tag Library, and reopening the Smart Space recovered its single result. The Rust helper confirmed both saved tag names. Existing single-tag Smart Spaces still decode, while importing reference tag-based Smart Spaces stays open. [Tags QA](docs/qa/visual-comparison.md#selecting-multiple-tags)

Twenty-three targeted Rust tests, strict Clippy, and native type-check passed. The independently downloaded 14,736,591-byte archive matched SHA-256 `c05cba0a5a0be30335d9a36e8174a51ba7c08f201a8979605fe504819e7f0865`. The downloaded app passed all seven signature and architecture checks, packaged MCP, and local replicas. Its three extensions registered from the 50,212 KiB canonical app. CleanOS verified removal of the disposable app, vault, compiler output, scripts, archives, and superseded build. The fixed one-Mac sample remains 39/48 (81%). Both official legacy installer links still returned HTTP 429. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.165)

## Preview 166 reference Smart Space tag import

Commit `db2e7a5` restores tag-based Smart Spaces from a Resurf backup and maps the observed default created-date sort to Newest first. Against a native Build 144 backup, Preview 165 saw five valid Spaces and one invalid rule. The downloaded Preview 166 helper imported all six, recovered both tag names, returned the reference's empty result, and skipped all six on unchanged retry. The source Space registry hash stayed identical. Twenty-one focused Rust tests and strict Clippy passed. Untested active criteria and unrecognized sorts still produce preview diagnostics. [Smart Space QA](docs/qa/smart-spaces.md#tag-rule-import-in-preview-166)

The independently downloaded 14,737,376-byte archive matched SHA-256 `01bd97eeefe83e2638efa31fded12c76a6a8337e5dbe31c5294543835a60aec8`. All seven signatures and architectures passed, along with packaged MCP and local replica checks. Three extensions registered from the 50,212 KiB canonical app. CleanOS verified removal of the local backup, extracted files, build outputs, scripts, and superseded preview. The synthetic rule remains in Resurf pending confirmation to remove it. The one-Mac acceptance sample remains 39/48 (81%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.166)

## Preview 167 reference Author rule and populated Display controls

Commit `bf8e92b` imports a Build 144 Smart Space with one author selected in its registry and preserves its tag. The downloaded helper restored seven Space definitions from the same backup that Preview 166 reported as six valid and one invalid. An unchanged retry skipped all seven, and both registry hashes stayed identical. Destination controls verified the author and tag intersection. Unknown IDs and multiple selected authors remain preview diagnostics. [Smart Space QA](docs/qa/smart-spaces.md#author-rule-import-in-preview-167)

Live QA opened the saved view in both apps. Removing the tag without saving yielded the same one quote. Both apps displayed it in Masonry and Justified with Display open. Revert restored the tag and empty result. Multi-card geometry and matching screenshots remain open. The one-Mac sample stays at 39/48 (81%). [Native QA](docs/qa/visual-comparison.md#populated-author-filter-in-preview-167)

Twenty-six targeted Rust tests and strict Clippy passed. The independently downloaded 14,735,909-byte archive matched SHA-256 `a6019abe58135410d57e5e257b379579ce642f14011caa467ac8991faef97599`. All seven signatures and architectures, packaged MCP, and local replica smoke passed. Three extensions registered from the 50,212 KiB canonical app. CleanOS verified removal of the backup, extracted vaults, compiler output, scripts, and superseded app. The synthetic Author rule remains in the reference app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.167)

## Preview 168 adjustable wall edges

Commit `2572549` applies Display Gap to the edges of Grid, Masonry, and Justified and shows the setting in points. Changing Gap from 32 to 20 moved the first Masonry card approximately 12 points left and up in each app. The downloaded preview retained the 20-point setting in Grid and Justified, and List showed its two density choices. The wall fixture also checked the new Grid column widths and retained 32-point defaults. Build 144's image Smart Space quit with a Swift assertion, so this comparison used a synthetic quote. Multi-card geometry and same-size window comparison remain open. The one-Mac sample stays at 39/48 (81%). [Display QA](docs/qa/visual-comparison.md#adjustable-wall-margins-in-preview-168)

The independently downloaded 14,737,655-byte archive matched SHA-256 `85923588ce8812212da3187bf3f514e33cbf3fdc427f9954b7fda4efe10f52b7`. All seven signature and architecture checks, packaged MCP, and local replicas passed. The three extensions registered from the 50,220 KiB canonical app. CleanOS verified removal of the disposable fixture vault, builds, archives, scripts, and superseded app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.168)

## Preview 169 Windows-line-ending excerpts

Commit `c318872` improves word search excerpts in CLI Find, CLI Search, and MCP Find. Each surface matched Build 144's exact excerpt and field on 50 of 78 cases, up from 19. Rust Anything 5.1.1 independently replayed the 33 basic Find cases and confirmed 11 matches in Preview 168 and 28 in Preview 169. The 72 targeted Rust tests and strict Clippy passed. Tests verified that saved Markdown retains its exact bytes. The one-Mac acceptance sample stays at 39/48 (81%). [Excerpt QA](docs/qa/find-excerpts.md#extended-line-ending-replay-in-preview-169)

Build 144's MCP settings showed both Claude Desktop and Codex unconfigured. The test restored the original assistant selection and quit the app. A native selection link still requires a local client connected to the same native library. The disposable helper connection and file handoff have separate evidence. [Handoff QA](docs/qa/reference-handoff.md#preview-169-same-mac-connection-check)

The independently downloaded 14,738,855-byte release matched SHA-256 `9510758b8959ada2fd412510659f0b3f6d2edcb6c58bc7261d676b966fcaa8d6`. All seven signatures and architectures passed. The download reproduced all 78 outputs across the three search routes and passed packaged MCP and local replica checks. All three extensions registered from the 50,220 KiB canonical app. CleanOS verified removal of the temporary vaults, tool download, compiler output, scripts, archive copies and superseded bundle. The 68 KiB active Babysitter run and 6,152 KiB of private synthetic fixtures and reference evidence remain for the ongoing comparison. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.169)

## Preview 170 native MCP server diagnostics

Commit `ad050d8` checks MCP initialization and tool discovery in Settings for the selected vault. The offscreen fixture verified a working read-only server and a failed helper. In the downloaded app, the live test reported **Server 0.1.0 · 8 tools · Read-only**. Build 144 reported the library readable with server 2.0.0 and read-only access. The local test accesses the bundled helper. The external native handoff remains open, and the one-Mac acceptance sample stays at 39/48 (81%). [Settings QA](docs/qa/mcp-settings.md#preview-170-server-diagnostics)

The independently downloaded 14,755,044-byte archive matched SHA-256 `0ee9e3135df0b05742d45830e3941555f87008e88fc64279dca9b24709f3e4e0`. All seven signatures and architectures passed. The download passed packaged MCP and local replica checks. All three extensions registered from the 50,256 KiB canonical app. CleanOS verified removal of the test vault, preferences, compiler output, archive copies and superseded app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.170)

The official legacy installer routes returned HTTP 429 for Apple silicon and Intel. The publisher's changelog confirms the earlier releases. Direct 1.x migration still needs a genuine legacy vault or installer. macOS reported zero valid signing identities, so this remains the authorized local-build preview. [Migration evidence](docs/qa/tooling-and-migration.md#legacy-fixture-availability) · [Release history](https://resurf.so/changelogs)

## Preview 170 visual style holdout

Commit `133d6e3` records 18 unscored posters, two independent labels, and the top-five ranks from Preview 170. The packaged CLI and MCP agreed for all 36 full rankings and four explicit like/dislike cases. Both reviews favored Composition over Visual for cross-subject retrieval. With a stricter commissioning-group restriction, Composition beat the color-only baseline under one review and trailed it under the other. The shipped default stays in use. Actual publisher attribution and a paired Build 144 run remain open. The one-Mac acceptance sample stays at 39/48 (81%). CleanOS verified removal of the disposable gallery, vaults, cache, and scripts. [Style holdout](docs/qa/similar-inspector.md#cross-subject-poster-holdout-in-preview-170)

## Preview 171 populated Masonry and Justified sizing

Commit `c5e3f35` uses a 220-point size target in both wall modes at 100%. A regular Space let Build 144 display the same six synthetic images that went into the Scrollable fixture. Both measured reference widths passed the Swift geometry check. The downloaded candidate rendered the expected columns and rows at its own window width, and the fixture verifies the panorama row safeguard. Equal-size live imagery and broader media coverage remain open. The one-Mac acceptance sample stays at 39/48 (81%). [Wall QA](docs/qa/visual-comparison.md#populated-wall-geometry-in-preview-171)

The independently downloaded 14,754,881-byte archive matched SHA-256 `1c6382ea2a2e18c4ed92adcc3d171ee5f907b0724cca11dee0785c83f90ac6b8`. All seven signatures and architectures, packaged MCP, and local replicas passed. The three extensions registered from the 50,256 KiB canonical app. CleanOS verified removal of the disposable vault, input images, compiler output, archives and superseded bundle. Build 144's six synthetic captures remain in recoverable Trash. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.171)

## Preview 172 file-type badges

Commit `b55fddd` shows the primary file extension on the cover in Grid, Masonry and Justified. Build 144's live switch hid its PNG overlay while leaving the cover and filename in place. The downloaded candidate exposed PNG on the card in all three wall layouts, removed and restored it via the switch, and kept the saved date in List. The Display fixture passed. Its first invocation used the Command Line Tools SDK and failed to load SwiftUI macros. The Xcode invocation passed. The fixed checkpoint stays at 39/48 (81%). [Display QA](docs/qa/visual-comparison.md#file-badges-in-preview-172)

The independently downloaded 14,757,772-byte archive matched SHA-256 `ee157782dfdaa0a7813a48a5bdf9cad0946529e35924b17ac982cea4bdf69d70`. All seven signatures and architectures, packaged MCP, and local replica checks passed. Three extensions registered from the 50,288 KiB canonical app. CleanOS verified removal of the synthetic files and vaults, compiler output, downloaded archives and superseded bundle. The single Resurf test PNG remains in recoverable Trash. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.172)

## Preview 173 sidebar, Display and Similar

Matched the observed light sidebar row dimensions and placement, set the inspector's default width to 250 points, and implemented four illustrated Display layout buttons. The live candidate verified sidebar reset, keyboard history, inspector width adjustment and each layout. The Similar inspector hides matches already in the current Space and sends the selected matches through the existing agent sheet. Build 144 exited on opening Library, so the paired Similar selection check remains open. The fixed one-Mac sample stays at 39/48 (81%). [Visual comparison](docs/qa/visual-comparison.md#sidebar-inspector-width-and-display-in-preview-173) · [Similar QA](docs/qa/similar-inspector.md#space-membership-and-selection-in-preview-173)

Rust Anything 5.1.1 matched all four selected public CLI behavior projections. The candidate matched zero of four complete responses, and Build 144 matched three on self-replay. A direct local MCP handshake returned the current Craft Anything 0.6.1. The Codex bridge reported 0.6.0. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

The independently downloaded 14,901,051-byte release matched SHA-256 `585d55c83c690cdff8bf0c5b5bb4e187f96d39bc72f8e8b56fb7f1c15b2a1338`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The downloaded bundle replaced the prior canonical local build and occupies 51,168 KiB. CleanOS verified removal of the checkpoint's build output, test vaults, caches, tool download, archives, and superseded app. The private synthetic comparison evidence and active parity run remain available for subsequent work. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.173)

## Preview 174 Welcome and Capture tutorial

The light Welcome and tutorial renders follow the preserved reference's 820 × 580-point layout, grayscale masonry preview, and bottom-aligned primary actions. The native Swift fixture rendered both screens and passed shortcut acknowledgment, screen-access transitions, AI progression, and the Library backdrop check. Live reference onboarding and dark appearance remain open. The current scoped sample is 39/47 (83%). The count of passing checks remains at 39. [Onboarding evidence](docs/onboarding.md#preview-174-welcome-and-capture-tutorial)

The independently downloaded 14,929,890-byte release matched SHA-256 `75deb4a0113ba6f7dcca689e19b2608a1fade7e322525708df61050d853e364a`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The downloaded canonical local app occupies 51,248 KiB. CleanOS verified removal of build output, fixture renders, archive copies, and the superseded app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.174)

## Preview 175 Screen Capture and AI setup

The Screen Capture page shows the authorization illustration and status at the retained reference dimensions. Connect AI uses five illustrated provider rows, an explicit model field, and the same verification-before-save operation as Settings. The Swift fixtures passed permission updates, AI setup labels, and all five provider request and response cases. No credentials were entered for this checkpoint. The scoped one-Mac sample remains 39/47 (83%). [Onboarding evidence](docs/onboarding.md#preview-175-screen-capture-and-ai-setup)

The independently downloaded 15,012,480-byte release matched SHA-256 `0b9b2d566770d85853e26fc15f69a7c9c7668ce3397c3c7e18e950c038209f6d`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The downloaded canonical local app occupies 51,644 KiB. CleanOS verified removal of the fixtures, builds, archive copies and superseded app. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.175)

## Preview 176 main Library toolbar

The main header groups navigation and the five primary controls in the order measured in Build 144. The Starred view passed live Filter, Search focus, AI Actions and Info checks in the candidate. The exact Filter panel and Assistant-window confirmation remain open. The scoped sample stays at 39/47 (83%). [Visual comparison](docs/qa/visual-comparison.md#main-toolbar-in-preview-176)

The independently downloaded 15,060,544-byte release matched SHA-256 `6a5249f71076c8dd02c92538c4a6043bd10c9d7c644e39e22912f53380ff75ce`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The canonical local app occupies 51,892 KiB. CleanOS verified removal of the disposable vault, app builds, caches and archives. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.176)

## Preview 177 inline Library Filter bar

Matched the primary Filter bar order observed in Build 144. The packaged app passed live keyboard expansion, Type selection and removal, a filtered empty state, tag selection, and selecting and clearing an empty Space. Type category mapping, submenu presentation and inline Meaning remain open. The fixed one-Mac sample stays at 39/47 (83%). [Paired Filter QA](docs/qa/visual-comparison.md#inline-filter-bar-in-preview-177)

The independently downloaded 15,151,381-byte archive matched SHA-256 `e67a27e4e283038e96274c802c2be657f2d3d2163b87f41091cf558d5858c92d`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The canonical app occupies 52,520 KiB. CleanOS verified removal of the disposable vault, builds, caches and archive copies. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.177)

A live Build 144 follow-up established that the Assistant replaces Info with a 420-point pane and restores the preceding 250-point Info pane on close. Scrollable's separate window is the next presentation gap. [Assistant comparison](docs/qa/visual-comparison.md#assistant-presentation-in-build-144)

## Preview 178 inline Library Assistant

Assistant now opens inside the Library, defaults to 420 points, and restores the previous Info state when closed. The packaged app passed Command–J, setup and empty History, local request review, New chat, and restoring an answer from History after reopening the pane. History is scoped to the current Library session. Persistent and multi-turn history and a paired configured reference run remain open. The scoped acceptance sample stays at 39/47 (83%). [Assistant comparison](docs/qa/visual-comparison.md#inline-assistant-in-preview-178)

The independently downloaded 15,223,494-byte archive matched SHA-256 `501c83c038c04b18a23dc6f70eeb700bd24e62cba419527858a2a131d54d51a2`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The canonical app occupies 52,988 KiB. CleanOS verified removal of the test vault, loopback fixture, builds, caches, and archive copies. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.178)

## Preview 179 persistent Assistant history

The Rust vault stores completed Assistant exchanges with their reviewed sources. The packaged app upgraded a Preview 178 vault and reopened a synthetic answer and exact source excerpt after quitting and relaunching with Assistant disabled. The Rust history fixture and 30 CLI compatibility tests passed. A configured Build 144 Assistant comparison and multi-turn behavior remain open. The scoped acceptance sample stays at 39/47 (83%). [Assistant QA](docs/qa/visual-comparison.md#vault-scoped-assistant-history-in-preview-179)

The independently downloaded 15,302,736-byte archive matched SHA-256 `6d43e773b4e445bb71e332d9a726d92c3c49719a0180868a79f60db5b99b3a33`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The canonical app occupies 53,288 KiB. CleanOS verified removal of the synthetic vault, local provider fixture, compiler output, caches and archive copies. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.179)

## Preview 180 Assistant follow-ups

Assistant reviews earlier messages before sending a follow-up. The packaged app sent two synthetic turns to a loopback fixture and reopened both from one History entry after quitting. Rust history tests passed migration and pagination. The five provider fixtures and 30 CLI compatibility tests passed. A configured Build 144 comparison and live hosted-provider follow-ups remain open. The scoped acceptance sample stays at 39/47 (83%). [Follow-up QA](docs/qa/visual-comparison.md#assistant-follow-ups-in-preview-180)

The independently downloaded 15,350,560-byte release matched SHA-256 `ad15b7750c5946b444a679d4e7e183793bd5cd70546e1f29b1b413b229f59c25`. All seven signatures and architectures, packaged MCP, and local replica checks passed. The canonical app occupies 53,484 KiB. CleanOS verified removal of the disposable vault, loopback provider fixture, compiler outputs and archives. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.180)


## Preview 181 inline Meaning and Type filters

Matched the observed Build 144 Meaning editor flow and added the four missing Type entries. The packaged app selected each of the four stored kinds, applied a Meaning query with Return, displayed the meaning-specific empty state, saved the criterion to a Smart Space and restored normal ordering on leaving it. The native ranking fixture and 259 default Rust tests passed, with three opt-in tests skipped by the default run. The separate Preview 9 upgrade test passed. Native Type popup styling and automatic type classification remain open. Paid-account designs are outside the visual scope. The one-Mac sample stays at 39/47 (83%). [Filter QA](docs/qa/visual-comparison.md#inline-meaning-and-type-in-preview-181)

Source commit `fd87247` is the release tag target. The independently downloaded 15,450,383-byte archive matched SHA-256 `c725b5bfdcdcb15517f25eb9ec205402381b303c51e3c1f25583bb93e96ef1dd`. Strict code signatures, all seven universal executables, packaged MCP and local replica checks passed. The 54,116 KiB canonical app is in `dist/Scrollable.app`, with all three extensions registered from that path. CleanOS verified removal of the candidate, test vaults, legacy download, build outputs, archive copies and superseded app. The ongoing parity run and private comparison evidence are retained. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.181)


## Preview 182 searchable Type picker

Build 144 supports selecting several types in its searchable popup while keeping the picker open. Scrollable now filters the Library by any selected type and saves the selection to a Smart Space. Foreground checks covered focused search, empty search, Return, arrow navigation, two simultaneous kinds, saved results, and accessible removal. The Rust Smart Space and CLI checks passed all 35 tests and strict Clippy passed. The scoped acceptance sample remains 39/47 (83%). Build 144 also exposed a searchable multi-select Space filter that preserves the current Library destination. Space and Color presentation remain open. [Paired filter QA](docs/qa/visual-comparison.md#searchable-type-picker-in-preview-182)

Source commit `888d2a4` is the release tag target. The independently downloaded 15,538,574-byte archive matched SHA-256 `31da1d7de4ff2167bb2a760626e72a7a45968ed4b713290bec0cd7d3419fee38`. Strict signatures, seven universal executables, packaged MCP and local replica checks passed. The canonical app occupies 54,648 KiB in `dist/Scrollable.app`, with three extension registrations verified. CleanOS verified removal of the temporary vault, builds, release copies, caches and superseded app. The active parity run and private comparison evidence remain available. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.182)


## Preview 183 searchable Space filter

Space now opens a searchable multi-select picker and keeps the current Library destination. Filters match the selected Space IDs and persist in Smart Spaces. The Rust regression verified membership, Starred scope, rename stability and saved-rule validation. The 36 focused Rust tests and strict Clippy passed. The fixed one-Mac sample remains 39/47 (83%). The Color reference probe verified Return-based hex application and immediate preset application. [Paired filter QA](docs/qa/visual-comparison.md#searchable-space-filter-in-preview-183)

Source commit `eef4d19` is the release tag target. The independently downloaded 15,563,692-byte archive matched SHA-256 `cbf38f5b690fd9108bb50fb50cb6f0c178430851a26f8cfa7a4d2a828620d092`. All seven universal executables, strict signatures, packaged MCP and local replicas passed. The 54,832 KiB canonical app retains all three registered extensions. CleanOS verified removal of the temporary vault, compiler outputs, archive copies and superseded bundle. The ongoing parity run and private comparison evidence remain available. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.183)


## Preview 184 inline Color picker

The Color chip opens a hue strip, saturation and brightness plane, palette, hex entry, and screen sampler. Pressing Return applies valid hex without dismissing the picker. The selected color combines with existing Library criteria. Rust returns up to seven vault-derived swatches and their counts from a bounded sample of recent eligible captures. The focused 42 Rust tests and strict Clippy passed. The fixed one-Mac sample stays at 39/47 (83%). Reference palette clustering, drag timing and distance remain open. [Color QA](docs/qa/visual-comparison.md#inline-color-picker-in-preview-184)

Source commit `c6f1e7b` is the release tag target. The independently downloaded 15,713,081-byte archive matched SHA-256 `7bcb3b53b4a0f07de70f375900b0f96e9d00b49c2621796e3e47eac8fbac9043`. All seven universal executables, strict signatures, packaged MCP and local replicas passed. The 55,444 KiB canonical app has three registered extensions. CleanOS verified removal of the synthetic vault, build outputs, downloads and superseded bundle. The continuing parity journal and private comparison evidence are retained. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.184)


## Preview 185 calendar Date filter

Added the five Build 144 calendar presets, a two-click custom calendar, and saved interval labels. Updated the Has labels to match the reference submenu. The standalone Swift calendar check passed all presets and a daylight-saving boundary. All 33 focused Rust tests and strict Clippy passed. The one-Mac sample stays at 39/47 (83%). Build 144’s saved behavior across later dates, grouped Status and Has chips, and Not enriched classification remain open. [Calendar QA](docs/qa/visual-comparison.md#calendar-date-filter-in-preview-185)

Source commit `d6ac088` is the release tag target. The independently downloaded 15,763,060-byte archive matched SHA-256 `0d05a2fecd4b1e61f2015c6adf34cc9516487593cca3e0e4eff08ba3d30ba5ec`. All seven universal executables, strict signatures, packaged MCP and local replicas passed. The 55,544 KiB canonical app has all three registered extensions. CleanOS verified removal of the synthetic vault, Swift fixture, build outputs, downloads, and superseded bundle. The continuing parity run and private comparison evidence are retained. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.185)


## Preview 186 grouped Status and Has filters

Add filter now exposes icon rows. Status and Has open their own lists and apply grouped chips that can be cleared independently. The Rust predicates and saved Smart Space fields continue to represent the same conditions. The scoped one-Mac sample remains 39/47 (83%). The Not enriched matching rule and populated Source picker still need reference evidence. [Grouped filter QA](docs/qa/visual-comparison.md#grouped-status-and-has-in-preview-186)

The foreground fixture verified menu retention, combined filters, independent removal, legacy saved predicates and the Today filter. All 56 targeted Rust tests and strict Clippy passed.

Source commit `8decad2` is the release tag target. The independently downloaded 15,833,062-byte archive matched SHA-256 `9c767bb824f3b9e826b02533ed5ae8caf091b0df3e6e722a6ea9e4f703906ab4`. All seven universal executables, strict signatures, packaged MCP and local replicas passed. The 56,040 KiB canonical app has all three extension registrations. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.186)

## Missing capture in MCP Comment

MCP Comment now returns structured `not_found` for an unknown capture ID, with matching JSON text and structured content. The annotation insert resolves the capture and writes the annotation in one SQLite statement. The regression covered the missing ID, and 73 targeted CLI and MCP tests plus strict Clippy passed. [Build 144 protocol evidence](docs/reference-mcp-inventory.md#resurf_comment)

## Preview 187 Author picker and MCP Comment

The native Library opens Author search inside a popover. The foreground fixture verified focus, query matching, Return and the filtered capture. Ten focused Rust author and Smart Space tests passed. The app includes the MCP Comment missing-capture fix from `1704964`. Rust Anything 5.1.1 replayed the preceding published helper against Build 144 on a disposable one-note fixture. All four behavior projections matched, and zero complete envelopes matched. The one-Mac sample remains 39/47 (83%). [Author QA](docs/qa/visual-comparison.md#author-picker-in-preview-187) · [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

Source commit `6469b6e` is the release tag target. The independently downloaded 15,855,537-byte archive matched SHA-256 `2feb9397025c2f18a10f3346e90732de83f587b6473936e8ad7e87b76da0b8eb`. All seven universal executables, strict signatures, packaged MCP, the new Comment regression and local replicas passed. The 56,136 KiB canonical app registered all three extensions. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.187)

The Author follow-up reproduced an accidental note save during automated paste in a disposable Library. A shortcut guard and a single-popover layout both reproduced the issue. CleanOS verified removal of both candidates, compiler outputs, synthetic vaults, replay tool, downloaded archives and superseded bundles. Available disk space increased by 1,938,516 KiB between checks for the first cleanup. The canonical app, ongoing parity journal and private comparison evidence remain available. [Author QA](docs/qa/visual-comparison.md#author-picker-in-preview-187)

## Preview 188 Author paste

Add filter and Author search share the Library window. Pasting into the focused Author field now narrows the list without creating a capture. Return applies the author, the chip can clear it, and paste still saves from the focused capture wall. The one-Mac acceptance sample stays at 39/47 (83%). Source grouping and Not enriched membership remain open. [Foreground QA](docs/qa/visual-comparison.md#in-window-add-filter-in-preview-188)

Source commit `21a0b5c` is the release tag target. The independently downloaded 15,880,363-byte archive matched SHA-256 `5ba9d44920144ba6a9d9a851ffeaaca0137602313b1a30451e911411ef652e89`. All seven universal executables, strict signatures, packaged MCP and local replicas passed. The signed candidate verified initial Author focus, paste, Return, clearing by clicking the Author chip, and Today. The canonical app occupies 56,276 KiB and has all three extension registrations. CleanOS verified removal of the owned builds, fixtures, logs and archive copies. Available disk space increased by 934,388 KiB between the cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.188)

## Preview 189 populated Source filter

Build 144 and the universal Scrollable candidate grouped the same three links into `example.com` (two) and `example.org` (one). Both kept the current Space when applying Source and reopened the saved rule with two captures. The candidate accepted pasted search text and Return without saving a capture. Rust applies one hostname predicate to results, counts and selection, and preserves earlier YouTube Smart Spaces. All 57 targeted Rust tests and strict Clippy passed. The one-Mac sample stays at 39/47 (83%). Build 144 backup mapping and Not enriched classification remain open. [Paired Source QA](docs/qa/visual-comparison.md#populated-source-filter-in-preview-189)

Source commit `23f9e3d` is the release tag target. The independently downloaded 15,936,155-byte archive matched SHA-256 `0b70b87d371ea2c04117621fe110bc70172ea8f19e4afb2ffc6777295924d851`. Strict signatures, seven universal executables, packaged MCP, local replica tests and readback of the saved hostname passed. The 56,464 KiB canonical app retains three registered extensions. CleanOS verified removal of task builds, downloads and synthetic vaults. Available disk space increased by 1,509,068 KiB between the cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.189)

## Preview 190 Source Smart Space import

A native Build 144 backup showed a hostname paired with one regular Space ID. Scrollable imports the verified rule using the stable destination Space ID. The candidate reopened the imported view and returned the two expected captures after restoring the disposable test links. The read-only preview and repeat import passed, as did 39 focused Rust tests. The one-Mac acceptance sample remains 39/47 (83%). A separate Build 144 check excluded a note with saved AI suggestions and recorded the serialized Not enriched rule. [Import and enrichment evidence](docs/qa/visual-comparison.md#source-smart-space-import-in-preview-190)

Source commit `019029c` is the release tag target. The independently downloaded 15,940,539-byte archive matched SHA-256 `96c250a18e4951b09acefde30052ec35dfb1ff15e6ff9ac4723b7329eecfecc2` and passed strict signatures, seven universal executables, packaged MCP, local replicas and direct import of the selected native records. The canonical app occupies 56,480 KiB and registers three extensions. CleanOS verified removal of the local reference exports, disposable vaults, compiler data, downloads and superseded app. Available disk space increased by 1,343,948 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.190)


## Preview 191 Not enriched filter

Library and Smart Spaces can filter for captures without enrichment. The signed candidate returned the fresh note and excluded pending and accepted review fixtures. The same result and removable Status chip returned after relaunch and reopening the saved Smart Space. Schema 34 keeps accepted-review state in the local vault, and import reads known enrichment metadata and the saved status rule from Build 144 backups. All 79 focused Rust tests and strict Clippy passed. The fixed sample remains 39/47 (83%). Build 144's accepted and cleared states still need a paired check. [Native and import QA](docs/qa/visual-comparison.md#not-enriched-filter-in-preview-191)

Source commit `798b3b9` is the release tag target. The independently downloaded 15,944,637-byte archive matched SHA-256 `c19d1176d56633cb9c7a0633a60679a4752a3327dd92aa1d4356f872c6d1028b` and passed strict signatures, universal architecture for seven executables, packaged agent tests and local replica tests. The 56,500 KiB canonical app is at `dist/Scrollable.app`, with three extensions registered there. CleanOS verified removal of this checkpoint's disposable vault, builds, QA scripts, caches, archives and superseded app. Available disk space increased by 1,795,428 KiB between checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.191)


## Preview 192 optional community onboarding

The new Community page matches the measured Build 144 layout and keeps Scrollable’s local-library completion. Both the mouse Skip action and Return advanced to folder selection. A fresh native run skipped AI setup and opened its disposable Library. The community routes point to the Scrollable issue tracker and releases. The fixed one-Mac sample remains 39/47 (83%). A fresh Rust Anything run matched 4/4 expanded CLI results and 0/4 full JSON responses. [Screen comparison](docs/qa/visual-comparison.md#onboarding-community-in-preview-192) · [CLI replay](docs/qa/cli.md#preview-192-replay)

Source commit `5441c44` is the release tag target. The independently downloaded 15,969,967-byte archive matched SHA-256 `358c908431417253fd1da3a328217196e1fcac1039d086ffc76cb749a0c0fd61` and passed strict signatures, seven universal executables, packaged agent tests and local replica tests. The 56,648 KiB canonical app retains all three extension registrations. CleanOS verified removal of this checkpoint’s temporary builds, vaults, replay tool, scripts, caches and archives. Available disk space increased by 1,178,436 KiB between cleanup checks. Private QA retains the paired window evidence. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.192)


## Preview 193 Sidebar Tags

The Tags picker now wraps hashtag chips alongside the sidebar. Live verification covered search focus, an unmatched query, Escape, Return selection, and creation of a tag before attaching it to a capture. The Rust vault keeps explicitly created tag names visible after reopen. Existing capture-derived tags retain their previous behavior. All 49 focused Rust checks and strict Clippy passed. The fixed sample remains 39/47 (83%). The reference also supplied a distinct empty Space screen, then exited on a populated Smart Space. [Tag and Space comparison](docs/qa/visual-comparison.md#sidebar-tags-and-empty-space-in-build-144)

Source commit `e5644ce` is the release tag target. The independently downloaded 16,055,342-byte archive matched SHA-256 `199d23edc117261b89ac668aa8342d002f40d04eed9645be1f33ba490c9a0ab3`. All seven universal executables, strict signatures, packaged agent tests and local replica smoke tests passed. The canonical bundle occupies 57,108 KiB with three registered extensions. CleanOS verified removal of the temporary test vaults, builds, compiler data, scripts, downloads and superseded app. Available disk space increased by 1,594,484 KiB between cleanup checks. The private QA evidence occupies 6,996 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.193)


## Preview 194 empty regular Space

An empty regular Space now shows the Build 144 heading, filing instructions, and drop and paste hint. The signed candidate switched from an empty to a populated Space and back. The paired captures record differences in the tray symbol and vertical position. The fixed sample remains 39/47 (83%). [Space screen evidence](docs/qa/visual-comparison.md#empty-regular-space-in-preview-194)

Source commit `26f5f0f` is the release tag target. The independently downloaded 16,079,680-byte archive matched SHA-256 `c36a596fbda543402f4abe25272df9270ab112822ef74c0db935224c7cbddccd`. Strict signatures, seven universal executables, packaged agent checks and local replica checks passed. The canonical app occupies 57,260 KiB. CleanOS verified removal of the synthetic vault, builds, caches, scripts, archives and superseded app. Available disk space increased by 869,936 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.194)


## Preview 195 unattached tag exchange

Explicit tags now cross the local shared folder even when no capture uses them. Tests preserved names that differ only by case, imported into an empty destination, and rejected oversized, mismatched, and noncanonical records. The macOS guarded-folder test exchanged an explicit tag together with an Area, Space and capture. Twenty-four focused Rust tests and strict Clippy passed. Two opt-in scale tests remained disabled. The one-Mac sample remains 39/47 (83%). Physical iCloud delivery remains outside this run.

Source commit `7ebf77d` is the release tag target. The independently downloaded 16,087,680-byte archive matched the staged file, SHA-256 `bee22906e11569f5f91047e63cb190f963e3f4cfa9d0ae9e6b61df0f4f991b45`. All seven universal executables, strict signatures, packaged agent tests, local replicas and direct unattached-tag replay passed. The canonical app occupies 57,276 KiB. CleanOS verified removal of the temporary patches, scripts, builds, compiler data, test vaults, archives and superseded app. Available disk space increased by 1,314,956 KiB between the release cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.195)


## Preview 196 empty Space geometry

The independently drawn tray mark and revised vertical placement bring the empty regular Space heading within two points of Build 144 in matching light windows. The packaged app verified the heading and paste instruction through Accessibility. The fixed sample remains 39/47 (83%). [Measured comparison](docs/qa/visual-comparison.md#empty-regular-space-geometry-in-preview-196)

Source commit `2817762` is the release tag target. The independently downloaded 16,094,052-byte archive matched SHA-256 `51e0ded1d5c440c6a4a2f67cca6f1b801948bc2555393b0cf2f37a11fac8a0a9` and passed seven universal executables, strict signatures, packaged agent checks and local replica checks. The canonical app occupies 57,316 KiB. CleanOS verified removal of the temporary builds, vaults, scripts, caches, downloads and superseded bundle. Available disk space increased by 903,896 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.196)


## Preview 197 MCP write action hints

Create, Submit, Comment, Organize and Update now advertise their action hints while enabled. The eight-by-eight launch and vault permission matrix verified all six write tools. Create and Submit report local effects. Organize reports that a repeated Later request can change the deadline. All 43 focused Rust tests and strict Clippy passed. The fixed sample remains 39/47 (83%). [MCP write QA](docs/qa/mcp-write-contract.md#tool-action-hints-in-preview-197)

Source commit `9891bde` is the release tag target. The independently downloaded 16,094,222-byte archive matched SHA-256 `e39fdc679e814f850dd6cf9597d7ec3ef86f14bca4cf4a15632271c71750cadb`. Strict signatures, seven universal executables, packaged MCP write discovery, packaged agent smoke and local replicas passed. The canonical app occupies 57,316 KiB. CleanOS verified removal of the temporary scripts, test vaults, builds, caches, archives and superseded app. Available disk space increased by 1,325,328 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.197)


### Open checks after Preview 197

The fixed sample has eight unresolved checks. The Build 144 capture tutorial requires a fresh or unfinished setup state. The voice checks require a new bounded candidate recording allowance and a paired permission denial and recovery run. The hosted-provider check requires valid test credentials for the four hosted providers. The import check requires a genuine synthetic Resurf 1.x library. WidgetKit and updater installation still need a Developer ID-signed candidate. These are the current evidence requirements for those checks.

For the meaning-search case, isolate one change at a time in the exact Build 144 bicycle note at threshold 0.75. Compare removing the appended railway passage, separating the joined words, and removing the HTML line break. Keep every other capture and title fixed. Check both bicycle terms and keep the known woodland positive as a control. The current ranker and its known positives stay in the release. [Retrieval evidence](docs/qa/semantic-corpus.md) · [Full acceptance sample](docs/qa/acceptance.md)

Screen comparisons continue outside the fixed sample. The paired Tags picker has visible surface and text-weight differences. Build 144 exited on the populated Smart Space probe. Complete CLI output and MCP success schemas remain open. Spherical e-means remains scheduled after core parity.


## Preview 198 MCP capture write receipts

Create, Organize, and Update return a structured capture receipt with its transaction revision. Existing text response payloads retain their fields, including the absence of a success error flag. The 74 focused Rust checks and strict Clippy passed. Build 144's public CLI confirmed the Create and Update receipt fields, and the live MCP probe verified Trash text and structured receipt equality. The direct successful reference MCP probe for the other writes remains open. The fixed sample stays at 39/47 (83%). [Write receipt evidence](docs/qa/mcp-write-contract.md#capture-write-receipts-in-preview-198)

Source commit `09daa01` is the release tag target. The independently downloaded 16,095,461-byte archive matched SHA-256 `1303052f6d430608522f27f418b2f7c4d1ab35356139cecdaed80f31ebfc7dd7`. Strict signing, seven universal executables, the packaged versioned write chain, packaged agent tests and local replica tests passed. The canonical app occupies 57,316 KiB. CleanOS verified removal of the copied reference vault, synthetic candidate vaults, scripts, builds, caches and archives. Available disk space increased by 1,460,616 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.198)


## Preview 199 Tags picker appearance

The light panel and first chip match three sampled Build 144 colors. Native checks verified focus, tag labels and dismissal in both appearances. Paired dark and full-pixel comparisons remain open. A separate ordered Submit replay matched the tested initial and replay projections in empty vaults and isolated a sequence offset when direct captures already existed. The fixed sample stays at 39/47 (83%). [Tags QA](docs/qa/visual-comparison.md#sidebar-tags-appearance-in-preview-199) · [Submit QA](docs/qa/reference-submit.md#ordered-text-and-link-receipts)

Source commit `1ab52ac` is the release tag target. The independently downloaded 16,100,597-byte archive matched SHA-256 `75b8370f8787d38ded1a8633b78620f6051cb2e43f8d3c077b0524c2069b6710`. Strict signatures, seven universal executables, packaged agent and local replica checks passed. The canonical app occupies 57,340 KiB. CleanOS verified removal of the builds, synthetic vaults, scripts, logs, caches and archive copies. Available disk space increased by 877,740 KiB between cleanup checks. The window crops remain in private QA evidence. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.199)


## Preview 200 shared Submit intake sequence

The Rust vault now shares its Submit sequence with direct capture creation. Build 144 CLI and Scrollable MCP agreed on sequences 2, 3, 4, 2 and 6 across save, reuse, rejection, replay and a second intervening direct capture. Schema 35 migration kept the earlier receipt unchanged. The 65 focused checks and strict Clippy passed. One opt-in Preview 9 migration test was skipped. The fixed acceptance sample stays at 39/47 (83%). [Submit sequence QA](docs/qa/reference-submit.md#shared-intake-sequence-in-preview-200)

Source commit `3639b0f` is the release tag target. The independently downloaded 16,102,074-byte archive matched SHA-256 `46d71292ce898388871b2168f287e7146edab98ad2dbc48ac8b8b36763f91611`. Strict signatures, seven universal executables, paired Submit sequence replay, packaged MCP and local replica checks passed. The canonical app occupies 57,340 KiB. CleanOS verified removal of the copied reference vault, migration vault, builds, scripts, caches and archives. Available disk space increased by 1,389,236 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.200)

## Preview 201 dark Tags and imported Type rules

In paired dark Tags picker crops, the sampled outline and chip matched Build 144. The panel and divider still measured one and three RGB levels apart. Native checks verified search focus, four tag labels and Escape in both appearances. The native Library reopened an imported Build 144 Smart Space with Type and Pinned chips, showing only the two expected starred captures. The 14 importer tests and strict Clippy passed. Both official legacy installer routes still returned HTTP 429. The fixed one-Mac sample stays at 39/47 (83%). [Tags QA](docs/qa/visual-comparison.md#sidebar-tags-dark-appearance-in-preview-201) · [Smart Space QA](docs/qa/smart-spaces.md#starred-type-rule-import-in-preview-201) · [Legacy installer QA](docs/qa/tooling-and-migration.md#legacy-installer-acquisition-follow-up)

Rust Anything 5.1.1 independently matched all four CLI behavior projections. The four complete responses still differ. The installed Craft Anything version matched publisher release 0.6.1. [CLI QA](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

Source commit `ee6ba15` is the release tag target. The independently downloaded 16,108,763-byte archive matched SHA-256 `8c3c478fd7bbac9b0d6183e04ebc9d6bb2cfa09c49515ee032df4a604e58b721`. Strict signatures, seven universal executables, packaged agent checks and local replica checks passed. The canonical app occupies 57,360 KiB and all three extensions register from it. CleanOS verified removal of disposable builds, vaults, tools, logs, scripts, archives and the superseded app. Available disk space increased by 1,433,168 KiB between cleanup checks. Private synthetic QA retains the paired crops and saved rule. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.201)

The current meaning helper returned identical ordered results for the exact truncated corpus and all three single-edit variants. The installed reference Library already held nine active captures, so its index was left alone. The recorded Build 144 `bike` difference remains open. The temporary helper and caches were removed. [Meaning replay](docs/qa/semantic-corpus.md#single-edit-candidate-replay-after-preview-201)

## Preview 202 quoted search excerpts

CLI Find, CLI Search, and MCP Find each matched 21 of 27 exact Build 144 snippet and field pairs, up from 11. Original Markdown bytes survived. All 60 focused tests and strict Clippy passed. Formatting checks for the changed renderer passed. Repository-wide rustfmt still flags pre-existing formatting in other ranges. The fixed one-Mac sample remains 39/47 (83%). The equal-size light and dark Display comparison identified different slider and switch geometry. [Excerpt QA](docs/qa/find-excerpts.md#quote-markers-in-preview-202) · [Display comparison](docs/qa/visual-comparison.md#display-panel-in-preview-202)

Source commit `ddba1c1` is the release tag target. The independently downloaded 16,112,412-byte archive matched SHA-256 `dd68fa0a0f7e6d72054b67b1791085f6d1650742f22f1f608236346bdce0f561`. Strict bundle signatures, seven universal executables, packaged MCP checks, and local replica checks passed. The canonical app occupies 57,360 KiB and registers all three extensions. CleanOS verified removal of the builds, scripts, caches, synthetic vaults, archives and superseded app. Available disk space increased by 1,656,432 KiB between cleanup checks. Private QA retains the paired crops and synthetic result projection. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.202)

## Preview 203 Library Display controls

The Display panel now shows Size and Gap in filled tracks and puts the Show names and Show file type switches at the trailing edge. Foreground light and dark checks exercised pointer adjustment, Accessibility increment and decrement, both switches, and the change to List. Tile artwork and focus rendering still differ from Build 144. The fixed acceptance sample remains 39/47 (83%). [Display QA](docs/qa/visual-comparison.md#display-controls-in-preview-203)

Source commit `bf18fb3` is the release tag target. The independently downloaded 16,129,241-byte archive matched SHA-256 `4f0ceca741b881889daf2c22b5fb9172261000a18cef629843646f2d9f95be5a`. Strict signatures, seven universal executables, packaged agent tests and local replica tests passed. The canonical app occupies 57,428 KiB and registers all three extensions. CleanOS verified removal of the temporary app, builds, caches, scripts, synthetic vaults, archives and superseded bundle. Available disk space increased by 885,724 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.203)

## Preview 204 Display layout tile artwork

The four layout tiles now use inner window surfaces, borders, spacing and card tones measured in Build 144. Both appearances passed all four selections and Accessibility selected-state checks. Use everywhere applied Grid across Starred and Library. A separate reference check found a Gap range of 8–48 points for Grid, Masonry and Justified. Preview 204 uses 4–44 points. Fixed acceptance remains 39/47 (83%). [Display QA](docs/qa/visual-comparison.md#display-layout-tiles-in-preview-204)

Source commit `0864af7` is the release tag target. The independently downloaded 16,142,929-byte archive matched SHA-256 `1a73485a988777ea55083d33b3f24eb3f184c25b811a5ed863592ee5a95bc50e`. Strict signatures, seven universal executables, packaged agent tests and local replica tests passed. The canonical app occupies 57,492 KiB and registers all three extensions. CleanOS verified removal of temporary apps, builds, caches, scripts, vaults, archives and the superseded bundle. Available disk space increased by 917,372 KiB between cleanup checks. Private QA retains the paired crops and reference control observations. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.204)

## Preview 205 Library Gap bounds

The Library Gap range matches Build 144 at 8–48 points. Native Accessibility reported the same bounds in Grid, Masonry, Justified and Appearance, with no slider in List. The normal value stayed at 32 points and a persisted 4-point value displayed at 8. The wall geometry fixture passed. Build 144 Accessibility increments Gap by four points. Scrollable still increments by two points. The fixed sample remains 39/47 (83%). [Gap comparison](docs/qa/visual-comparison.md#display-gap-range-in-preview-205)

Source commit `b4a2868` is the release tag target. The independently downloaded 16,143,072-byte archive matched SHA-256 `6721ceb6d6511715c3878b8e2cf6efdb47df01b47a0962ab155fb4c505546012`. Strict signatures, seven universal executables, packaged agent tests and local replica tests passed. The canonical app occupies 57,500 KiB and registers all three extensions. CleanOS verified removal of temporary apps, builds, caches, scripts, vaults, archives and the superseded bundle. Available disk space increased by 914,180 KiB between cleanup checks. Private QA retains the control measurements. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.205)

## Preview 206 Display pointer and Accessibility input

At the same pointer location, Build 144 and the packaged candidate returned Size 145.12% and Gap 29 points. Accessibility moved Size from 100% to 116% and Gap from 32 to 36 points. The paired Gap checks also covered 29 to 33, clamping 47 to 48 and retaining 8 on decrement. Hardware-key parity and a paired check of the separate Appearance sliders remain open. The fixed sample remains 39/47 (83%). [Display input comparison](docs/qa/visual-comparison.md#display-pointer-and-accessibility-input-in-preview-206)

Source commit `e885b31` is the release tag target. The independently downloaded 16,143,370-byte archive matched SHA-256 `5a5fd7e4a4fc11cae66cbc60e7f55313e20030517a9345a3e88cfd27e00d7bad`. All seven universal executables passed strict signature verification. Packaged agent tests and local replica tests passed. The canonical app occupies 57,500 KiB and registers all three extensions. CleanOS removed the builds, apps, caches, scripts, vaults, archives and superseded bundle. Available disk space increased by 897,052 KiB between cleanup checks. Private QA retains the input measurements. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.206)

## Preview 207 hosted provider connection sheets

Paired native checks opened and canceled all five provider sheets. Scrollable's hosted sheets now match the 400-point Build 144 width and put the focused API-key field, reveal control and disabled empty-key Connect action first. They keep model editing and saved-key removal in a disclosure, which opens automatically when a model is required. Ollama retains its model field. Request fixtures passed for all five providers. Live setup and the remaining visual differences in Settings stay open. The fixed sample remains 39/47 (83%). [Provider sheet comparison](docs/qa/provider-settings.md#api-key-first-sheets-in-preview-207)

Source commit `05431e7` is the release tag target. The independently downloaded 16,186,074-byte archive matched SHA-256 `726db9b1aec0b0b02f63f4031868f3dc9d437c5ed8f9784a94645f17547e46d2`. Universal signatures, packaged agent tests, and local replica tests passed. The canonical app occupies 57,752 KiB and registers all three extensions. CleanOS removed the temporary builds, scripts, fixture executables, vaults, archives and superseded bundle. Available disk space increased by 944,556 KiB between cleanup checks. Private QA retains the comparison images. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.207)

## Preview 208 Settings navigation and Providers

Settings now uses a 660-point content width, a 200-point sidebar, and a five-row Providers card. In light and dark, native checks reached all twelve included panes, verified sidebar search and selected states, opened all five connection sheets, and confirmed that the active-model controls remain accessible. Build 144's outer window measured 660 × 660 points. Scrollable's outer window measured 660 × 692 with its macOS title bar. The fixed sample remains 39/47 (83%). [Settings comparison](docs/qa/provider-settings.md#settings-sidebar-and-providers-list-in-preview-208)

Source commit `ebc4baa` is the release tag target. The independently downloaded 16,235,537-byte archive matched SHA-256 `e9172467b1a46065eaf63af8827653db29eab4bcc379eaaf54497e86c25d716c`. All seven universal executables, packaged agent tests, and local replica tests passed. The canonical app occupies 58,092 KiB and registers all three extensions. CleanOS removed temporary builds, scripts, vaults, archives and the superseded bundle. Available disk space increased by 905,520 KiB between cleanup checks. Private QA retains comparison images. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.208)

## Preview 209 Settings window and Appearance tiles

The packaged app's 660 × 660-point Settings window matches Build 144's outer dimensions. Native checks passed Command–comma, the Connect AI Agents entry, Command–W and reopen, light and dark theme selection, all four default layouts, and Escape dismissal of the OpenAI connection sheet. Dock icon and Space icons choices, Appearance card spacing, and the remaining noncommercial screen comparisons stay open. The one-Mac sample remains 39/47 (83%). App and native workflows pass 24/27 (89%), MCP passes its 4/4 sample, and all 31 reference CLI commands have a corresponding entry. A fresh Rust Anything replay on Preview 208 matched all four projected reads and zero full JSON envelopes. [Settings QA](docs/qa/provider-settings.md#settings-window-and-appearance-in-preview-209) · [CLI evidence](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

Build 144 listed a synthetic imported WAV under Audio and excluded it from Voice Note. Scrollable currently stores microphone recordings as Audio. The live capture and denial checks remain open. The first-launch reference tutorial still needs a paired shortcut interaction. [Voice QA](docs/qa/voice-capture.md#audio-and-voice-note-classification) · [Onboarding QA](docs/onboarding.md#build-144-tutorial-evidence-limit)

Source commit `0468ca9` is the release tag target. The independently downloaded 16,261,083-byte archive matched SHA-256 `2ae02b409d6ad03823f40db91bb0920a0551ff8ca1f1452d10356d8725b2ff1e`. Strict verification covered all seven universal executables. Packaged MCP and local replica tests passed. The canonical app occupies 58,212 KiB and registers Share, Resurface Widget, and Safari extensions. CleanOS verified removal of the disposable builds, archives, tool copies, vaults, scripts and superseded app. Available disk space increased by 973,220 KiB between cleanup measurements. Private QA retains the comparison crops. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.209)

## Preview 210 Dock and Space icons

The native Appearance pane has Blue, Orange, and Black Dock icons drawn from the Scrollable logo. Folders and Symbols apply to ordinary Spaces. The Build 144 sidebar showed colored folders in Folders mode and neutral glyphs in Symbols mode. Scrollable's native check exercised both modes and all three Dock choices, verified Black and Symbols after relaunch, and confirmed that switching display modes preserved the synthetic Space's saved star. The fixed sample remains 39/47 (83%). The remaining Appearance differences include background surfaces, card spacing, layout glyphs, sliders, and list density. [Appearance QA](docs/qa/provider-settings.md#dock-and-space-icons-in-preview-210)

Source commit `2654632` is the release tag target. The independently downloaded 16,311,617-byte archive matched SHA-256 `1b36c2e2bb8bc152c45b7638bc0d1eb41d02353f50ade5d1bfb6e160d0dcecae`. All seven universal executables passed signature and architecture verification. Packaged agent and local replica tests passed. The canonical app occupies 58,548 KiB and registers all three extensions. CleanOS verified removal of temporary apps, builds, archives, scripts, vaults, and the superseded bundle. Available disk space increased by 897,516 KiB between cleanup measurements. Private QA retains the selected crops. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.210)

## Preview 211 Appearance layout and card controls

Appearance now uses selection tiles for list density, link cover and title, video hover, and capture opening. It shows the number of per-view layout overrides. The Card size and Spacing sliders share the Library Display implementation and use the 144-point track measured in Build 144. In both apps, Accessibility changed Card size from 100% to 116% and Spacing from 32 to 36 points, then restored both. The packaged native check also exercised the choice tiles and Use everywhere. Reader control visibility and the remaining visual differences stay open. The fixed one-Mac sample remains 39/47 (83%). [Appearance QA](docs/qa/provider-settings.md#appearance-layout-and-card-controls-in-preview-211)

Source commit `204e8f9` is the release tag target. The independently downloaded 16,338,295-byte archive matched SHA-256 `120a3e2e91b4748dd5b2ac6321d2bd63cd3452571ecac4e5b6a4bf9e1698f1fd`. Strict verification passed across seven universal executables, along with packaged MCP and local replica tests. The canonical app occupies 58,772 KiB and registers all three extensions. CleanOS verified removal of disposable builds, scripts, vaults, archives, and the superseded app. Available disk space increased by 899,960 KiB between cleanup measurements. Private QA retains the paired control crop. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.211)

### Voice Note classification after Preview 211

New native recordings use the Voice Note type. The existing audio player and waveform preview accept it, and ordinary file imports still use Audio. A synthetic run found one capture under each CLI type filter and retained the exact managed audio bytes and transcript. Thirty CLI and thirty MCP integration tests passed. The native fixture passed simulated permission, save retry, transcription, and playback-file reopen checks. The paired live microphone checks and the reference Transcript and Notes presentation remain open. The public Preview 211 binary predates this change. [Voice evidence](docs/qa/voice-capture.md#audio-and-voice-note-classification)

## Preview 212 Voice Note reader

The public preview includes new Voice Note classification and separate Transcript and Notes tabs. The packaged native check selected Transcript, Notes, and Transcript again. Accessibility reported the expected active tab and the two distinct synthetic texts. Build 144 microphone permission and recording states remain open, along with a paired reader layout and generated notes. The fixed one-Mac sample remains 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#voice-note-reader-in-preview-212)

Source commit `c52554b` is the release tag target. The independently downloaded 16,354,395-byte archive matched SHA-256 `a206931594eca1ee0d03b7eb626aa76eccee57c50c8e08a382fc134ff2267e5c`. Strict verification passed on seven universal executables. Packaged MCP and local replica tests passed. The canonical app occupies 58,860 KiB and registers all three extensions. CleanOS verified removal of the build, fixture vaults, tools, archives, and superseded app. Available disk space increased by 904,584 KiB between cleanup measurements. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.212)

## Preview 213 link reader controls and Settings coverage

Paired foreground captures cover the twelve Settings panes in scope. The review identified grouped Backup and editable Shortcuts as priorities and documented the other visual and behavior gaps. Scrollable's native long-article test passed hiding on downward scroll, revealing on upward scroll and at the bottom, and keeping both actions visible with the new preference enabled. Pointer-edge reveal was inconsistent under synthetic events and the paired live reference interaction stays open. The fixed sample remains 39/47 (83%). [Settings and reader QA](docs/qa/provider-settings.md#build-144-and-preview-212-settings-pane-sweep)

Source commit `d4ad0a4` is the release tag target. The independently downloaded 16,372,099-byte archive matched SHA-256 `edeae29c81fa925fc1eab9e26cd5415904657e9fd7e95896b7f17c5afb57b426`. Strict verification covered seven universal executables. Packaged MCP and local replicas passed. The canonical app occupies 58,936 KiB and registers all three extensions. CleanOS verified removal of the disposable media, vaults, builds, tool copies, scripts, archives, and superseded bundle. Available disk space increased by 982,328 KiB during cleanup. Private QA retains the paired Settings crops and Scrollable reader evidence. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.213)

## Preview 214 Backup Settings

The Backup pane groups the manual action, latest backup time, and automatic backup switch. The native test canceled one save, wrote a separate SQLite vault on the second attempt, passed `PRAGMA quick_check`, and saw the timestamp update. A focused fixture checked destination validation and schedule eligibility. The manual picker rejects an active library change before the backup starts. The enabled-state reference comparison stays open. The fixed sample remains 39/47 (83%). [Backup QA](docs/qa/provider-settings.md#backup-settings-in-preview-214)

Source commit `4c43879` is the release tag target. The independently downloaded 16,394,625-byte archive matched SHA-256 `5c36d1e2b94935564431362bad834acef14809035189f040fd347d47f5b7f13c`. Strict verification covered seven universal executables. Packaged MCP and local replica tests passed. The canonical app occupies 59,052 KiB and registers all three extensions. CleanOS verified removal of the disposable builds, vaults, backup files, scripts, archives, and superseded bundle. The task-specific preferences were removed. Available disk space increased by 1,039,748 KiB during cleanup. Private QA retains the Settings comparison. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.214)

## Preview 215 Shortcuts Settings

The 23 settings rows now use the same four groups as Build 144. Both apps accepted a new Library chord, rejected the Inbox chord, supported Escape and cleared the assignment. Scrollable verified persistence after relaunch, restored foreground defaults, recognized the existing global chord during recording, and opened a Quick Note draft while Finder was frontmost. The focused fixture passed. Remaining differences include the recorder focus outline, colors and sidebar spacing. Copy Hint's live rebind and the other optional global routes remain open. The fixed sample is 39/47 (83%). [Shortcut QA](docs/qa/provider-settings.md#shortcuts-settings-in-preview-215)

With a fresh synthetic note, Rust Anything 5.1.1 matched all four projected Build 144 CLI cases and none of the complete responses. The reference self-replay matched three complete responses and all four projections. The installed Craft Anything CLI and latest publisher release both report 0.6.1. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Tool availability](docs/qa/tooling-and-migration.md#tooling-availability)

Source commits `8040c05` and `ca06281` contain the shortcut editor and the Settings event routing fix. The tag targets `ca06281`. The independently downloaded 16,538,642-byte ZIP and production updater download matched SHA-256 `11b21ab80a22d1c8c0dc133b4578e6efff3d33e734a120f51f4ef9576caefa93`. All seven universal executables passed strict verification. Packaged MCP and local replicas passed. The sole canonical app occupies 59,564 KiB and registers all three extensions. CleanOS removed and verified the 2,146,426,880 allocated bytes of task scratch, including builds, scripts, tools, vaults and the previous app. Free space increased by 2,030,336 KiB between the final two measurements. The task-created shortcut override and dedicated test preferences were removed. Private QA retains the two synthetic screen captures. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.215)


## Preview 216 General Settings

The native comparison verified Dock, Menu bar, and Background visibility with Settings open. Both apps switched to the menu bar alone when the last window closed in Menu bar mode. Scrollable hid and restored a live menu bar Inbox count using the General switch. The General to MCP fixture passed and the packaged server advertised eight read-only tools. The fixed sample remains 39/47 (83%). The live Dock badge, background reopening, sound and automatic update controls, and exact pane styling still need comparison. [General QA](docs/qa/provider-settings.md#general-settings-in-preview-216)

The release tags `8fed1a4`. Both the independently downloaded 16,613,603-byte ZIP and the production updater download matched SHA-256 `06ee0b6e1c300575eb3e718ce37d134941e459cfce43da2c3fccc504eb5020d7`. All seven universal executables passed strict verification. Packaged MCP and local replica tests passed. The canonical app occupies 60,124 KiB and all three extensions register from it. CleanOS removed and verified 1,384,574,976 allocated bytes of scratch and the superseded bundle. The disposable General preferences were removed. Available disk space increased by 1,296,340 KiB across the cleanup measurement. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.216)


## Preview 217 Quick Search

Both apps opened a separate Quick Search overlay with no Dock or menu bar icon in Background mode. The candidate matched Build 144's 1120 × 840-point window and 760 × 540-point search surface. The release's Apple silicon code passed the recent-capture, keyboard focus, match, Return, no-results and Escape checks on a disposable library. Scrollable routes the configurable global shortcut, capture picker, menu bar and search URL into that panel. The fixed sample remains 39/47 (83%). Card rendering, exact ranking, Space-name queries and clipboard payloads still need paired QA. Live Dock badge, Sounds and auto-install remain open. This Mac has zero valid code-signing identities. [Quick Search QA](docs/qa/capture-comparison.md#quick-search-in-preview-217)

The release tag targets `78a674c`. The 16,732,792-byte ZIP matched both the independent GitHub download and production updater download. SHA-256 `65280fbae7abfdb448d0b78c3aca4b2834e90388194469fe9b368212ffd5b4b0`. All seven universal executables passed strict verification. Packaged MCP and local replicas passed, and the canonical app registers all three extensions. It occupies 60,696 KiB. CleanOS verified removal of 1,422,213,120 allocated bytes of scratch. Free space increased by 1,323,696 KiB during the cleanup measurement. The isolated preferences and temporary app saved state were removed. Private QA retains the paired synthetic screens. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.217)


## Preview 218 Quick Search collections

Build 144 displayed ordinary and Smart Space matches above captures and opened each as a scoped view inside Quick Search. In the same spot, Scrollable now lists both collection types, searches capture Space names, and applies saved filters when opening a Smart Space. Native tests opened both collection types and excluded an unrelated capture. Seventy-three targeted Rust tests passed, including the CLI and MCP suites. The fixed acceptance sample remains 39/47 (83%). The comparison left exact ranking, reference Tab completion, clipboard formats, and meaning and Like This collection results open. [Collection QA](docs/qa/capture-comparison.md#quick-search-collections-in-preview-218)

The tag targets `ba2aa60`. The 16,797,318-byte ZIP matched the independent download and the production updater download. SHA-256 `610d4111e6a28ff9a2040e403bfb1984e344327b97ebc7ae68e1f1430b163c6e`. All seven universal executables passed strict verification. Packaged MCP and local replicas passed. The canonical app occupies 61,000 KiB and registers all three extensions. CleanOS verified removal of 2,190,811,136 allocated bytes of scratch, including builds, scripts, test vaults and the previous app. Free space increased by 1,845,960 KiB during the measured cleanup. The test preferences and temporary saved state were removed. Private QA retains both synthetic comparison screens. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.218)

## Preview 219 Quick Search keyboard and filters

Both apps applied a suggested Space with Tab and kept the search field focused. Both accepted a second Space, committed an unmatched text query with Return, removed a chip without clearing the current query, and dismissed with Escape. The Scrollable fixture returned only the capture common to both selected Spaces. Seventy-three targeted Rust tests and strict Clippy passed. The fixed one-Mac sample remains 39/47 (83%). The paired screens exposed different chip placement, Tab cue placement, and card rendering. Live input method behavior and clipboard format comparisons remain open. [Quick Search QA](docs/qa/capture-comparison.md#quick-search-keyboard-and-chips-in-preview-219)

The tag targets `a908b00`. The 16,839,273-byte archive matched the independent GitHub and production updater downloads. SHA-256 `a566c3318003f4d8dbc83de613f64c2c3f8e7cad62ff2b244ebc8e2f6944cd27`. The extracted bundle passed strict verification for seven universal executables. Packaged MCP and local replicas passed. The canonical app occupies 61,248 KiB and registers all three extensions. CleanOS verified removal of the build, synthetic vaults, archived packages, temporary preferences and previous app. The cleanup plan estimated 1,943,478,272 allocated bytes. Free space increased by 1,750,332 KiB during the measured interval. Private QA retains the paired synthetic screens. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.219)

## Preview 220 Quick Search header

Paired screens established one row for chips and search, with a completion cue beside the typed term and collection suggestions above the divider. The native regression covered applying and removing chips, keeping focus, Tab without a visible suggestion, scrolling to a long new chip, Return and Escape. Panel material, result cards, clipboard payloads and live input method behavior remain open. The fixed one-Mac acceptance sample remains 39/47 (83%). [Quick Search evidence](docs/qa/capture-comparison.md#quick-search-header-in-preview-220)

Rust Anything 5.1.1 replayed four public CLI reads on fresh synthetic vaults. Scrollable matched four projected responses and zero full envelopes. Build 144 matched all four projections and three full envelopes in its self-replay. The remaining meaning-search comparison now has a proposed paired experiment that varies formatting artifacts and mixes subjects independently. No cutoff was changed. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Meaning search QA](docs/qa/semantic-corpus.md#separating-formatting-from-a-second-subject)

The tag targets `a27525b`. The 16,869,432-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `90f67d7db6ff26260fe59b9184871ff979440511c8e5f5624b01ea084a6928bc`. The extracted package passed strict verification for seven universal executables. Packaged MCP and local replica tests passed. The canonical app occupies 61,340 KiB and registers all three extensions. CleanOS verified removal of the scratch tree, including temporary builds, tool downloads, test vaults, archive copies and the superseded app. The plan estimated 1,615,142,912 allocated bytes. Free space increased by 1,508,276 KiB during the measured interval. Test preferences and saved state were removed. Private QA retains the synthetic comparison screens. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.220)

In follow-up checks, the released candidate copied an exact synthetic note body and a managed PNG file URL whose bytes matched the source. The reference clipboard payload remains open. Both apps applied a saved Like This Smart Space with a missing anchor and displayed no results. The candidate also returned an exact image twin from a populated Like This Smart Space and a bicycle note from a saved `bike` meaning filter. Populated reference rankings remain open. [Clipboard and saved-filter evidence](docs/qa/capture-comparison.md#quick-search-clipboard-probe)

## Preview 221 Quick Search panel appearance

Paired light and dark captures measured the same 760 × 540-point Quick Search surface within the 1120 × 840-point window. At two sampled points in the unmatched-query state, the panel tone matched Build 144 in dark appearance and was within one RGB channel level in light. The lower control uses the Scrollable mark. Result cards, material over other backgrounds, and populated retrieval need additional comparison. The fixed one-Mac sample remains 39/47 (83%). [Appearance measurements](docs/qa/capture-comparison.md#quick-search-panel-appearance-in-preview-221)

The tag targets `d953dc6`. The 16,874,458-byte archive matched GitHub and production updater downloads. SHA-256 `e4d322ab7204b931fbb53a683b1fb7ef6363e1b4e4f00ae9afb2a069b7cbfe61`. All seven universal executables passed strict verification. Packaged MCP and local replica checks passed. The canonical app occupies 61,372 KiB and registers all three extensions. CleanOS verified removal of temporary builds, test vaults, packages, preferences, saved state and the superseded app. The scratch plan estimated 1,007,202,304 allocated bytes. Free space increased by 898,884 KiB during the measured interval. Private QA retains the four appearance captures. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.221)

## Preview 222 Quick Search cards

Build 144 kept image art and the title visible on keyboard selection. Scrollable now matches that interaction and uses compact note cards, saved link covers, video posters, and PDF thumbnails. Candidate checks covered light and dark selection and opening, the matching Library capture after a pointer event, and cached artwork from a synthetic backup. Copy remains available in the card menu. The final Copy payload and reference link and media layouts still need paired evidence. The fixed one-Mac sample remains 39/47 (83%). [Card comparison](docs/qa/capture-comparison.md#quick-search-cards-in-preview-222)

The release tags `ba7d96e`. The 16,886,602-byte archive matched independent GitHub and production updater downloads. SHA-256 `d770872a1b92a7da330e38acd1d2402be04ca9271795482a00e0ea7a910b34c3`. The extracted bundle passed strict checks for seven universal executables, packaged MCP and local replicas. The canonical app occupies 61,444 KiB and registers all three extensions. CleanOS verified removal of the build, archives, fixture vaults, cached previews, scripts, and superseded package. The scratch plan estimated 1,032,224,768 allocated bytes. Free space increased by 920,468 KiB during the cleanup interval. Private QA retains the card captures. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.222)

## Preview 223 Quick Search saved ranking

The Rust vault applies the first active chip's ordered filter before the 24-result limit. Text and later chips narrow those results. A saved explicit sort takes precedence over similarity or meaning ranks in the same chip. The native Like This fixture returned the exact twin first, placed a newer contrast image second, and narrowed to that image without admitting the anchor. The 88 focused Rust tests and strict Clippy passed. This establishes Scrollable's ordering behavior. Populated Build 144 comparisons stay open, and the fixed one-Mac sample remains 39/47 (83%). [Ranking QA](docs/qa/capture-comparison.md#saved-result-ordering-in-preview-223)

The release tags `39863fa`. The 16,889,735-byte archive matched independent GitHub and production updater downloads. SHA-256 `99df6c4e2c10690850081bdf1004685a60cfc1f456b06ee62717c4918c30c790`. All seven universal executables passed strict checks. Packaged MCP and local replicas passed. The canonical app occupies 61,460 KiB and registers all three extensions. CleanOS verified removal of the test tools, caches, vaults, intermediate builds, package copies, and superseded app. The scratch plan estimated 1,736,228,864 allocated bytes. Free space increased by 1,534,136 KiB during the cleanup interval. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.223)

## Preview 224 Quick Search suggestion rows

Build 144 wrapped a broad query's fifth collection suggestion to a second row. Scrollable now wraps suggestions with the measured 40-point row step, using the existing tag chip layout. The native fixture verified three rows, selected the last suggestion, and confirmed that its saved capture remained visible. Build 144 also yielded one repeatable four-image order for `QA Date`. The identical-input ranking comparison remains open. The fixed sample remains 39/47 (83%). [Suggestion and ranking evidence](docs/qa/capture-comparison.md#wrapped-collection-suggestions-in-preview-224)

The release tags `7bb328e`. The 16,887,390-byte archive matched GitHub and production updater downloads. SHA-256 `e37000dbaa8482b5115df1ae9d4f90b3f0672979fab760ceb76d5f552e618d0e`. All seven universal executables passed strict checks. Packaged MCP and local replica checks passed. The canonical app occupies 61,432 KiB and registers all three extensions. CleanOS verified removal of the temporary build, QA preferences and saved state, fixtures, archive copies, and superseded app. The scratch plan estimated 1,004,302,336 allocated bytes. Free space increased by 907,380 KiB during cleanup. Private QA retains the two comparison captures. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.224)

## Space names in CLI and MCP Find

Preview 224 omitted Space-name-only captures from CLI and MCP word searches. The shared Rust Find path now searches current Space names. It ranks tag and Space matches after the title group for single unquoted terms and keeps Space-name hits classified as words when meaning search also finds them. Across two opposite save orders, the local build matched Build 144 on ordered titles, match mode, and match field for 14 CLI and 14 MCP cases. All 61 focused Rust tests passed. Native Quick Search ranking and exact title tie-breaking remain open. The released one-Mac checkpoint remains 39/47 (83%). [Ranking QA](docs/qa/search-ranking.md#space-names-in-cli-and-mcp-find)

Four migration-fixture failures reproduced on the unchanged Preview 224 baseline. Each fixture lowers the schema version while retaining the newer `vault_intake_sequence` table, which migration 36 then tries to recreate.

## Preview 225 release

Preview 225 includes the Space-name Find change from `eb9e5d8` and tags `5e2fb3a`. The updated migration tests restore the correct historical schemas before opening their fixtures. All 275 default Rust tests passed, with three ignored. Strict Clippy passed.

The 16,890,610-byte archive matched the independent GitHub and production updater downloads. SHA-256 `33e9f105db99380d21998803a61987e177d80b9337475b0f044a8f841f911e57`. The bundle passed signature and architecture checks for seven universal executables. Packaged MCP and local replica checks passed. The downloaded helper found a synthetic capture through its Space name. The release is ad-hoc signed. The one-Mac sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.225)

The canonical `dist/Scrollable.app` occupies 61,432 KiB and has all three extensions registered. CleanOS verified removal of the temporary worktree, compiler outputs, test vaults, archive copies, and superseded Preview 224 bundle. The cleanup plan measured an estimated 2,782,158,848 allocated bytes.

### Native Quick Search ranking follow-up

Build 144 and Preview 225 returned the same four synthetic images for `QA Date`, in different orders. The narrower two-image query also differed in order. Both apps agreed on the one-image and no-match queries. The documented four-image result repeated after other queries. Build 144's populated Library quit on a duplicate capture ID, but the standalone overlay worked. The duplicate records leave the ranking rule unresolved. The one-Mac sample remains 39/47 (83%). [Native ranking comparison](docs/qa/capture-comparison.md#native-quick-search-image-ranking-in-preview-225)

### Quick Search keyboard focus

The native comparison verified that the ranked accessibility cards follow their screen positions. It also exposed a separate URL focus failure in Preview 225 when a Library window was open. The local Swift build focused the overlay on both empty and prefilled URLs and passed typing, Down, Right, second-row navigation, and Escape. The fixed one-Mac acceptance sample remains 39/47 (83%). [Focus QA](docs/qa/capture-comparison.md#keyboard-focus-when-opening-by-url)

## Preview 226 release

Preview 226 includes the focus fix from `faaeef2` and tags `f471cfd`. The downloaded app focused the overlay from an empty URL and a prefilled URL with Library open. A four-note fixture verified typing, reopening, arrow navigation, Escape, and Return without a click. Packaged MCP and local replica checks passed. The one-Mac sample remains 39/47 (83%). The native ranking comparison and live input method verification remain open. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.226)

The 16,892,729-byte archive matched the independent GitHub and production updater downloads. SHA-256 `8bcdf4d53e0addbdc547ac85a88ecdec60a04cd036986e0cebe9167a40ae380f`. All seven universal executables passed strict signature and architecture checks. The canonical ad-hoc signed app occupies 61,452 KiB and has all three extensions registered. CleanOS verified removal of the build, worktree, temporary vaults, downloads, and superseded local package. The cleanup plan measured an estimated 964,820,992 allocated bytes.

### Quick Search result order

Build 144's observed multi-hit text results agreed with descending modification time in 16 distinct queries on seven existing synthetic captures. Its empty overlay agreed with descending creation time. The Rust Quick Search path now uses modification time within each existing literal relevance group before applying its limit. The local native build matched the reference order for the four imported images in 16 of 16 observations. All 62 focused Rust tests passed. Title-versus-body priority and exact ties still need controlled comparisons. The one-Mac sample remains 39/47 (83%). [Ranking QA](docs/qa/capture-comparison.md#modification-time-ordering-for-text-queries)

## Preview 227 release

Preview 227 includes the Quick Search ordering fix from `bb80cb0` and tags `7cd274c`. Preview 226 reproduced the order mismatch for `qa date`. The downloaded Preview 227 matched all 16 recorded Build 144 observations in a disposable vault containing the same four images. All 62 focused Rust tests, packaged MCP tests, and local replica checks passed. The one-Mac sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.227)

The 16,892,980-byte archive matched the independent GitHub and production updater downloads. SHA-256 `4a4cf4b4d5f182bb745b8b4421c804bf76d0b08ef1da794fd8b1fdcbfdd14074`. The bundle passed signature and architecture checks for seven universal executables. The ad-hoc signed canonical app occupies 61,452 KiB and has all three extensions registered. CleanOS verified removal of the temporary worktree, compiler outputs, test vaults, downloaded archives, and superseded app. The cleanup plan measured an estimated 1,578,815,488 allocated bytes.

## Preview 228 Quick Search filters

Commit `446849e` adds Quick Search suggestions and chips for capture types, colors, tags, source sites, dates, Pinned, Recent and Random. The installed Build 144 confirmed Tab and pointer application, intersection, short hex normalization, and replacing the active sort. The universal candidate passed the native comparison on three synthetic images and one pinned tagged note. Build 144 also exposed Screenshot, Reading and Recipe suggestions. Their populated behavior and exact styling remain open. [Quick Search QA](docs/qa/capture-comparison.md#quick-search-filters)

All 277 Rust tests passed, with three ignored. Strict Clippy, packaged MCP and local replica checks passed. Rust Anything 5.1.1 matched 4/4 expanded CLI projections and 0/4 complete candidate envelopes on the synthetic Build 144 read replay. The fixed one-Mac sample remains 39/47 (83%). [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.228)

The 16,932,774-byte archive matched the independent GitHub download and the production updater download. SHA-256 `979bcc2fdc8552ca21b3764385233802854a88bc2752e54c5a9a653706464b4f`. The downloaded app passed strict signature and architecture checks for seven universal executables, the foreground filter checks, packaged MCP, and local replicas. The ad-hoc signed canonical build occupies 61,624 KiB at `dist/Scrollable.app` with all three extensions registered. CleanOS removed the checkpoint scratch, compilation outputs, temporary vaults, downloaded tools and release copies, and the superseded Preview 227 app. Its cleanup preview measured 3,047,956,480 allocated bytes.

### Retrieval follow-up after Preview 228

The isolated current meaning helper reproduced all 17 candidate results after validating the stored corpus hashes. Counts matched Build 144 on 11/11 complete-note queries and 5/6 recovered-note queries. The recovered Careful repair note is the extra match for bike. The controlled style fixtures also reproduced the held-out alternating-palette result: Composition 6/6 same-layout first and Vision 2/6. The one-Mac sample remains 39/47 (83%). [Text retrieval QA](docs/qa/semantic-corpus.md#preview-228-corpus-replay) · [Image retrieval QA](docs/qa/similar-inspector.md#preview-228-layout-relevance-replay)

## Preview 229 Screenshot and Reading facets

Commit `164f2df` adds both confirmed Build 144 Quick Search filters. The reference included imported PNGs, a saved region capture and a URL-backed JPG under Screenshot. Reading included links with a saved offline article and excluded a plain bookmark and PDF. The native candidate passed both filters, their exclusion controls, click, Tab and chip removal. The suggestion row aligned in the paired renders. Symbol, label and Tab cue styling still differ. Recipe remained empty for structured Recipe markup, its plain control and a tagged control. Recipe, Place and Person remain open. [Comparison](docs/qa/capture-comparison.md#screenshot-and-reading-facets)

All 54 targeted Rust tests, strict Clippy, and packaged MCP and local replica checks passed. These checks fall outside the fixed sample, which remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.229)

The full Rust suite passed 278 tests with three ignored. The downloaded 16,931,155-byte archive matched the uploaded ZIP and the production updater download. SHA-256 `3263779f1d1d6338899d76b4a3c31f2fcef3147993f3cfa55caadc04779c5f92`. All seven universal executables passed strict verification. The archive passed the same native filter checks, packaged MCP and local replica smoke tests. The canonical ad-hoc signed build occupies 61,640 KiB at `dist/Scrollable.app` with all three extensions registered. CleanOS verified removal of this checkpoint's builds, comparison captures, scratch scripts, vault copies, releases and superseded app. The cleanup preview measured 2,784,571,392 allocated bytes. Three new synthetic records remain in the reference's recoverable Trash.

## Preview 230 Quick Search header

Commit `a7a44d8` aligns suggestion and applied-chip spacing, sizes the Tab cue to its text, and enlarges Close to the observed 32 × 32-point target. Build 144 and the universal candidate matched Screenshot and Reading suggestion bounds and the field start after applying Screenshot. Side-by-side renders still show differences in the field width, source icons, and small offsets. The foreground checks passed click, Tab, retained typed text, chip removal and a long combined query. Packaged MCP and local replica checks passed. The fixed one-Mac sample remains 39/47 (83%). [Paired QA](docs/qa/capture-comparison.md#quick-search-header-in-preview-230)

A separate Build 144 probe found that Note plus Image can return both types, whereas Reading plus Image intersected. Reading plus Screenshot returned both matching groups. The Rust query currently intersects these combinations. Further grouped-filter and chip-order probes remain open. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.230)

The 16,934,914-byte archive matched the independent GitHub download and the production updater download. SHA-256 `6e1eae25e778bab721cbe07733df422c9a5ba5319de50307ce42a8c719aebcfc`. The downloaded app passed foreground geometry rechecks, packaged MCP and local replicas. Seven universal binaries passed strict verification. The canonical ad-hoc signed app occupies 61,688 KiB with all three extensions registered. The private paired header render occupies 208 KiB. CleanOS verified removal of this checkpoint's scratch, build outputs, test vaults, archive copies and superseded app. The cleanup preview measured 1,122,754,560 allocated bytes.

## Preview 231 Quick Search filter groups

Commit `e8c197e` implements the observed Quick Search type and facet groups in Rust before ranking and pagination. Image, Note, and other tested types are alternatives. Screenshot, Reading and source facets form a second group. The groups intersect each other and the other filters. An applied suggestion no longer appears a second time. Preview 230 reproduced two empty-result errors. The universal candidate matched all 17 paired result projections and the duplicate-suggestion state. Exact chip order and complete category and source classification remain open. [Paired QA](docs/qa/capture-comparison.md#quick-search-groups-in-preview-231)

All 279 Rust tests passed, with three ignored. Strict Clippy, packaged MCP and local replica checks passed. Rust Anything 5.1.1 matched 4/4 expanded CLI projections on the synthetic read corpus and 0/4 full candidate envelopes. Build 144's raw self-replay matched 3/4. The fixed one-Mac sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.231)

The 16,944,062-byte archive matched GitHub and the production updater download. SHA-256 `73de4c38f43b0d6e2be16e15d7f0c7360ea25ce943b01e9e6dddef5405231256`. The downloaded app matched all 17 foreground projections and passed packaged MCP, local replica and seven-executable verification. The ad-hoc signed local bundle occupies 61,724 KiB with all three extensions registered. CleanOS verified removal of the compiler outputs, scripts, app copies, archives, replay tool and temporary vaults. The cleanup preview measured 2,847,072,256 allocated bytes. Chip display order remains a separate mismatch. Build 144 displayed Image before Note in both selection orders and Reading before Screenshot in both.

## Preview 232 applied Quick Search chips

Commit `ba84356` matches the measured chip display order, wraps applied chips with the search field, and replaces the active date on selection. Swift preserves the original request order, so Rust ranking precedence remains intact. The universal candidate matched 20/20 applied chip sequences and their search-field row. Foreground tests passed Tab, mixed-type results, a long chip label, removal with typed text preserved, focus and Escape. All 18 Rust store tests and packaged MCP and local replica smoke tests passed. The fixed sample remains 39/47 (83%). [Paired QA](docs/qa/capture-comparison.md#applied-chip-order-in-preview-232) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.232)

The 16,956,397-byte archive matched the GitHub download and the production updater download. SHA-256 `3b1552e5d405722978b81cfaa956bdba4127aba716342f9e326757447b56b8d3`. The downloaded app repeated all 20 matched chip sequences and field rows, plus the native keyboard and grouped-result checks. The field's horizontal position differed by at most six points. AppKit reports the field's accessibility frame 8.5 points lower because the frame differs in height. All seven universal executables passed strict verification. The ad-hoc signed canonical build occupies 61,696 KiB with all three extensions registered. CleanOS verified removal of the task's builds, scratch scripts, app and archive copies, and test vaults. Its cleanup preview measured 1,727,758,336 allocated bytes.

## Preview 233 Quick Search result actions

Commit `6ddf080` adds the measured hover-only Open and Copy controls and the brief Copied state. Pointer clicks in Build 144 and the downloaded preview placed matching PNG and Markdown bytes on the pasteboard through file URLs. The candidate matched the 100 × 28-point control sizes and six-point gap. The PNG controls sit about one point lower and the Open button blue differs. The reference Accessibility press hit a duplicate capture ID in the existing QA vault. Other result types and exact visual styling remain open. The one-Mac sample remains 39/47 (83%). [Paired QA](docs/qa/capture-comparison.md#quick-search-result-actions-in-preview-233) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.233)

The 16,978,155-byte archive matched the independent GitHub and production updater downloads. SHA-256 `b847ae90524f5725323d4d35a47cd3ec88d2615cf997c182647f4126c214e46e`. The downloaded build passed native hover, copy feedback, focus, Open and Escape checks. Packaged MCP and local replica smoke tests passed. The seven universal executables passed strict signature verification. The retained ad-hoc signed app occupies 61,808 KiB in `dist/Scrollable.app` with three extensions registered. CleanOS removed the task's builds, test vaults, scripts and archive copies. Its preview measured 1,295,908,864 allocated bytes. The separately verified synthetic Markdown export was removed from the macOS temporary directory and the clipboard was empty.

## Preview 234 Quick Search quote copy

Commit `5a5bfdb` routes Quote through the same file copy path as Note. Build 144 and the downloaded preview copied exactly the same 46 Markdown bytes through a `public.file-url` to `note.md`. Preview 233 copied the quote body as plain text. This comparison falls outside the fixed one-Mac sample, which remains 39/47 (83%). [Paired QA](docs/qa/capture-comparison.md#quick-search-quote-copy-in-preview-234) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.234)

The downloaded build passed packaged MCP, local replica and strict signature checks for seven universal executables. The 16,977,534-byte archive matched the independent GitHub and production updater downloads. SHA-256 `4fa00c67367f40e5cf97178bdf74b0e920359c242ee938bd4b4915f295986962`. The canonical ad-hoc signed app occupies 61,808 KiB in `dist/Scrollable.app` with all three extensions registered. CleanOS removed the test builds, fixtures, scripts, test tooling and archive copies, estimated at 1,410,297,856 allocated bytes. The separately verified Markdown export was removed and the system clipboard was empty.

Rust Anything 5.1.1 matched all four expanded public CLI reads with the Preview 234 helper. Full candidate responses matched 0/4, and Build 144 matched 4/4 on self-replay. The installed Craft Anything CLI and a fresh MCP handshake matched upstream 0.6.1. This chat's existing bridge still reported 0.6.0. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Craft Anything release](https://github.com/storytold/craft-anything/releases/tag/v0.6.1)

The current simulated Swift voice fixture passed denial, restriction, retry, approval, save, discard and audio recovery. System Settings did not expose either app's permission row to the read-only Accessibility preflight. Neither recorder opened. The two paired hardware checks remain open. [Voice QA](docs/qa/voice-capture.md#preview-234-microphone-preflight)

## Preview 235 Quick Search text and Tab cues

Commit `ba919f1` adds the inline **Enter to add** cue and matches the measured truncation of collection suggestions beside Tab. The downloaded candidate passed nine rendered header checks and nine native keyboard and focus checks. The reference applied a literal with and without an existing chip and retained field focus when Tab applied a collection. Its QA vault still quit with a duplicate capture ID when Return opened the Library, so the opened result was not paired in this pass. The field itself remains wider in Scrollable. These checks fall outside the fixed one-Mac sample, which remains 39/47 (83%). [Paired QA](docs/qa/capture-comparison.md#quick-search-inline-text-cue-in-preview-235) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.235)

The 16,983,056-byte archive matched the independent GitHub and production updater downloads. SHA-256 `7c9295f8dd371e12de835be0a03a6baf87c3852f3eecd5c62e657e37e2631bd3`. The downloaded bundle passed packaged MCP and local replica checks and strict verification for all seven universal executables. The retained ad-hoc signed app at `dist/Scrollable.app` occupies 61,824 KiB with its three extensions registered. CleanOS verified removal of the temporary builds, renders, scripts, vaults and archive copies, estimated at 1,272,520,704 allocated bytes.

A high-priority visual retrieval gap is the Build 144 order for Like This combined with Tag, Starred and Words. Scrollable's existing fixture verifies pre-ranking filters and ordered native, CLI and MCP outcomes. The paired run still needs a reference view that avoids the duplicate-capture crash. [Visual retrieval QA](docs/qa/similar-inspector.md#stable-cli-and-mcp-image-candidates)

## Preview 236 Like This and explicit Meaning

Commit `de80f0a` resolves an explicit Meaning filter before the Rust-backed image candidate selection. The test reproduced an empty result on the prior source and found the qualifying image after the fix. Its image falls outside the unfiltered five. Library and Quick Search both returned it. Native Tag, Starred, Words, Visual and Composition still passed, and the downloaded CLI and MCP helpers agreed with the fixture's ordered image results and preference filters. The standalone meaning fixture passed threshold, cancellation and words-only fallback checks. [Retrieval QA](docs/qa/similar-inspector.md#explicit-meaning-before-image-ranking-in-preview-236)

Build 144 opened the existing Like This Smart Space in Quick Search with no captures. Experiments showed the embedding model unavailable with zero indexed images, and opening Inbox failed on the duplicate capture ID. No production reference data or settings changed. The populated reference rank comparison remains open. This checkpoint did not change the fixed one-Mac sample of 39/47 (83%).

The 16,978,305-byte archive matched the independent GitHub and production updater downloads. SHA-256 `63ca739c35b35646ad4191fa0d6894eb9ef8fec67a9d489557b11d11768270db`. All seven universal executables passed signature verification. Packaged MCP and local replica smoke checks passed. The retained ad-hoc signed app at `dist/Scrollable.app` occupies 61,824 KiB with three extensions registered. CleanOS verified removal of the task's builds, vaults, logs, scripts and archive copies, estimated at 1,312,780,288 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.236)

## Preview 237 inline update check

Commit `0cc6340` moves the General Settings check into its existing Updates row. Build 144 and the public Scrollable download both displayed the installed version, Check now and an inline **You're up to date** result. An older-version fixture using the candidate code found the public Preview 236 release and opened the verified ZIP window through **View update**. The production downloader's local fixture passed redirect, ZIP, digest and staging checks. Resurf's Automatic updates switch still has no equivalent in the preview. The public ad-hoc app failed macOS Gatekeeper and distribution checks, and this Mac has no valid signing identity. Signed update installation and restart remain open. The fixed one-Mac sample stays 39/47 (83%). [Paired update QA](docs/qa/updates.md#general-settings-update-check-in-preview-237)

The 16,990,075-byte archive matched the independent GitHub and production updater downloads. SHA-256 `9a03d48ee5c7cf52c222ccecd571df206baa7fc0057be1b90f30bb21483c5e6c`. All seven universal executables passed strict verification. Packaged MCP and local replica smoke checks passed. The retained ad-hoc signed app at `dist/Scrollable.app` occupies 61,836 KiB with three extensions registered. CleanOS verified removal of the task's builds, app and archive copies, scripts and test vaults, estimated at 1,267,904,512 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.237)

### Preview 237 selection handoff follow-up

The installed Build 144 helper could read the active native vault. A local read-only stdio test drove the MCP pane to **Connected** and **In use now** for a temporary client registration. Opening the existing synthetic quote then exited on a duplicate capture ID before the native composer appeared. The test did not open an agent or modify capture content. Its temporary registration was removed and all pre-existing registry hashes matched. The successful Build 144 link remains open. [Reference QA](docs/qa/reference-handoff.md#preview-237-native-vault-connection-probe)

The production Swift prompt builder produced a trimmed question followed by the new local selection link. The bundled MCP server resolved two ordered synthetic notes with their like/dislike preferences. The packaged helper agreed across CLI Read, MCP resource reads, and the read tool. A later title and preference edit appeared on a new read, and a separate vault rejected the link. Packaged agent smoke and all 36 focused Rust MCP tests passed, including expiry. The Swift fixture called the prompt builder directly. The foreground clipboard action remained unverified in this pass. The one-Mac sample stays 39/47 (83%). CleanOS verified removal of the fixture apps, tool output, scripts, test vaults and build data, estimated at 1,000,693,760 allocated bytes. [Scrollable handoff QA](docs/qa/agent-handoffs.md#native-send-to-agent)

## Preview 238 scoped MCP connection status

The native MCP pane now reports whether an external client initialized for this library. Foreground macOS QA observed **Not connected**, **Connected** after a read-only external client initialized, and **Not connected** after its exit. A second vault stayed at zero connections. The built-in test still reported eight read-only tools and left the library's connection state unchanged. The reference showed **Connected** and **In use now** on the prior live probe. Assistant-specific setup and recent-use presentation remain open. The fixed one-Mac sample remains 39/47 (83%). [MCP settings QA](docs/qa/mcp-settings.md#preview-238-library-connection-status)

Rust passed 280 tests, with three ignored. Strict Clippy, packaged MCP, local replicas and verification of seven universal executables passed. The lifecycle test checked two simultaneous clients, repeated initialization, graceful exit, abrupt exit and cleanup, and an unused second vault. Session records contain no client-supplied identity or permission data.

The public archive at source commit `859eea2` matched the independently downloaded release and the production updater download. It contains 17,034,017 bytes with SHA-256 `215c529c686882b6717433c40e0f820bc71eb45503a3eddac5012b9ba3175eb1`. The download repeated the foreground Settings lifecycle, packaged MCP and replica checks. The canonical ad-hoc signed bundle at `dist/Scrollable.app` occupies 62,236 KiB and registers all three extensions. CleanOS verified removal of this checkpoint's build outputs, disposable vaults, QA scripts, archives, superseded app and orchestration run, estimated at 3,540,328,448 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.238)

## Preview 239 capture tutorial lessons

Aligned six capture topics, page indicators and accessible labels with Build 144's lesson inventory. The preserved reference image also shows the first card and a clipped second card with **Show a hint**. Scrollable uses original SwiftUI views and describes its own browser extensions and AirDrop workflow. The native fixture passed lesson ordering, adjacent-page navigation data, shortcut acknowledgment, and the simulated screen capture permission transitions. Foreground checks opened all six cards, showed and hid the copy hint, and opened Quick Capture through **Try it**. The offscreen first-card render matched the six-dot count and approximate action bounds. Differences remain in the card surface, control typography and neighboring artwork. The installed reference exposed no tutorial replay menu. [Tutorial comparison](docs/qa/capture-tutorial.md#six-capture-topics-in-preview-239)

Rust Anything 5.1.1 matched four of four expanded CLI projections on copies of the one-note synthetic vault and zero of four complete JSON envelopes. Build 144 matched four of four on self-replay. Both official legacy installer routes still returned HTTP 429. The fixed one-Mac sample remains 39/47 (83%). [CLI reproduction](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Publisher legacy links](https://resurf.so/blog/migrate-from-resurf-1)

The public archive at source commit `9a2c1b9` matched both the independent GitHub download and the production updater download. It contains 17,037,007 bytes with SHA-256 `d979d6ee89464ccc76ba1745be9faaed95f4bcde1cca9f7be5f55fb0bcc9c161`. The downloaded bundle repeated the six-card foreground check and passed verification of seven universal executables, packaged MCP and local replicas. The canonical bundle at `dist/Scrollable.app` occupies 62,240 KiB and registers all three extensions. CleanOS removed and verified the checkpoint's builds, scripts, vaults, archive copies, prior app, Rust Anything download and orchestration run, estimated at 1,694,720,000 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.239)

The downloaded app's foreground **Copy MCP Link** action passed with two synthetic notes. The clipboard URI resolved identical ordered bodies and like/dislike preferences through CLI and both MCP read routes. A separate vault could not read the selection. The check restored the empty clipboard and did not open an external agent. CleanOS verified removal of its temporary vaults, accessibility probe and orchestration run, estimated at 206,934,016 allocated bytes. The vendor composer remains open and the paired sample stays at 39/47. [Native handoff QA](docs/qa/agent-handoffs.md#native-send-to-agent)

## Preview 240 handoff link recovery

Made the shared Rust resolver explain possible vault mismatch and 30-day expiry and tell the reader how to recover. Six CLI cases agreed with Build 144 on exit status, error classification, and URI details. Two paired MCP cases agreed on resource error codes, Read tool error status and recovery information. The native reference reopened through Launch Services. Go → Starred showed zero items, Go → Spaces reached the directory, and Go → Inbox exited on the same duplicate capture ID. No reference vault records or settings changed in the preflight. All 61 targeted Rust tests and strict Clippy passed. The fixed sample stays 39/47 (83%). [Paired recovery QA](docs/qa/reference-handoff.md#preview-240-missing-and-malformed-link-recovery)

The public archive at source commit `331dea2` matched the independent GitHub and production updater downloads. It contains 17,037,343 bytes with SHA-256 `2e2154e6c1a1e5caeb66f750c095c9e69b302ec153396ff086b138713d249d4d`. The downloaded bundle passed all eight paired cases, packaged MCP, local replicas and strict verification of seven universal executables. The canonical bundle at `dist/Scrollable.app` occupies 62,240 KiB and registers all three extensions. CleanOS verified removal of the task's builds, scripts, test vaults, archives, superseded app and orchestration journal, estimated at 1,783,050,240 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.240)

## Preview 241 Quick Search field geometry

Matched Build 144's 260 × 36-point editable field and its window-relative origin in the empty and Screenshot chip states. Preview 240 exposed 658 × 21 points with no chips and 571.5 × 21 after applying Screenshot. An AppKit field cell centers the text and selection within the larger editable area. In the window-scoped render, the query and completion cue share a baseline. The foreground fixture exercised Tab completion, wrapped collection chips, chip removal while typing, a long scrolling query, Tab focus on Close and Escape. The fixed sample stays at 39/47 (83%). Full result-card styling and live input method composition remain open. [Paired field geometry](docs/qa/capture-comparison.md#quick-search-field-in-preview-241)

The public archive at source commit `1884d42` matched the independent GitHub and production updater downloads. It contains 17,043,089 bytes with SHA-256 `b3a5e2f6909f489dd206afd31761138e1cc72c5e1b7bd8f42435fb5a45a29e4c`. The downloaded bundle repeated the native Quick Search fixture and passed packaged MCP, local replicas and strict verification of seven universal executables. The canonical app at `dist/Scrollable.app` occupies 62,244 KiB and registers all three extensions. CleanOS verified removal of the checkpoint's compiler outputs, scripts, screenshots, test vaults, archives, superseded app and orchestration journal, estimated at 1,248,681,984 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.241)

## Preview 242 Quick Search result cards

Compared the idle and selected Quick Search cards with retained Build 144 renders. The candidate matched the PNG title's measured width and vertical position and moved the artwork to within one raster pixel of the observed top edge. The sampled idle and selected card grays are now within one RGB level of the reference. Native Down and horizontal selection retained field focus. Return opened the selected image and closed Quick Search. Escape and the three-column geometry passed. Pointer automation did not activate the hover actions in this pass. The fixed sample remains 39/47 (83%). [Card QA](docs/qa/capture-comparison.md#quick-search-card-styling-in-preview-242)

The public archive at source commit `4a74947` matched the independent GitHub and production updater downloads. It contains 17,047,726 bytes with SHA-256 `e05def362f04455ece5b853fe7b2b53033818683b5eff004b5ac0087299fda68`. Seven universal executables passed strict verification. The downloaded app passed packaged MCP and local replica checks. The canonical bundle at `dist/Scrollable.app` occupies 62,288 KiB and registers all three extensions. The foreground check repeated three-column layout, keyboard selection, Return and Escape on the canonical bundle. Preview 233 remains the paired evidence for hover and Copy on PNG and note results. CleanOS verified removal of the checkpoint's compiler outputs, screenshots, scripts, test vaults, archive copies, superseded app and orchestration journal, estimated at 1,196,470,272 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.242) · [Earlier hover comparison](docs/qa/capture-comparison.md#quick-search-result-actions-in-preview-233)

## Preview 243 quoted list excerpts

The shared Rust excerpt renderer preserves nested quoted list lines and the following paragraph break. CLI Find, CLI Search and MCP Find matched 24/27 retained Build 144 field and excerpt pairs on each route, up from 21/27 in Preview 242. No prior matches regressed. The fixtures cover LF, CRLF and bare CR and verify original Markdown readback. Three other quote and fence cases remain open. The fixed one-Mac acceptance sample remains 39/47 (83%). [Excerpt QA](docs/qa/find-excerpts.md#quoted-lists-in-preview-243)

The public archive at source commit `c933102` matched the independent GitHub and production updater downloads. It contains 17,036,779 bytes with SHA-256 `f651b7542ad754a4224277eef6b29acfdb7652660e5b06919fef51de38f213fc`. The downloaded helper reproduced 24/27 on each route and passed packaged MCP and local replica checks. Strict signature and architecture verification passed for all seven executables. Rust passed 280 tests with three ignored, and strict Clippy passed. The repository-wide formatting check still reports pre-existing differences outside the changed lines. The canonical app at `dist/Scrollable.app` occupies 61,960 KiB and registers all three extensions. CleanOS verified removal of the checkpoint's compiler outputs, scripts, test vaults, archive copies, superseded app and orchestration journal, estimated at 2,766,110,720 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.243)

## Preview 244 CR quote separators and fences

The shared Rust renderer preserves CRLF and bare-CR quote separators and parses unlabelled fenced blocks in bare-CR notes. CLI Find, CLI Search and MCP Find matched 27/27 retained Build 144 field and excerpt pairs on each route. The prior build matched 24/27. Regression fixtures cover the three repaired cases and original Markdown readback. Broader mixed-ending Markdown and native Quick Search hover still need paired evidence. The fixed one-Mac acceptance sample remains 39/47 (83%). [Excerpt QA](docs/qa/find-excerpts.md#cr-quote-separators-and-fences-in-preview-244)

The public archive at source commit `06225bd` matched the independent GitHub and production updater downloads. It contains 17,040,275 bytes with SHA-256 `b50ca8508cd5884ffd727f599980216bef228deead876519dd61a9ba5af4095a`. The downloaded helper reproduced 27/27 on all three routes and passed packaged MCP and local replica checks. Seven universal executables passed architecture and strict signature verification. Runtime checks ran on Apple silicon. This Mac rejected an attempt to launch the Intel slice. Rust passed 280 tests, with three ignored, and strict Clippy passed. The canonical bundle at `dist/Scrollable.app` occupies 61,976 KiB and registers all three extensions. CleanOS verified removal of the compiler outputs, scripts, test vaults, archives, superseded app and orchestration journal, estimated at 2,780,938,240 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.244)

## Preview 244 synonym controls

The packaged helper returned all four formatting and subject variants for each of three new synonyms and their literal terms at both 0.74 and 0.75. The unrelated query returned zero. CLI Find, CLI Search and MCP Find agreed on all four ordered public comparisons at the default threshold. The two hash-checked historical corpora still match 11/11 complete and 5/6 recovered Build 144 outcomes. Build 144 opened through Launch Services, but the menus provided no verified GUI vault selector, and its explicit disposable CLI requests timed out. The new notes were tested in the Scrollable vault only. The ranker stays unchanged and the fixed acceptance sample remains 39/47 (83%). CleanOS verified removal of scripts, compiler cache, test vaults, and orchestration scratch, estimated at 95,592,448 allocated bytes. [Meaning search QA](docs/qa/semantic-corpus.md#preview-244-synonym-controls)

## Preview 245 Quick Search backdrop

Measured a transparent surround and local shadow in the retained Build 144 window captures. Preview 244 applied 40% black across the surround. The candidate uses a transparent click target and a local panel shadow. A foreground check verified clear outside corners, Down selection with the field focused, and dismissal by clicking outside the panel. The foreground light material remains different. Further paired pointer and dark-mode checks remain open. The fixed acceptance sample remains 39/47 (83%). [Quick Search QA](docs/qa/capture-comparison.md#quick-search-backdrop-in-preview-245)

The public archive at source commit `fef0c3e` matched the independent GitHub and production updater downloads. It contains 17,042,982 bytes with SHA-256 `07c14f14c942081cdc6814d6f6bf583b6b4c35275aa3b8e19f739bcba2c6f6f2`. All seven universal executables passed strict verification. The downloaded build repeated the native Down, focus, and outside-click checks and passed packaged MCP and local replicas. The canonical app at `dist/Scrollable.app` occupies 62,004 KiB and registers all three extensions. The reference and fixture processes exited. CleanOS verified removal of the build outputs, archives, probes, test vault, superseded app, and orchestration journal, estimated at 1,253,097,472 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.245)

## Preview 246 Quick Search light material

Measured paired foreground Quick Search captures with an unmatched query. At three empty panel positions, Build 144 and the Preview 246 candidate measured 254/255 JPEG luminance. Preview 245 measured 185/255. The candidate uses a near-white tint over native material and passed field focus and outside-click dismissal. The reference has a stronger shadow at the measured positions. Dark foreground, different underlying backgrounds, and full hover behavior need paired evidence. The fixed one-Mac sample remains 39/47 (83%). [Quick Search QA](docs/qa/capture-comparison.md#quick-search-light-material-in-preview-246)

The public archive at source commit `bd09da1` matched the independent GitHub and production updater downloads. It contains 17,043,787 bytes with SHA-256 `f6e987ba0bba3765d3f0fc3130065ef3b05630fdc1e3c9eff9fe43928e2588d9`. The downloaded build repeated the three foreground measurements and outside-click dismissal. Packaged MCP, local replicas and strict verification of seven universal executables passed. The canonical bundle at `dist/Scrollable.app` occupies 62,004 KiB and registers all three extensions. CleanOS verified removal of temporary builds, shell and Swift probes, test vault, archives, superseded app and orchestration journal, estimated at 1,046,618,112 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.246)

## Preview 247 Quick Search copied Markdown

Preview 246 replaced a note's copied `note.md` when the next Copy action copied a quote. Preview 247 keys the temporary folder by the Markdown body digest while preserving the `note.md` filename and the file URL format previously measured in Build 144. The native Accessibility Copy test confirmed exact bytes at two separate URLs after the second copy and dismissal. The app also checks file readability before replacing the pasteboard. Sequential reference copies and missing-file feedback remain unverified. The fixed one-Mac sample remains 39/47 (83%). [Quick Search QA](docs/qa/capture-comparison.md#quick-search-copied-markdown-in-preview-247)

The public archive at source commit `d30311f` matched the independent GitHub and production updater downloads. It contains 17,044,873 bytes with SHA-256 `fe44d462619167015241bb70901d7f79da63f993990cb524c5b0c7caf5a69a5e`. The downloaded app repeated both native copies and retained the exact bytes after quitting. All seven universal executables passed strict verification, packaged MCP and local replicas passed, and the canonical app occupies 62,004 KiB with three registered extensions. The initially empty clipboard was restored and the two owned files under the system temporary directory were removed. CleanOS verified removal of build outputs, probes, archive copies, test vault, superseded app, and orchestration journal, estimated at 1,136,865,280 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.247)

## Preview 247 layout and agent replay

The native image ranking actor and packaged CLI and MCP agreed on all 144 ordered lists across two synthetic layout corpora, both modes and three preference selections. Composition placed an opposite-palette card with the same layout first for all six held-out alternating-palette queries, and a same-layout card first for all six fixed-palette queries. Both regression assertions passed. Real-style rankings and the paired Build 144 comparison remain open. The fixed one-Mac sample remains 39/47 (83%). CleanOS verified removal of the compiled fixture, images, vaults, and orchestration scratch, estimated at 569,090,048 allocated bytes. [Similarity QA](docs/qa/similar-inspector.md#preview-247-native-and-agent-layout-replay)

## Preview 247 real poster controls

Replayed 18 hash-verified archive posters. CLI and MCP agreed on all 36 complete lists. Visual led Composition on the strict catalog-publisher slice for both reviewers, and the palette comparison favored different modes across the two reviews. Only four and six queries had a relevant catalog-publisher match. With matched palette distances in the broader commissioning slice, neither shipped mode beat the palette baseline for either reviewer. Production scoring stays unchanged. Build 144 ranks and a larger known-publisher corpus remain open. The fixed one-Mac sample stays 39/47 (83%). CleanOS verified removal of source downloads, catalog metadata, scripts, disposable vault, and orchestration scratch, estimated at 2,490,368 allocated bytes. [Poster QA](docs/qa/similar-inspector.md#preview-247-real-poster-palette-and-publisher-controls)

## Preview 248 native launcher links

Matched the Build 144 launcher routes for MCP setup and Settings pane selection. The test opened MCP directly, switched the same Settings window to Sync, and confirmed an unknown pane preserved selection. The candidate's Inbox link raised its disposable Library and selected the Inbox note through the normal navigation path. The reference brought the main window forward without showing Inbox selected in the existing QA library. Both official legacy download links returned HTTP 429 and no valid signing identity was available for a paired WidgetKit retry. The fixed one-Mac sample remains 39/47 (83%). [Native launcher link QA](docs/qa/reference-handoff.md#preview-248-native-launcher-links)

The public archive at source commit `570fab6` matched the independent GitHub and production updater downloads. It contains 17,051,655 bytes with SHA-256 `b21b8d019f044ef0ee195f73f999e2efb7174958fcbd66374820e330ba78c94c`. The downloaded app repeated the MCP, Sync and Inbox navigation. Seven universal executables passed strict verification, and packaged MCP and local replica checks passed. The canonical app occupies 62,160 KiB and registers all three extensions. CleanOS verified removal of temporary builds, scripts, test vault, archives, superseded app and orchestration journal, estimated at 1,206,820,864 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.248)

## Preview 249 immediate-save links

Commit `f6b5256` adds native launcher URLs that save a note or web link with optional title and tags. The downloaded app preserved the note bytes and encoded URL, merged duplicate-link tags, rejected five invalid inputs, and kept `scrollable://capture` in review mode. The first-run tutorial shortcut remains open. Retained Build 144 screenshots show the lesson and the following screen. The current profile offered no supported way to reopen the lesson with a disposable library. The fixed one-Mac sample remains 39/47 (83%). [Immediate-save QA](docs/qa/reference-handoff.md#preview-249-immediate-save-links) · [Tutorial QA](docs/qa/capture-tutorial.md#six-capture-topics-in-preview-239)

The public archive matched the independent GitHub and production updater downloads. It contains 17,063,719 bytes with SHA-256 `f30e97e5668077ee1863aeff943dc4b0b633783c0eb3f2d6efd7c7746c021339`. Seven universal executables passed strict verification. Packaged MCP and local replicas passed. The canonical app occupies 62,184 KiB and registers all three extensions. CleanOS verified removal of the owned build files, caches, test vaults, archives, superseded bundle, and orchestration journal, estimated at 1,047,834,624 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.249)

## Preview 250 MCP Comment receipts

Commit `d275fcf` adds a structured Comment receipt with the saved annotation and capture summary. The legacy text block still contains the original annotation JSON. The downloaded helper passed output discovery, a Unicode write, missing-ID and invalid-text errors, and two concurrent comments that returned distinct committed counts. The full Rust suite passed 280 tests with three ignored, and strict Clippy passed. [MCP Comment QA](docs/qa/mcp-write-contract.md#comment-receipts-in-preview-250)

Build 144 and the Preview 249 helper advertised equal action hints and output schemas for Find, Get, Read, and Trash. Find, Get, and Read were observed in read-only discovery. Trash was observed with the Trash permission enabled in both copies. A fresh Rust Anything 5.1.1 CLI replay matched four expanded read projections and zero complete responses. Build 144 matched three of its four complete responses on self-replay. The installed Craft Anything CLI matches the latest published 0.6.1. The existing Codex bridge reports 0.6.0. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Craft Anything release](https://github.com/storytold/craft-anything/releases/tag/v0.6.1)

The fixed sample remains 39/47 (83%). The eight open checks cover the tutorial shortcut, two microphone workflows, meaning-search ranking, live configuration of all five AI providers, a genuine legacy vault, live WidgetKit, and updater restart. The current reference profile cannot reopen onboarding through its menus. It also has no supported selector for an isolated native vault. On the recovered meaning corpus, both bicycle notes reach the same Apple word score from the retained `bicycle` token. Build 144 separates those notes at its default threshold. Scoring stayed unchanged pending a paired source-text experiment. [Fixed checks](docs/qa/acceptance.md) · [Meaning search experiments](docs/qa/semantic-corpus.md#separating-formatting-from-a-second-subject)

The public archive matched the independent GitHub and production updater downloads. It contains 17,077,033 bytes with SHA-256 `6ec2ccbef2c470ba78e5c468b31e4d3dcddb7813487c53dde7d3687a9fd8613e`. Seven universal executables passed strict verification, and packaged MCP and local replicas passed. The canonical app occupies 62,188 KiB and registers all three extensions. CleanOS verified removal of the checkpoint's compiler outputs, test vaults, tool archive, probes, release copies, superseded bundle and orchestration journal, estimated at 3,396,419,584 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.250)

## Preview 251 Quick Search Escape

Commit `a05c1d5` matches the observed Build 144 Escape sequence. With text present, the first Escape clears the field and keeps its focus. A second Escape closes the panel. The candidate retained an applied filter while clearing text and closed when only the filter remained. The downloaded app repeated the two-Escape sequence. The same light-appearance query produced matching panel bounds and empty-result copy. Shadow, badge background, and heading position still differed. The fixed one-Mac sample stays at 39/47 (83%). [Native QA](docs/qa/capture-comparison.md#quick-search-escape-in-preview-251)

The public archive matched independent GitHub and production updater downloads. It contains 17,080,026 bytes with SHA-256 `300ec51ea5674c569d26aa701c2d846b28442b9deb40906fa7568a07c0240712`. Seven universal executables passed strict verification. Packaged MCP and local replicas passed. The canonical app occupies 62,216 KiB and registers all three extensions. CleanOS verified removal of this checkpoint's builds, temporary vaults, probes, archives, superseded bundle and orchestration journal, estimated at 1,048,248,320 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.251)

## Preview 252 light Quick Search appearance

Commit `445b764` updates the light panel edge, search badge background, and empty-state spacing from a paired Build 144 foreground comparison. The reference and Scrollable used the same synthetic query. The downloaded Scrollable app showed the updated panel, held field focus, and opened the disposable Library from its badge. The shadow near the panel remains different. The fixed sample remains 39/47 (83%). [Native QA](docs/qa/capture-comparison.md#light-quick-search-panel-in-preview-252)

The public archive matched independent GitHub and production updater downloads. It contains 17,080,286 bytes with SHA-256 `f6090a3a2345f978c7a1327ce91180dd174cae90be8a68663c4e2acbd52f7972`. Seven universal executables passed strict verification, and packaged MCP and local replicas passed. The canonical bundle occupied 62,232 KiB with all three extensions registered. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.252)

## Preview 253 Quick Search restoration

Commit `1f64974` restores the current Library's draft and applied filters when Quick Search reopens in the same app session. Build 144 and the downloaded Scrollable build both restored a committed filter and an uncommitted query after the Close button and a launcher reopen. The candidate also verified that a new explicit query replaces the saved state and a switch to a different disposable Library clears it. A reference app restart and the reference's explicit-query behavior remain unchecked. The fixed one-Mac sample stays at 39/47 (83%). [Native QA](docs/qa/capture-comparison.md#quick-search-state-on-reopen-in-preview-253)

The public archive matched independent GitHub and production updater downloads. It contains 17,085,335 bytes with SHA-256 `5acfe8b95fcafe2aaab1a781a3fb136770384858dd6021dd51946c578b06418e`. Seven universal executables passed strict verification. Packaged MCP and local replicas passed. The canonical app occupies 62,252 KiB and registers all three extensions. CleanOS verified removal of the two previews' builds, downloads, scripts, test vaults, superseded bundles and orchestration journal, estimated at 1,259,200,512 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.253)

## Preview 254 dark Quick Search and poster ranking

Commit `983bcc5` uses the retained Build 144 panel's charcoal fill, with a brighter edge at the top and bottom and a dimmer badge. Preview 253 appeared lighter over a bright background. The downloaded Scrollable app showed the same synthetic unmatched query as the retained reference and preserved the two-Escape sequence. The screenshot paths differ, so exact shadow alpha and control colors remain open. The fixed one-Mac sample stays at 39/47 (83%). [Dark Quick Search QA](docs/qa/capture-comparison.md#dark-quick-search-in-preview-254)

The same 12 WPA posters used in the live Build 144 test passed source SHA-256 verification. CLI and MCP agreed on all 24 complete ranking lists. Giving each Scrollable list the same result count as the reference reproduced the order for two of nine nonempty anchors in Visual and one in Composition. They recovered nine and five of 20 displayed reference results, respectively. A current attempt located the synthetic QA Date anchor in the reference search and did not reach its populated inspector. The ranking implementation remains unchanged. [Poster comparison](docs/qa/similar-inspector.md#controlling-the-result-count-on-the-12-paired-posters)

The public archive matched independent GitHub and production updater downloads. It contains 17,085,520 bytes with SHA-256 `29edc049931db7c234c3d4a56097f2fbdad61d10b796c83e20ac94b61bef8d2b`. Seven universal executables passed strict verification. Packaged MCP and local replicas passed. The canonical app occupies 62,256 KiB and registers all three extensions. CleanOS verified removal of the temporary builds, vaults, poster files, feature caches, archives, superseded bundle and orchestration journal, estimated at 1,049,608,192 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.254)

## Preview 255 MCP image Read

Commit `05617ab` matches Build 144's dimensions and status block order for all nine imported image Read cases. Eleven of 15 mixed-media response payloads matched. The four differences were resized photo JPEG bytes. The three original image payloads matched, including the PDF thumbnail whose saved height differs from its encoded height. The Rust regression verified that repeat import can restore original dimensions in an older receipt. The fixed one-Mac sample remains 39/47 (83%). [MCP Read QA](docs/qa/mcp-attachment-metadata.md#imported-image-read-in-preview-255)

Rust Anything 5.1.1 matched all four expanded CLI Read projections and zero complete responses. Build 144 matched three of four complete responses on self-replay. The production updater discovered Preview 255 from Preview 254 and its verified archive matched the independent GitHub download. The archive contains 17,084,669 bytes with SHA-256 `7610d7e424d80da8109fdfb1f1d41e8c0e106e09bc6c93e7db18b98c37752f62`. The downloaded app repeated the paired MCP read, packaged agent and replica tests, and strict verification of seven universal executables. The final Rust suite passed 280 tests with three ignored, and strict Clippy passed. The repository contains existing Rust formatting differences outside this change. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.255)

The canonical local preview at `dist/Scrollable.app` occupies 62,276 KiB and registers all three extensions. CleanOS verified removal of the owned builds, test vaults, archives, tool download, superseded app, probes and completed orchestration journal, estimated at 3,320,131,584 allocated bytes. The main project orchestration journal and private side-by-side QA evidence remain for the open comparisons.

## Preview 256 JPEG preview encoding

Commit `23e5b62` changes the native JPEG preview quality to the ImageIO setting measured against Build 144. The downloaded release matched the reference bytes on nine Read previews and two Get previews, covering the four differences from Preview 255, generated noisy PNGs and JPEG input. Packaged agent and replica tests passed. Other source formats and macOS versions remain open. [JPEG QA](docs/qa/reference-image-context.md#jpeg-previews-in-preview-256)

Build 144 reopened to the synthetic filtered Library. Attempting to reach the populated Library by clearing the tag filter ended the process. After reopening without restored windows, the Inbox keyboard shortcut also ended the process. The attempt left the visible capture counts and permissions unchanged. It adds no paired screen evidence. The fixed one-Mac sample remains 39/47 (83%). [Fixed checks](docs/qa/acceptance.md)

The 17,084,667-byte archive matched the independent GitHub and production updater downloads. SHA-256 `7c1f2642e223e792e2c1b8f0ba8dec670bbfbee9b65e20e4856dc591749d6a4e`. Seven universal executables passed strict verification. The canonical local bundle occupies 62,276 KiB and registers all three extensions. CleanOS verified removal of the temporary test libraries, build files, archives, scripts, superseded bundle and orchestration journal, estimated at 926,478,336 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.256)

## Preview 257 Sync settings

Commit `d48850a` adds the Build 144 **This Mac** and **iCloud** modes and compact status row to the native Sync settings. Build 144 opened the off-state settings and its account-status window without a Library interaction. The candidate's same-size native check covered status help, folder picker cancellation, a completed exchange with a disposable local folder and a switch back to **This Mac**. All six SyncCoordinator phases and the settings-render OCR assertions passed. The account report and physical iCloud remain unverified. The fixed one-Mac sample stays at 39/47 (83%). [Sync QA](docs/qa/sync-folder-identity.md#sync-settings-in-preview-257)

A follow-up Build 144 Capture check verified the Copy Hint **Double-tap** and **Shortcut** states and restored **Double-tap**. With no shortcut configured, the reference displayed its fallback to double-tap Option. The Capture settings currently leave the Trigger and Key choices in menus. The browser controls require a separate integration comparison. [Copy Hint QA](docs/qa/copy-hint.md)

The 17,124,360-byte public archive matched independent GitHub and production updater downloads. SHA-256 `00135623c43fc33951b8d94b2856e8e90ada02824e5a920200134a7c6aa91809`. Seven universal executables passed strict verification. Packaged MCP and replicas passed. The canonical local bundle occupies 62,444 KiB and registers all three extensions. CleanOS verified removal of the owned build outputs, vaults, compiler cache, test app copies, archives, scripts and orchestration journal, estimated at 1,549,459,456 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.257)

## Preview 258 Copy Hint

Commit `f6306c4` adds the Build 144 Copy card controls to Capture settings. Native Accessibility exposed both trigger choices, all five modifier choices, and disabled and selected states. The disposable native check cancelled the recorder with Escape, registered a chord, reopened the app and recovered that chord. The synthetic controller fixture delivered two Option taps while Shortcut was unconfigured and verified the exact managed file in Inbox. A physical gesture comparison in both production apps and browser extension controls remain open. The fixed one-Mac sample stays at 39/47 (83%). [Copy Hint QA](docs/qa/copy-hint.md#capture-settings-in-preview-258)

The public archive's 17,145,798 bytes matched independent GitHub and updater downloads. SHA-256 `49684c13e20f0f987f184d74a6f28d5fd6841803f6f804e380a541f498e46f19`. The downloaded app passed packaged agent and local replica checks and strict verification of seven universal executables. The canonical app occupies 62,544 KiB and registers all three extensions. CleanOS verified removal of the owned fixture libraries, development builds, compiler outputs, archives, scripts and orchestration journal, estimated at 1,100,812,288 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.258)

## Preview 259 browser capture settings

Commit `7f19a61` adds the Chrome switch and Safari action to Capture settings. Build 144's Chrome switch moved from On to Off and back. In the disposable candidate, Chrome Off sent a tagged draft and a tagged social link to Capture settings. A generic link still opened a draft. Chrome On opened a tagged draft with its exact title, URL and note. Cancelling left the library empty. The Safari action displayed the documented setup fallback. The four browser JavaScript fixtures, native Safari draft fixture, Settings render and media capture suites passed. The Chrome control applies to the updated unpacked extension and uses macOS app links. Live paired toolbar delivery and Safari enablement remain open. The fixed sample stays at 39/47 (83%). [Browser QA](browser/QA.md#capture-extension-controls-in-preview-259)

The 17,175,735-byte public archive matched independent GitHub and production updater downloads. SHA-256 `3bfbfcf63ab9555c0a624389281ca3b432946ca6f6aec98e71acecfea7eba5cd`. Seven universal executables, packaged MCP, packaged replicas and the Safari script in the downloaded bundle passed verification. The canonical local app occupies 62,808 KiB and registers all three extensions. CleanOS verified removal of the owned build outputs, vaults, temporary app, archives, scripts and orchestration journal, estimated at 1,113,075,712 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.259)

## Preview 260 Data transfer settings

Commit `50f2867` groups CSV import, export and Resurf vault selection in one Data card. CSV options appear after selecting a file. Import checks that the current library identity and options match the reviewed preview. The native disposable run changed Create missing spaces, imported one row, and exported the same ID, title and Markdown bytes. Selecting a synthetic Resurf 1 folder showed migration guidance. The 23 Rust transfer and import tests and the Settings render check passed. A real legacy import and the reference Reset actions remain open. The one-Mac sample stays at 39/47 (83%). [Data QA](docs/qa/csv-roundtrip.md#data-settings-in-preview-260)

The 17,184,750-byte public archive matched independent GitHub and production updater downloads. SHA-256 `490186f2ef21cc4b819a743e816cabcf541c7ef0eed076b9c7e2f48ecfbb37df`. Seven universal executables passed strict verification. Packaged agents and local replicas passed. The canonical local app occupies 62,800 KiB and registers all three extensions. CleanOS verified removal of the task's temporary builds, test libraries, export, archives, scripts and orchestration journal, estimated at 1,641,746,432 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.260)

## Preview 261 Voice settings

Commit `0ee9820` adds On-device and Cloud choices in the Build 144 layout order. The comparison used a retained Build 144 capture and a current offscreen Scrollable render. The card fill, row spacing and model controls differ. Scrollable uses macOS Speech Recognition for On-device. Cloud uses `gpt-transcribe`, a connected OpenAI key and explicit upload consent. The native render and synthetic voice fixtures passed. The provider fixture verified the request and rejected symbolic links, hard links, out-of-vault audio and requests without consent. Live microphone, cloud transcription, model installation and reader re-transcription remain open. The one-Mac sample stays at 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#voice-settings-in-preview-261)

The 17,245,765-byte public archive matched the independent GitHub and production updater downloads. SHA-256 `be200fe7be54915021eb8a9efeedae357f65cd1c03bb5f9147ecb01fb10ca879`. Seven universal executables passed strict verification. The downloaded helpers passed packaged agents and local replicas. The canonical app occupies 63,012 KiB and registers all three extensions. CleanOS verified removal of the owned build, archives, scripts, fixture libraries, superseded bundle and orchestration journal, estimated at 1,227,243,520 allocated bytes. The private Voice comparison and Cloud render were retained under `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.261)

## Preview 262 Voice Note re-transcription

Commit `264ee2b` uses the selected transcription mode in the Voice Note reader. Cloud asks before uploading and rechecks the saved recording and Trash state. A reviewed transcript replaces the previous text only if the reader's library, recording and prior transcript are current. The synthetic native fixture verified replacement, stale proposals, two consecutive standalone Audio appends and preservation of the original recording. It also rejected a trashed Voice Note at the pre-transcription check. The live reader comparison, microphone workflows and audio recognition remain open. The fixed one-Mac sample stays at 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#voice-note-re-transcription-in-preview-262)

Rust Anything 5.1.1 replayed two Find cases, one List and one Get on copies of the same synthetic note. The downloaded Scrollable helper matched all four expanded projections and zero complete responses. Build 144 matched all four projections and three complete responses on self-replay. The Craft Anything executable and a fresh local MCP handshake matched upstream 0.6.1. The existing Codex tool bridge reported 0.6.0. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Tool availability](docs/qa/tooling-and-migration.md#tooling-availability)

The 17,293,011-byte public archive matched independent GitHub and production updater downloads. SHA-256 `48a2e22ea1c10c7970fcf7506919d0399ef49ad65eb80b4140b5e17061a23230`. Seven universal executables, packaged MCP and local replicas passed. The canonical app occupies 63,148 KiB and registers all three extensions. CleanOS verified removal of owned compiler outputs, tool archive, replay vaults, scripts, release copies, superseded bundle and orchestration journal, estimated at 1,217,830,912 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.262)

The Build 144 public CLI stored synthetic M4A as Audio and listed zero Voice Notes. File import therefore did not provide the disposable reference reader state. CleanOS verified removal of the copied vault, synthetic audio and scratch journal, estimated at 630,784 allocated bytes. [Reference seed check](docs/qa/voice-capture.md#voice-note-re-transcription-in-preview-262)

## Preview 263 downloadable Voice models

Commit `7216f92` adds the four local Voice model choices observed in Build 144. Scrollable verifies each weight file and uses its Rust helper for offline transcription. The native path downloaded Tiny English, transcribed a synthetic M4A and removed the QA model. The fixture also checked English and auto language behavior, a rejected format, a rejected language, and a bad model checksum. A light-appearance comparison shows closer control order with remaining differences in card fill, spacing, and the separate automatic switch. The Tiny English file uses upstream Q8 weights and displays 42 MB. The 30-minute limit and Apple Speech option differ from the reference controls. Paired microphone, speech accuracy, larger downloads and Intel runtime remain open. The fixed sample stays at 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#local-voice-models-in-preview-263)

The 18,474,864-byte archive matched both the independent GitHub download and the production updater. SHA-256 `9f8afcbabb68ebb2eb7988333b68a41a8f7aecb4e4b89a4deee6ee654a93b741`. Seven universal executables passed signature and architecture checks. The Intel helper declares macOS 14.0. Packaged MCP and replicas passed, and the downloaded helper repeated the synthetic transcription. The Rust toolchain printed a nonfatal debug-strip warning about its missing LLVM dynamic library. The canonical local app occupies 66,376 KiB and registers three extensions. CleanOS removed and verified the temporary compiler tools, models, test vaults, builds, release copies and journal, estimated at 1,836,662,784 allocated bytes. The private side-by-side Voice image remains in `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.263)

## Preview 264 Voice settings card

Commit `6684484` brings the light Voice settings card within two comparison pixels of the retained Build 144 card edges and row dividers at a 480-pixel scale. Language and Model show trailing chevrons. The native render fixture exercised both transcription modes and the existing model checksum and legacy preference checks. Download button treatment, tile artwork, dark appearance, and the additional automatic-transcription switch remain open visual comparisons. The fixed sample stays at 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#voice-card-layout-in-preview-264)

The 18,519,101-byte archive matched independent GitHub and production updater downloads. SHA-256 `0d2fad5ba580f2a68ea6eb8355e26dbe3ff27cc3481a5a94eec021183a594eca`. Seven universal executables passed strict verification. Packaged agents and local replicas passed. The canonical app occupies 66,564 KiB. CleanOS removed the owned compiler tools, fixtures, builds, archives, previous app and journal, estimated at 1,758,973,952 allocated bytes. The private Voice comparison remains in `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.264)

## Preview 265 disconnected Cloud and dark Voice

Commit `a8c1527` matches Build 144's disconnected Cloud interaction. The click kept On-device selected and showed an inline informational message. The downloaded Scrollable app repeated that interaction in a disposable dark window and cleared the message on an On-device click. The dark card and Download button use the measured reference styling as a guide. The reference System theme was restored. Live connected Cloud, detailed dark colors and live microphone remain open. The fixed sample stays at 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#disconnected-cloud-and-dark-voice-in-preview-265)

The 18,534,573-byte archive matched both GitHub and the production updater. SHA-256 `4a501f04b6eef4181025a1d3197018696bb0f76a7d75a7be2b42cd3b18ea6cd8`. Seven universal executables, packaged MCP and local replicas passed. The canonical local app occupies 66,724 KiB. CleanOS verified removal of the compiler tools, working builds, release copies, disposable vaults, test renders and journal, estimated at 1,758,826,496 allocated bytes. The private dark Voice render was retained. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.265)

## Preview 266 imported capture links

Commit `d5059f7` advertises the imported `resurf://open/{id}` Markdown resource template. The paired Build 144 check found the template and the same synthetic body through both MCP read routes. Within each server the two routes returned identical Markdown. Missing and malformed resource error codes matched. Full Markdown metadata and file-link formatting still differ. [Paired MCP QA](docs/reference-mcp-inventory.md#imported-capture-link-discovery-in-preview-266)

The glued-heading controls reproduced Scrollable's earlier behavior at two meaning thresholds across three topics. Build 144 returned a lexical hit but reported that meaning search was unavailable in the disposable vault after a rebuild. The ranker stays unchanged. The fixed one-Mac sample remains 39/47 (83%). [Semantic QA](docs/qa/semantic-corpus.md#glued-heading-controls-in-preview-266)

The 18,536,489-byte public archive matched independent GitHub and production updater downloads. SHA-256 `a9640660efe9ccfc4944b1173eeb3c5d17021e9b919bc4c7c770d790664212ec`. Targeted Rust tests, seven universal executables, packaged agent and local replica checks passed. The canonical local app occupies 66,724 KiB and registers all three extensions. CleanOS verified removal of the owned compiler outputs, build, fixture vaults, archives, superseded bundle and completed orchestration journal, estimated at 1,705,836,544 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.266)

## Preview 267 default Voice controls

Commit `5bc2268` matches the unconfigured Voice pane's control hierarchy and adjusts the two mode icons. The retained Build 144 image and the current 660 × 660-point Scrollable render show the same mode, language and model controls. Scrollable keeps its automatic-transcription switch available for configured modes and existing opt-ins. The render fixture verified the default, disconnected Cloud hint, configured Cloud, and legacy preference states. The laptop outline still differs. The installed reference still has no verified disposable GUI vault route or three-second production stop path for the microphone check. The fixed one-Mac sample remains 39/47 (83%). [Voice QA](docs/qa/voice-capture.md#default-voice-controls-in-preview-267)

The 18,537,756-byte release matched independent GitHub and production updater downloads. SHA-256 `6a0182a07d407089bd3c3f195095ee51f812aa6a49574b129ac9eeb93c29e5f0`. Seven universal executables, packaged agent and local replica checks passed. The canonical local app occupies 66,408 KiB and registers all three extensions. CleanOS verified removal of the temporary CMake tool, compiler outputs, builds, archive copies, fixture vaults, superseded bundle and orchestration journal, estimated at 2,046,078,976 allocated bytes. The private comparison remains in `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.267)

## Preview 268 dark Tags divider

Commit `b7cafd8` matches the dark sidebar divider at neutral RGB 60 in the retained Build 144 capture and the current offscreen component. The inline Tags control retains the standard divider. Border, shadow, and foreground focus remain open in this comparison. Rust Anything 5.1.1 matched four expanded CLI reads and zero full envelopes. Build 144 matched all four full envelopes on self-replay. A fresh check of both publisher legacy download routes returned HTTP 429. The fixed sample remains 39/47 (83%). [Tags comparison](docs/qa/visual-comparison.md#sidebar-tags-divider-in-preview-268) · [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

The 18,540,183-byte release matched independent GitHub and production updater downloads. SHA-256 `54bcc6e4d2f00e8bd45dde20322d8d2b6bbbee4c3de5eaaab74ac9361b217152`. Seven universal executables, packaged agent and local replica checks passed. The canonical local app occupies 66,412 KiB and registers all three extensions. CleanOS verified removal of the checkpoint's tools, builds, test vaults, archives, superseded app and journal, estimated at 1,788,370,944 allocated bytes. The private comparison remains in `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.268)

The earlier Chrome for Testing scratch tree occupies 8 KiB. The browser files are gone. CleanOS blocks removal of the remaining tree while macOS NotificationCenter holds a reference to a removed browser resource. The active parent parity journal occupies 68 KiB. Both remain under `/private/tmp/ai-development`.

## Preview 269 file handoff folder

Commit `bf91792` matches the observed Build 144 filenames `context.md`, `sources.json`, and `handoff.json`, and keeps the question in the receipt on file export. The native fixture passed ordered source records, exact original bytes, annotations, the imported PDF original, clipboard draft text, and rollback. Existing exports keep their original paths. Exact Build 144 source JSON fields and media attachment paths remain open. The fixed one-Mac sample stays at 39/47 (83%). [Export QA](docs/qa/agent-handoffs.md#export-folder-in-preview-269)

The 18,537,494-byte release matched independent GitHub and production updater downloads. SHA-256 `210f0a2ff8c3239225a64e43f1b22ed726c6795c7fa9fa2e8d7784fb100af47f`. Seven universal executables, packaged MCP, and local replica checks passed. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.269)

## Preview 270 long MCP Get batches

Commit `653f52e` raises the aggregate Get excerpt limit to 24 MiB. The downloaded helper and Build 144 returned identical excerpt text, source byte size, and truncation and availability flags in synthetic requests for 1, 10, 20, and 50 items. The 50-item request returned 25,000,000 excerpt bytes in both apps and used about 50 MB of stdio output. The earlier helper returned 4,194,300 excerpt bytes before it emptied the remaining sections. The new ceiling covers the measured comparison. Reference behavior beyond this total remains open. All 52 focused Rust tests passed. The fixed one-Mac sample stays at 39/47 (83%). [Paired MCP evidence](docs/reference-mcp-inventory.md#long-get-batches-in-preview-270)

The 18,537,501-byte release matched independent GitHub and production updater downloads. SHA-256 `e151ff81c0207a0ec36aea2a607e8bc4a24ee63c7c9257d9da92db6260467757`. Seven universal executables, packaged MCP, and local replica checks passed. The canonical local app occupies 66,412 KiB and registers all three extensions. CleanOS verified removal of Preview 269 and 270 tool downloads, builds, vaults, archives, scripts, superseded bundles, and both completed journals, estimated at 1,802,698,752 allocated bytes. Available space increased by 1,683,492 KiB between cleanup checks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.270)

## Preview 271 MCP settings cards

Commit `8f79e9b` uses the Build 144 grouping, access descriptions, and trailing controls. The retained reference and Scrollable's 660 × 660-point render show the same order. Assistant-specific installation, the picker appearance, and switch sizing still differ. In a disposable library, the native Settings link opened MCP, Test connection returned the read-only diagnostic, the Add permission wrote and restored its state, and Manual setup revealed the Codex command. Accessibility exposed the sample-copy control. The fixed sample stays at 39/47 (83%). [MCP settings QA](docs/qa/mcp-settings.md#preview-271-settings-cards)

The 18,604,917-byte release matched independent GitHub and production updater downloads. SHA-256 `3bcf699a4fe52c6912a94eaf4247c4828a4e98da3d1d0913e8ab1ac052f31bea`. Seven universal executables, packaged MCP, and local replica checks passed. The canonical local app occupies 66,812 KiB and registers all three extensions. CleanOS verified removal of the temporary tools, build, test libraries, archives, superseded bundle and journal, estimated at 1,716,723,712 allocated bytes. The private side-by-side comparison was retained. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.271)

## Preview 272 foreground Tags picker

Commit `a07b243` aligns the lower edge and dark panel surface. In matched 1,280 × 800-point foreground windows, the Build 144 and Scrollable crops sampled at RGB 50 for the panel fill, 60 for the divider, and 65 for the first tag chip. The lower outline, caret, and shadow still differ. Focus, Return, and Escape passed in light and dark. A separate Preview 271 probe verified Down navigation and ruled out a reported Escape failure caused by the initial event injection. Live Build 144 arrow navigation remains open. The fixed one-Mac sample stays at 39/47 (83%). [Tags QA](docs/qa/visual-comparison.md#foreground-sidebar-tags-in-preview-272)

The 18,605,954-byte release matched independent GitHub and production updater downloads. SHA-256 `36c115cfbaaf5d9696c39833ab416fe453adbd220e2e278e18d78011a563246b`. Seven universal executables, packaged MCP, and local replicas passed. The canonical app occupies 66,812 KiB and registers all three extensions. CleanOS verified removal of the builds, disposable vault, test probes, archives, superseded bundle and journal, estimated at 690,597,888 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.272)

## Preview 273 Similar first-use cancellation

Commit `9cb98a3` keeps the initial opt-in provisional until a comparison succeeds. Cancel returns to **Turn on**, matching the recorded Build 144 setup outcome. A disposable native replay compared Preview 272 and the downloaded Preview 273 executable with a test-only delay before image lookup. A successful empty comparison displayed the empty state and kept Similar enabled on reopen. The fixed one-Mac sample stays at 39/47 (83%). [Similar setup QA](docs/qa/similar-inspector.md#first-use-cancellation-in-preview-273)

Two generated image controls agreed across CLI and MCP. Both rankers placed the unrelated candidate last in a mixed set and returned it when it was the only candidate. The tests did not establish an admission threshold for Build 144, so image scoring stays in place. [Synthetic controls](docs/qa/similar-inspector.md#synthetic-admission-controls-in-preview-273)

The 18,606,678-byte release matched independent GitHub and production updater downloads. SHA-256 `0e40cbcac70eb06c331596d72e9059d90642d4ac1f40d78d11feaeb9e4472f61`. Seven universal executables, packaged MCP, and local replicas passed. The canonical app occupies 66,812 KiB. CleanOS verified removal of the builds, fixture preferences, test vaults, generated images, archives, superseded bundle, and run journal, estimated at 756,277,248 allocated bytes. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.273)

## Preview 274 filter errors and dark Tags outline

Commit `6895ed4` matches 12 missing-tag and missing-Space error payloads across CLI Find, CLI List, and MCP Find in separate synthetic vaults. The two targeted Rust suites passed 62 tests. A fresh Rust Anything 5.1.1 run matched four expanded reads and zero complete responses. Build 144 matched four complete responses on self-replay. The sampled dark Tags lower edge matched Build 144 at RGB 111. The upper edge, caret, and shadow still differ. The fixed one-Mac sample stays at 39/47 (83%). [CLI and MCP QA](docs/qa/cli.md#missing-selectors-in-preview-274) · [Foreground Tags QA](docs/qa/visual-comparison.md#dark-tags-outline-in-preview-274)

The 18,593,451-byte archive matched independent GitHub and production updater downloads. SHA-256 `898b8bb34629834f91834f37860682f29f9f73eb012be933f4cfc839dba5f267`. All seven universal executables, packaged agent checks, and local replica checks passed on the extracted download. The canonical local app occupies 66,812 KiB and registers all three extensions. CleanOS verified removal of the compiler tools, build cache, synthetic libraries, superseded bundle, release copies, and temporary probes. Estimated allocated size was 2,404,823,040 bytes. The 56 KiB private comparison remains in `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.274)

## Preview 275 Author navigation and shortcut recording

Commit `ccf6d1e` keeps the highlighted Author row visible during keyboard navigation and outlines a shortcut while its recorder is open. The downloaded app scrolled to the 12th author and Return applied its filter. The light shortcut comparison matched the sampled horizontal border spans with a two-pixel difference at the top. Escape closed the recorder and preserved Command–1. Dark shortcut appearance, paired Author keyboard behavior, and the eight open fixed checks remain. The one-Mac sample stays at 39/47 (83%). [Author QA](docs/qa/visual-comparison.md#author-keyboard-scrolling-in-preview-275) · [Shortcut QA](docs/qa/provider-settings.md#recording-outline-in-preview-275)

The 18,607,360-byte archive matched independent GitHub and production updater downloads. SHA-256 `971b12143265905d9e0bf70367643cc4a750dcd1a557e8ccc6c34c7f9e1ae8b7`. All seven universal executables, packaged agent checks, and local replica checks passed. The canonical local app occupies 66,920 KiB and registers all three extensions. CleanOS verified removal of the disposable builds, test libraries, compiler tools, scripts, release copies, and superseded app, estimated at 1,711,300,608 allocated bytes. The private 12 KiB shortcut comparison remains in `qa-private/comparison/`. The active parent parity journal and macOS Notification Center's earlier browser reference remain tracked in their respective CleanOS tasks. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.275)

### CLI source checkpoint after Preview 275

Commit `a78d35f` matches repeated and conflicting pin filters in CLI Find and List. The source helper matched 72 Build 144 cases. All 32 CLI regression tests passed. The fix is on public main for the next release. CleanOS verified removal of its build, probes, and synthetic vaults, estimated at 1,196,494,848 allocated bytes. Both publisher legacy installer endpoints returned HTTP 429 without redirect on December 6. The local keychain still has zero valid code-signing identities. [CLI QA](docs/qa/cli.md#repeated-and-conflicting-pin-filters) · [Publisher migration guide](https://resurf.so/blog/migrate-from-resurf-1)

## Preview 276 Find and List filter diagnostics

Commit `b697daa` ships the pin-filter change and adds equivalent lifecycle flag handling. The downloaded helper matched Build 144 on 72 pin and 144 lifecycle comparisons. The lifecycle cases verified repeated flags, output channels, ordered diagnostics, and the expected active and deleted IDs. The source CLI and MCP suites passed all 64 tests. A fresh MCP discovery check matched the Build 144 Read tool's argument shapes, required URI, default size, bounds, and action hints. The fixed one-Mac sample stays at 39/47 (83%). [CLI QA](docs/qa/cli.md#repeated-and-conflicting-lifecycle-filters) · [MCP discovery QA](docs/reference-mcp-inventory.md#read-only-discovery-recheck)

The 18,610,065-byte archive matched the independent GitHub download and the production updater. SHA-256 `d06327494c67af52784fe60a2d3ff5883ee0cc650a4a05a46203f378da81b84b`. All seven universal executables, packaged agent checks, and local replicas passed. The canonical app occupies 66,936 KiB and registers all three extensions. CleanOS verified removal of the tool download, build cache, release copies, synthetic vaults, probes, and superseded preview, estimated at 2,394,718,208 allocated bytes. Free space increased by 2,081,196 KiB between measurements. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.276)

## Preview 277 formatted headings in note capture

Commit `70aa3b4` presents ATX headings while retaining the original Markdown in the editor and vault. The downloaded build's Heading 3 slash action showed the heading without the opening markers. A fresh helper read the exact saved Markdown. The AppKit fixture exercised caret placement, marker reveal, Unicode, undo and redo, fenced code, image paste, and highlight persistence. This matches the recorded Build 144 heading behavior. Broader rich editing and exact geometry remain open. The fixed one-Mac sample stays at 39/47 (83%). [Native note QA](docs/qa/text-highlight.md#live-heading-presentation-in-preview-277)

The 18,629,331-byte archive matched an independent GitHub download and the production updater. SHA-256 `761591a975251b1f513b9599a1ecc04ae6a672b091881179f22e31c906c5937c`. The seven universal executables, packaged agent checks, and local replicas passed. The canonical app occupies 66,980 KiB and registers all three extensions. CleanOS verified removal of the builds, compiler tools, probes, vaults, archives, and superseded preview, estimated at 1,800,626,176 allocated bytes. Available space increased by 1,656,480 KiB between the two measurements. The private 44 KiB note editor comparison remains under `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.277)

## Preview 278 inline bold and italic in note capture

Commit `4fc0f31` applies bold and italic from the keyboard and presents the styled runs during editing. Build 144 and the downloaded preview both displayed the two formatted spans after the same shortcut sequence, with no visible delimiters. The reference draft was cleared without saving. Scrollable's Rust Get returned the exact Markdown, and the native fixture passed nested emphasis, Unicode, escaped characters, code spans, selection, and prior heading and annotation checks. The fixture emitted two nonfatal AppKit glyph-index diagnostics. Overall note layout and other rich blocks remain open. The fixed one-Mac sample stays at 39/47 (83%). [Paired note QA](docs/qa/text-highlight.md#inline-emphasis-in-preview-278)

The 18,645,038-byte archive matched independent GitHub and production updater downloads. SHA-256 `58ae0e9876a3c7e30c6f1a99969ae897ebfee6fc464112f05f7fe838d40c71af`. All seven universal executables, packaged agent checks, and local replicas passed. The canonical app occupies 67,020 KiB and registers all three extensions. CleanOS verified removal of the builds, downloaded tools, probes, vaults, archives, and superseded preview, estimated at 1,842,884,608 allocated bytes. Available space increased by 1,709,956 KiB between measurements. The private 24 KiB inline comparison remains under `qa-private/comparison/`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.278)


## Preview 279 Library note composer

Commit `637197c` opens new Library notes in a document composer with a destination picker, Save, and a centered heading. The paired 1280 × 800-point light comparison matched the prompt's position at x=426, y=82. The title differed vertically by one point. The downloaded preview passed initial focus, typing, tag editing, Save, formatting visibility, and Escape. A fresh Rust helper verified the exact body, tag, and single saved capture. The reference draft was closed empty. Right-side controls and dark appearance remain open. The fixed sample stays at 39/47 (83%). [Note composer QA](docs/qa/text-highlight.md#library-note-composer-in-preview-279)

The 18,714,982-byte archive matched the independent GitHub download and the production updater. SHA-256 `e04a2bb3d88976c2595ce4a502c6c6c6b5047d802b598bfb32a18fbd8d989018`. Seven universal executables, packaged MCP, and local replicas passed. The canonical app occupies 67,352 KiB and registers three extensions. CleanOS removed and verified the owned tool download, compiler cache, archives, vaults, probes, and superseded preview, estimated at 2,010,705,920 allocated bytes. Available space increased by 1,847,104 KiB between measurements. The private comparison occupies 40 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.279)

A fresh CLI replay confirmed the conditional write difference. Build 144 accepted two edits with expected revision 1 and returned the second title at revision 1. Preview 279 accepted the first edit and rejected the second with exit 5, retaining the first title at revision 2. Scrollable keeps optimistic concurrency protection. [CLI QA](docs/qa/cli.md#versioned-capture-updates)


## Preview 280 Library note Markdown shortcuts

Commit `8745b99` adds the centered, scrollable Markdown shortcuts panel observed in Build 144. Its measured light appearance footprint was 420 × 546 points in both apps. Section spacing and glyph widths differ. The source and downloaded builds passed Escape, focus restoration, Heading 2, Paragraph, Numbered list, and exact saved Markdown. The AppKit fixture verified Unicode selection, inline code wrapping, and prior highlight coverage. Its two nonfatal glyph-index diagnostics remain reproducible. Build 144's adjacent AI, Assistant, and Info controls were checked without saving the reference draft. Their composer placement remains open, as does the paired dark appearance. The fixed sample stays at 39/47 (83%). [Native QA](docs/qa/text-highlight.md#markdown-shortcuts-panel-in-preview-280)

Rust Anything 5.1.1 replayed four synthetic CLI reads against Build 144 and Preview 279. All four expanded projections matched. Zero complete candidate envelopes matched. The installed Craft Anything CLI's fresh MCP handshake reported 0.6.1. The existing chat bridge reported 0.6.0. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison)

The 18,819,390-byte archive matched independent GitHub and production updater downloads. SHA-256 `504cb5e97574016bb56bef53a4a9151597719625e8dd320dc8c627339f5f00db`. Seven universal executables, packaged MCP, and local replicas passed. The canonical app occupies 68,364 KiB and contains all three registered extensions. CleanOS removed and verified the temporary tools, compiler cache, vaults, probes, archives, and superseded build, estimated at 1,968,914,432 allocated bytes. Available space increased by 1,812,244 KiB. The private side-by-side crop occupies 112 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.280)


## Preview 281 core inspiration milestone

The downloaded Preview 281 passed five workflow checks on this Mac:

1. Save image originals, a source URL and standalone notes in a Rust-backed vault, and organize them in Spaces.
2. Save a like, a dislike and a separate personal rationale on image captures. Recover both reasons through MCP Get.
3. Run the packaged local semantic ranker with a Space and preference filter. Retrieve a note by subject and an image by a phrase found only in its personal rationale.
4. Rank images with Vision and Composition. CLI and MCP returned identical results for both modes with both preference filters. Composition ranked the intended same-layout reference first on the synthetic liked slice. The separate held-out layout fixture scored 6/6 for Composition and 2/6 for Vision. Real-design style quality varies by corpus.
5. Resolve an ordered agent handoff containing source material, preference labels and both personal notes. The packaged MCP client simulation verified protocol discovery, source images and originals, and selection transport through both resource and tool reads.

This is **5/5** for the scoped core workflow. It uses separate semantic text and image similarity queries. Explicit preference labels filter retrieval, and the agent reads the user's notes when interpreting taste. A single blended score and learned taste profiles remain follow-up. The broader Build 144 checkpoint remains **39/47 (83%)**, including native workflows at **24/27 (89%)**, MCP at **4/4 sampled checks**, and CLI at **31/31 command leaves**. Exact screen and response parity, benchmark expansion, and the e-means evaluation are separate follow-up. [Agent workflow](docs/agent-guide.md) · [Style evidence](docs/qa/similar-inspector.md#preview-228-layout-relevance-replay) · [Acceptance sample](docs/qa/acceptance.md)

Release commit `aa27390` adds the note composer’s AI, Assistant and Info controls. A foreground run of the downloaded app verified the setup sheet, both side panels, the draft's details and exact Rust save readback. Build 144’s toolbar was inspected separately. Complete control placement and styling remain open. [Native QA](docs/qa/text-highlight.md#library-note-toolbar-in-preview-281)

The 18,868,730-byte archive matched independent GitHub and production updater downloads. SHA-256 `b7436bc76dbc795c48e76c3e4369216a2d6377c5d20c5d6873fecd98d1f282ed`. Seven universal executables passed strict verification. Packaged MCP and same-Mac replicas passed. The canonical bundle occupies 68,712 KiB and uses ad-hoc signing. The run kept a 12 KiB private toolbar crop with SHA-256 `609db04257ccbb82bd0d0e743b65047d118e273d0ad0eb2c0ec1ec5b19059353`. CleanOS verified removal of the builds, temporary tools, probes, vaults, archives, and superseded bundle, estimated at 1,976,119,296 allocated bytes. Available space increased by 1,843,524 KiB. The superseded parent orchestration journal was also removed. macOS Notification Center still holds one earlier browser localization resource in its 8 KiB task tree under `/private/tmp/ai-development/chrome-testing-1796359471427216000-16191-0`. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.281)


## Preview 282 note shortcut layout and MCP image status

Commit `f9465d5` aligns the note shortcut help with the retained Build 144 light appearance. In the 1280 × 800-point Library, Headings and Blocks moved from six and eighteen points high to zero and one point high. The public bundle verified Escape, editor focus, Heading 2, Save, and exact Rust readback. Shortcut glyphs and the scrolled dark state still need a paired comparison. [Native evidence](docs/qa/text-highlight.md#markdown-shortcuts-spacing-in-preview-282)

Eight imported image Reads matched Build 144 in exact MCP content, including status text, MIME and bytes. Both report 927 × 1200 for the stored PDF thumbnail at original size and return the same PNG with encoded dimensions 927 × 1199. The default preview label reports the encoded 927 × 1199 dimensions. This verifies the existing behavior in Previews 281 and 282. It leaves the broader MCP schema comparison open. The fixed acceptance sample stays at 39/47 (83%). [MCP replay](docs/qa/reference-image-context.md#imported-image-status-text-in-preview-281)

The 18,872,179-byte archive matched independent GitHub and production updater downloads. SHA-256 `5ea4f2ea42b23f4675a3201d3500cec5cd14886cd73211838e255be0c28789c9`. Seven universal binaries, packaged MCP, and local replicas passed. The canonical bundle occupies 68,740 KiB. CleanOS verified removal of the temporary compiler tools, builds, fixture vaults, probes, archives, replaced app and completed Babysitter journal, estimated at 1,868,767,232 allocated bytes. Available space increased by 1,722,540 KiB. The private 112 KiB comparison crop remains. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.282)


## Preview 283 inline code and strikethrough

Commit `b8a93fc` renders native monospaced inline code and strikethrough without their delimiters during note editing. The paired light draft matched Build 144's formatting behavior. The code highlight has square edges and less padding in Scrollable. The downloaded app accepted typed syntax and keyboard shortcuts and its Rust helper returned the exact Markdown for both replays. The AppKit fixture passed nested styling, Unicode, literal backticks, and the existing selection and annotation checks. Build 144's separate equals-delimited highlight remains open. The private paired crop has SHA-256 `82d43b3cd8694d8ae2b09ac246ab339ad954aeed0973d500d0d06ffe6a85738b`. The fixed acceptance sample remains 39/47 (83%). [Native evidence](docs/qa/text-highlight.md#inline-code-and-strikethrough-in-preview-283)

The 18,882,481-byte archive matched independent GitHub and production updater downloads. SHA-256 `2c0bd81eeb2feada65f185a4be213c18c30b054814591841c4ddbdd63a94ecd8`. Seven universal executables, packaged MCP, and local replicas passed. The canonical app occupies 68,776 KiB. CleanOS verified removal of compiler tools, builds, vaults, probes, archives, the replaced bundle, and the completed Babysitter journal, estimated at 1,760,968,704 allocated bytes. Available space increased by 1,611,964 KiB. The private comparison occupies 12 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.283)


## Preview 284 equals delimiters in the note editor

Commit `5e9aaab` hides paired equals in the live Library note editor. The 1280 × 800-point light comparison recognized the same two words in Build 144 and downloaded Preview 284. Preview 283 visibly showed the delimiters. Build 144's measured draft showed no colored fill, and the glyph widths still differ. The candidate Rust helper and a separate Build 144 CLI vault both preserved literal equals in saved Markdown. The native fixture passed Unicode, rich text, code, marker reveal, and imported annotation tests, with the existing nonfatal AppKit glyph-index diagnostics. The reader and its annotation offsets stay unchanged pending a paired saved-reader test. The private comparison has SHA-256 `137d16d23c36811a33279122b692aa0288e25097d547113e1830f9be80193f4a`. The fixed sample remains 39/47 (83%). [Native QA](docs/qa/text-highlight.md#paired-equals-in-the-library-editor-in-preview-284)

The 18,886,750-byte archive matched independent GitHub and production updater downloads. SHA-256 `b5500697574abce6cca24a148c80527f9b8909bf01e09915c3a08dbead434ae1`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 68,780 KiB. CleanOS verified removal of build tools, compiler outputs, drafts, fixture vaults, release copies, the replaced app, and the completed journal, estimated at 1,789,239,296 allocated bytes. Available space increased by 1,641,688 KiB. The private crop occupies 4 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.284)


## Preview 285 CLI triage and saved-reader follow-up

Commit `637907f` aligns Find and List triage parsing with Build 144. The downloaded CLI matched 320 invocations across both grouped commands and short aliases. It uses the last filter value, accepts `--triage=value`, and reports the allowed values with command-specific diagnostics and exit 2. CLI Update still accepts `archive`. The CLI and MCP Rust suites passed 65 tests. Release tag `v0.1.0-preview.285` points to `516ce94`. [CLI evidence](docs/qa/cli.md#triage-filters-in-preview-285)

Build 144 returned the exact Markdown for one new synthetic note in its QA library. The direct link and CLI Open caused the reference GUI to exit. The foreground Library also failed to expose its card. The note moved to recoverable Trash, leaving nine active items and 123 Trash items. The published Preview 284 reader exposed the literal equals in an isolated library. The paired reference reader remains open, so no reader styling or annotation anchor changed. The 36 KiB private candidate crop has SHA-256 `709d2b5f3f1a6c1b3013576eab77450523a284aeaed34076fae3bbf3cbf5bd54`. The fixed sample remains 39/47 (83%). [Reader evidence](docs/qa/text-highlight.md#saved-reader-follow-up)

The 18,892,293-byte archive matched independent GitHub and production updater downloads. SHA-256 `4abfe30a33fed560b283d0d625f88e246be8470b455216ad5a65402403be19c2`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 68,796 KiB. CleanOS verified removal of compiler outputs, temporary tools, fixtures, archive copies, the replaced bundle, and the completed journal. Estimated allocated size was 2,418,651,136 bytes, and available space increased by 2,114,004 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.285)

## Preview 286 Library note save shortcut

Release commit `ea6fd98` gives the Library note composer the same Command–Return save shortcut observed in Build 144. The downloaded app passed three foreground checks covering an empty draft, Return inserting a paragraph, and Command–Return saving one note with exact Markdown through Rust. Build 144 preserved paired equals and added a final newline on native save. Its GUI exited on Open again, leaving saved-reader appearance and annotation parity open. The fixed sample remains 39/47 (83%). [Native evidence](docs/qa/text-highlight.md#library-note-save-shortcut-in-preview-286)

The 18,911,797-byte archive matched independent GitHub and production updater downloads. SHA-256 `50e80c92cea40c5f3f2151224cbd5893b5303bd242afedd1921e95b5068a8632`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 68,796 KiB and registers three extensions. CleanOS verified removal of compiler outputs, CMake, the test vaults, scripts, archive copies, the superseded bundle, and the completed journal. Estimated allocation was 1,364,787,200 bytes. Available space increased by 1,244,148 KiB. The private synthetic crop occupies 24 KiB. Notification Center still maps a 96-byte localization resource in the earlier 8 KiB Chrome test tree. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.286)

## Preview 287 CLI filter and Date menu comparison

Release commit `803b91a` aligns inline flags, repeated option handling, and filter diagnostics for Find and List. The downloaded helper matched 1,538 of 1,568 projected Build 144 cases, up from 343 in Preview 286. All 30 remaining differences occur on bare `find` invocations routed through the older raw path. The CLI and MCP integration suites passed 81 tests. The one-Mac acceptance sample remains 39/47 (83%). [CLI replay](docs/qa/cli.md#type-tag-space-and-ordering-options-in-preview-287)

The reference Date submenu opened on hover. At the window's trailing edge, Custom range opened its calendar to the left and kept both parent menus visible. The sparse Starred view was sufficient to compare menu layout. A paired populated check still needs to verify the resulting range. The private reference crop occupies 156 KiB. [Native Date filter evidence](docs/qa/visual-comparison.md#calendar-date-filter-in-preview-185)

The 18,927,105-byte archive matched independent GitHub and production updater downloads. SHA-256 `d2e78b4d738b455bd4311df581338a8a70af517a77c9aab9ef281de90fc40885`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 68,796 KiB and registers three extensions. CleanOS verified removal of the compiler outputs, CMake, test vaults, probes, archives, superseded bundle, and completed journal. Estimated allocation was 1,294,737,408 bytes. Available space increased by 1,163,864 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.287)

## Preview 288 Library Date cascade

Release commit `4ef8763` opens the Date submenu and calendar beside their owning rows and keeps both parent menus visible. The downloaded app passed Escape, the inclusive December 3–5 range on six starred notes, and Today. Build 144 excluded its December 6 synthetic note from December 3–5 and included it in Today. The reference note moved to recoverable Trash. Calendar materials and label weights still differ, and Build 144 membership at the two custom endpoints remains open. The paired crop occupies 248 KiB. The fixed sample remains 39/47 (83%). [Paired Date evidence](docs/qa/visual-comparison.md#cascading-date-picker-in-preview-288)

The 18,974,161-byte archive matched independent GitHub and production updater downloads. SHA-256 `96319e41063efd6d8425567465d3e532082e169bff618472ee5e5a0e958775e8`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 69,136 KiB and registers three extensions. CleanOS verified removal of compiler outputs, CMake, vaults, probes, archives, the superseded bundle, and the completed journal. Estimated allocation was 1,351,049,216 bytes. Available space increased by 1,235,484 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.288)

## Preview 289 bare Find and mixed-media handoff comparison

Release commit `25c7934` resolves the 30 remaining filter cases from the Preview 287 matrix. The downloaded helper matched 1,568/1,568 projected Build 144 results across the tested commands and output modes, up from 1,538 in Preview 288. Bare successful calls keep their raw array. The CLI, MCP, and sort-history suites passed 85 tests. The one-Mac acceptance sample stays at 39/47 (83%). [CLI evidence](docs/qa/cli.md#bare-find-filters-in-preview-289)

Both native apps exported a synthetic note and the original PNG with identical image bytes. The question was in the receipt and the note was in the Markdown. Scrollable included both preference labels and rationales. Source order, composer layout, and the attachment record differ. The retained side-by-side crop occupies 112 KiB. The reference fixtures moved to recoverable Trash, restoring nine active and zero starred captures. A Build 144 native MCP selection link remains open. [Mixed-media evidence](docs/qa/reference-handoff.md#mixed-media-file-handoff-in-preview-289)

The 18,975,039-byte archive matched independent GitHub and production updater downloads. SHA-256 `cd8b88d2b8dc9790fa5f88dd22163a1bf0d85720ebe235e68860607ee8bde95a`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 69,172 KiB and registers three extensions. CleanOS removed the test build and vaults, export copies, CMake, archives, replaced app, and completed journal. Finder recreated a single `.DS_Store` during removal. The file and its owned scratch directory were removed and verified absent. Estimated allocation was 1,305,444,352 bytes. Available space increased by 1,199,608 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.289)

## Preview 290 handoff attachment metadata

Release commit `9f98864` exports originals under `attachments/` with a MIME type and a relative path in each source record. The downloaded app matched Build 144's attachment path, image MIME, and exact original bytes for a two-item synthetic selection. It retained both preferences and rationales. The media and agent fixtures passed, including the imported PDF original and rollback on a missing capture. Build 144 exported the second pair image-first in two runs. It exported the earlier pair note-first under Select All. Scrollable keeps display order while the reference rule remains open. [Mixed-media evidence](docs/qa/reference-handoff.md#attachment-metadata-and-connected-composer-in-preview-290)

The reference composer recognized a local read-only Claude Desktop handshake and changed its recipient to Full context. The menu still showed only Markdown and file export. The primary Open in Claude action was left unopened, so link generation and resolution remain unverified. The temporary connection record was removed and the previous records matched their original hashes. The reference returned to nine active and zero starred captures, with 129 in Trash. The private connected composer crop occupies 52 KiB. The fixed one-Mac sample remains 39/47 (83%).

The 18,973,742-byte archive matched independent GitHub and production updater downloads. SHA-256 `8cdcf14eb002e06c1cf354770cbdad01407dbb372cd0926fd272391d1e498729`. Seven universal executables, packaged MCP, and local replicas passed. The canonical bundle occupies 69,172 KiB and registers three extensions. The build, vaults, temporary exports, CMake, archives, superseded app, and completed journal were removed. Finder recreated a single `.DS_Store` during cleanup. The file and directory were removed and verified absent. Estimated allocation was 1,387,470,848 bytes. Available space increased by 1,275,864 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.290)

## Preview 291 native agent composer

Release commit `b10b34f` brings the capture preview, optional question, recipient, primary action, and alternate transports into the compact Send to Agent composer. Preview 291's foreground run verified Markdown copy, vault-scoped link resolution through CLI and MCP, exact PNG export, and the route to MCP settings. The private paired crop occupies 96 KiB. Build 144 recipient connection status, menu contents, and successful native MCP link resolution remain open. The scoped sample stays at 39/47 (83%). [Paired composer evidence](docs/qa/reference-handoff.md#compact-composer-in-preview-291)

A separate replay used the downloaded helper with three synthetic images and one link in a disposable Space. Semantic MCP queries found the link via `bike` in its separate rationale and `sofa` in its saved article. CLI and MCP image similarity both returned the requested Like or Dislike group for the same image anchor. The identical image bytes controlled the preference filter. The CLI and MCP handoff returned the same ordered Markdown with the source URL, both rationales and both preference labels. The replay vault was removed and verified absent. The next ranking comparison needs a ready Build 144 index and fixed note bytes while the surrounding corpus changes. The current ranker stays in use because the tested cutoff also drops expected matches. [Build 144 ranking evidence](docs/qa/semantic-corpus.md#candidate-score-comparison-across-both-corpora)

The 19,042,801-byte archive matched separate GitHub and production updater downloads. SHA-256 `60043460e68fb232afc5a9a90b66c01fcca01ea79d5b41b50e8c8b1366248d4f`. Seven universal executables passed strict verification. The downloaded package passed MCP and local replica checks. The canonical app at `dist/Scrollable.app` occupies 69,596 KiB and registers three extensions. CleanOS verified removal of temporary tools, builds, vaults, exports, screenshots, archives, the superseded app, and the completed orchestration journal. Estimated allocation was 1,449,410,560 bytes. Available space increased by 1,310,816 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.291)

## Preview 292 active rationale search and relevance order

Release commit `98e717a` uses original imported creation milliseconds within CLI and MCP Find relevance groups. Build 144 Get and Find confirmed that a separate personal rationale stays distinct from the original body and participates in lexical retrieval. The downloaded helper matched 39/39 ordered Build 144 projections on each Find surface. The older `capture search` projection matched 21/21 on the same fixtures. A regression checks the CLI cursor crossing two imports in the same second. All 55 focused Rust tests passed. The fixed acceptance sample stays at 39/47 (83%). These scenarios add lexical coverage alongside the open paired semantic ranking check. [Paired search QA](docs/qa/search-ranking.md#active-rationale-search-in-preview-292)

The 19,041,806-byte archive matched separate GitHub and production updater downloads. SHA-256 `9681fc0d6488d37ff056b639523914be1fb3cb38d56656655f9100b8737ee0ea`. Seven universal executables passed strict verification. The downloaded package passed MCP and local replica checks. The canonical `dist/Scrollable.app` occupies 69,580 KiB and registers three extensions. CleanOS removed the owned builds, fixtures, temporary tools, archives, superseded app, and completed and abandoned orchestration files. Estimated allocation was 2,160,644,096 bytes. Available space increased by 1,855,792 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.292)

## Preview 293 light Quick Search shadow

Release commit `5f56bea` reduced the light panel's exterior shadow alpha error against retained Build 144 captures from 2.427 to 1.147 on a 0–255 scale. The downloaded foreground app reproduced the samples and passed initial focus, Escape to clear, and Escape to close. Dark centerline alpha matched the previous preview. The remaining shadow tail, icon and type differences are open. The private three-way crop occupies 52 KiB. The fixed sample stays at 39/47 (83%). [Visual comparison](docs/qa/capture-comparison.md#light-quick-search-shadow-in-preview-293)

The 19,044,300-byte archive matched independent GitHub and production updater downloads. SHA-256 `49cecec852ac6626acd6e3b26347756a4d5763de12c692318f44b0e0cc9a4c47`. Seven universal executables, packaged MCP, and local replica checks passed. The canonical `dist/Scrollable.app` occupies 69,608 KiB and registers three extensions. CleanOS removed the builds, test processes and vaults, measurements, temporary tools, archives, superseded app and completed orchestration files. Estimated allocation was 1,622,904,832 bytes. Available space increased by 1,406,432 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.293)

## Preview 294 inline capture notes

Release commit `ea666b3` replaces the personal-note popover with an inline Info card and a shared draft in the expanded Note pane. Build 144 and Scrollable saved via Command–Return and Escape, kept a draft after clicking elsewhere, and cleared the note without altering the source quote. The downloaded app repeated expansion with uncommitted text and recovered the source, separate rationale and explicit Like through MCP Get. The 88 KiB private crop shows the remaining difference in card placement. Matching the surrounding Info controls and the reference transition into the reader remain open. The paired acceptance sample stays at 39/47 (83%). The reference test quote was unpinned and returned to recoverable Trash. [Paired note QA](docs/qa/user-note.md#build-144-info-note-workflow)

The 19,117,414-byte archive matched independent GitHub and production updater downloads. SHA-256 `4bdf441caa32b4cd3a12f7e184d58727600ec11be1e32330d6ddec73f42d5a34`. Seven universal executables, native media and agent fixtures, packaged MCP, and local replicas passed. The canonical `dist/Scrollable.app` occupies 70,024 KiB and registers three extensions. CleanOS removed the temporary tools, app copies, vaults, logs, archives, superseded app and completed orchestration files. Estimated allocation was 1,661,882,368 bytes. Available space increased by 1,522,256 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.294)

## Preview 295 expanded note and source reader

Release commit `d084b2b` places the selected source in the reader when a personal note expands. Build 144 and the downloaded app saved via Back, Escape and Close. Back and Escape restored Info. Close hid it. Both kept the source visible. Scrollable reopened Info and returned to Starred with the same selection. MCP Get returned the unchanged quote, its separate note and its Like. The 84 KiB private crop records the paired state. Other media and exact inspector styling remain open. The reference quote was cleared, unpinned and returned to recoverable Trash. The fixed sample stays at 39/47 (83%). [Paired navigation QA](docs/qa/user-note.md#expanded-note-navigation-in-preview-295)

The 19,185,993-byte archive matched the GitHub and production updater downloads. SHA-256 `40c02128a12aa889be9c6d6b48d1a138c8b28849a8198327acad45a188f81a92`. Seven universal executables, native media and agent fixtures, packaged MCP and local replica checks passed. The canonical `dist/Scrollable.app` occupies 70,272 KiB and registers three extensions. CleanOS removed the temporary tools, apps, compiler outputs, vault, archives and orchestration files. Estimated allocation was 1,784,778,752 bytes. Available space increased by 1,638,204 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.295)

## Preview 296 capture Info inspector

Release commit `dfe5ce3` aligns the Capture Info structure with Build 144 and retains explicit Like and Dislike for agent context. The paired quote crops put the personal note card one scaled pixel apart. Metadata rows and footer controls still differ. The downloaded app passed title editing, Like and Dislike, Details collapse and reopen, and Close. MCP Get preserved the original quote and its separate rationale. The fixed acceptance sample stays at 39/47 (83%). The private crop occupies 128 KiB and has SHA-256 `db671e5191fbc12335d5b01b0cd0370594da9fae0c3ddaa77dd54635e5aaa9e1`. [Paired Info QA](docs/qa/user-note.md#capture-info-layout-in-preview-296)

The 19,291,343-byte archive matched independent GitHub and production updater downloads. SHA-256 `83febfb6935ec97bf34122137d82c0a77002e3b6c55aefe37d7c86d11d910ddc`. Seven universal executables passed strict verification. Packaged MCP and same-Mac vault replicas passed. The ad-hoc-signed canonical `dist/Scrollable.app` occupies 70,840 KiB. CleanOS verified removal of the owned builds, vaults, tools, archives, and completed orchestration journal. Estimated allocation was 1,990,807,552 bytes. Available space increased by 1,763,708 KiB. The earlier 8 KiB browser test tree remains open in macOS Notification Center. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.296)

## Preview 297 independent source and note embeddings

Preview 296 returned no semantic result for `bike` when the source body used `bicycle` and an unrelated personal note filled the shared text limit. Release commit `64c6d0e` gives the original body and the personal note independent 3,840-character inputs. Native and agent ranking consider a relevant passage separately when shortlisting captures with personal notes. The vault schema stays at its existing version.

The GitHub-downloaded Preview 297 passed the five core workflow checks. A disposable Space contained source images, a link with a saved article, and a standalone note. CLI and MCP meaning search found the source by `bike`. MCP found a liked image by `dinner` from `supper` in its long rationale and a disliked link by `sofa` from `couch` in its article. Vision and Composition agreed across CLI and MCP for both preference filters. The agent session resolved the ordered handoff with the source URL, image, personal notes, and preferences. All 14 focused Rust tests and the native semantic fixture passed. The paired semantic fixture matched 11/11 complete-note counts and 5/6 counts from the fixed native corpus. The broader acceptance sample stays at 39/47 (83%). [Meaning search QA](docs/qa/semantic-native.md) · [Agent workflow](docs/agent-guide.md)

The 19,288,683-byte GitHub and production updater downloads matched by SHA-256 `7ed67d84d32fb70aa7ad0abaac6dd2ede5b0d3d14c1075fd2747fe2e4b6e4330`. Seven universal executables passed strict verification. Packaged MCP and same-Mac replicas passed. The ad-hoc-signed canonical `dist/Scrollable.app` occupies 70,856 KiB. CleanOS removed the owned tools, builds, test vaults and caches, archives, superseded app, and orchestration files. Estimated allocation was 1,816,743,936 bytes. Available space increased by 1,508,396 KiB. The earlier 8 KiB browser test tree remains open in macOS Notification Center. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.297)

## Preview 298 Capture Info device and footer

Release commit `b744e1e` places the saved device between Type and Created. The Build 144 quote and the downloaded candidate show the same row order. Both show Copy and Finder on the left. Scrollable keeps Like and Dislike in its circular footer controls. Its header menu, section spacing and Finder destination for captures without files still differ. The foreground run verified the row, footer controls, Like persistence, and creation of a new capture with the Mac's configured name. CLI and MCP Get returned the same stored label. The private paired crop occupies 88 KiB and has SHA-256 `b719542bb0ab85981c8ea31f4d1d036cc3b3568863068987257f4a79f1c2855c`. The fixed acceptance sample stays at 39/47 (83%). [Paired inspector QA](docs/qa/user-note.md#device-and-footer-in-preview-298)

Schema 37 stores capture origin and can read it from an existing Resurf import receipt. CSV transfer and upgraded replicas carry known labels. The Rust run passed 63 tests with three opt-in cases ignored. The downloaded app passed packaged MCP and same-Mac replica checks. All seven universal executables passed strict verification. The 19,320,892-byte archive matched the GitHub and production updater downloads by SHA-256 `7ac309543c53f54f334fc5e29ef7dd22735382d91f6f95dd1059d72993342e93`. The canonical `dist/Scrollable.app` occupies 70,956 KiB. CleanOS verified removal of the builds, temporary apps, tools, vaults, archives, and orchestration files. Estimated allocation was 1,861,259,264 bytes. Available space increased by 1,565,808 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.298)

## Preview 299 populated Capture Info membership

Release commit `3ea6ba5` renders Space and tag memberships as removable chips and opens searchable pickers from the section controls. Both apps toggled an existing Space and tag without closing the picker. Adding a Space preserved Inbox state. The downloaded preview also created and attached a new Space and tag from search and removed memberships inline. The Build 144 fixture returned to recoverable Trash with its original unpinned and unfiled state. Popover placement, spacing, and recent-item history still differ. The fixed sample stays at 39/47 (83%). [Paired inspector QA](docs/qa/user-note.md#populated-space-and-tags-in-preview-299)

The private populated crop occupies 116 KiB and has SHA-256 `12b2a4ace7714753ac5bfc00109ea463709effa53f5528e02ccd79f097427ec0`. The paired picker crop occupies 296 KiB and has SHA-256 `a3c8ee6a75ffe04ece91ed2dbe8da3b174a49614f37ed97f050dd865d153d744`. The Rust run passed 32 tests, including older-schema fixtures corrected for schema 37. Seven universal executables passed strict verification. The downloaded app passed packaged MCP and same-Mac replicas. The 19,423,814-byte archive matched GitHub and production updater downloads by SHA-256 `a594ef095676a75ae27daeaf6451ac348e621870aac71c45eb1aa036b3e450ba`. The canonical `dist/Scrollable.app` occupies 71,464 KiB. CleanOS removed the owned builds, test apps, vaults, tools, archives, and orchestration files. Estimated allocation was 1,612,468,224 bytes. Available space increased by 1,345,048 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.299)

## Preview 300 Capture Info header and picker placement

Release commit `1fde718` moves Capture Actions to the Library toolbar and adjusts the Info header, section insets, and footer. In the 255 × 800-point crops, the vertical difference from Build 144 fell from 14 to 2 points for Space, 18 to 6 for Tags, and 22 to 10 for Details. The downloaded build kept Capture Actions available with Info open and closed, switched to Similar and back, fit the 830-point window, and applied a Space from the open picker without changing Inbox status. The expanded-note action path, exact popover styling, and remaining metadata and comments controls stay open. The fixed sample stays at 39/47 (83%). [Capture Info QA](docs/qa/user-note.md#capture-info-alignment-in-preview-300)

The private geometry crop occupies 116 KiB and has SHA-256 `096e10e6b15ccaef232482a45f500cda58d0d7efa463a606bd0b78ddb0370213`. The paired picker crop occupies 284 KiB and has SHA-256 `854d0709a4cd9d85d7761fed2854cb29be13d6727c98b0cd37f0a6ef5204cff5`. Seven universal executables passed strict verification. Packaged MCP and same-Mac replicas passed. The 19,483,326-byte archive matched the GitHub and production updater downloads by SHA-256 `f6fc8282a9e953f2d4d32ece9c08c4f60f110acd425a176462edfb2ae4b52932`. The canonical `dist/Scrollable.app` occupies 71,800 KiB. CleanOS removed the owned builds, vaults, tools, archives, superseded app, and orchestration files. Estimated allocation was 1,585,557,504 bytes. Available space increased by 1,318,228 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.300)

## Preview 301 Capture Info source and comments

Release commit `fd2f261` adds the Updated row, inline source URL editing, and a comment composer. Both apps saved the synthetic quote's source and comment. The downloaded Scrollable build rejected a non-web URL, cleared the saved source without altering the quote, and returned the comment, source URL, personal note, and preference together through MCP Get. The Build 144 fixture returned to recoverable Trash with test edits removed. The two light inspector crops still differ in section spacing, local file controls, and the footer. Comment editing and removal controls remain open. The private crop occupies 100 KiB and has SHA-256 `0956a04c88b7be42064d4fe4a40f5c5b3e3cf0456876619b6fe30111e3d9685f`. [Paired inspector QA](docs/qa/user-note.md#source-and-comments-in-preview-301)

The downloaded build passed the five core workflow checks. A synthetic Space held images, a link with an offline article, a note, and a generic file whose saved original matched the input bytes. Apple semantic search through CLI and MCP found `bike` and `sofa` in the article and `dinner` in a separate image rationale. CLI and MCP agreed on the Vision and Composition result order for each preference filter. Composition ranked the matching layout first on the synthetic liked slice. MCP Get and the ordered selection resource retained the source URL, file reference, likes and dislikes, and personal rationales. The broader Build 144 sample stays at 39/47 (83%). These checks cover the released workflow. Real-design style ranking and the reference meaning-search difference remain open. [Agent workflow](docs/agent-guide.md) · [Style evidence](docs/qa/similar-inspector.md#preview-247-real-poster-palette-and-publisher-controls) · [Acceptance sample](docs/qa/acceptance.md)

The Rust run passed 38 focused tests. The 19,595,064-byte archive matched the GitHub and production updater downloads by SHA-256 `974356c092c78eab8f0e3506ab7e92428403e37c712852bfa842c644d97d5405`. All seven universal executables passed strict verification. Packaged MCP and same-Mac replicas passed. The ad-hoc-signed canonical `dist/Scrollable.app` occupies 72,324 KiB. CleanOS verified removal of the owned builds, disposable vaults, download copies, tools, completed orchestration files, and superseded app. Estimated allocation was 1,681,018,880 bytes. Available space increased by 1,411,448 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.301)

## Preview 302 local original details and source keyboard behavior

Release commit `fcbd88a` adds the Build 144 **On this Mac** controls for readable managed originals and uses Return to save and Escape to cancel an inline source edit. The public download exposed the original path and Finder actions. Keyboard replay rejected an invalid address, saved and cleared a valid source, and preserved the original bytes and Like. Text captures stored in SQLite have no local original row. The private candidate crop occupies 48 KiB and has SHA-256 `20f93557a2341c4c2bcc54729166ace308f114d919bd95eb2e679fa974f1e53a`. Exact paired geometry, path action results, and comment editing and removal remain open. The fixed sample stays at 39/47 (83%). [Inspector QA](docs/qa/user-note.md#local-originals-and-source-editing-in-preview-302)

The 19,609,265-byte archive matched independent GitHub and production updater downloads by SHA-256 `8fa1dc6a678101a8195294e6f02e48a0b834603655aeec61bf3c60dff95374bb`. Seven universal executables, packaged MCP, and same-Mac replica checks passed. The canonical `dist/Scrollable.app` occupies 72,380 KiB. CleanOS verified removal of the owned build, test app copies, vaults, tools, archives, superseded app, and completed orchestration files. Estimated allocation was 765,308,928 bytes. Available space increased by 710,012 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.302)

## Preview 303 Capture Info comment actions

The Build 144 comment menu exposed Copy and Delete. Delete removed the selected comment immediately. A single click and the menu exposed no edit action. Release commit `6316a3a` adds both actions to the native Scrollable menu and Accessibility. The downloaded app copied the exact text and deleted one comment while preserving a second comment, a highlight, the separate rationale, and Like. MCP Get reflected the change. A Rust RPC control rejected a stale deletion after a concurrent edit and removed the text from keyword search after a valid deletion. The paired crop occupies 124 KiB and has SHA-256 `4be9c4db8320ee5ff9a9f04d79eab5ada9e5355aebe17804c1a6211be0b5a0cd`. Popover dimensions, color, and inspector spacing still differ. The fixed sample remains 39/47 (83%). [Comment QA](docs/qa/user-note.md#comment-actions-in-preview-303)

The 19,625,967-byte archive matched independent GitHub and production updater downloads by SHA-256 `f118ae6358f2577be58beb6c000c0da6b1999b31199009bdc3cfbc9f9c1ce3c7`. Seven universal executables, packaged MCP, and same-Mac replica checks passed. The canonical `dist/Scrollable.app` occupies 72,540 KiB. CleanOS verified removal of the owned builds, vaults, tools, archives, replaced app, and completed run files. Estimated allocation was 769,585,152 bytes. Available space increased by 714,108 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.303)

## Preview 304 first-run window and foreground tutorial

Release commit `9a00212` fills the 820 × 580-point onboarding window on every page. Preview 303 left a 32-point strip on four paired screens. Preview 304 puts the measured primary control fill at rows 514–551 on all five noncommercial screens, matching the retained Build 144 screenshots. The downloaded app exercised all six tutorial lessons, Command–Shift–C, Escape, Next, permission status, AI and community skips, and opening an empty local vault. Build 144's Window → Welcome to Resurf action opened the trial page. It provided no route back to its capture tutorial, so the live paired check and the 39/47 (83%) fixed sample stay unchanged. The private five-screen image occupies 388 KiB and has SHA-256 `210296c69c6449ae2cc59ead69b5289cd03d0a4a9ddc856b73dffa7a6a665a07`. [First-run QA](docs/qa/capture-tutorial.md#preview-304-foreground-onboarding)

The 19,625,953-byte archive matched independent GitHub and production updater downloads by SHA-256 `e38e8aa7f07bd6762cd838c043bc5805ed7cefc28d1c12dfda3c6d80f2762f6a`. Seven universal executables, packaged MCP, and same-Mac replica checks passed. The canonical `dist/Scrollable.app` occupies 72,540 KiB. CleanOS verified removal of the owned builds, downloaded copies, disposable libraries, tools, archives, superseded app, and completed run files. Estimated allocation was 868,831,232 bytes. Available space increased by 811,160 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.304)

## Preview 305 Voice settings and generated reader verification

Release commit `b131d11` aligns Voice settings artwork and Download typography and uses the library's display type names in Capture Info. Build 144 measured the Download target at 85.5 × 30 points against Scrollable at 86 × 30. The downloaded app imported a generated WAV as Voice Note, preserved the original bytes, showed the separate Transcript and Notes tabs, and returned both texts over MCP. Build 144 validated WAV and AAC Voice Note CSV rows but failed to import them. It also failed to import the ordinary Audio CSV control. Its public file command accepted the same AAC as Audio. Public Trash returned that test capture to recoverable Trash. The two microphone checks remain open, and the fixed sample stays at 39/47 (83%). The private comparison occupies 136 KiB and has SHA-256 `dda47223612816bf831a0d7408add1209285503c34a15c633a3d7e132c27cf6c`. [Voice QA](docs/qa/voice-capture.md#generated-voice-fixtures-in-preview-305)

The 19,625,838-byte archive matched independent GitHub and production updater downloads by SHA-256 `ae52f5eb013e8c45962572ce2ae99b2934c98acb31a0c5db91188168911607b8`. Seven universal executables, packaged MCP, and same-Mac replica checks passed. The canonical `dist/Scrollable.app` occupies 72,540 KiB. CleanOS verified removal of the owned build outputs, generated audio, disposable libraries, archives, superseded app, and completed run files. Estimated allocation was 769,957,888 bytes. Available space increased by 714,472 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.305)

## Preview 306 native What’s new and update check

Release commit `331ea40` opens **What’s new** as a native sheet from the Library workspace menu. The Build 144 sheet and the downloaded Scrollable build both show a release date, heading, changes, and an **Open full changelog** action. The downloaded app read its own published notes, dismissed the sheet with Escape, and showed the correct current build in Check for Updates. Scrollable uses the published release text. Build 144 groups changes with category badges. The preview explains ad-hoc signing before download. A signed restart and automatic installation remain open, and the fixed sample stays at 39/47 (83%). The private comparison occupies 156 KiB and has SHA-256 `77e43b26ac300ed5f7caf6c394fe7da81f9ea3bd48bc2d9a71179d0d3f1ff7b3`. [Update QA](docs/qa/updates.md#whats-new-in-preview-306)

The release parser and download fixtures passed. The 19,680,549-byte archive matched independent GitHub and production updater downloads by SHA-256 `29bd151fd424a5961db769cc0c95dc1426f2a31b2bb7f217ebed1903a7482979`. Seven universal executables, packaged MCP, and same-Mac replica checks passed. The canonical `dist/Scrollable.app` occupies 72,864 KiB. CleanOS verified removal of the owned builds, vaults, fixture server files, archives, superseded app, and completed run files. Estimated allocation was 767,885,312 bytes. Available space increased by 712,504 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.306)

## Preview 307 agent context and core release verification

Release commit `01f9bba` displays the selected library's live MCP status in **Send to Agent**. The downloaded app reported disconnected, connected, and status unavailable, then recovered. A separate vault's active MCP client did not change the label. The composer retained Markdown as the default in both connection states and dismissed with Escape. Build 144 identifies the selected Claude recipient specifically. Scrollable reports the active library because its status API counts sessions by vault. A successful Build 144 native selection link and the remaining recipient and menu comparisons are open. The fixed one-Mac sample stays at 39/47 (83%). [Handoff QA](docs/qa/reference-handoff.md#library-mcp-status-in-preview-307)

The downloaded build found `bike` and `sofa` in a saved reader article and `dinner` in a separate rationale through local semantic search. CLI and MCP both returned the rationale match. Apple Vision and Composition returned the same image IDs across both interfaces with Like and Dislike filters. In the unfiltered synthetic layout test, Composition ranked the vertically divided reference ahead of the horizontal control. Packaged tests also passed capture context, original images, ordered handoff, and same-Mac replication. The core milestone stays at 5/5. Held-out design-style ranking and the remaining reference semantic mismatch stay open. [Packaged core evidence](#preview-301-capture-info-source-and-comments) · [Acceptance sample](docs/qa/acceptance.md)

The 19,698,305-byte archive matched independent GitHub and production updater downloads by SHA-256 `6197c8a24c47aaba4ab3be4de3853fcfaf564636faa25c057af3f562fdc64bd1`. All seven universal executables passed strict signature verification. The ad-hoc-signed canonical `dist/Scrollable.app` occupies 72,952 KiB. CleanOS verified removal of the owned builds, fixtures, scripts, archives, superseded app, and orchestration files. Estimated allocation was 529,592,320 bytes. Available space increased by 498,984 KiB during removal. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.307)

## Preview 308 recipient-specific agent context

Release commit `e2c18e6` matches the reference's recipient-specific **Full context** state for a recognized client connected to the selected vault. The documented behavior uses an MCP link by default for that recipient. An unrelated client in the same vault and Claude in a separate vault both leave the draft in text mode. The downloaded preview exercised those controls, the draft format override, and a native copied link that resolved the same capture and preference through CLI and MCP. The green indicator failed to render in the connected screenshot because the menu's native label omitted its overlay. The retained Build 144 screenshot shows that indicator. A successful native Build 144 selection link remains unverified. The fixed one-Mac sample stays at 39/47 (83%). [Handoff QA](docs/qa/reference-handoff.md#recipient-specific-context-in-preview-308) · [Resurf send guide](https://resurf.so/guides/send-to-agent)

All 31 Rust MCP integration tests passed, along with the native agent and media fixtures. The 19,707,681-byte archive matched independent GitHub and production updater downloads by SHA-256 `484cd3974081bdd47a6070fc29427ea159d2561ffc9515ee574a059eb96bfc4a`. All seven universal executables, packaged MCP, and same-Mac replicas passed verification. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.308)

## Preview 309 connected recipient indicator

Release commit `286999d` moves the green connection dot onto the recipient control so it renders on macOS. The downloaded app reproduced the selected-vault state transitions and native copied-link readback, then showed the green dot in a connected screenshot. The retained Build 144 image shows the same status affordance. The glyph, sheet proportions, alternate menu, and selection count differ in the paired crop. The crop occupies 128 KiB and has SHA-256 `53d7574cc0377c4343dcb5e9f77fb1495a7699b9bf197892a896bbc8afca0e0a`. The fixed one-Mac sample stays at 39/47 (83%). [Native handoff QA](docs/qa/reference-handoff.md#connection-indicator-in-preview-309)

The 19,707,575-byte archive matched independent GitHub and production updater downloads by SHA-256 `5dc7351116069b079a517199fede7177fbb13e7d9e31255721b264b37b1f019c`. All seven universal executables passed strict verification. Packaged MCP and same-Mac replica checks passed. The canonical ad-hoc-signed `dist/Scrollable.app` occupies 72,920 KiB. CleanOS verified removal of task-owned builds, vaults, test scripts, archives, and run files. Available space increased by 1,995,400 KiB during removal. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.309)

## Preview 310 external agents and handoff menu

Release commit `e2fbf7e` removes in-app agent chat, its shortcut, and its setup toggle. Existing conversation records stay in the vault. A synthetic exchange written with the prior preview remained readable through the Rust recovery RPC. The downloaded build retained the Library Inspector, AI Actions, and external MCP. Request and response fixtures passed for all five optional AI providers.

The native **More ways to send** menu matches the two observed Build 144 actions in connected and disconnected states. Scrollable retains link copy and the draft-format switch in the recipient menu. The local UI test opened and canceled file export, copied Markdown, toggled the draft format, and resolved a copied selection link through CLI and MCP with its personal note and Like. The retained side-by-side crop occupies 80 KiB and has SHA-256 `ccd8d520b7a2eff2780480153b9c3b3d5997b6ae0b13477e0d7954bfdf198d3f`. Popover treatment and sheet geometry still differ. The one-Mac acceptance sample stays at 39/47 (83%). [Handoff QA](docs/qa/reference-handoff.md#two-action-send-menu-in-preview-310)

The 19,438,949-byte archive matched independent GitHub and production updater downloads by SHA-256 `9ab5b9456f5a6eef4f40a045068604f3be215fcded6cb20fe3d74bb3ab4771aa`. All seven universal executables, packaged MCP, and same-Mac replicas passed. The canonical ad-hoc-signed `dist/Scrollable.app` occupies 71,744 KiB. CleanOS verified removal of owned builds, test vaults, scripts, archives and completed run files. Available space increased by 628,160 KiB during removal. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.310)

## Preview 311 shared image notes and external agents

Release commit `6b27cc6` focuses the build on the shared inspiration library and external agents. The native Info editor uses the existing capture note with version checks. An image keeps the same note and Like or Dislike preference in every project Space. No placement-note schema was needed. The release removes automatic AI enrichment, voice recording and transcription, standalone color capture, social-photo extraction, and in-app playback. Existing captures, transcripts and original files remain readable. Safari, Chromium, Share, the desktop widget, import, backup, shared-folder sync, and updates remain available.

The downloaded build saved 50 synthetic images, filed one image in two Spaces, retrieved its general note with CLI and MCP, found the note by meaning in both Spaces, and returned the image in a liked Composition search. The same note appeared in the agent handoff. The native media fixture exercised editing and stale-write protection. Settings navigation, the bundled MCP connection test, browser capture routes, and same-Mac replicas passed. This checkpoint covers the core workflow. The historical paired sample remains 39/47 (83%) for Preview 310. Side-by-side screen verification and Build 144 benchmarks were outside this release check. [Packaged agent replay](scripts/test-packaged-agent.py) · [Style-ranking evidence](docs/qa/similar-inspector.md)

The 16,707,518-byte archive matched the independent GitHub and production updater downloads by SHA-256 `7bf6b0f3fd960429baba93aad5d1b443e68dffdf50549fa296714b7ec98e10a7`. All seven universal executables passed strict verification. All three extensions registered from the canonical ad-hoc-signed `dist/Scrollable.app`, which occupies 61,752 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.311)

CleanOS verified removal of the Preview 311 builds, test data, compiler caches, archives, and orchestration files. Available space increased by 1,582,800 KiB during cleanup. A previous browser fixture still has an 8 KiB directory held open by macOS Notification Center. [Browser test cleanup](browser/QA.md#headed-chrome-for-testing-toolbar-check)

## Preview 312 composer proportions and live Codex MCP

Release commit `40b3f21` reduces the connected composer width by 24 points, adds 12 points of vertical space below the question, and narrows the two-action popover by 12 points. The private 96 KiB comparison shows closer outer proportions against the retained Build 144 capture. The recipient glyph and active-row decoration differ. Both popover actions and the connected status were verified in the packaged native view. [Native comparison and screenshot checksum](docs/qa/reference-handoff.md#composer-proportions-and-installed-mcp-clients-in-preview-312)

The actual Codex client discovered the packaged MCP tools and returned the expected note, preference-filtered result, and ordered handoff. Claude Code connected to Preview 311 from a temporary setup. Antigravity's global management command did not list the workspace server, so session discovery remains unverified. The 50-image core replay and same-Mac replicas passed in the independently downloaded package. The historical 39/47 paired acceptance score has no new passes from this narrow visual comparison. [MCP client evidence](docs/qa/reference-handoff.md#composer-proportions-and-installed-mcp-clients-in-preview-312) · [Antigravity configuration](https://antigravity.google/docs/mcp/?tab=cli)

The 16,708,329-byte archive matched independent GitHub and production updater downloads by SHA-256 `68c5aed1c66614fe5129dd16ef49edb10d655737030aeca72cf28bd5ad659f31`. All seven universal executables and three extension registrations verified. The canonical local bundle at `dist/Scrollable.app` occupies 61,768 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.312)

CleanOS verified removal of the build and test vaults, client configs, scripts, caches, archives, and orchestration files. Available space increased by 1,105,648 KiB during cleanup. The earlier 8 KiB browser fixture is still held by Notification Center.

## Preview 313 direct project queries and native capture

Release commit `d217c84` replaces the native handoff composer with **Copy Space ID** in the Space context menu. Users paste the ID into their connected client's chat or project instructions. The foreground native menu copied the exact ID, and the real Codex client used it to find the synthetic project capture, its saved note, and its Like. The packaged replay queried 50 references across two Spaces by ID, including after a rename. Duplicate Space labels remained isolated. Existing selection links kept their CLI and MCP behavior. [Agent guide](docs/agent-guide.md)

Safari and Chromium extension surfaces are deferred. Settings retains Copy Hint and MCP setup. The final candidate saved a direct native link with its exact URL. The old Chrome extension URL opened no draft. The browser probe stopped when the scope changed. The native media fixture passed file capture, screenshot review, and ordinary clipboard context. The historical paired sample stays at 39/47 (83%). [Browser QA](browser/QA.md)

The 16,341,184-byte archive matched independent GitHub and native updater downloads by SHA-256 `7bc0dc3a468d94500a8c178f2803467703b77c17a0745f3c9d2cc740fd9b74ba`. Six universal executables, packaged MCP, and same-Mac replicas passed. Share and WidgetKit registered from `dist/Scrollable.app`, which occupies 59,836 KiB. Task-owned builds, profiles, caches, fixtures, and processes were removed. macOS Notification Center holds one 96-byte localization in the new Chrome scratch tree at `/private/tmp/ai-development/scrollable-browser-and-menu-1796595449614918000-67738-0`, which now occupies 8 KiB including its ownership manifest. The older 8 KiB Chrome scratch tree is also still held. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.313)

## Preview 314 project-scoped visual retrieval

Release commit `cd4b761` lets MCP and the CLI rank images from a specific Space using its name or stable ID. The Space and preference filters run before the result limit. An anchor can be anywhere in the library. Results are checked against current membership after ranking. Tests cover a Space rename, an out-of-Space exact duplicate, and a concurrent membership change. The three targeted Rust test suites passed 70 tests.

The packaged Visual and Composition rankers replayed 18 hash-verified posters from the Library of Congress. CLI and MCP agreed on all 72 ordered lists, and all 360 results belonged to the requested Space. Visual had higher nDCG@5 for the two existing reviewers on six-image project pools. The implementation keeps both models. No native Build 144 Space-scoped results were observed. The historical paired score remains 39/47 (83%). [Visual retrieval QA](docs/qa/similar-inspector.md#space-scoped-image-search-in-preview-314)

The 16,342,936-byte archive matched independent GitHub and native updater downloads by SHA-256 `f671d01289664c1b45cdc46a8400d71021fbc88bb2694a7b514d6624b54bc2a8`. The downloaded build passed the packaged MCP and same-Mac replica tests. Six universal executables verified, and Share and WidgetKit registered from `dist/Scrollable.app`, which occupies 59,852 KiB.

CleanOS verified removal of build files, downloaded posters, disposable vaults, caches and orchestration files. Available space increased by 1,554,548 KiB during cleanup. The early packaged smoke test's separate 40 KiB feature cache was also removed. The two earlier 8 KiB Chrome scratch directories remain held by Notification Center. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.314)

## Preview 315 Similar results navigation and scoped QA

Release commit `dba5827` records the preceding Library view when **Show all in library** opens Similar results. The universal build passed Back, Forward and filter clearing checks for Visual and Composition. The Build 144 result screen has retained evidence. Its Back and Forward sequence remains open. Browser extensions and the native handoff UI stay outside the current scope. The historical one-Mac sample remains 39/47 (83%). [Native Similar QA](docs/qa/similar-inspector.md#library-history-in-preview-315)

The downloaded build passed the 50-image project replay, shared notes and preferences, same-Mac replicas, and verification of six universal executables. Rust Anything 5.1.1 matched all four expanded Find, List and Get projections against installed Build 144. Complete JSON matched in zero of four cases. The one-result lexical median was 7.07 ms for Scrollable and 16.61 ms for Build 144 over CLI, and 0.47 ms and 3.21 ms over persistent MCP. Antigravity 1.5.14 required sign-in in the disposable profile. Its project tool call and the Claude Desktop project tool call remain open. [CLI replay](docs/qa/cli.md#reproducible-build-144-json-read-comparison) · [Paired timings](docs/qa/performance.md#preview-315-single-result-lexical-find)

Independent GitHub and production updater downloads both matched the published 16,346,946-byte ZIP. SHA-256 `8e39d3624d5ac427a8cb7d6f56cd74775e770f85f2b83ec7c72a8a3e07741afc`. The canonical ad-hoc-signed app occupies 59,852 KiB at `dist/Scrollable.app`. Share and WidgetKit are registered from that bundle. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.315)

CleanOS removed the Preview 315 build, temporary registrations, test vaults, downloads, caches and run files. Available space increased by 1,092,552 KiB during cleanup. The 27,996 KiB `qa-private` directory retains reference QA evidence. macOS Notification Center still holds resources associated with the earlier 8 KiB `scrollable-browser-and-menu-1796595449614918000-67738-0` and `chrome-testing-1796359471427216000-16191-0` scratch directories under `/private/tmp/ai-development`.

## Preview 316 Library history hit areas

Release commit `a2d7017` matches Build 144's measured 28 × 28 pt Back and Forward controls. Preview 315 reported 6.5 × 11.5 pt accessibility bounds. The downloaded Preview 316 verified both 28-point targets and navigated between Library and a Space using mouse clicks three points inside each button's top-left corner. The control positions still differ by up to three points. The historical behavior sample stays at 39/47 (83%). [Native comparison](docs/qa/visual-comparison.md#library-history-controls-in-preview-316)

The downloaded app passed the 50-image MCP project replay and same-Mac replicas. Six executables passed universal architecture and strict ad-hoc signature verification. The 16,351,832-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `ff6a2bdd7588281b9ceb65ae92c7b8e10b458da252f437f9e7eb762f0e304426`. The canonical app at `dist/Scrollable.app` occupies 59,864 KiB. Craft Anything's live MCP session reported 0.6.1, matching the publisher's latest release. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.316) · [Craft Anything release](https://github.com/storytold/craft-anything/releases/tag/v0.6.1)

CleanOS removed and verified the task-owned builds, registrations, test vaults, temporary tools, downloads and run files. Available space increased by 1,053,660 KiB during cleanup. The two earlier Chrome scratch paths listed above remain held by Notification Center.

## Preview 317 Library toolbar actions

Release commit `eea29c6` gives Create Capture, Hide Sidebar, Filter and Search the same 28 × 28 pt targets observed in Build 144. The downloaded app verified each action by clicking three points inside its top-left corner. Inspector toggling and sidebar reopening also passed. Matched-size Starred captures show residual border and right-group spacing differences. The private comparison crop is `qa-private/comparison/preview317-library-toolbar.png` (52 KiB). The historical one-Mac behavior sample stays 39/47 (83%). [Visual QA](docs/qa/visual-comparison.md#library-toolbar-actions-in-preview-317)

Six universal executables, packaged 50-image MCP retrieval, and same-Mac replicas passed. The 16,353,395-byte archive matched independent GitHub and production updater downloads. SHA-256 `237a31655664cc41c43d52066a2a1b2914b79d5d23d06c9e73d6566e579a6e0c`. The canonical app at `dist/Scrollable.app` occupies 59,860 KiB. CleanOS verified removal of temporary builds, vaults, registrations, tools, archives and orchestration files. Available space increased by 1,054,192 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.317)

## Preview 318 quote reader beside a personal note

Release commit `cb928c5` removes the repeated quote title and renders the saved quote with a serif opening mark and an inset column when its personal note opens. The comparison uses the retained Build 144 quote and foreground replays in Preview 317 and Preview 318. The downloaded build restored Info and the selected Library card. A fresh MCP process returned the original quote, its separate personal note, and its Like. Font metrics, toolbar controls, and Info layout still differ. The private comparison crop occupies 36 KiB at `qa-private/comparison/preview318-expanded-quote-reader.png`. The historical behavior sample remains 39/47 (83%). [Quote reader QA](docs/qa/user-note.md#expanded-quote-presentation-in-preview-318)

The 16,360,406-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `228b4461f446d5f12627a75484af2756c86674e7264d80659b86da54b5d41d9b`. Six universal executables, the packaged 50-image MCP project replay, and same-Mac replicas passed. The canonical app at `dist/Scrollable.app` occupies 59,888 KiB. CleanOS removed and verified the temporary builds, profiles, vaults, scripts, archives and orchestration files. Available space increased by 1,054,288 KiB. The two older Chrome scratch paths remain held by Notification Center. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.318)

### Preview 318 native capture restart and MCP readback

The packaged foreground app saved one standalone note and one loopback link through the native editors. Capture Info saved a separate personal note on the link. Finder drags into the native Library saved a synthetic PNG and PDF across several attempts. After Command–Q, an independent process reopened the same vault and displayed all four formats. Fresh MCP Get calls recovered the exact note body, source URL, and separate personal note. MCP Read with `size: 0` returned the byte-identical 698-byte PNG and 3,669-byte PDF. The source SHA-256 digests were `b1234c5a03d564698ded20e8f31a7cbd915d798a34058efccf4a45f9eb8ce7c1` and `2c27bfae69700b49e79cda02babafb66cd50ac4e7885666b08a58cb629ea29ea`.

The test vault contained four PNG captures and three PDF captures after the drag attempts, alongside the note and link. Controlled single-file Finder replays into fresh vaults produced zero captures. The test establishes persistence and readback for the four formats. Single-drop multiplicity and the Media review file-picker path need separate verification. No product code or acceptance denominator changed. CleanOS removed the disposable vaults, loopback server files, app copy, automation tools, and temporary registrations. Available space increased by 281,584 KiB during cleanup.

## Preview 319 native Media review receipt

Release commit `84cb775` gives Media review a batch receipt when multiple files are captured. Preview 318's native picker saved exactly one PNG and one PDF without a batch receipt. The independently downloaded Preview 319 selected the same two fixture files, saved exactly two captures and displayed **2 saved to Inbox**. **Show 2 in Inbox** selected both items. MCP verified original basenames and exact bytes. The native source fixture passed ordered IDs and retry checks. The retained Build 144 run used two PNGs and displayed **2 saved to Inbox Images**. The exact receipt wording, panel styling and single-drop Finder replay remain open. [Media QA](docs/qa/posts.md#media-review-receipt-in-preview-319)

The 16,359,035-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `2fd47db96a50da93aae2707aae2082916f8691b4d2760f17bc68b34a232a980c`. Six universal executables, the packaged 50-image MCP replay and same-Mac replicas passed. The canonical app at `dist/Scrollable.app` occupies 59,888 KiB. The private Media review and receipt image occupies 80 KiB at `qa-private/comparison/preview319-media-review-and-receipt.png`. CleanOS verified removal of temporary builds, app registrations, fixtures, caches, archives, and run files. Available space increased by 1,150,736 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.319)

## Preview 320 Finder drop and searchable image text

Release commit `a3666f1` runs native image OCR in the existing media helper with a three-second deadline. The accurate Vision request stalled on this Mac. The fast request recognized the synthetic image text. An OCR failure leaves the validated original saved and records an error in the app log. The downloaded preview saved exactly one image from one Finder drag, showed **Saved to Inbox**, returned the original bytes through MCP, and found the image by its recognized text. [Finder and OCR QA](docs/qa/posts.md#finder-drop-and-image-text-in-preview-320)

The 16,355,297-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `1944a242bbd01a741862de12c590893ecec354e3a12f3be75f4b2f255fde03be`. Strict signatures and both architecture slices passed for six executables. The packaged preview passed the OCR fixture, 50-image MCP project replay and same-Mac replicas. The canonical bundle at `dist/Scrollable.app` occupies 59,888 KiB. CleanOS verified removal of the build, superseded local bundle, vaults, temporary registrations, scripts, archives and orchestration files. Available space increased by 1,282,076 KiB during cleanup. The two older 8 KiB Chrome scratch paths remain held by Notification Center. Browser extensions remain outside the release scope. The historical paired sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.320)

## Preview 321 saved image text in MCP Get

Release commit `a10a7a3` includes a saved image body in the bounded MCP Get context when the image has no managed OCR attachment. An original attachment, personal note, Like and Space ID verified separately. The downloaded app accepted one Finder drop into an empty vault. After app exit, fresh MCP Get returned **Letterpress study** and a fresh resource read recovered the original PNG bytes. All 45 targeted Rust MCP and import tests passed. The Build 144 public CLI and MCP returned one original and no text sections when the same PNG was submitted through the public CLI. Native Build 144 capture and OCR parity remain open. [Agent QA](docs/qa/mcp-attachment-metadata.md#saved-image-text-in-preview-321)

A second Build 144 file-ingestion check left default enrichment enabled. The original and colors sidecar were present, with no text section. Scrollable recognized the same fixture text. CleanOS verified removal of the disposable reference vault and fixture.

The 16,356,561-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `cd97c1d519f292514e92d41cffe9588f6ebf8c8b68368b8e09bd18d2eed412ad`. Six universal executables, the 50-image packaged MCP replay and same-Mac replicas passed. The canonical app at `dist/Scrollable.app` occupies 59,888 KiB. CleanOS verified removal of the builds, synthetic inputs and vaults, registrations, scripts, archives and run files. Available space increased by 1,431,240 KiB during cleanup. The historical paired sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.321)

## Preview 322 Library toolbar chrome

Release commit `aa30dbd` brings the sidebar and history groups from 57 to 64 points wide, matches the two measured light fills, and changes their top outlines from two pixels to one at 2×. Build 144 measured 64.5 and 64 points. The downloaded build passed native toolbar actions and rendered in light and dark appearance. The light top outlines sit half a point lower than Build 144. The right-side control placement and paired dark appearance still need comparison. [Native visual QA](docs/qa/visual-comparison.md#library-toolbar-chrome-in-preview-322)

The 16,370,071-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `1f57b97ac101a9903abfdfabccc9737506b8d4fa5c954436f0f4b12778e93996`. Six universal executables, packaged 50-image MCP retrieval and same-Mac replicas passed. The canonical app at `dist/Scrollable.app` occupies 59,964 KiB. CleanOS verified removal of builds, registrations, temporary scripts, archives, fixtures and orchestration files. Available space increased by 924,720 KiB. There is no new acceptance sample pass. The historical paired sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.322)

## Preview 323 Similar results hidden in a Space

Release commit `a694919` keeps Show and the number of hidden matches visible after all results in a Space are hidden. A real zero-match comparison still shows the empty state. The downloaded build starred only the selected result outside the Space and restored both matches after Show. The CLI and MCP matched the Space-restricted result in Visual and Composition. Build 144 opened the empty regular QA Space and exited on its populated Like This Smart Space. The paired selection and score remain open at 39/47 (83%) for the historical sample. [Similar QA](docs/qa/similar-inspector.md#hidden-matches-and-scoped-selection-in-preview-323)

Claude Code 2.1.311 reported Connected to Preview 322 using an isolated project and synthetic vault. The test removed the configuration afterward. A headless project query stopped at the sign-in prompt. Actual Claude Code and Claude Desktop project responses remain open. [Claude Code CLI reference](https://code.claude.com/docs/en/cli-reference)

The 16,370,156-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `67eb20bcabff7fc3f50c6d7547d5802896dfdb1b816ebb5e03d9c8f8b5e53f23`. Six universal executables, packaged 50-image MCP retrieval and same-Mac replicas passed. The canonical app at `dist/Scrollable.app` occupies 59,964 KiB. CleanOS verified removal of this checkpoint's builds, profiles, vaults, archives, scripts and run files. Available space increased by 926,688 KiB. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.323)

## Preview 324 meaning search in long personal notes

Release commit `ee8d90d` samples later passages of saved content and personal notes for local meaning search. The Rust projection and native Swift ranker recovered text after character 3,840. The downloaded package verified single-word and phrase searches, Space scoping, preference filters, and refresh after editing the late paragraph. Eight targeted Rust tests and the native semantic fixture passed. The fixed Build 144 replay remains 11/11 complete and 5/6 recovered. The one recovered `bike` match remains open. [Meaning QA](docs/qa/semantic-corpus.md#late-passages-in-saved-content-and-personal-notes-in-preview-324)

The 16,374,522-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `59a4af767ba333391f1cbba31da5cd8d1cd1f6563eeebaaab0f70bee888e8471`. The download passed checks for six universal executables, 50-image MCP retrieval and same-Mac replicas. The canonical app at `dist/Scrollable.app` occupies 59,980 KiB. CleanOS removed and verified task builds, logs, vaults, caches, temporary bundles and archives. Available space increased by 1,466,008 KiB. The historical one-Mac sample remains 39/47 (83%). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.324)

## Preview 325 repeated image files and submissions

Release commit `25815c6` shares image identity between `file` and `capture submit`. Both the Build 144 helper and the downloaded Scrollable preview reused one active capture when given identical PNG bytes under a second filename. They added memberships and stored separately a file with different bytes. Scrollable kept the first original, the general note and Like through the second `file` call and a later `capture submit`. Read-only MCP returned the three Space memberships and original bytes. Six parallel submissions in a disposable Scrollable vault produced one capture, six memberships and one original. A subsequent save of a trashed original created a new active capture.

The 16,393,514-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `6a6cbf5c30991431ff51a727ee7c4cbba7a63e81568cc8374352e503404d2ea9`. Six universal executables passed strict signature verification. The 72 targeted Rust tests, packaged 50-image MCP replay and same-Mac replicas passed. A foreground replay through Scrollable’s File → Import Files saved two captures for the same bytes. This records a separate native intake gap. The paired toolbar review confirmed differences in control grouping. Build 144 opened in light appearance under the launch override, so dark-mode matching remains open. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.325)

## Preview 326 repeated native Library imports

Release commit `3500c6b` uses the Rust image matcher for standalone Library imports. An exact repeat adds the selected Space and keeps the saved title, general note, preference, triage and original. The verified Finder file-picker route reused the first capture when the same PNG arrived under a second name. The downloaded app displayed **Already saved**. A new MCP server read the edited title, saved note, Like and original reference. The original PNG matched byte for byte. The native fixture additionally verified additive Space memberships and picker provenance. Build 144’s CLI behavior was compared in Preview 325. Its native repeated-import behavior and the separate Capture Media picker remain open.

Rust Anything 5.1.1 matched four of four selected CLI read projections against Build 144. Full response equality was zero of four. The reference matched three of four full responses against its own recording. The 72 targeted Rust tests and native media fixture passed. Repository-wide `cargo fmt --check` still reports existing formatting differences. `git diff --check` passed.

The 16,404,637-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `5236fe2055356478c021c74e0649c401b6412b05edfe8a7e1f72190bbf480a5d`. The downloaded bundle passed strict ad-hoc verification for six universal executables, the 50-image MCP replay and local replica smoke tests. CleanOS removed and verified the checkpoint’s temporary builds, archives, scripts, caches, app registrations and vaults. Available space increased by 1,936,324 KiB between the before and after checks. The canonical app at `dist/Scrollable.app` occupies 60,040 KiB. The private synthetic receipt is `qa-private/comparison/preview326-existing-image-receipt.png` (40 KiB, SHA-256 `e3da7205a88e744830a1e613bbded0e8f5dd18c2da1d21c971bf7d485e87628c`). [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.326)

A same-size follow-up paired the Build 144 and Preview 326 light Starred toolbar with Inspector open and closed. Opening Inspector moved the title 125 points in both apps. The title width, chrome, glyphs, and Inspector header still differ. The 116 KiB comparison is retained at `qa-private/comparison/preview326-paired-library-toolbars.png`. [Visual measurements](docs/qa/visual-comparison.md#starred-toolbar-with-inspector-open-and-closed-in-preview-326)

## Preview 327 Library toolbar material

Release commit `cad79a0` uses SwiftUI glass on the retained Library toolbar groups on macOS 26 and later. The downloaded preview rendered the empty Starred screen in both appearances and passed native Inspector and Create actions. The light History capsule sample is closer to Build 144. Dark base colors, glyphs and window-control placement still differ. The Reference appearance was restored to System. [Paired toolbar measurements](docs/qa/visual-comparison.md#library-toolbar-material-in-preview-327)

The 16,407,416-byte ZIP matched independent GitHub and production updater downloads. SHA-256 `02686f5fd7730009f661e7d736e429096644e98aa2ee468d7cbe5e0fa59651a3`. Six universal executables, the 50-image MCP replay and same-Mac replicas passed. CleanOS verified removal of the checkpoint’s builds, caches, test vaults and downloads. Available space increased by 1,104,444 KiB during cleanup. The canonical bundle at `dist/Scrollable.app` occupies 60,044 KiB. Private QA evidence occupies 28,484 KiB at `qa-private`. The two previously logged 8 KiB browser scratch directories are still in use by macOS Notification Center. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.327)

## Preview 328 populated Quick Search cards

Release commit `4e5f644` aligns the link fallback and title cue, rounds fitted poster corners, and sizes wide video artwork to the measured card. A same-Mac comparison used identical synthetic link, PDF and video fixture IDs. Preview 328’s video poster was 188 × 106 points. Build 144 measured 188.5 × 106 points. The downloaded app preserved artwork on selection and closed Quick Search when Return opened the video in both appearances. Link opening in the reference hit its duplicate capture ID crash. A direct read verified all three temporary reference restorations were returned to Trash. [Quick Search comparison](docs/qa/capture-comparison.md#paired-link-pdf-and-video-cards-in-preview-328)

Independent GitHub and production updater downloads matched the 16,406,604-byte ZIP. SHA-256 `b84f94d441869cea257771bf55c1779525879743fadc29305b761cb6821e60e1`. Six universal executables passed signature checks, the 50-image MCP project replay and local replica tests. CleanOS removed the checkpoint’s builds, scratch vault, scripts, run files and archives. Available space increased by 889,124 KiB during cleanup. The canonical app at `dist/Scrollable.app` occupies 60,044 KiB. Private QA evidence at `qa-private` occupies 28,784 KiB. The historical sample totals stay the same. [Universal macOS preview](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.328)
