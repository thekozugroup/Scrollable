# Agent access QA

## Reference observations

On 3 December 2026, the Resurf 2.16.0 (144) helper was run only with an explicit `--vault` pointing to the supplied synthetic copy. The reference's empty backup and the original application were not modified. The helper was observed through its public CLI and newline-delimited MCP protocol; no binary inspection was used.

A live MCP connection negotiated protocol `2025-06-18`. Read-only discovery returned `resurf_find`, `resurf_get`, and `resurf_read`. With `--allow-write` and the synthetic vault's enabled settings, discovery also returned `resurf_create`, `resurf_submit`, `resurf_update`, `resurf_organize`, and `resurf_comment`. No trash tool appeared with those settings. The helper says settings are re-read for each call; this QA did not change reference settings to test revocation or enable trash.

`resurf_find` found the synthetic note, returning a versioned envelope in both text and structured content, including refinements and pagination. `resurf_get` returned its note body and metadata. `resurf_read` rejected `file:///etc/passwd`. The reference create schema permits a local `file_path` and URL fetching; neither was exercised. The create, submit, update, organize, and comment schemas were inspected, but their MCP mutations were not individually exercised.

The actual CLI `capture update --triage archived` succeeded on the synthetic note. `capture --help` did not list a trash or restore command, and `capture update --help` exposes no trash or restore option. This establishes no general conclusion about other app interfaces. Scrollable RPC supports `update` with `trashed: true` and `trashed: false`, and supports archive through triage; these are separate from the reference CLI observations.

## Scrollable behavior and remaining differences

Read-only discovery includes the legacy `search`, `read`, `spaces`, and `tags` and the prefixed `scrollable_find`, `scrollable_get`, and `scrollable_read`. Add permission enables `save`, `add_space`, `scrollable_create`, `scrollable_submit`, and `scrollable_comment`. Organize enables `scrollable_organize` and `scrollable_update`; the legacy `update` also appears for Trash permission. The server ceiling requires `--allow-write`, and the corresponding vault permission is read again per request. The existing `update` can trash and restore when Trash is enabled.

- **Find:** `query`, arrays of `types`, `tags`, and `spaces`, `tag_match` (default all), `space_match` (default any), `state` (active or deleted), `scope`, `triage`, `preference`, `offset`, and `limit` are supported. Matching uses local store semantics and exact tag/space names. The result is a text-encoded array, not the reference envelope. The reference's `cursor`, `include`, `order`, `pinned`, `sort`, `words_only`, `state: all`, relevance/semantic search, phrase handling, refinements, pagination envelope, and structured content are absent. Scrollable adds scope, preference, and offset.
- **Get:** `ids` (1–50) and `require_all` return per-ID local captures, annotations, and a managed attachment URI where present. The reference's `include_images`, `size`, open URLs as IDs, its capture shape, result envelope, and image previews are absent.
- **Read:** `scrollable://open/<id>` returns a JSON capture as text. `scrollable://file/<id>/attachment` reads only that capture's managed attachment, rejects symlinks and path escapes, and limits raw bytes to 1 MiB. Recognized PNG, JPEG, GIF, WebP, WAV, MP3, M4A, and OGG extensions produce native MCP image/audio blocks; PDF and other binary files produce an embedded resource blob. Other valid UTF-8 files produce text. MIME type is inferred from the extension, not file contents. Reference handoff, skill, file IDs, image resizing, 8 MiB limit, Markdown rendering, HTTPS links, and resource discovery are absent.
- **Create:** accepts title, markdown or URL, and tags. No local file path, remote fetch, description, source metadata, spaces, or create-spaces option is accepted. It returns the local capture JSON rather than a reference envelope.
- **Submit:** accepts up to 100 `request.items` with item IDs and text or link content, returning per-item successes and failures. Asset and remote-asset items, attachment paths, most metadata, request/batch tracking, and reference response schema are absent. Each item may include an optional `retry_key` (a nonempty string of at most 512 bytes). The key is vault-wide and is bound atomically to the normalized kind, title, and text or URL plus the saved capture ID. A matching retry returns the same capture, including subsequent edits; changed input using the same key fails. Items without keys create independent captures. Item `id` is a response correlation ID, not a retry key. This is a Scrollable-specific contract; it does not implement the reference's requestID, batchID, or durable per-item result schema. Keys persist across server restarts in the vault database.
- **Comment:** adds a comment annotation under Add permission; its text must be nonempty and at most 10,000 bytes. Comment attribution and the reference envelope are absent.
- **Organize and update:** pin, triage, and additive/removal tags and spaces are supported; update additionally accepts title and source URL. Optimistic version checks, explicit create-spaces behavior, description, source app, attribution, and comment updates/removals are absent. Space names are created by the underlying store when needed. Concurrent read-modify-write changes to tags or spaces can overwrite each other. Neither tool changes note content.

Legacy tool schemas and the local error shapes remain different from the reference. No MCP tool accepts an arbitrary filesystem path. MCP tests use synthetic temporary vaults; they cover live revocation, the write ceiling, partial bulk results, comments, filters, binary encoding, attachment limits, and symlink/path rejection.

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
