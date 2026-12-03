# Scrollable working log

Target: reproduce the observable macOS screens and functions of Resurf 2.16.0 (144) in independent Swift and Rust code. Keep the library local, searchable, and accessible to agents through MCP. Record likes and dislikes as explicit user preferences.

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
