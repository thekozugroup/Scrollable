# Build 144 MCP contract inventory

## Scope and evidence

On 3 December 2026, the build 144 helper (server version 2.0.0) ran with an explicit `--vault` pointing to a disposable copy of the synthetic fixture. The server was initialized over newline-delimited JSON-RPC with MCP protocol `2025-06-18`. Discovery was read with `--allow-write` and the fixture's existing access settings. Negative calls used missing IDs, invalid arguments, or a disabled Trash scope; no existing capture was modified, no provider or external URL was contacted, and no private code or binary internals were inspected. The reference process was terminated and waited for after each session. MCP annotations and schema descriptions are advertised contracts; the negative tests are actual observations. A safe negative test does not prove all valid behavior.

With that fixture, `tools/list` advertised **eight** tools: `resurf_find`, `resurf_get`, `resurf_read`, `resurf_create`, `resurf_submit`, `resurf_update`, `resurf_organize`, and `resurf_comment`. A separate read-only discovery returned the first three. `resurf_trash` was not advertised under the fixture's access settings, but a direct call returned a structured Trash `scope_denied` error. Its enabled schema and behavior were not measured; absence from this list must not be interpreted as absence from the build.

Every advertised tool's input schema is an object with `additionalProperties: false`. Unless marked required below, a property is optional in its schema. Runtime validation can impose additional constraints.

## Input schemas and effects

Types below: `s` = string, `b` = boolean, `i` = integer, `s[]` = array of strings, `obj` = object. Defaults and bounds are as advertised.

### `resurf_find`

- `query: s`; `cursor: s`; `limit: i` (1–200, default 20; described default 5 and maximum 50 for context).
- `include: s` (`brief|summary|context`, default `brief`); `order: s` (`asc|desc`, default `desc`); `sort: s` (`relevance|created|updated|opened`).
- `pinned: b`; `state: s` (`active|deleted|all`, default `active`); `triage: s` (`inbox|later|archived`); `words_only: b` (default false).
- `spaces: s[]`; `space_match: s` (`all|any`, default `any`); `tags: s[]`; `tag_match: s` (`all|any`, default `all`); `types: s[]`.

Effect: read-only search. Advertised hints: readOnly=true, destructive=false, idempotent=true, openWorld=false. Invalid `limit: 0` returned `isError: true`, structured `invalid_input` with the limit and maximum.

Live comparison with Preview 61 used eight synthetic notes in each vault. `brief` returned flat ranked hits with an excerpt and no full body. `summary` returned the capture metadata under `items[].capture` with Space entries alongside it. `context` added `items[].detail` with the saved note text and defaulted to five results. Both completed the next page with the remaining three notes. The suite also matched the error code and limit details for zero brief results, a summary limit of 201, and a context limit of 51. Scrollable retains its own preference data and capture URIs. Reference refinements, alternatives, and additional provenance fields remain open.

Preview 62 adds first-page refinements across all filtered matches. Thirteen live paired cases matched the projected counts, applied selectors, page fields, or error code and details. The fixtures covered tags, Spaces, capture types, case-insensitive selectors, zero results, and empty refinements on continuation. The reference capped tag and Space refinements at 20. The same cursor could resume with a different limit or `include` value and rejected a changed query. Scrollable accepts that behavior for newly issued cursors. IDs, complete result payloads, provenance, and any nonempty `alternatives` response remain outside this comparison.

Preview 63 carries the local revision with structured Find results and lists the saved Markdown resource in context results. A seeded note in each product had a source URL and app, a comment, and a context section tied to a readable file entry with the same byte count. Scrollable Find and Get agreed on the local version before and after a description edit, and a stale revision returned `conflict`. Build 144 Find and Get agreed with each other but both reported version 1 before and after the observed edit. Vendor device names, source-domain and origin metadata, and original file IDs are separate from Scrollable's local data.

Preview 65 matched the reference's saved note in summary and context results, and matched the ordered comment and highlight text and markers in context. Brief omitted the saved note. CLI and MCP context expose OCR and extracted PDF text as linked resources, with availability and truncation flags. Raw annotation IDs, timestamps, and source metadata remain separate. [Media comparison](qa/mcp-attachment-metadata.md#find-context-in-preview-65)

Preview 66 preserves imported source metadata separately from the live source URL and app. Eighty projected CLI and MCP Find and Get results agreed on source and device fields, spanning five URL forms and four edit states. The fixture included mixed-case hosts with ports, IPv6, internationalized domains, a trailing dot and a percent-escaped host. An unchanged re-import can fill missing provenance in an older receipt without changing the local revision. Full backups retain it. CSV and replica exchange carry the live URL and app. [Import behavior](resurf-vault-import.md#resurf-2x-folder) Six imported file captures also matched their source objects in CLI Get. Four subsequent edits to one file capture kept its original kind and filename.

Preview 73 matched the rank, match mode, match field, and excerpt projections of 84 paired Find cases across brief, summary, and context. Preview 72 matched 15 of those projections. The fixtures include title, description, note body, tag, URL, source app, terms split across fields, a late Markdown match, and empty results. Reported terms and total counts also matched in all 84 cases. Build 144 returned an empty alternatives object throughout these probes. The field inventory still differs where the apps index different data. Enabled semantic alternatives and raw response equality remain open. [Find projection evidence](qa/find-excerpts.md)

An isolated Build 144 replay produced a nonempty `alternatives.withoutFilters` response. Eight synthetic notes matched `swatches` and the image type filter excluded all eight. The alternative returned count 8 and three ranked samples, even with the primary page limited to one. Brief samples used flat fields. Summary and context samples nested capture metadata. None carried the context detail. An explicit ascending creation sort applied to the primary query did not change the alternative sample order. The alternatives object stayed empty when the filter admitted matches or the unfiltered query returned zero. Preview 81 renders the filtered-empty count in CLI Markdown. Structured CLI and MCP samples still require implementation and replay.

Preview 82 returns `alternatives.withoutFilters` in structured CLI and MCP Find. A first page with zero filtered hits can return the count and up to three samples after relaxing the type, tag, Space, triage, and pin filters. The selected vault, preference, lifecycle and query remain in effect. The original empty result, total, refinements, and cursor remain authoritative. Brief samples stay flat. Summary and context samples return capture metadata without the optional full context section. Markdown uses the same alternative count.

Preview 85 matches Build 144's `invalid_usage` response for nonblank text in the `deleted` or `all` states. Whitespace-only input is a browse request. Nine paired projections covered active text, deleted and all-state errors, named color and punctuation queries, sorting and cursor precedence, and browsing. All-state browsing verified the new capture's membership because the two disposable vaults contained different controls. [CLI lifecycle checks](qa/cli.md#find-lifecycle-in-preview-85)

The populated mixed-backup check verified all six deleted IDs in order. MCP now uses the precise imported creation timestamps used by CLI Find. Both helpers returned the same nine all-state IDs. Preview 89 resolves the descending tie difference. It matched all six MCP projections on the original backup and all six on the copy with identical creation dates. [Creation-time evidence](qa/cli.md#imported-creation-time-ties)

Nine paired MCP cases and ten paired CLI cases matched their projections. Text cases checked capture ID, rank, match field, snippet, tags, Space labels, and sample shape. Browse-only cases checked count and sample size. Build 144 returned a stable filesystem enumeration order in the tested browse-only fixture. Scrollable uses creation order. Full envelopes, semantic alternatives, and the reference restriction on text search outside active captures remain open. [CLI QA](qa/cli.md#ranked-find-alternatives)

### `resurf_get`

- **Required:** `ids: s[]` (1–50 items, each nonempty); accepts IDs, Resurf open URIs, or returned HTTPS open URLs.
- `include_images: b` (default false); `require_all: b` (default false); `size: i` (128–1024, default 512 for previews). Description limits image previews to 20 captures and 8 MiB overall.

Effect: read-only hydration. Hints: readOnly=true, destructive=false, idempotent=true, openWorld=false. `ids: []` returned structured `invalid_input`; `ids: ["missing"]` returned `not_found`, a failed item, and `isError: true`.

Preview 114 returns `partial_failure` for mixed batches, with successful and failed items in request order. Multiple missing IDs return `not_found` with `failedCount`. With `require_all`, the first missing ID is identified and no results or preview images are returned. These rules apply with and without image previews. Both structured and text results use the same error.

MCP Get adds `type`, `pinned`, `deleted`, `commentCount`, RFC 3339 dates, and the Scrollable capture URI alongside the existing capture fields. The imported creation date retains its precision while its stored creation second agrees. `sourceUpdatedAt` preserves the imported value when subsequent local edits advance `updatedAt`. Scrollable revision numbers, the reference's hosted open link, and its default `metadata` object still differ. [Batch QA](qa/cli.md#batch-get-errors-in-preview-114)

### Default text context in Preview 115

Build 144 emits default context for saved notes and supported text originals, plus registered OCR, extracted PDF text, reader Markdown and metadata, and video preview metadata. A synthetic PNG without OCR and a UTF-8 file with a binary extension returned empty sections. The text cutoff was 20,000 graphemes, including emoji sequences, decomposed accents, and CRLF. For the 242,000-byte Unicode fixture, it returned 62,855 bytes. A UTF-8 BOM was absent from text and counted in the original size. Malformed UTF-8 anywhere in the file, including beyond the excerpt, returned `invalid_encoding`. A removed managed text file returned `content_unavailable`.

The downloaded Scrollable build matched all 40 projected results across synthetic originals and three Build 144 backups, including five extra encoding and chunk-boundary cases. The projection included context completeness and each ordered section's kind, MIME type, byte count, availability, truncation, text and error code. A batch containing the same Unicode capture ID 50 times returned 4,000,000 excerpt bytes in both products. That preview limited each section to 256 KiB and each batch to 4 MiB of new excerpt text and 32 MiB of attachment validation reads. Managed links resolve through `files[].id` and `uri`. The new sections omit filesystem paths. Saved articles with only reader text can return that text as a local fallback.

Preview 151 raised the MCP Get section ceiling to 1 MiB and retained the 20,000-grapheme cutoff and the existing 4 MiB batch output and 32 MiB attachment-read budgets. A synthetic text original contained 20,001 family emoji clusters in 500,025 UTF-8 bytes. Build 144 and the downloaded preview both returned exactly 20,000 clusters (500,000 bytes), marked the excerpt truncated and reported the context as incomplete. The previous preview returned 10,485 clusters (262,125 bytes). A ten-item repeat produced 5,000,000 excerpt bytes in Build 144. Scrollable's batch cap still limits that workload.

### Long Get batches in Preview 270

Build 144 and the Preview 270 source helper returned 500,000 excerpt bytes per item in batches of 1, 10, 20, and 50. Each request repeated the ID of the same synthetic UTF-8 original. Preview 269 returned 4,194,300 excerpt bytes in each batch of 10 or more. That was eight full excerpts, one partial excerpt, and then empty excerpts. Preview 270 raises the batch text limit to 24 MiB. The 1 MiB section limit, 20,000-grapheme cutoff, and 32 MiB attachment-validation limit still apply. The largest compared batch carried 25,000,000 excerpt bytes and approximately 50 MB over stdio. The reference's behavior beyond this excerpt total remains open.

### Capture metadata and annotations in Preview 116

Build 144 includes highlights in Get's `comments` array and `commentCount`. Compact CLI Get keeps the count and omits the array. Scrollable now follows those rules in structured CLI and MCP Get. The local annotation ID, original text, quote, highlight flag and PDF page are available to agents. Imported reference annotation IDs, text prefix and suffix, PDF rectangles and edit timestamps remain outside the projection.

Get context includes capture state, the note's logical filename when present, and the Scrollable revision. Imported lifecycle dates are available while the capture retains the imported revision timestamp and its current state agrees. After a local edit, Get reports the current state and preserves the original update time as `sourceUpdatedAt`. The reference's remote upload flag and hosted open URL are vendor-specific.

Seventeen captures from two backups and one disposable reference vault agreed on annotation count and the ordered text, quote, highlight flag and PDF page. The capture details also matched the saved lifecycle timestamps and the note filename where a managed note exists. The sample covered default MCP Get, CLI Get with context and compact CLI Get, for 51 paired projections. Local unpin and re-pin retained the live pin state without claiming the source pin timestamp as a local event.

### Imported annotation anchors in Preview 132

A synthetic PDF highlight on page 71 and a Unicode note highlight were read through the Build 144 public helper and Scrollable's imported vault. Default CLI Get, CLI Get with context, MCP Get, and contextual Find in both interfaces matched all ten projected annotation records. The comparison mapped Build 144's annotation ID to Scrollable's `sourceId` and compared text, quote, highlight flag, original timestamps, attribution, text anchors, PDF page and normalized rectangles where present. Compact CLI Get matched both counts and omitted the annotation list in both apps. The local identifier remains available for editing and deletion. [Import behavior](resurf-vault-import.md#resurf-2x-folder)

### Imported Get content metadata in Preview 144

Three synthetic Build 144 backups supplied 15 captures. Preview 143 omitted the reference's declared `note.md` path on media and links and omitted the screenshot cover choice on two links. The fix matched all 15 `metadata.content` objects and file counts. A declared note path can exist without a saved note file. Only readable files appear in the file inventory. Reimporting an unchanged source backfills the path on an older receipt while retaining local edits. Scrollable retains its local revision and state fields. Two untitled reference notes still have generated display titles after import.

### `resurf_read`

- **Required:** `uri: s` (minimum length 1), described for handoff, open, HTTPS open URL, or registered file URI.
- `size: i` (0–4096, default 2048; description allows 0 or 128–4096 for image files).

Effect: read-only content retrieval. Hints: readOnly=true, destructive=false, idempotent=true, openWorld=false. `file:///etc/passwd` returned an error text block and `isError: true`; no content was returned. This tool does not advertise an output schema and its text error was not a structured envelope.

Preview 144 applies the file size argument rule to imported text and binary files as well as images. The paired Build 144 MCP check on a synthetic image matched all 22 error and payload-type projections across its original, palette, OCR, and capture links. File reads accept 0 or 128–4096. Capture links ignored 127. The projection compares the resource or image block when the reference includes an additional status text block.

In Preview 146 the Read tool also validates explicit sizes on saved note file links and ignores size on capture and handoff links. Missing or invalid text URIs and unknown arguments use text tool errors without a structured envelope. With a synthetic Build 144 note, 17 paired calls matched their response shapes, including invalid sizes, missing captures, missing handoffs and a rejected local-file URI. The Read discovery fields matched the Build 144 types, required URI, size bounds and default, and four action hints. Product-specific URIs and error wording remain visible.

### `resurf_create`

- `markdown: s` (minimum length 1), `url: s`, or `file_path: s`; runtime requires exactly one.
- `title: s`, `description: s`, `source_app: s`, `source_url: s`, `create_spaces: b` (default false).
- `spaces: s[]` (maximum 50, each nonempty); `tags: s[]` (maximum 100, each nonempty).

Effect: creates a note, link, or local-file capture; its description says link capture may fetch a URL and create-spaces may create Spaces. Hints: readOnly=false, destructive=false, idempotent=false, openWorld=true. Empty arguments and simultaneous markdown plus URL each returned structured `invalid_input`; no URL was fetched.

### `resurf_submit`

- **Required:** `request: obj`; `attachment_paths: obj` with string values.
- Description identifies CaptureRequest v1 item content variants `text`, `link`, `asset`, and `remoteAsset`; schema does not specify the request object's inner fields.

Effect: bulk submission may create captures, read specified local attachments, and fetch remote assets according to its description. Hints: readOnly=false, destructive=false, idempotent=false, openWorld=true. Missing `request` returned structured `invalid_input`. No file or remote asset was submitted in this inventory.

### `resurf_update`

- **Required:** `id: s`.
- `title`, `description`, `source_url`, `source_app`, `quote_attribution`: `s`; `pin: b`; `triage: s` (`inbox|later|archived`); `if_version: i`; `create_spaces: b` (default false).
- `add_tags`, `remove_tags`, `add_spaces`, `remove_spaces`, `add_comments`, `remove_comments`: `s[]`.
- `update_comments`: array of objects with **required** `id: s` and `text: s`, and no additional properties.

Effect: metadata, organization and comment mutations; description says removing a highlight's comment removes that highlight. Adding comments is non-idempotent; empty text metadata values clear corresponding fields. Hints: readOnly=false, destructive=true, idempotent=false, openWorld=false. Missing ID returned structured `invalid_input`. Split Add/Organize permission behavior for mixed patches was not tested in this inventory.

Preview 155 trims titles passed to `scrollable_update`. An empty or whitespace-only title clears the title. The update result and subsequent MCP Get omit the title, and the note body remains available. The regression exercises both cases through stdio and checks the persisted title. In the Build 144 follow-up, Organize was disabled and all three matching MCP writes returned `scope_denied`. The public CLI's title clearing was measured separately in Preview 150. [CLI evidence](qa/cli.md#versioned-capture-updates)

### `resurf_organize`

- **Required:** `id: s`.
- `pin: b`; `triage: s` (`inbox|later|archived`); `if_version: i`; `create_spaces: b` (default false).
- `add_tags`, `remove_tags`, `add_spaces`, `remove_spaces`: `s[]`.

Effect: changes pin, triage, tags and Spaces; description says not note content. Hints: readOnly=false, destructive=true, idempotent=true, openWorld=false. A pin request for `missing` returned structured `not_found`.

### `resurf_comment`

- **Required:** `id: s`, `text: s` (1–10,000 characters per schema).

Effect: appends an AI-attributed comment; repeating may add another. Hints: readOnly=false, destructive=false, idempotent=false, openWorld=false. Commenting on `missing` returned structured `not_found`.

## Outputs and resources

The seven tools other than `resurf_read` advertise the same output schema: object, no additional properties; required `schemaVersion: s`, `command: s`, `ok: b`, `warnings: array`, `meta: obj`; optional `data: obj`, `error: obj`, `page: object|null`, and `requestId: s`. In the negative tests, their tool results included both a JSON text block and `structuredContent`, with `isError: true`; failures used `resurf.cli/v1` and error objects with `code`, `message`, `retryable`, and sometimes `details`. Read's failed URI produced text and `isError`, without `structuredContent`.

The reference listed `resurf://skill` as a Markdown resource and advertised templates `resurf://handoff/{id}`, `resurf://open/{id}`, and `resurf://file/{captureId}/{fileId}`. Prior synthetic resource observations, including Markdown open and registered-file reads, are in [agent handoffs QA](qa/agent-handoffs.md). Successful reference handoff creation, expiry, and contents remain unmeasured.

### Imported capture link discovery in Preview 266

The installed Build 144 helper advertised `resurf://open/{id}` as a Markdown resource template. Preview 265 could resolve the URI with both `resources/read` and `scrollable_read` but omitted it from discovery. Preview 266 advertises the same URI pattern and MIME type with a label for imported captures.

A native Build 144 CLI note was imported into a disposable Scrollable library. Both servers discovered the template, returned the same synthetic note body from both MCP read routes, and agreed on the missing and malformed resource error codes. Each server's tool and resource Markdown matched within that server. The full Markdown differs between servers in metadata and file-link formatting. This comparison covers capture-link discovery and resolution. Native selection-handoff creation remains open.

### Read-only discovery recheck

Build 144 and the Preview 144 source each advertised the same four Get input names, required fields, types and bounds. Find advertises all 15 reference input names and adds color, offset, preference, scope, and the `archive` alias for `archived`. Find and Get advertise the same four action hints. Read advertises the same input names and numeric bounds. Build 144 additionally advertises action hints, a nonempty URI constraint and a 2048 size default on Read. Neither Read tool advertises an output schema. This recheck covers discovery under read-only settings on synthetic vaults.

A later read-only `tools/list` comparison with the Preview 276 source verified the same Read input types, required URI, URI minimum length, size bounds and default, and all four action hints in both helpers. Both leave the output schema unset. The tool names and descriptions differ. This closes those discovery discrepancies. Successful native selection links remain a separate check.

## Discrepancies for a Rust implementer

This comparison uses `tools/list` from the available pass5 Scrollable binary with all three local permissions enabled; it may not reflect later working-tree edits. Local `scrollable_*` names and `scrollable.cli/v1` identity are intentional differences. Retain existing security boundaries: reference support for server-side arbitrary `file_path` is not a reason to expose unrestricted local file access.

1. **Find schema:** local `scrollable_find` advertises `query`, `types`, `tags`, `spaces`, matching modes, active/deleted state, triage, cursor and limit, plus local scope, preference and offset. It does not advertise reference `include`, `order`, `pinned`, `sort`, `words_only`, or `state: all`. Reference has richer output interpretation and refinements; verify behavior before asserting full parity.
2. **Get/read schema:** local get lacks `include_images` and `size`; local read lacks `size`. Reference advertises image resizing and up to 8 MiB; local attachment behavior and limits differ. Do not treat image previews as verified by this inventory.
3. **Create/submit:** local create accepts markdown, URL, title, tags but not reference description, source fields, spaces or create-spaces. Local submit takes only `request`, not `attachment_paths`, and supports a narrower content model and different retry contract. The reference's arbitrary-file input is intentionally outside the local safe boundary.
4. **Update/organize/comment:** local update lacks `if_version`, description, source app, attribution and all comment-editing fields; organize lacks `if_version` and `create_spaces`. Local tools add `due_at`. Local `scrollable_comment` schema declares string fields but does not advertise reference's text length constraints. Reference comment deletion can remove a highlight and requires separate safety and data-model analysis.
5. **Trash and permission shape:** local legacy `update` exposes `trashed` under Trash permission; no prefixed Trash tool was advertised by the observed local binary. Reference Trash schema under enabled permission and live reference revocation remain untested. Prior local changes provide structured `scope_denied` for five prefixed write tools; confirm actual running binary/version before relying on them.
6. **Errors and metadata:** reference negative cases for find/get/create/submit/update/organize/comment are structured tool results. Local implementations may return JSON-RPC errors or plain text for comparable validation and write failures. Match useful error categories without claiming identical vendor metadata or error wording; preserve legacy clients.
7. **Discoverability and annotations:** reference tool declarations include the hints listed above and output schemas for seven tools. Compare annotations and output schemas for each local tool before changing them; `resurf_read` has no advertised output schema.

No positive writes, live reference settings mutations, file access beyond the synthetic fixture, arbitrary file reads, remote fetches, comment deletion, Trash mutation, or successful reference handoff was attempted in this inventory.
