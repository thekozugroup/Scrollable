# Agent access QA

## Reference observations

On 3 December 2026, the Resurf 2.16.0 (144) helper was run only with an explicit `--vault` pointing to the supplied synthetic copy. The reference's empty backup and the original application were not modified. The helper was observed through its public CLI and newline-delimited MCP protocol; no binary inspection was used.

A live MCP connection negotiated protocol `2025-06-18`. Read-only discovery returned `resurf_find`, `resurf_get`, and `resurf_read`. With `--allow-write` and the synthetic vault's enabled settings, discovery also returned `resurf_create`, `resurf_submit`, `resurf_update`, `resurf_organize`, and `resurf_comment`. No trash tool appeared with those settings. The helper says settings are re-read for each call; this QA did not change reference settings to test revocation or enable trash.

`resurf_find` found the synthetic note, returning a versioned envelope in both text and structured content, including refinements and pagination. `resurf_get` returned its note body and metadata. `resurf_read` rejected `file:///etc/passwd`. In a further live check, `resurf_read` returned identical Markdown for `resurf://open/<id>` and its HTTPS open URL. `resurf_find` returned an invalid-input structured error for an invalid cursor; missing get IDs returned not-found errors, and missing open reads returned a text tool error. The reference create schema permits a local `file_path` and URL fetching; neither was exercised. The create, submit, update, organize, and comment schemas were inspected, but their MCP mutations were not individually exercised.

The actual CLI `capture update --triage archived` succeeded on the synthetic note. `capture --help` did not list a trash or restore command, and `capture update --help` exposes no trash or restore option. This establishes no general conclusion about other app interfaces. Scrollable RPC supports `update` with `trashed: true` and `trashed: false`, and supports archive through triage; these are separate from the reference CLI observations.

## Scrollable behavior and remaining differences

Read-only discovery includes the legacy `search`, `read`, `spaces` and `tags` tools as well as `scrollable_find`, `scrollable_get` and `scrollable_read`. An enabled local meaning index also exposes `scrollable_find_meaning`. The user can limit writes both at launch and in Settings. The server checks live vault permissions on each call. The [live scope comparison](qa/reference-live-scopes.md) records the tested reference and Scrollable behavior.

| Workflow | Scrollable behavior |
| --- | --- |
| Find | Search indexed words or use the separately enabled meaning tool. Filter by Space, tags, type, lifecycle state, pin or like/dislike. Sort by relevance, creation, update or last native open. `brief`, `summary` and `context` control the result detail. Opaque cursors are tied to the query and use offset pagination. |
| Get | Read 1–50 IDs in request order, with optional image previews for up to 20 captures. Results include annotations and available managed-file metadata. The `require_all` option turns a missing record into a failure for the request. |
| Read | Open a capture, a selected-capture handoff, a saved Markdown note, an attachment, a visual preview or the usage guide. Read tools recognize build-144 open links for matching IDs in the selected Scrollable vault. [Handoff](qa/agent-handoffs.md) · [File metadata and visual checks](qa/mcp-attachment-metadata.md) |
| Create and submit | Create a note or link with Add permission. Submit up to 100 text or link items with individual results. An optional per-item `retry_key` prevents duplicate saves across retries and server restarts. |
| Organize, update and comment | Organize permission enables metadata, pin, triage, tags and Spaces. Add permission enables comment operations. A combined update requires both. Conditional updates use the capture version returned by Get. [Write contract](qa/mcp-write-contract.md) |
| Trash and restore | Trash permission enables both actions. A caller can supply the current capture version for a conditional change. |

Read results use Scrollable's own response fields and URIs. The original raw envelope, reference-side derived files and reference batch identifiers remain compatibility gaps. New file paths supplied by an MCP client are rejected. Reads of managed files enforce vault boundaries and size limits. The [agent guide](agent-guide.md) explains how to retrieve both liked and disliked captures for a preference comparison.

## Repeatable differential check

The opt-in `differential_reference_find_get_read` integration test compares basic query discovery and note-body retrieval through both servers. It checks behavior, not complete schema parity. Supply an executable reference helper and an already initialized **disposable synthetic-only** reference vault containing one note. The test passes `--vault` explicitly, performs only read operations, and creates a temporary Scrollable vault. It contains no proprietary asset and makes no network request itself; whether the supplied reference executable uses the network is outside this test's control. For a strictly offline run, enforce network isolation externally.

```sh
SCROLLABLE_REFERENCE_BINARY=/absolute/path/to/resurf \
SCROLLABLE_REFERENCE_VAULT=/absolute/path/to/disposable/vault \
SCROLLABLE_REFERENCE_ID=synthetic_capture_id \
SCROLLABLE_REFERENCE_QUERY=unique_title_term \
SCROLLABLE_REFERENCE_BODY='synthetic note body' \
cargo test --test mcp_cli differential_reference_find_get_read -- --exact
```

The test skips when any variable is missing. The reference vault must already contain the specified ID, matching query, and body. The check was run successfully against the supplied synthetic copy on 3 December 2026. The reference binary and vault remain outside this repository.
