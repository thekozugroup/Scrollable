# Space appearance QA

Scrollable stores optional color and icon strings on a Space in vault schema v11. Existing spaces migrate with null appearance; name-based `spaces` and existing memberships remain unchanged. `space_details` returns name, color and icon; `add_space` accepts optional appearance, and `update_space` changes it. Rename preserves the fields. Backup uses the vault database and preserves appearance. CLI `space create NAME --color COLOR --icon ICON` and `space list` expose the fields. A repeated create leaves the existing appearance unchanged.

The native sidebar reads `space_details`, displays supported color names and SF Symbol names, and offers color and icon menus in the Space context menu. Creation accepts optional color and symbol strings. Unsupported color names fall back to the standard sidebar color; unrecognized symbol names depend on the system symbol renderer. These are Scrollable choices; exact reference color and icon values await the separate public CLI observations.

Storage tests cover create, rename, reopen, clearing, and backup. Existing CLI compatibility tests pass. The native source was typechecked, but the controls were not exercised in a running app.

**Outstanding:** Replica sync does not carry standalone Space appearance, including empty Spaces. Existing capture-based replica records do not represent independent Space changes; adding fields to them would not sync empty Spaces and older readers reject unknown fields. A versioned independent Space record with conflict and rename semantics is still needed. Do not claim end-to-end sync parity from this change.

Reference build 144 public probes in [reference-spaces.md](reference-spaces.md) found that repeated create trims and case-folds ASCII names and does not overwrite existing appearance. Scrollable now follows those cases and accepts empty appearance strings, while retaining a 128-byte limit and rejecting control characters. SQLite's case-insensitive comparison is ASCII-oriented; Unicode case equivalence is not claimed.

A separate Space-record sync prototype was tested but removed: applying remote renames before capture reconciliation changed local capture revisions and failed existing replica regressions. No Space replication change is included. The independent-record protocol still needs atomic coordination with capture revision state, collision handling, conflict preservation and replay tests before it is safe to ship.
