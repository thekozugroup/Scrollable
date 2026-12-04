# CaptureRequest v1 CLI submission

## Public contract and scope

Resurf build 144 advertises `capture submit --request PATH [--attachment-paths PATH]` through CLI help. `--request` names a JSON document with 1–100 items, and `--attachment-paths` names a JSON object mapping attachment IDs to local source paths. The public MCP inventory lists four content variants: `text`, `link`, `asset`, and `remoteAsset`. The publisher's public guides describe capture integrations and grouped social posts, but the accessible pages did not provide a complete CaptureRequest schema. The field shapes below come from the public helper's accepted submissions and validation errors. [Resurf guides](https://resurf.so/guides) · [CLI inventory](../reference-cli-inventory.md) · [MCP inventory](../reference-mcp-inventory.md)

All writes targeted an explicit copy of the supplied synthetic vault. No MCP file paths were used. The only link was an unreachable loopback address, and no remote asset was fetched.

## Empirically accepted shape

```json
{
  "schemaVersion": 1,
  "requestID": "qa-submit-v1",
  "items": [
    {"id": "note", "content": {"kind": "text", "text": "Synthetic submit body"}},
    {"id": "link", "content": {"kind": "link", "url": "http://127.0.0.1:1/synthetic-page"}},
    {"id": "red", "content": {"kind": "asset", "asset": {"attachmentID": "red", "filename": "red.png", "mimeType": "image/png"}}}
  ]
}
```

The three shapes were tested in separate submissions or batches. Omission of `schemaVersion` also worked. Explicit version 999 was rejected. A request needs `requestID` and unique item IDs. The local attachment map has the shape `{"red":"/absolute/disposable/path/red.png"}`. Item `metadata.title` and `organization.tags` were verified by subsequent Get. The tested organization keys `spaces`, `spaceIDs`, `spaceIds`, and `spaceNames` did not assign a space. The supported field for assigning a space in a CaptureRequest remains unverified.

## Observed results

| Case | Resurf build 144 |
| --- | --- |
| Text note | Exit 0, one `saved` item, stable capture ID on identical replay. |
| Unreachable loopback link | Exit 0 with one `saved` link. A subsequent list retained the supplied URL and reported no attachments. |
| Two local PNG asset items | Exit 0 with two `saved` results, distinct capture IDs, and one file on each capture. |
| One asset item with `assets: [...]` | Exit 2, `invalid_input`, reported missing singular `asset`. |
| One `post` item with assets | Exit 2, `invalid_input`, unrecognized item content kind. |
| Two asset items with an added `content.groupID`, and additional `content.assets` on the first | Both assets were individually reused. The probe produced no group. The tested fields do not establish the absence of a different grouping contract. |
| Text plus asset missing from the map | Exit 6, `partial_failure`. Text stayed saved. The missing item was `rejected` with `sourceUnavailable` and `retryable: false`. |
| Same failed batch and request ID with the missing map entry supplied | Exit 6. The original saved capture ID and rejected item were replayed at attempt 1. |
| Same payload and repaired map with a new request ID | Exit 0. It created a second text capture and reused the matching previously imported PNG by content. |
| Same successful request ID, changed text or appended item | Exit 5, `idempotency_conflict`. |
| Empty, 101 items, duplicate item IDs, or unsupported schema version | Exit 2, `invalid_input`. |

Successful response data exposed `batchID`, `counts`, `items`, `inputClosed`, `paused`, `cancelled`, and `revision`. The observed item records included `itemID`, `state`, `attempt`, `sequence`, `warnings`, and either `captureID` or `failure`.

## Preview 6 comparison

The packaged Scrollable helper from bundle build 6 did not advertise a public CLI Submit command. Help and actual note, link, separate-image and post fixture commands exited 1 with `unknown subcommand for capture`. The explicit candidate vault was not created. The pass7 debug helper returned the same diagnostic for the note fixture. Scrollable's MCP Submit and native Media Capture grouping are separate entry points and were outside this CLI check. There is no shared accepted CLI fixture to retain.

The tested packaged helper SHA-256 was `56f2d547746fe90715aa1489ee6e965190d6bf534698b1ae49f70be49b962c9a`.

## Replay

Create small local PNGs in an owned scratch directory, write the JSON request and attachment map there, then run:

```sh
"$HELPER" capture submit --vault "$SYNTHETIC_VAULT" \
  --request "$SCRATCH/request.json" --attachment-paths "$SCRATCH/paths.json" \
  --json --non-interactive
"$HELPER" capture list --vault "$SYNTHETIC_VAULT" --json --non-interactive --limit 50
```

For the partial case, add a second asset item with an attachment ID absent from the map. For replay, submit the same document without changing the request ID, then retry with a repaired map and compare outcomes.
