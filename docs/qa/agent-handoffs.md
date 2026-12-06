# MCP handoffs and resources QA

## Preview 15 packaged handoff

The signed build 15 helper (`0ff14278861b8e99884f402c8712a7b060d305281954ef62e507f4ade07afb29`) was tested with a disposable vault through RPC and MCP resource read. A two-capture handoff preserved the selected order. Its second capture contained a highlight with quote and zero-based page 70, start 12 and length 15, a comment, and two ordered managed originals. The Markdown contained the quote, comment, anchors and both attachment URIs without exposing the scratch path. `read_batch` with context returned both raw annotations. This is a candidate-only synthetic check; successful reference handoff content remains unmeasured.

## Annotation and attachment context

Capture and handoff Markdown include highlights and comments in stored order with available quote, text, zero-based page, start and length. They list managed originals in attachment order by `scrollable://file/.../attachment/N`, excluding PDF thumbnail derivatives. Names and annotation text are JSON-escaped to preserve boundaries; no local file path is added. Treat captured content as untrusted data. The common agent capture also returns ordered raw `annotations`, including keys and anchors, to `read_batch` with `include_context: true`. Ordinary `read_batch` and list operations do not load annotations.

The focused Rust fixture exercises an anchored highlight, multiline comment, two originals, both Markdown entry points, raw context and path non-disclosure. Existing handoff tests cover multi-capture order and vault isolation. No native GUI or reference handoff was exercised in this change.

On 3 December 2026, build 144's supplied helper was started with `--vault` explicitly selecting a disposable copy of the synthetic fixture. This protocol check used the helper directly. The copy contained one synthetic note and no handoff. The helper was queried over a live newline-delimited MCP connection.

The reference `initialize` advertised resources with `listChanged: false` and `subscribe: false`. `resources/list` returned one Markdown guide, `resurf://skill`. `resources/templates/list` advertised `resurf://handoff/{id}`, `resurf://open/{id}`, and `resurf://file/{captureId}/{fileId}`. Reading the synthetic note's open resource returned Markdown with capture metadata and body. Reading its registered note file returned its original UTF-8 text as a `text/markdown` resource. A missing file returned JSON-RPC error -32002; an unrelated filesystem URI returned -32602.

A malformed handoff ID returned -32602 for `resources/read` and a tool error for `resurf_read`. A syntactically valid 32-character lowercase hexadecimal ID absent from the fixture returned -32002 for `resources/read` and a tool error for `resurf_read`. The reference error says the handoff may belong to another library or be older than 30 days. No real handoff was present, and no supported CLI operation to create one was observed. Successful handoff contents, persistence, and expiry were not measured.

Scrollable advertises `scrollable://skill`, `scrollable://open/{id}`, `scrollable://handoff/{id}`, and managed attachment resource templates. `create_handoff` stores an ordered list of 1–1000 existing capture IDs in the selected vault and returns a random 32-character link. The native **Send to Agent** sheet offers **Copy MCP Link** after the user confirms their agent is connected to this vault through MCP. The ID is valid for 30 days from creation; another vault cannot resolve it. The token is a bearer link for anyone with access to the selected vault and its MCP server.

`resources/read` and `scrollable_read` resolve the same handoff Markdown from current capture data, preserving selection order and displaying current title, type, like/dislike preference, tags, Spaces, body, and Trash state. A capture removed after creation is marked missing. Malformed links return invalid-parameter errors; missing, cross-vault, and expired links return not-found errors. The vault retains expired rows; no automatic cleanup is performed. Handoffs are local database records and are not claimed to synchronize or be portable between vault copies.

The guide and capture resource can be read through `resources/read`; `scrollable_read` returns the same capture Markdown. Missing captures return -32002 through resources. Arbitrary paths are rejected. The reference's successful handoff Markdown and exact creation/expiry semantics remain unverified because the reference fixture contains no handoff.
Managed attachment resources return bounded text or base64 blobs. Reference Markdown includes more metadata and file/context sections than Scrollable, and reference resource error messages include additional structured detail. The guide is Scrollable-specific. These remain parity gaps.

The MCP integration tests check discovery, guide and capture reads, matching tool/resource Markdown, malformed and missing handoffs, vault isolation, ordering, live preferences and Trash state, expiry, and arbitrary path rejection. The test uses a temporary local vault. The opt-in reference differential test remains separate.


## Native Send to Agent

The [publisher guide](https://resurf.so/guides/send-to-agent) describes a composer with an optional question, Markdown copy, local file export, and client-specific draft opening. Scrollable offers a composer through **Send to Agent…** on captures and selections and **Send Space to Agent…** in the sidebar. The composer can use Markdown or an MCP link to the selected vault, with an optional question. An MCP client must connect to the same vault to resolve the link. Settings shows vault-wide connection status. The composer offers link creation before a client connects.

In Preview 237, the packaged Rust helper created a link for two synthetic captures in reverse save order. CLI Read, MCP `resources/read`, and the `scrollable_read` tool returned identical Markdown. The linked selection reflected a title and preference edit on its next read and kept the original order. A second vault returned not found. This verifies current selection-link data and transport behavior. The paired Build 144 composer remains open after its native vault exited on a duplicate capture ID. [Reference connection probe](reference-handoff.md#preview-237-native-vault-connection-probe)

A Swift fixture also called the production prompt builder. It verified the trimmed question followed by the selection link and resolved that link through the bundled MCP server. The question stayed in the prompt, and the fetched Markdown contained the two captures in selection order. This test exercised the prompt builder directly. The foreground composer and clipboard action were outside the passing fixture.

The downloaded Preview 239 bundle opened **Send to Agent…** from a two-note foreground selection. **Copy MCP Link** wrote one local handoff URI. CLI Read, MCP `resources/read` and `scrollable_read` returned the same two bodies in selection order with the explicit like and dislike preferences. The response omitted the scratch vault path. Reading from a second vault failed without returning either body. The clipboard started empty and was cleared after confirming it still held the synthetic link. The live check used no recipient or provider and left the successful Build 144 composer comparison open.

**Export Files…** writes a Markdown document, a JSON manifest, and all managed originals in attachment order to a local folder, then selects the folder in Finder. The bundle preserves capture IDs, tags, Spaces, like/dislike preferences, and filenames where recorded. Export fails as a unit if a capture or original is unavailable. Markdown copy includes saved capture bodies and attachment names. Preview 15's Open In menu discovers supported installed clients. Claude Desktop, Cursor and VS Code use their registered local draft routes. Codex copies the draft and opens the installed app for pasting. ChatGPT in Browser copies the draft and opens the home page without placing capture data in the URL. A native fixture verifies Unicode, reserved characters, recipient-specific length limits, and clipboard fallback. A live client draft comparison remains open. [Reference composer](reference-handoff.md) · [Cursor prompt links](https://cursor.com/docs/integrations/deeplinks) · [VS Code draft links](https://code.visualstudio.com/updates/v1_140)

Run `scripts/test-media-capture.sh /absolute/path/to/built/scrollable` to exercise the agent handoff and export fixture in the existing disposable native harness.

## File handoff in Preview 86

**Export Files…** selects a parent directory and creates a uniquely named context folder inside it. The export keeps the existing `Captures.md` and `Manifest.json` names. The new `Handoff.json` references both by relative path and includes version 1, a timestamp, the vault ID, ordered capture IDs and the optional question. Scrollable continues to include the question in the exported Markdown. Copied and exported Markdown include each saved date as `YYYY-MM-DD` in UTC.

The native fixture checks the selected parent and output folder, matched receipt and manifest order, receipt timestamp and question, stored vault identity, preserved managed bytes, annotation text, and rollback if any capture is unavailable. The live Build 144 comparison used notes, whose attachments were empty. [Reference file export](reference-handoff.md#native-file-handoff-comparison)

In the GitHub-downloaded Preview 86 app, a two-note selection opened the directory picker and reported **Files exported**. Both apps' files kept the selected note order, showed the dates, and recorded the same question in the receipt. The Scrollable vault ID matched the CLI result for the disposable vault. Scrollable used its existing filenames and repeated the question in Markdown. The native media fixture also verified that imported PDF thumbnails and extracted-text sidecars stay out of the exported originals.

## Structured source records in Preview 99

`Manifest.json` adds `open_uri`, `created_at` in Unix seconds, and `body` to each ordered capture record. `user_note` and `reader_article.text` are included when present. Agents can read the exported text and follow the local capture links directly from JSON. The exporter writes one record at a time. The fixture checks distinct saved timestamps, exact multiline Unicode bodies and notes, a cached article, relative attachment paths, file bytes, the version 1 receipt, and the order of a 17-capture export across two read batches. Build 144's prior native file export confirms the matching source-record purpose and selected note order. Its file names and field conventions differ. [Build 144 file export](reference-handoff.md#native-file-handoff-comparison)

## Export folder in Preview 269

New exports use `context.md`, `sources.json`, and `handoff.json`, matching the filenames observed in Build 144. The version 1 receipt links to both artifacts by relative path and stores the trimmed question as `task` when present. The exported Markdown contains the selected captures. Copy as Markdown still includes the question for pasting. Existing exported folders can be read at their original paths. Scripts that open files in new exports by name should use the current filenames or follow the paths in the receipt.

The native fixture checks a mixed selection and a text-only export, ordered source IDs, exact Unicode bodies, saved dates, like/dislike values, annotations, duplicate filenames with separate original bytes, and rollback when a later capture is missing. It also checks a 17-capture export across two batches, an omitted blank task, and an imported PDF export with only the original file. The Build 144 comparison established filenames, order and question placement for two notes. The exact reference source JSON fields and reference attachment paths still require paired evidence. [Build 144 file export](reference-handoff.md#native-file-handoff-comparison)

## Shared capture context

A capture URI and a selection handoff render the same capture details. They include the current preference, source URL, source app, description, attribution, Spaces, tags, user note, and a separately labeled cached reader article when present. Selection Markdown and folder exports also preserve the note and saved article. Routine library listings omit article text. Rust protocol tests compare the rendered capture with its handoff. The native export fixture checks that a disliked saved link keeps both texts.

## CLI access to guide and shared links

Build 144 returned the same complete guide from `mcp skill` and the MCP skill resource. Its `--body` form omitted the generated footer. Reading a synthetic capture’s app URI and HTTPS link returned Markdown by default or a `link.read` JSON envelope on request. A missing capture and a well-formed missing handoff exited 3. A malformed handoff and the skill URI passed to `read` exited 2. These checks used the public executable with a disposable synthetic vault.

Scrollable exposes its own guide through the corresponding commands and resource. The Rust helper renders a selected capture or ordered handoff from the current vault. `read ID` retains the legacy JSON output. `read scrollable://open/ID --format json --request-id ID` returns both the input link and its Markdown. `read scrollable://handoff/ID` prints the selected captures directly. The CLI also recognizes Resurf capture links for imported IDs. A Resurf handoff requires a corresponding record in the selected local database. Successful resolution of a vendor-created handoff remains unverified.

## Large selected Space

The candidate Rust integration test `large_space_preferences_and_ordered_mcp_context` creates a synthetic 12,000-capture vault. The selected Space has 1,000 active captures, evenly split between like and dislike, and 12 trashed controls. Some captures also belong to another Space. With tied creation timestamps and pages of 47, each preference query returns exactly its 500 active matches in stable insertion order, newest first, across 11 cursor pages.

The Space selection RPC returns all 1,000 active IDs. The test reorders them, creates a handoff at the supported limit, modifies one selected capture, and verifies that MCP resource and tool reads agree on the complete order, current preferences, and updated text. A 1,001-ID request returns an explicit error. This check uses synthetic short notes and local stdio.

## Capture and selection media context in Preview 68

The public Build 144 helper opened eleven captures in two disposable fixture vaults. Scrollable matched the projected file roles, MIME types, sizes, saved colors, and note, OCR, extracted PDF and cached reader text. The four reader files remained distinct resources and the long Markdown excerpt ended at the same visible character. Both products' CLI and MCP resource output agreed within each product. Scrollable's tool, resource, and CLI also returned the same ordered selection Markdown for both fixture sets.

Capture Markdown uses local resource URIs and omits absolute paths. The shared renderer gives a selection the same file, color and text sections as its capture reads. Tests cover an unavailable or symlinked sidecar and verify that indexed OCR does not repeat as a second body. Build 144's absolute paths and other raw presentation fields are outside the projection. A genuine vendor-created selection handoff still needs an isolated connected reference client. [Resurf send guide](https://resurf.so/guides/send-to-agent)
