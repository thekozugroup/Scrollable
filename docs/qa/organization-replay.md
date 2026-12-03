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
