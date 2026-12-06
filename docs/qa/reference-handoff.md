# Resurf build 144 native agent handoff

The reference Library started empty with 27 known synthetic entries in Trash. Two synthetic notes were created and selected through the native Library. The inspector’s **Send to agent…** opened a two-capture composer with an optional question, destination selector, and **More ways to send**.

## Copy transports

With Claude selected, the composer said Claude was disconnected and would get a copy of the text. **More ways to send** offered **Copy as Markdown** and **Export files…**. **Copy MCP Link** was absent in this state. The destination menu labeled Claude, Codex in ChatGPT, and Claude Code **Text only**, and Claude Cowork **With files**. **Connect** opened MCP settings, where Claude showed **Not set up** and **Add to Claude**. No client was configured or opened. A successful reference MCP link, its question and membership semantics, and edit visibility remain unverified.

**Copy as Markdown** reported **Copied 2 captures as Markdown**. The prepared question appeared verbatim after the capture blocks. The payload began with **Resurf context** and included a source-material warning, both selected notes in displayed order, note type, saved date, and separate `resurf://open/cap_…` links. The pasted note bodies matched the stored text, including truncation from native entry. A local NSPasteboard fixture captured only the synthetic result and restored the prior item representations held in memory. Nothing was sent externally.

## Resource and tool reads

Only the two task notes were moved to recoverable Trash, returning Library to 0 active and increasing Trash to 29. The native backup was extracted into disposable scratch and the original build 144 helper served MCP against that copy with explicit `--vault`. For each of the two exact IDs copied as Markdown:

- `resources/read` on its open URI and `resurf_read` returned identical Markdown, including the Trash state, capture ID, type, note body, and registered file resource.
- `resources/read` on its `file_note` URI returned the original UTF-8 Markdown, including its terminal newline, as `text/markdown`. The two originals were 17 and 13 bytes.

These reads verified capture and original-note resources. Comments, highlights, and actual MCP handoff contents were not tested.

## Standalone note-original check and Scrollable resource

The installed build 144 helper created three synthetic notes via public `note --stdin` in a disposable empty backup. CLI Get advertised exactly one registered file, `file_note`, on each. MCP resource and tool reads returned identical original text. The inputs were 10 UTF-8 bytes with no final newline, 22 bytes containing accented text, an emoji and repeated CRLF, and 5 bytes ending with two LF characters. Get sizes and SHA-256 matched the payloads. A public title edit left the bytes, checksum and count unchanged. The helper's public update command edits metadata, so reference note-body editing was outside this probe. A missing registered file and a missing capture both returned resource error `-32002`, with different messages.

Scrollable Get lists a virtual `note` file for a nonempty note or quote body, including Trash and imported notes. Its URI is `scrollable://file/{id}/note` and its resource MIME is `text/markdown`. Byte size and SHA-256 describe the saved UTF-8 body. Hashes share Get's existing 8 MiB metadata budget. Reads through either MCP route are limited to 1 MiB. The URI is stable across edits and resolves the current body, with original line endings and no inserted newline. When a real Markdown attachment exists, Get exposes that original on its existing URI and omits the virtual file. Links, cached articles, and comments do not acquire a virtual note file.

New directory imports with a registered Markdown note or quote keep the description in its own field so it cannot change the Markdown bytes. Earlier imports that combined fields still expose their current saved body. Three genuine notes from the live public CLI probe imported byte-for-byte and returned their original SHA-256 through the new URI. Rust tests cover body edits, missing content, size limits, and existing attachment resolution.

### Reading imported links

MCP resource and tool reads accept a saved `resurf://file/{captureId}/file_note` link for an imported note in the selected vault. An import fixture verifies exact Unicode and CRLF bytes, the Markdown MIME type, and errors for missing resources and malformed links. MCP resource reads also accept the `resurf://open/{captureId}` and `https://resurf.so/open#{captureId}` forms. An original-style link resolves the current stored Markdown after an edit. General Resurf attachment IDs and vendor-created handoffs still need separate compatibility work.

The build 144 helper and the GitHub-downloaded Preview 25 helper returned the same 50 bytes for a note from the synthetic mixed backup via both MCP read routes. The returned bytes matched `note.md`, with SHA-256 `4f8f6070853727dccdf9b68987ca6c132fbb76f6157345e59a59cdb1ec310fa8`. The test passed explicit disposable vault paths to both helpers.

### Missing link behavior

The installed Build 144 helper handled synthetic invalid and absent links in a disposable vault. Resource reads rejected malformed IDs with JSON-RPC error -32602 and require 32 lowercase hex characters. A valid-shaped, absent ID returned -32002 and suggested that the link belongs to another library or has expired after 30 days. The equivalent tool call returned an MCP tool error with the same recovery text. A genuine reference-created handoff remains necessary to verify successful content and ordering.

### Imported attachment links in Preview 67

Two disposable Build 144 backups supplied 32 saved file links. The mixed-media and link-cover fixtures covered notes, PDFs, image originals, thumbnails, palettes, OCR, extracted text, link artwork and four offline reader files. Through MCP resource reads, all 32 pairs matched MIME and bytes. Through the tool, all 32 matched the text, image or embedded resource payload. Build 144's extra image status text was outside the comparison.

Both servers rejected malformed resource URIs with -32602 and valid-shaped unknown file IDs with -32002. Build 144's standalone CLI rejected file URIs with invalid_input. Scrollable's MCP resolves file IDs through the explicitly selected vault's import receipt. Tests verify that a symlink or changed bytes cannot retarget an imported file link. An unchanged re-import recovers an older receipt without overwriting attachment files. A fresh local replica has its own Scrollable attachment links. Successful vendor-created handoff contents still need a genuine link.

### Isolated connection probe

A local MCP handshake with the explicit path to a disposable Build 144 vault recorded the synthetic client under that vault's connection directory. The helper advertised Find, Get and Read. This establishes a local test connection on a separate vault. The native composer still needs a verified way to use that isolated vault and client before it can generate the reference selection link. [Resurf connection guide](https://resurf.so/guides/connect-agents)

### Native file handoff comparison

The active reference Library started empty with 91 previous test items in Trash. In MCP Settings, Build 144's built-in Server Test reported that the current library was readable with Server 2.0.0 and read-only access. Its manual setup displayed the explicit library path. From this shell the standalone helper reported that the manifest at that exact path was missing or unreadable, even though a file existed at the documented location. The test changed no permissions or client configuration. The Claude composer still reported disconnected, so a genuine MCP selection link remains unverified.

Two synthetic notes and an optional question were entered in the native composer. **Export files…** asked for a parent directory. Build 144 created a uniquely named context folder inside the selected local scratch directory and revealed it in Finder. The folder contained `context.md`, `sources.json`, and `handoff.json`. The Markdown included both note bodies in selection order and a `Saved: YYYY-MM-DD` line on each. The source records kept the same two ordered IDs, timestamps, open URIs and exact note text. Both attachment lists were empty. The receipt contained the same ordered IDs, `version` 1, `preparedAt`, a vault ID, the question under `task`, and relative paths to the Markdown and source records. The question did not appear in the Markdown file. The two test notes moved to recoverable Trash, returning Library to 0 active captures and increasing Trash from 91 to 93. No draft opened in a client. [Preview 86 export](agent-handoffs.md#file-handoff-in-preview-86)

### Mixed media file handoff in Preview 289

Build 144 and packaged Preview 288 each saved and starred a synthetic note and the same 320 × 200 PNG. Selecting all in Starred showed the image before the note in both apps. Each native composer exported `context.md`, `sources.json`, `handoff.json`, and the unchanged original PNG, SHA-256 `0c0424d03e49dd3b58be7256440882dc59b42e3552481396ec96ab4440200ba9`. Both receipts stored the question under `task`, and both Markdown files contained the source note with the question omitted.

Build 144 exported the note before the image and wrote the image as `attachments/2-1-cedar-layout.png` with `mimeType: image/png`. Scrollable used visible display order and wrote `files/1/1-cedar-layout.png` with its original filename and kind. It carried both explicitly saved preferences and rationales. The native composer and source metadata formats still differ. A second selection order is needed to determine how Build 144 chooses its order. The private paired composer crop has SHA-256 `fcf6cbd1c6783a5bb5b50b36ca8b90fdad5f61bc6323b379ac82b540492a37a0`. The reference fixtures moved to recoverable Trash. No external client opened and the test generated no reference MCP link.

### Attachment metadata and connected composer in Preview 290

Build 144 exported a second synthetic pair twice, after Select All and after removing and re-adding the note. Both exports placed its image first. The earlier pair exported its note first after Select All, although both grids showed the image first. The two pairs leave Build 144's ordering rule open. Scrollable keeps display order for selected Library items and retains explicit capture ID order for supplied selections.

New Scrollable exports put managed originals under `attachments/` as `<capture index>-<attachment index>-<filename>` and include `mimeType` in their source records. The package retains the generated paths in Markdown and keeps the optional question in the receipt. MIME comes from the local file extension with an octet-stream fallback. Relative paths emitted by existing export folders still resolve within those folders.

A temporary read-only Claude Desktop stdio handshake against the native reference vault exposed Find, Get, and Read. The connected Claude recipient changed to **Full context** and gained a green connection indicator. Its menu still offered **Copy as Markdown** and **Export files…**. The main action was **Open in Claude** and stayed unopened. The temporary registration was removed and the previous connection records were hash-verified. The reference synthetic fixtures moved to recoverable Trash, restoring the active and starred counts. The private connected composer crop has SHA-256 `b58d5cf4bb4313553795efc207991c0daa79d35b8bea5aaa9440935b276ffd54`. A native link generated without opening a client remains unverified.


### Compact composer in Preview 291

The Library and semantic search share a composer with a capture count and preview, optional question, recipient menu, and **Open in** action. **Connect** opens MCP settings. **More ways to send** keeps Markdown and file export together with Scrollable's local handoff options. Build 144's connected recipient shows a status dot and offers just Markdown and file export in this menu. Recipient discovery, status, and menu contents still differ.

On this Mac, a foreground Scrollable run selected a synthetic image and note. Markdown included both sources and the question. **Copy MCP Link** put the question and a vault-scoped link on the clipboard. CLI Read and MCP `resources/read` resolved the same two source records in selection order. The clipboard was restored after each copy. File export preserved the question in the receipt, the PNG MIME type, and the exact original bytes. The Connect action opened the MCP pane. No draft was submitted to an external recipient.

### Library MCP status in Preview 307

The downloaded preview opened the composer from a synthetic Inbox note. Its Accessibility tree exposed **Library MCP: Not connected** and explained that a connected client can differ from the selected recipient. A read-only stdio handshake to a separate test vault left the status unchanged. A handshake to the same test vault produced **Connected**, then returned to **Not connected** when its process exited. Replacing the disposable session registry directory with a test file produced **Connection status unavailable**. Restoring the directory returned the disconnected label. Markdown stayed the default throughout and Escape closed the sheet. No client app opened and no content was sent to an external recipient.

Build 144's observed **Full context** status applies to its selected Claude recipient. Scrollable's indicator reports sessions for the selected library and leaves link transport to the explicit draft toggle. Successful generation and resolution of a native Build 144 selection link remain open. [Build 144 connected observation](#attachment-metadata-and-connected-composer-in-preview-290)

### Recipient-specific context in Preview 308

The downloaded build selected Claude in the native composer for a synthetic Inbox note. **Text only** remained visible during a Claude Desktop handshake in a separate vault and a Claude Code handshake in the selected vault. A `claude-ai` handshake in the selected vault changed the accessible recipient label to **Full context**, removed the disconnected notice, and enabled the MCP link draft option by default. Turning the option off returned the draft to text. Forcing a link after disconnection labeled the route **MCP link** and surfaced the connection requirement. **Copy MCP Link** produced a selection URI whose CLI and MCP reads matched and included the original note and Like. No client app opened and no draft was sent.

The status registry stores only recognized client keys on its existing local session locks. Unrecognized sessions still count toward the library status. The client name comes from the MCP handshake and does not grant access. Build 144 directly showed **Full context** for a connected recipient, and its current guide describes the automatic link. Successful native link creation and the full recipient menu remain open for the installed reference. [Build 144 connected observation](#attachment-metadata-and-connected-composer-in-preview-290) · [Resurf send guide](https://resurf.so/guides/send-to-agent)

### Connection indicator in Preview 309

The downloaded native preview rendered the green dot beside Claude while a `claude-ai` session held the selected vault's MCP connection. Pixel inspection found 124 green pixels in the recipient-control crop. The retained Build 144 screenshot also shows a green dot and hides the disconnected notice. The independent candidate still differs in its recipient glyph, sheet proportions, and alternate menu. The compared screenshots use different synthetic selections. The copied selection link resolved through the packaged CLI and MCP, preserving the capture and Like. No client app opened. [Preview 309](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.309)

### Two-action send menu in Preview 310

The downloaded build exposed **Copy as Markdown** and **Export files…** in that order in both Claude connection states. The same actions appear in retained Build 144 observations. The downloaded preview opened and canceled the export picker, copied Markdown with a synthetic source and rationale, and copied a selection link from the recipient menu. The packaged CLI and MCP returned identical link content, including the Like and rationale. The release candidate also switched a connected draft to text from the recipient menu. The paired screenshot uses different synthetic selections and shows differences in hover treatment and sheet geometry. No external client opened. [Build 144 connected observation](#attachment-metadata-and-connected-composer-in-preview-290) · [Preview 310](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.310)

### Composer proportions and installed MCP clients in Preview 312

Native accessibility measured the same connected Scrollable selection in a 1280 × 800-point Library. The sheet changed from 520 × 148 to 496 × 160 points. The window server reported that the two-action popover narrowed from 250 to 238 points with the same 102-point height. The retained connected Build 144 crop and the candidate crop show closer sheet and menu proportions. They use two reference captures and one candidate capture. The recipient glyph, row highlight, and some vertical spacing still differ. Both candidate menu actions and the connected recipient label were present in the native view. The private comparison has SHA-256 `5c6a859ade4c07d9acb7e9a99560dbb02573e4980d7169ea62048b12f28ab9ac`.

Codex CLI 0.151.0 used its own app-server to start the packaged Preview 312 MCP helper for a disposable local vault. The client found the three core tools and the helper recorded an active Codex recipient. Get returned the saved general note and Like. Find returned the only Dislike in the project Space. Read resolved a two-capture selection link in the supplied order with both preferences and the general note intact. The test used an ephemeral Codex chat and explicit tool calls. Claude Code 2.1.311 reported Connected to Preview 311 using an isolated local-scope configuration. A Claude Code handoff read, a workspace session in Antigravity, and a successful native Build 144 selection link remain open. [Preview 312](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.312)

### Preview 89 isolation follow-up

The Build 144 File menu offered **Open Vault in Finder** and backup. Settings → Data exposed CSV transfer, legacy import, and reset. Neither offered a way to select a disposable native vault. MCP Settings still showed the configured native path. The public helper returned `vault_invalid` from `vault stats` for that path. The reference Library stayed at zero active captures and 93 Trash entries. The paired test still needs an isolated native session with a configured local client. [Resurf vault guide](https://resurf.so/guides/vault)

### Preview 99 connection follow-up

The existing synthetic quote in Build 144 opened through **Capture actions**, **Send to agent**, then **More options…**. With Claude disconnected, **More ways to send** listed **Copy as Markdown** and **Export files…**. The public CLI exposes `mcp serve --vault` and `read LINK`, with no selection-link creation command in the inventory. The composer was closed without opening a client or exporting the quote. The publisher describes a connected client for full context and says the native vault location is fixed. A native successful selection link remains open. [CLI inventory](../reference-cli-inventory.md) · [Send guide](https://resurf.so/guides/send-to-agent) · [Vault guide](https://resurf.so/guides/vault)

### Preview 169 same-Mac connection check

The installed reference reported bundle build 144. Its Settings → MCP pane reported **Not set up** for Claude Desktop and Codex. Add and Organize were off, and Move to Trash was on. The test restored the Claude Desktop selection and closed Resurf. It made no changes to permissions or client configuration. The supported comparison requires a local client connected to the same native library. The successful helper handshake on a disposable vault verifies stdio transport for that vault. The app's native selection link remains unverified. [Connection guide](https://resurf.so/guides/connect-agents) · [Send guide](https://resurf.so/guides/send-to-agent)

### Preview 237 native-vault connection probe

The selected Build 144 vault manifest was readable from the shell. A temporary local stdio client identified itself as Claude Desktop to the installed public helper. It used the selected native vault, omitted `--allow-write`, and advertised Find, Get and Read. The native MCP pane then reported **Connected** and **In use now**. No Claude process, client configuration, or external delivery was involved.

Opening the existing synthetic quote through its capture URL exited on a duplicate capture ID before the composer appeared. This pass verifies native-vault connection detection and leaves successful reference link creation and resolution open. The temporary registration was removed, and the pre-existing connection records matched their original hashes. [Send guide](https://resurf.so/guides/send-to-agent)

### Preview 240 missing and malformed link recovery

The installed Build 144 and package candidate handled six CLI reads against separate copies of the one-note synthetic vault. The cases covered a valid capture link, a missing capture, an absent handoff, a malformed handoff, a guide URI and a file URI. Both returned exit 3 for missing records and exit 2 for unsupported or malformed input. Both omit `error.details` for missing records and include the input URI for invalid input. Scrollable's handoff errors now explain the library mismatch and 30-day expiry and ask for a new selection link. Both MCP resource reads returned -32002 for the absent handoff and -32602 for the malformed handoff. Both Read tools flagged the errors. Build 144 prefixes resource errors with its protocol description. Scrollable uses app-specific wording and supports its own link scheme alongside imported capture links.

The native preflight used Open to reopen the installed app window before invoking the Go menu. Starred displayed zero items, Spaces displayed the directory, and opening Inbox reproduced the duplicate capture ID crash. The checks left existing captures and settings in place. The successful reference native handoff and populated image ranking remain open.

### Preview 248 native launcher links

Installed Build 144 opened the MCP pane from `resurf://connect-agents` and selected Sync from `resurf://settings/sync`. Sending an unknown pane left Sync selected. The Inbox link brought the main window forward in the retained reference library, but the Inbox selection did not become visible. The earlier duplicate-capture state leaves the reference Inbox link outcome open. [Resurf URL guide](https://resurf.so/guides/url-scheme)

Scrollable now handles `scrollable://connect-agents`, `scrollable://settings/<pane>`, and `scrollable://inbox`. The native test used a disposable library. The agent link raised Settings with MCP selected, the Sync link changed the open Settings pane, and an unrecognized pane left the previous selection intact. The Inbox link raised the Library, navigated through the existing history path, and exposed the synthetic Inbox note. No agent was connected and no sync option changed.

### Preview 249 immediate-save links

The publisher documents `resurf://new?content=…` and `resurf://new?url=…` as direct macOS saves with optional `title` and comma-separated `tags`. That guide is the behavior specification for this check. Live Build 144 readback and link enrichment remain open. [Resurf URL guide](https://resurf.so/guides/url-scheme)

A Launch Services test sent the equivalent Scrollable links to a disposable Library. The note retained its exact Markdown, including a paragraph break, `&` and `+`. The link retained its encoded query and added a second tag to the same capture when reopened. A file URL, two `content` parameters, blank content, simultaneous `content` and `url`, and an unsupported path left the count unchanged. The existing `scrollable://capture` route displayed a composer and let the user cancel without saving. The direct link path stores the source URL and tags immediately. It leaves article fetching and cover generation to other capture flows.
