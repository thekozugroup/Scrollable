# CLI JSON envelope comparison

Compared the public build 144 helper and Scrollable using an explicitly selected disposable copy of the synthetic vault. Added one synthetic note through the reference CLI and imported the resulting fixture into a separate Scrollable vault. No application or personal vault was used. Rust Anything 5.1.1 was checked against the publisher's SHA-256. [Rust Anything record and replay](https://rustanything.ai/docs/whole-apps/record-replay)

## Verified behavior

Explicit JSON find, list, and get retain the Scrollable schema. The new `capture find` alias exposes the same structured find behavior. Request IDs are echoed at the envelope root and retained in the prior metadata location. Invalid result limits and cursors return structured `invalid_input` and exit 2. Missing named list selectors exit 3. Legacy non-JSON output is preserved.

Stored link/source-app values populate a nested source object when available. Get context includes available saved body and reader text as separate sections. Compact get retains requested context. Body-only lexical matches report Content, as observed in the reference.

## Differential result

| Replay | Reference | Scrollable |
| --- | ---: | ---: |
| Raw | 5/5 on the latest run | 0/5 |
| Expanded projection, including exit status | 5/5 | 5/5 |

All five cases passed with `--format json`. Partial get exits 6 in this mode, matching build 144. The existing `--json` and unflagged Scrollable paths retain exit 1 for mixed results. Both explicit JSON flags return the same partial-result payload. A wholly missing get or a missing item with `--require-all` still exits 3.

| Case | Shared expanded stdout SHA-256 |
| --- | --- |
| Normal find | `cab67e6e84b22f07c9d79b333b587cfcd48f6db0d97106beb434ad85f19cc3a9` |
| Empty find | `109335f48db6c4e82b445e55d04ad3cda58be01b126041d3def4687389b8d601` |
| Two-item list | `7cc59ff4393bbc1e953daf8da612836302fbdd6b439ae1b5cc3fd399020d1fad` |
| Multi-ID get | `e267ff7913fe3b2df3096f2d760485d9fd946c980a0998931a0318fb6672cfa4` |
| Partial get | `47536cef76cec4a6364602ecad4756b6ce2d09b1522bf128025178eec32477c3` |

The projection kept envelope command, success/error, pagination and request ID, then ordered IDs, titles, creation dates, item success/errors, match field, rank, snippet and available context kind/text. Raw results differ in schema, vendor IDs/URIs, device/source metadata, attachment and sidecar representation, local lifecycle, and timing. Error responses can omit page in the reference. Scrollable preserves its existing nullable page field. Exact raw parity is outside this change.
