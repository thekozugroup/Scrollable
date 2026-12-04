# Space appearance QA

Scrollable stores optional color and icon strings on a Space in vault schema v11. Existing spaces migrate with null appearance; name-based `spaces` and existing memberships remain unchanged. `space_details` returns name, color and icon; `add_space` accepts optional appearance, and `update_space` changes it. Rename preserves the fields. Backup uses the vault database and preserves appearance. CLI `space create NAME --color COLOR --icon ICON` and `space list` expose the fields. A repeated create leaves the existing appearance unchanged.

The native sidebar reads `space_details`, displays supported color names and SF Symbol names, and offers color and icon menus in the Space context menu. Creation accepts optional color and symbol strings. Unsupported color names fall back to the standard sidebar color; unrecognized symbol names depend on the system symbol renderer. These are Scrollable choices; exact reference color and icon values await the separate public CLI observations.

Storage tests cover create, rename, reopen, clearing, and backup. Existing CLI compatibility tests pass. The native source was typechecked, but the controls were not exercised in a running app.

**Preview 7:** Replica sync does not carry standalone Space appearance, including empty Spaces. Existing capture-based replica records do not represent independent Space changes; adding fields to them would not sync empty Spaces and older readers reject unknown fields. A versioned independent Space record with conflict and rename semantics is still needed. Do not claim end-to-end sync parity from this change.

Reference build 144 public probes in [reference-spaces.md](reference-spaces.md) found that repeated create trims and case-folds ASCII names and does not overwrite existing appearance. Scrollable now follows those cases and accepts empty appearance strings, while retaining a 128-byte limit and rejecting control characters. SQLite's case-insensitive comparison is ASCII-oriented; Unicode case equivalence is not claimed.

A separate Space-record sync prototype was tested but removed: applying remote renames before capture reconciliation changed local capture revisions and failed existing replica regressions. No Space replication change was included in Preview 7. The independent-record protocol still needs atomic coordination with capture revision state, collision handling, conflict preservation and replay tests before it is safe to ship.

## Preview 8 replica verification

Each Space now has a durable identity. Schema 13 derives it from the original name when migrating a schema 12 vault. A new Space gets a random identity, including when its name matches one that was deleted. Immutable versioned records in the shared folder carry its name, color, icon, area and deletion state. Capture revisions with Space memberships include their ordered identities. Capture-only peers must upgrade before exchanging new-format revisions.

Each property keeps a separate logical clock. Concurrent edits to different properties merge. On equal-clock edits to the same property, all peers choose the same value by the same ordering. A tombstone permanently retires that identity. Distinct active Spaces that request the same case-folded name remain distinct: one keeps the name, and the others receive a conflict suffix. An area assigned to a Space travels with it. Standalone empty Areas still lack an independent replica record.

The incoming catalog populates Space rows before capture revisions are reconciled. Name changes cascade through memberships in a transaction without manufacturing an offline edit to the note. Local edits to the actual membership list still mark the capture revision dirty. A capture whose referenced Space has not arrived is deferred until a retry. A deleted Space is omitted from replayed membership even if its name has been reused. Old capture-only records derive their Space identities from the recorded names.

The tests exercised two vaults, a real packaged Preview 7 shared-folder fixture, and backup recovery. They cover empty Space appearance, offline capture edits during a rename, independent edits to color and icon, deletion and name reuse, name collisions, delayed metadata delivery and retries. The fixture used a local shared directory. Physical iCloud transport and account switching remain open. [Upgrade run](space-upgrade.md) · [Replica tests](../../tests/space_replica.rs)

## Drag captures onto a Space

The sidebar Space rows and the Spaces directory accept Scrollable's private capture drag payload. A plain drop replaces the selected captures' Space memberships. Hold Shift when releasing to append the target while preserving existing memberships. The target uses the current vault's stable Space ID and forwards the ordered capture IDs saved at drag start, including selections from filtered views. A vault switch during payload loading cancels the drop. Space-to-Area drags and external file drops use their existing routes. The replace and append behavior follows the [public Spaces guide](https://resurf.so/guides/spaces).

For an interactive check, filter the capture view, select two captures that already belong to a Space, and Shift-drop them onto a sidebar Space. Verify that both memberships remain and an unselected capture is unchanged. Repeat with a plain drop onto a Space in the directory and verify replacement. Drag a Space onto an Area and drop an external file into the capture view to verify the existing routes.

The native fixture exercises provider decoding, ordered selection, foreign vault rejection and both assignment modes with the Rust helper. It does not synthesize pointer events or Shift timing. This check uses Scrollable source and the public guide.
