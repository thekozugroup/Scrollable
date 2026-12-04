# Stack migration from Scrollable Preview 8

On 2026-12-03, the packaged Preview 8 helper (bundle version 0.1.0, build 8) created two disposable schema 13 vaults through its production RPC. A current Cargo debug helper opened the same vaults and migrated them to schema 14. Both vaults reported their schema through a read-only PRAGMA check. Fixtures and assertions are in [tests/stack_upgrade.rs](../../tests/stack_upgrade.rs).

| Case | Observed result |
| --- | --- |
| Seven captures, two existing stacks | The legacy capture-to-stack map matched exactly after upgrade. Both stack IDs survived, names were initially null, and each stack acquired deterministic capture-ID ordering. |
| Existing capture, unknown capture in one append | The request failed and neither stack changed. |
| Repeated append with existing and duplicate members | Two new captures appended in caller order, each once. The other stack kept its membership and order. |
| Rename and restore | Renaming kept the stack ID and member order. Opening the vault produced by the backup RPC recovered the renamed stack, both memberships, and capture data. |
| Unrelated metadata | The unrelated capture record matched before and after stack edits. An appended capture retained its personal note, Space, tag, and like preference. |
| Populated vault with no prior stack operation | Migration produced an empty stack list and preserved the unstacked capture and its dislike preference. |

## Replay

Use the helper from a verified Preview 8 bundle to create the old vaults:

```sh
SCROLLABLE_PREVIEW8_HELPER="/path/to/Scrollable.app/Contents/Helpers/scrollable" \
  cargo test --test stack_upgrade
```

Set `SCROLLABLE_STACK_TEST_HELPER` to test a specific new release helper. The default uses the binary built by Cargo. With `SCROLLABLE_PREVIEW8_HELPER` omitted, the regression seeds the schema 13 stack table shape locally and still exercises the current helper. Both modes passed. Restore was verified by opening the backup as a vault through RPC.

Helper SHA-256 values used in the packaged comparison:

- Preview 8: `556ac893b6b2411dd74b7aa1166e66d7eba9eb00c1f419df1e0a1357620e1fe4`
- Cargo debug: `6fa582dae4a3acecef184fefd8c15538bf6c38af03b73917253fcd10a4a19725`
