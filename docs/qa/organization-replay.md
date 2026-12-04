# Capture pin lifecycle replay

## Previous coverage

The prior Rust Anything 5.1.1 comparison covered four read-only cases: a matching find, empty find, one-item list, and get by ID. All four expanded projections matched, while none of the raw candidate envelopes matched. Pin and unpin had command inventory and local tests, and earlier cross-app GUI QA covered space assignment and Trash. That evidence did not replay the public pin aliases against the reference. [Read-only replay](cli.md) · [Native QA](native.md)

## Current coverage

Rust Anything 5.1.1 recorded one stateful public CLI case against Resurf build 144. Reference replay and Scrollable candidate replay each passed 1/1. The candidate was a fixed copy of the current pass5 `build/cargo/debug/scrollable` helper with SHA-256 `f0fe68c88d0c859ce5e6635e8d41b2c39fcd61ae35a6a912eadeb751a8fa127a`. The older packaged Preview 4 helper predates the aliases and is outside this result.

The fixture is `cap_ACA0577A5DDD4730B46A`, an initially unpinned synthetic note tagged `qa` and filed in `QA Space`. The replay ran `capture pin` twice and `capture unpin` twice. Initial and post-write fresh `capture get --include content` and `capture list --pinned` produced the same sequence in both apps: false, true, true, false, false. Capture ID, title, type, active state, note text, tag, and space name remained stable. Raw mutation labels differ: Resurf reports `capture.update`; Scrollable reports `capture.pin` and `capture.unpin`. The projection omits raw labels, timestamp changes, and response metadata. Repeated writes verify stable semantic state, with no claim about update counters or timestamps.

Create the candidate seed through public `csv_import` with the columns below and a `note.md` containing the exact text `Synthetic apple note` with no trailing newline.

```csv
capture_id,type,title,tags,spaces,note_path
cap_ACA0577A5DDD4730B46A,note,Synthetic QA note,qa,QA Space,note.md
```

```sh
jq -nc --arg path "$CSV_FOLDER" '{op:"csv_import",args:{path:$path}}' |
  "$CANDIDATE_HELPER" rpc --vault "$CANDIDATE_SEED"
python3 scripts/replay-organization-parity.py \
  --rust-anything "$RUST_ANYTHING_5_1_1" --reference "$REFERENCE_HELPER" \
  --candidate "$CANDIDATE_HELPER" --reference-vault "$REFERENCE_SYNTHETIC_FIXTURE" \
  --candidate-vault "$CANDIDATE_SEED" --scratch "$PASS5_SCRATCH" \
  --capture-id cap_ACA0577A5DDD4730B46A
```

The runner creates a fresh copy of the synthetic vault for each invocation and supplies explicit vault paths to every helper command. Rust Anything used public process recording and replay with `--no-traps`. No GUI or proprietary implementation inspection was used.

## Preview 9 live replay

Rust Anything 5.1.1 ran the checked-in lifecycle runner against live build 144 and the downloaded Preview 9 bundled helper. Each invocation used a fresh copy of either the original synthetic fixture or its matching Scrollable import. Build 144 self-replay and Preview 9 each passed 1/1. The runner exited 0 and both projections produced the pin sequence `false, true, true, false, false`. Fresh get and pinned-list checks agreed at every step. The capture's identity, title, type, note, tags, Space membership and active state remained stable. The matching projected state sequence had SHA-256 `c2cb0d43634e683be6e25549a6e4ae92a435745c9d455687e110262781e60299` over sorted compact JSON. [Preview 9 read replay](cli.md#preview-9-live-public-read-replay)

## Preview 10 signed candidate

The checked-in organization runner exited 0 against live build 144 and the signed Preview 10 bundled helper. Rust Anything 5.1.1 scored build 144 self-replay and Preview 10 replay 1/1. Fresh Get and pinned-list reads agreed on `false, true, true, false, false`. All other fields kept by the lifecycle projection remained equal, including Space membership by display name. This is a behavior comparison of the projected state, independent of the raw JSON schema differences. [Preview 10 read replay](cli.md#preview-10-signed-candidate-replay)

## Preview 11 signed candidate

The checked-in pin lifecycle runner exited 0. Rust Anything 5.1.1 scored both live build 144 self-replay and the signed Preview 11 candidate 1/1. Fresh Get and pinned-list checks agreed on `false, true, true, false, false`. The projection resolved Space IDs to matching names and confirmed that unrelated capture fields stayed stable.

In a separate disposable vault, MCP Get emitted the Space ID before rename. After the rename, MCP Find accepted that same ID, and MCP Update assigned two archived captures to the renamed Space using `create_spaces: false` for one and `true` for the other. Each readback showed the original Space ID, the renamed membership, and archived triage. Neither update created a Space named after the ID. The original capture retained its ordered memberships and primary Space ID. [Preview 11 read replay](cli.md#preview-11-signed-candidate-replay)

## Preview 12 signed candidate

Rust Anything 5.1.1 ran the checked-in pin lifecycle replay against build 144 and the signed Preview 12 helper from supplied release source `4931e1336fa396a7311569592a7d94f6353f09df`. The reference helper SHA-256 was `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`; the candidate helper SHA-256 was `e5d603c2f12ab075b69d76ee18dd0d5657fd9791bd2284a97b469092413f619d`. Build 144 self-replay and candidate replay each passed 1/1; the runner exited 0.

The projected Get and pinned-list states matched at every step: `false, true, true, false, false`. The selected ID, title, type, note, tag, Space name and active state also matched and stayed stable. The replay used isolated copies of the synthetic vault and its candidate import; it does not establish raw response equality or timestamp equivalence. [Preview 12 read replay](cli.md#preview-12-signed-candidate-replay)

## Preview 13 signed candidate

The checked-in Rust Anything 5.1.1 pin lifecycle replay exited 0 using live build 144 and the signed Preview 13 helper. Reference self-replay and candidate replay each passed 1/1; the projected states matched `false, true, true, false, false`, including pinned-list membership and the retained selected capture fields. The reference helper SHA-256 was `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`, and the candidate helper SHA-256 was `abad088d81aca7de250397a2ba8bdd75222f30e5b0df7df1241b92aa3d719fc8`. The test used separate disposable synthetic vaults. It compares projected fields, not raw envelopes or timestamps. [Read replay](cli.md#preview-13-signed-candidate-replay)

## Preview 14 signed candidate

The checked-in Rust Anything 5.1.1 pin lifecycle replay exited 0 against build 144 and signed Preview 14 using disposable synthetic vault copies. Reference self-replay and candidate replay each passed 1/1; projected pinned and pinned-list states matched `false, true, true, false, false`, with the other projected capture fields retained. Candidate helper SHA-256: `af5f30b56fd4a3f708b732aecf54ded2f6ea4113cfd359e7d2e1a07348622dba`; reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. Raw response and timestamp equality were outside the projection. [Read replay](cli.md#preview-14-signed-candidate-replay)

## Preview 15 signed candidate

The checked-in Rust Anything 5.1.1 pin lifecycle runner exited 0 against build 144 and signed Preview 15. Reference self-replay and candidate replay each passed 1/1; projected states matched `false, true, true, false, false`, including pinned-list membership and retained fields. Candidate helper SHA-256: `0ff14278861b8e99884f402c8712a7b060d305281954ef62e507f4ade07afb29`; reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. The comparison used disposable synthetic vaults and does not assert raw response or timestamp equality. [Read replay](cli.md#preview-15-signed-candidate-replay)

## Preview 17 signed candidate

The downloaded preview and the build 144 helper passed the Rust Anything 5.1.1 projected pin lifecycle replay. Both reported `false, true, true, false, false` through two pin and two unpin requests against a disposable synthetic note. Scope includes capture ID, text, tags, Spaces, and pinned-list membership. [Read replay](cli.md#preview-17-signed-candidate-replay)
