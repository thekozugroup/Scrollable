# Native sync folder identity

## Sync settings in Preview 257

Build 144 opened Settings after launch with **This Mac** selected, an **iCloud** tile and a single **Status** row. Its info button opened a window with device status, account matching instructions and report actions. This check opened and closed that window without enabling iCloud or sending a report.

Scrollable uses the same mode choices and status row in its 660 × 660-point Settings window. Its status popover describes the shared-folder transport. In a disposable local library, the iCloud tile opened the folder picker. Cancel kept **This Mac** selected. Choosing a local test folder selected **iCloud** and showed the completed exchange. Returning to **This Mac** stopped future exchanges, retained the folder and disabled **Sync Now**. The six production coordinator fixture phases passed. The settings check covers local mode changes only. Resurf's account code and sync-report window remain separate gaps.

## Guarded helper handoff

The native coordinator now passes the checked directory's device, inode and birth time to a private `sync_guarded` RPC. The helper canonicalizes the selected path, opens and retains the directory, compares its identity before creating the replica root, and rechecks the held and current directory before replica directory creation and object publication. A controlled native fixture replaces the folder after the coordinator check but before the helper call; the helper rejects it and the replacement remains empty. Rust tests also replace the directory before guarded RPC and between guard setup and publication; the ordinary local replica suite and existing native folder phases pass.

Guarded directory creation and object publication now traverse from the retained directory descriptor with `openat` and `O_NOFOLLOW`; staging, linking and cleanup are relative to the opened destination directory. The helper rejects a changed root and reopens the destination before linking. A synthetic reader swapped a subdirectory during publication: the operation failed and neither the replacement nor the parked directory retained the object. The helper no longer resolves the selected path twice. The native coordinator obtains the saved identity comparison and RPC fields from one stat result.

This protects the tested write destinations from redirection into a replacement, but does not make the entire exchange atomic. Inventory and remote-record reads remain path-based, and a swap after the final recheck can publish to an already-open directory that has been moved away. It does not identify an Apple Account, cancel in-flight writes, or protect direct unguarded `sync` RPC calls. No cloud behavior is claimed.

### Guarded replica reads after Preview 25

The guarded sync helper lists entries, fingerprints metadata and opens replica records relative to the opened directory descriptor. This applies to capture records, Areas, Spaces and managed blobs. A test swapped the `records` directory after listing it and confirmed metadata and contents came from the same opened directory. A symlink was fingerprinted as a symlink and rejected for content reads. A replacement of the configured root stopped later opens. The incoming write checks the root again before committing. A second fixture used the guarded RPC to apply an Area, Space, Capture and exact attachment bytes to a local peer, then repeated the exchange with no changes.

The guarded sync path retains the current per-directory and per-record transaction boundaries. A newly opened subdirectory can differ from an earlier scan, and completed transactions do not roll back with the entire exchange. Unguarded CLI sync still uses paths. The same-path channel and Apple Account checks below remain open.

A debug run during verification published 12,001 captures including one 64 MiB attachment in 124.59 s. After warming the inventory, five unchanged calls took 0.714 s total. These are single-machine local measurements.

### Guarded scale check

On this Mac, the debug `sync_guarded` test used the existing scale fixture: 12,000 synthetic notes plus one 64 MiB attachment. Initial publication of 12,001 captures took 117.689 seconds; five unchanged calls took 0.727 seconds total after one warm-up. The supplied Preview 18 unguarded debug baseline was 110.31 seconds and 0.574 seconds for the same phases. These are single runs, not a controlled repeated benchmark; the unchanged times are totals for five calls, not individual-call timings. The guarded implementation avoids directory fsync for an already-existing directory and verifies an already-existing object via its anchored descriptor without staging or reading the source. A unit test checks that fast path, checksum failure and symlink rejection. The full Rust suite passed; intentionally ignored external/scale fixtures were not all exercised.

Replica channel history currently uses the canonical path. Explicitly selecting a different folder at the same path can therefore inherit old channel state; this change does not reset it. A prospective design must bind channel state to an approved folder generation and keep the previous channel and remote data intact, then treat the replacement as a fresh exchange with conflict-safe import. Migration, in-flight sync, and old-folder reselection require tests before any reset. Until then, same-path replacement is not a verified safe fresh channel.

## Local APFS volume remount

On one Mac, two task-owned 64 MiB sparse APFS images were mounted sequentially at the same disposable path. A native in-process fixture used the production coordinator, isolated preferences, a synthetic local vault, and a packaged helper. After explicit selection, image A published one capture. A normal eject and remount of A at the same path retained the configured identity and the next sync published zero changes. Replacing A with image B at that path caused the coordinator to reject sync and left B's selected directory empty. Explicitly reselecting B allowed the pending local capture to publish. Both images were normally ejected and removed after testing.

This verifies the selected APFS directory across one local remount and a different-volume substitution, not across every filesystem, reboot, cloud provider or Apple Account transition. No account, cloud folder or GUI was used. Apple cautions that [file identifiers are not stable across all mounts](https://developer.apple.com/documentation/foundation/urlresourcevalues/fileidentifier), so other filesystems may require reselection even when the folder is legitimate. The fixture source is `tests/sync_volume_fixture.swift`; the image setup and mounts are task-owned and were not retained.

## Account and configuration audit

The app uses an explicitly selected shared directory and local per-vault preferences. Its normal library scene starts the periodic coordinator; Settings supplies folder selection, enable/disable and Sync Now. The shipped app is ad-hoc signed by the build script without an iCloud entitlement; this is ordinary folder-based replication, not an Apple account identity or CloudKit integration. It does not detect an Apple Account change directly. The sandboxed extensions use separate entitlements and are not sync coordinators.

A local review found that an in-flight sync result could overwrite the current status after sync was turned off and back on: the completion only checked the current enabled value and vault. The coordinator now associates each request with a configuration generation and ignores stale success and failure results after settings reload, folder selection or enable-state changes. It does not cancel a write already dispatched to the helper. A disable can therefore stop future attempts but cannot retract an exchange already in progress; folder replacement between identity verification and helper access remains a separate race. An Apple Account or provider change that leaves the same directory identity is not detected. No real iCloud account, folder, setting, network or GUI was used.

The synthetic `stale` fixture holds a coordinator request in flight, disables and re-enables sync, then completes the old request and checks that its result does not replace the new ready status. The same local harness reran all four existing folder phases with two independent local vaults: configure, replace, retry and reselect passed. The helper used for these local exchanges was a packaged Scrollable helper. This establishes status handling and the tested local replica sequence, not safety under a live account transition or cancellation of already-started writes.

With the prior native coordinator, a synthetic vault configured by path published one capture revision into a new directory after the original directory was moved aside and replaced at the same path. The harness invoked the same `syncNow()` entry point used by the automatic timer. It ran locally with a disposable vault and the Rust helper.

Explicit folder selection now saves the macOS volume UUID, directory inode, and directory birth time with the per-vault configuration. Manual and automatic sync both verify that identity before invoking the helper. If a folder is temporarily unavailable, sync skips the attempt and can retry the same identity when it returns. If the path points to a different identity, the user must choose the folder again to authorize it. Turning sync off and back on preserves the saved identity.

Path-only settings from earlier releases keep the selected path and saved toggle state. They cannot publish until a user explicitly chooses the folder again. The app cannot establish the prior directory identity from a path alone. A folder on a filesystem that supplies no macOS volume UUID cannot be confirmed by this check. An unchanged supported folder needs no re-selection on normal relaunch.

## Local regression

Compile `tests/sync_folder_fixture.swift` with the macOS app sources other than `ScrollableApp.swift` in a disposable app bundle, with the Rust helper under `Contents/Helpers/scrollable`. Run it in four separate processes with the same disposable root, isolated preferences, and `SCROLLABLE_VAULT` pointing at a fresh vault inside that root.

| Phase | Observed |
| --- | --- |
| `configure` | Legacy path-only settings published nothing. Explicit selection enabled sync and a second local vault received the capture. |
| `replace` | A new process could sync the original folder. A missing path paused sync. A replacement at the same path stayed empty despite pending local content. |
| `retry` | A third process still rejected the replacement. Restoring the original directory resumed sync, produced one conflict copy for divergent edits, and reported no new conflicts on retry. |
| `reselect` | Explicitly selecting the replacement authorized publication of a new synthetic capture. |

This fixture covers a local directory replacement through the production coordinator. Apple Account changes, connectivity to a live provider, and folder picker and timer behavior require separate checks. The guarded helper handoff above covers replacement between the native check and the helper opening the directory. Direct CLI and unguarded RPC behavior retain their existing path-based contract.

## Explicit tags in Preview 195

A vault can create a tag before assigning it to a capture. The shared folder now carries those names as immutable, content-addressed records. Receivers preserve exact case and validate the name, size and digest. Existing capture revisions continue to carry assigned tags. Older helpers can still exchange captures and their tags.

Two local empty vaults verified publication, application, idempotent replay and rejection of malformed files. The macOS guarded-folder fixture also transferred an explicit tag alongside a Space, Area and attached file. Physical iCloud delivery remains outside this verification.
