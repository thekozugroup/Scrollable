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

The three shapes were tested in separate submissions or batches. Omission of `schemaVersion` also worked. Explicit version 999 was rejected. A request needs `requestID` and unique item IDs. The local attachment map has the shape `{"red":"/absolute/disposable/path/red.png"}`. Item `metadata.title` and `organization.tags` were verified by subsequent Get. The follow-up probe below verified the case-sensitive field `organization.spaceIDs`.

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

## Current Scrollable source comparison

On 2026-12-03, the same JSON requests and two synthetic PNGs were run against the public CLI of Resurf 2.0.0 build 144 and a fresh Scrollable debug build. The reference used an explicit disposable copy of a synthetic vault with one existing note. Scrollable used a separate empty vault. All ten cases below matched on exit status and the asserted item outcomes.

| Submission | Both helpers |
| --- | --- |
| Text plus unmapped asset | Exit 6 and `partial_failure`. The text was saved and the asset was rejected with `sourceUnavailable` and `retryable: false`. |
| Identical partial replay | Exit 6. Same capture ID and per-item results at attempt 1. Receipt revision increased from 5 to 6. |
| Repaired map, same request ID | Exit 6. Same per-item results. Receipt revision increased to 7. |
| Changed text, same request ID | Exit 5 and `idempotency_conflict`. |
| Repaired map, new request ID, two distinct PNGs | Exit 0. The note and both images were saved with distinct capture IDs. |
| Successful replay with an empty map | Exit 0. Same capture IDs and per-item results. |
| Previously submitted asset, new request ID | Exit 0. The item was `reused` with its original capture ID. |
| Unsupported schema version | Exit 2 and `invalid_input`. |
| Valid note followed by an assets-only array | Exit 2 and `invalid_input`. |
| Duplicate item IDs | Exit 2 and `invalid_input`. |

Final lists contained two submitted notes and two images per helper, plus the reference vault's existing note. The Scrollable regression also checks that malformed requests leave a missing vault uncreated, that each image has one named attachment, and that supplying changed file bytes to an already completed request replays its receipt. Separate build 144 probes confirmed that a repeated link URL under a new request ID reuses the capture and that an unreadable mapped file reports a per-item `persistence` failure. Revisions are receipt-local and sequence values are vault-local.

Scrollable uses its own CLI envelope identifier and diagnostics. Local paths are accepted only by the CLI command. Asset reuse is indexed for files saved through this command. Remote assets and the full publisher metadata schema are outside the verified local subset. The native grouped-post RPC and atomic MCP Submit have separate regression coverage.

## Space assignment and interrupted submissions

The build 144 CLI accepted `items[].organization.spaceIDs` as an array of space IDs from `space list`. A two-space submission returned both IDs in order, with the first as `primarySpaceId`. A string in place of the array returned `invalid_input`. A new request reusing the same link appended the requested space and retained the existing primary. The probe used a disposable vault and loopback URL.

Scrollable accepts the same field with local space names from `space list`, which are its space identifiers. It uses the existing ordered space membership writer. New names follow Scrollable's normal behavior of creating named spaces.

A regression starts three CLI processes against a locked synthetic vault. Two use the same request ID, and all use the same asset. It checks that partial receipts agree on the capture ID, that only one capture and file are stored, and that the next submit removes a simulated orphan while preserving unrelated files. The orphan represents an interruption before SQLite committed the receipt. Recovery runs under the same writer lock and is limited to files named by the CLI stager.

## Replay

Create small local PNGs in an owned scratch directory, write the JSON request and attachment map there, then run:

```sh
"$HELPER" capture submit --vault "$SYNTHETIC_VAULT" \
  --request "$SCRATCH/request.json" --attachment-paths "$SCRATCH/paths.json" \
  --json --non-interactive
"$HELPER" capture list --vault "$SYNTHETIC_VAULT" --json --non-interactive --limit 50
```

For the partial case, add a second asset item with an attachment ID absent from the map. For replay, submit the same document without changing the request ID, then retry with a repaired map and compare outcomes.

## Versioned submissions over MCP in Preview 93

`scrollable_submit` accepts a CaptureRequest v1 envelope when the request has `requestID` or `schemaVersion`. A versioned request needs a nonblank request ID and unique item IDs. Its receipt includes a batch ID, revision, counts and ordered item outcomes. CLI and MCP share the receipt in the selected vault. An identical request replays the stored outcomes, including any rejected items. A changed request with the same ID returns `idempotency_conflict`. The earlier MCP request without either marker keeps its per-item retry keys and output.

Text batches preserve supplied descriptions, citation URLs, tags and existing Space membership. Link batches use the capture URL as their source. Reusing a link with requested organization changes requires Organize access. An Add-only caller receives a rejected item and the existing capture stays unchanged. Agent batches accept text and links. The local CLI handles paths for imported files.

The seven paired cases compare Build 144's CLI with Scrollable's MCP on disposable vaults. They measure complete and partial receipts, identical replay, changed input, duplicate item IDs, an unsupported version and a missing request ID. The projection compares receipt revision, counts, item status and failure detail. It checks that each product reuses its own original capture ID. Public Get also matched title, description, type, tags and citation URL. The installed Build 144 MCP server had its Add scope off for the fixture and rejected the native protocol call with `scope_denied`. Direct Build 144 MCP receipt comparison remains open. [Build 144 permissions](https://resurf.so/guides/agent-access)

## Markdown note titles in Preview 160

Versioned text submissions use the shared Markdown title derivation. An omitted, null, or blank metadata title requests derivation. A nonblank title keeps its text after trimming. A note with no derivable title remains untitled. The original Markdown is stored unchanged.

The paired CLI replay matched all nine ordered cases for headings, links, fences, image-only lines, grapheme truncation, CRLF, explicit and blank titles, and rejection of a whitespace-only body. The eight saved bodies matched their original bytes. Retrying the request returned the same item outcomes and capture IDs in each vault. A separate request containing two different items with identical note bodies saved two distinct captures in both helpers. The candidate MCP regression checks the shared CLI receipt, exact body readback, permission enforcement, and same-ID conflicts.

## Ordered text and link receipts

Compared Build 144 CLI and Preview 198 versioned MCP with one synthetic Markdown note and one loopback link. Against initially empty vaults, both initial and replay receipts matched on batch ID, input closure, pause and cancellation state, counts, revision, and ordered item IDs, states, attempts, sequences, warnings and failure fields. Each implementation reused its own capture IDs and advanced the receipt revision from 6 to 7 on replay.

With one existing synthetic note, Build 144 assigned sequence numbers 2 and 3. Scrollable assigned 1 and 2. The same offset appeared when the baseline note was imported and when both helpers captured it directly. After a new direct note between batches, Build 144 assigned sequence 5 to the next submitted item. The ordered receipts remain stable within each vault. The Build 144 MCP Submit success path remains open.

### Shared intake sequence in Preview 200

In the paired lifecycle, a direct note took the first sequence. The first submitted link returned 2, reusing the link returned 3, a rejected blank note returned 4, and a second direct note consumed 5. Retrying the first request kept its original sequence 2 and capture ID. The next new batch returned 6. Both helpers matched the receipt flags, counts, revisions, ordered item states, attempts and warnings.

Schema 36 allocates sequences inside the vault write transaction. Reopening a schema 35 vault with one direct note and one older saved receipt preserved that receipt at sequence 1. The next batch received sequence 3. The upgrade reconstructs the starting counter from the highest retained receipt sequence and surviving captures outside those receipts.
