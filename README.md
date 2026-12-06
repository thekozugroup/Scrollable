# Scrollable

A local inspiration library for macOS. Save references, group them into spaces, record what you like or dislike, and let an agent retrieve that context over MCP.

The native interface uses SwiftUI, AppKit, Vision, PDFKit, and AVFoundation. The Rust helper owns the SQLite vault and full-text index. Imported files are copied into the vault. This is an independent implementation in development. The [working log](working.md) records tested features and the remaining differences from Resurf 2.16.0 (144).

[Download the universal macOS preview](https://github.com/thekozugroup/Scrollable/releases). These previews use ad-hoc signing. Apple notarization and complete Resurf parity are pending.

## Build and open

On macOS, install a Rust toolchain, Xcode, and CMake, then run the build script.

```sh
./scripts/build-mac.sh
open dist/Scrollable.app
```

The script builds for the current Mac architecture, bundles the Rust helper, and signs the result locally. Set `SCROLLABLE_UNIVERSAL=1` with both Apple Rust targets installed to build Apple silicon and Intel slices. Set `SCROLLABLE_BUILD_DIR` to redirect build caches. Pass the desired output bundle path as the first argument. The deployment target is macOS 14 or newer.

In Settings → Voice, choose and download an On-device model. Scrollable stores the model on this Mac and runs it locally. The model and its downloads stay outside the vault. English models always transcribe English. Base multilingual can auto-detect the language. The local engine currently accepts recordings up to 30 minutes. [Model and library notices](docs/voice-model-notices.txt)

From a stable bundle location, run `Scrollable.app/Contents/Helpers/scrollable install cli --dry-run` to preview a link in `~/.local/bin`. Run without `--dry-run` to create it. Run `scrollable install completions --shell zsh` for zsh, or choose `bash` or `fish`. Both commands print any shell setup required. [Installer QA](docs/qa/cli.md#install-commands)

For an existing Resurf 2.x vault, choose **Settings → Data → Resurf 2.x vault** and preview the extracted folder. Review [supported records and import limits](docs/resurf-vault-import.md).

Preview 48 upgrades Scrollable vaults to schema 21 for automatic AI suggestions. Back up before upgrading. Earlier builds cannot open an upgraded vault. Saved suggestions stay in that vault and its backups. Applied title, tag and Space changes use the existing replica format. Schema 19 added link cover selection.

Preview 109 upgrades vaults to schema 28 and records the original basename for new individual file-picker captures. Update all replica peers before sharing these captures with them.

Preview 139 upgrades vaults to schema 29 for permanent Trash deletion. Back up before upgrading. Update every replica peer before using permanent deletion so each peer can process deletion records. Existing backups and shared replica history may retain earlier copies.

Preview 140 upgrades vaults to schema 30 for 30-day Trash retention. Existing Trash receives a full 30-day window beginning at upgrade. New Resurf vault imports preserve the source deletion time. Update all replica peers before syncing this preview so each peer understands the saved expiry.

Preview 148 upgrades vaults to schema 31 to remember imported Smart Spaces across retries. Back up before upgrading and update the app and helper together.

To sync between Macs with iCloud Drive, keep a separate local Scrollable vault on each Mac. In **Settings → Sync**, turn on **Sync using a shared folder** and select the same dedicated iCloud Drive folder on each Mac. Your local vault stays available when the shared folder is offline. **Local exchange completed** means Scrollable finished exchanging changes with the selected folder on this Mac. iCloud Drive handles uploads and downloads separately.

In **Settings → AI**, enable **Suggest as you capture** and review the provider and model. New captures then send a bounded title and text excerpt with Space names to the approved provider. Review the result in the capture inspector or open **AI Actions** to apply several suggestions together.

On first launch, choose a library folder. The default is `~/Library/Application Support/Scrollable/Library`. The vault contains the database and imported attachments. Use Library settings to switch folders. Before upgrading an existing library, make a backup and update all Macs that share its replica. Preview 10 upgrades the vault to schema 15 and preserves existing stacks. New stacks support names, ordered members, and drag or paste from the library. [Stack migration tests](docs/qa/stack-upgrade.md)

Preview 17 upgrades the vault to schema 17 using a full-text index rebuild. It preserves existing capture data and adds a dedicated capture note. Upgrade helpers and replica peers before editing or syncing the upgraded vault. Schema 16 introduced multiple Spaces with the same display name. Use the Space ID returned by MCP or the CLI to address a particular Space. Opening a schema 16 database requires an updated helper. A Space keeps its identity when you rename it or move it into an Area. Empty Spaces and their colors and icons can sync between vaults. Upgrade every peer before exchanging new revisions. With schema 15, empty Areas sync too. Deleting an Area returns its Spaces to the top level and keeps their captures. A new Area with the same name starts empty. [Space upgrade and backup tests](docs/qa/space-upgrade.md)

Press **⌘⇧C** in another app to open the capture panel. **⌘N** in the Library opens the five-action picker. The global panel also offers Screenshot, Search and Open App.

Save a supported public X permalink to choose between its photos and the link. Multiple photos become one ordered Stack. Change the default in **Settings → General → Social link capture**. [Native capture QA](docs/qa/reference-social.md)

## Search the Library by meaning

Library search matches words by default. To also find related concepts, turn on **Settings → Experiments → Use in library search**. Best Match keeps word matches first and adds up to 200 locally ranked meaning matches. The Library still applies your current filters and sort. If local embeddings are unavailable, search falls back to words. Turn the setting off to use words only. [Library search QA](docs/qa/library-meaning.md)

After saving one capture, use its receipt to file it into a Space, add a dedicated capture note or tags, pin it, or set a reminder. A repeated link save adds tags and Spaces to the existing capture. The existing title and saved article stay with that capture. [Duplicate link QA](docs/qa/link-duplicate.md)

For a link card, open **Cover image** to choose saved artwork, upload your own image, refresh the page image, or take a website screenshot. Set the default cover and title visibility in **Settings → Appearance → Link previews**. That pane also controls whether saving or refreshing can fetch a declared cover from another website. [Link cover QA](docs/qa/web-reader-redirect.md#link-cover-workflow)

## Give an agent context

Open **Scrollable → Connect AI Agents…** for the paths to the running app and its current vault. For a local MCP client that accepts JSON, use absolute paths:

```json
{
  "mcpServers": {
    "scrollable": {
      "command": "/absolute/path/to/Scrollable.app/Contents/Helpers/scrollable",
      "args": ["mcp", "serve", "--vault", "/absolute/path/to/your/library"]
    }
  }
}
```

**Settings → MCP** shows whether an external client has initialized a session for this library. **Test connection** checks the bundled helper independently.

Use `scrollable://connect-agents` to open MCP settings from a launcher. `scrollable://settings/sync` opens the Sync pane, and `scrollable://inbox` opens the active library's Inbox.

Use `scrollable://new?content=…` or `scrollable://new?url=…` to save a note or a web link immediately. Percent-encode each value. Optional `title` and comma-separated `tags` are saved with the capture. Use `scrollable://capture` when the capture should open for review.

A read-only connection can search captures, read details, and list spaces and tags. For example, ask the agent to search a project's space twice, once with `preference: "like"` and once with `preference: "dislike"`, then cite the matching captures when explaining your preferences. Search results belong to the selected vault. Your MCP client's provider may receive the content it retrieves.

In **Settings → MCP**, enable local meaning search to find related concepts within a Space and filter by preference. Read a result's capture URI to retrieve its note, saved article, source, tags, Spaces and like/dislike choice. The response identifies whether local embeddings or keyword search supplied the result. [Search behavior and measurements](docs/qa/semantic-native.md)

The same vault setting enables meaning in `capture search`, `capture find`, and the MCP tool `scrollable_find`. Best Match keeps word hits first and then shows meaning-only hits. Use `--words-only` in the CLI or `words_only: true` in MCP to limit a request to words.

`capture search` returns up to 20 matches by default. Use `--limit N` for a different cap, or start with `--offset 0` to get a continuation cursor and the full match count.

For visual inspiration, call `scrollable_get` with capture IDs and `include_images: true`. It returns a preview alongside each available image or PDF and its saved context. Read a returned file URI with `size: 0` for the managed original. The bundled helper also supports `mcp skill --body` and `read LINK --md` for agents running shell commands. [Agent guide](docs/agent-guide.md) · [Image and PDF behavior](docs/qa/image-context.md)

To compare a saved image with the active library, call `scrollable_find_similar_images` with its `id`, or run `scrollable capture similar ID --vault PATH`. Both accept a preference filter (`like`, `dislike`, or `neutral`) and a limit. Vision is the default. For layout comparison, pass `mode: "composition"` to MCP or `--mode composition` to the CLI. Results include a capture URI, the comparison model and its distance. Lower distances indicate closer matches within a model. [Image similarity QA](docs/qa/similar-inspector.md)

For layout references, choose **Composition** in the Library's Similar inspector or the image reader. Save the Library result as a Smart Space to reopen it with the same comparison. Agents can pass `mode: "composition"` to MCP and `--mode composition` to the CLI. This mode compares the arrangement of contrast and edges. Compare distances within the same mode. [Composition evaluation](docs/qa/similar-inspector.md#composition-relevance-in-preview-88)

Select captures and choose **Send to Agent…**. Add an optional question, choose a recipient, then click **Open in** to prepare a draft. A recognized recipient connected to this library defaults to an MCP link. Other recipients default to capture text. Claude Desktop, Cursor and VS Code receive editable drafts on supported installations. Codex and ChatGPT copy the draft for pasting. ChatGPT opens its home page with an empty URL query. **More ways to send** offers Markdown and file export. Use the recipient menu to copy an MCP link or change the draft format. **Connect** opens MCP settings. [Native comparison](docs/qa/reference-handoff.md)

**Export Files…** creates a new context folder inside the folder you choose. It includes `context.md` for capture text, `sources.json` for ordered source records, and `handoff.json` for the receipt and optional question. Managed originals go under `attachments/`. Their relative paths and MIME types appear in `sources.json`. [Export QA](docs/qa/agent-handoffs.md#export-folder-in-preview-269)

## Test

Run `cargo test --locked` for the Rust store, CLI, and MCP integration checks. The [reference matrix](docs/parity.md) lists the evidence for each comparison.

## Browser capture

**Safari on macOS:** Choose **Scrollable → Settings → Capture → Safari**, or open **Safari → Settings → Extensions**. Enable **Save to Scrollable** if Safari offers it. The toolbar opens a draft for the current page. The context menu also handles links and selected text. Review and save the draft in Scrollable. The extension requests access to the active tab on use and declares no host permissions. Safari may require a distribution-signed build for normal enablement. [Apple Safari Web Extensions](https://developer.apple.com/documentation/safariservices/safari-web-extensions)

**Chromium:** Load the `browser` directory as an unpacked extension. Use the toolbar or context menu to review an ordinary link. On a supported X permalink, choose **Check post images** and **Review post images in Scrollable** to choose between photos and the link. Scrollable's **Settings → Capture → Chrome** switch controls these requests. Reload any previously loaded unpacked copy to apply the new route. [Browser QA](browser/QA.md)

See the [macOS coverage ledger](docs/coverage.md) for remaining feature and screen comparisons.
