# Native sync folder identity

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

This is a local directory-replacement test. It does not exercise an Apple account transition or a live cloud provider. The check identifies the local folder, so a provider change that retains the same local identity is outside its coverage. The helper still accepts a path, leaving a race if the folder changes between the native check and the helper opening it. Direct CLI and RPC sync behavior is unchanged. The fixture exercises the production coordinator without automating the open panel or timer.
