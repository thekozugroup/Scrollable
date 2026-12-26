<img src="docs/Palette.png" width="96" height="96" alt="">

# Palette

A local inspiration library for macOS. Save images, source links, files, and notes. Use Spaces as project groups, and add the same reference to multiple Spaces. Each reference has one general note and a Like or Dislike preference. Search the library by meaning or image similarity and give development agents the matching context over MCP.

The native interface uses SwiftUI, AppKit, Vision, PDFKit, and AVFoundation. The Rust helper owns the SQLite vault and full-text index. Imported files are copied into the vault.

[Download the universal macOS preview](https://github.com/thekozugroup/Scrollable/releases). These previews use ad-hoc signing.

## Build and open

On macOS, install a Rust toolchain and Xcode, then run the build script.

```sh
./scripts/build-mac.sh
open dist/Palette.app
```

The script builds for the current Mac architecture, bundles the Rust helper, and signs the result locally. Set `SCROLLABLE_UNIVERSAL=1` with both Apple Rust targets installed to build Apple silicon and Intel slices. Set `SCROLLABLE_BUILD_DIR` to redirect build caches. Pass the desired output bundle path as the first argument. The deployment target is macOS 14 or newer.

The app icon is drawn by [make-app-icon.swift](scripts/make-app-icon.swift). To rebuild it, run `swift scripts/make-app-icon.swift "/path/to/temporary-directory"` with a fresh temporary output directory.

Use **Palette → Check for Updates** to install a newer published build. If files are importing, tagging is running, a reply is in progress or a chat message is unsent, finish that work and try **Update and Relaunch** again. Switching libraries waits for the same work. If a reply could not be saved, open **Chat** and choose **Retry** or **Discard**. The updater verifies the release archive and replaces the app in its current writable folder. A published macOS release should include `Palette-macOS-universal.zip` with `Palette.app` at the archive root. Previews through 339 use the compatibility archive `Scrollable-macOS-universal.zip` with `Scrollable.app` at its root. Both packages contain the same signed app. Set `SCROLLABLE_RELEASE_TAG` to the release tag when building. The tag must match the version and preview build number in the app’s Info.plist.

From a stable bundle location, run `Palette.app/Contents/Helpers/scrollable install cli --dry-run` to preview a link in `~/.local/bin`. Run without `--dry-run` to create it. Run `scrollable install completions --shell zsh` for zsh, or choose `bash` or `fish`. Both commands print any shell setup required.

Import CSV files or compatible extracted library archives from **Settings → Data**. [Library archive import](docs/archive-import.md)

To sync between Macs with iCloud Drive, keep a separate local Palette vault on each Mac. In **Settings → Sync**, turn on **Sync using a shared folder** and select the same dedicated iCloud Drive folder on each Mac. Your local vault stays available when the shared folder is offline. **Local exchange completed** means Palette finished exchanging changes with the selected folder on this Mac. iCloud Drive handles uploads and downloads separately.

Existing libraries and preferences carry over. The CLI, MCP tools and `scrollable://` links keep their names. If you move the app, update any absolute paths in external clients.

On first launch, choose a library folder. The default is `~/Library/Application Support/Scrollable/Library`. The vault contains the database and imported attachments. Use **Settings → General → Choose Library** to switch folders. Before upgrading an existing library, make a backup and update all Macs that share its replica. New stacks support names, ordered members, and drag or paste from the library.

The vault’s `files` folder contains managed attachments. Files already referenced by the database remain part of the library even when their names begin with `.tmp-`. New managed files use a `file-` prefix. Back up the whole vault to preserve the database and its attachments together.

Palette stores derived search vectors separately from the originals. It converts older cached vectors to a compact format as you search. If a cache entry is missing or damaged, Palette can rebuild it from the library.

Press **⌘⇧C** in another app to open the capture panel, or **⌘N** in the Library to start a capture. Select multiple files to import them as individual references. Select the resulting captures and use **Add to Spaces** to file them in one or more projects. Open a capture's Info panel to edit its general note and preference.

In **Settings → Appearance**, choose Original, Tinted or Graphite for the Dock icon. The Finder icon stays the same. In a new note, use **Note details** beside Save to edit the title, tags or source URL. Closing a draft with content asks before discarding it.

Click a capture once to select it in the Library. Double-click to open it. The collapsed sidebar keeps destination icons and Space shortcuts available. Batch imports show progress and report how many files were added, already saved, or failed.

Scroll through the Library under the floating controls. For solid buttons, turn on **Reduce transparency** in macOS Accessibility settings. In the image viewer, use the slider below the image to zoom and the arrows beside the slider to fit the image to the window. Press Escape to return to the Library.

In **Settings → Capture → Import**, choose **Keep Original**, **High Quality**, **Balanced**, or **Smaller**. The built-in [OxiMedia](https://github.com/cool-japan/oximedia) Rust encoder compresses compatible opaque PNGs as JPEG. Other supported media can use locally installed FFmpeg. Palette keeps the source format when conversion is unavailable or does not produce a smaller usable file.

Select one or more images and open **Similar**. The reference stack shows the starting images. In a match’s menu, choose **Use as Search Reference** to refine the search or **Keep in Collection** to set it aside without changing the search. Click the stack to review or remove images. **Add Collection to Space** files the references and kept matches together in a new or existing Space. Existing Space memberships stay intact.

In a Space, **Hide** skips images that already belong to it before ranking. **View in Library** opens up to 200 results. Save the search as a Smart Space to keep the reference IDs and the exclusion for future searches. You can also compare images from the reader’s **Find Similar Images** carousel.

Open **Info** to view the description, expand **Visual style** for brightness, chroma and detail, and record what you like or dislike. Specific notes, such as “Love the fine grid and condensed type. Avoid gradients.”, give Similar more context. Click a match’s information label to compare color, layout and texture. Percentages describe closeness to your references. They do not predict how much you’ll like the result.

Similar combines measurements of color, texture and layout with Apple Vision, tags, saved descriptions, notes and explicit ratings. Note polarity cues such as “like” and “avoid” work in English. Local sentence embeddings supplement exact terms when available. On Apple silicon, the first comparison downloads about 865 MB of [quantized EmbeddingGemma 2 weights](https://huggingface.co/ggml-org/embeddinggemma-2-GGUF) to refine the closest images on your Mac with Metal. Manage the download in **Settings → Providers → Search**. If a download fails or you cancel it, choose **Use Built-In Similarity**. Intel Macs use built-in comparison.

Under **Settings → Providers → AI Tagging**, choose **Codex (ACP)** or **Claude Code (ACP)** to use your agent’s sign-in and default model. You can also configure an image-capable OpenAI, OpenRouter, or custom HTTPS endpoint. Each ACP request starts a separate session with no Palette MCP server. The agent may retain the submitted image or text in its history. Saving an agent as the provider applies to individual, batch and automatic tagging. **Test Connection** sends a generated image to check the key and model. In a capture’s Info pane, **Suggest AI Tags & Style…** sends one thumbnail or a short saved excerpt for review.

In the Library’s **…** menu, choose **Tag New or Untagged with AI…** to skip anything that already has tags, or **Retag Entire Library with AI…** to analyze everything. The selection menu offers the same choices for selected items. Check the count and model before starting. Retagging adds suggestions and preserves existing tags and notes. Enable **Tag new captures** for automatic tagging in the current library. Each eligible capture can incur a separate provider charge. **Save descriptions when blank** is off by default. Enabling it lets batch and automatic tagging fill empty descriptions across libraries. It preserves existing descriptions and personal notes.

Drag captures to Finder or another app to share the saved files, web links or note text. On macOS 26 and later, dragging a selected capture includes the other selected items. Earlier versions export the item you drag. Dragging within Palette still works with Spaces and stacks.

Secondary-click an image and choose **Copy Image** to paste full-resolution pixels into another app. The Info pane and Similar results also offer image copying. Command-C keeps the capture’s Markdown and stack data.

## Chat with a local agent

Choose Codex, Claude Code, Antigravity, Gemini CLI, OpenCode, Hermes, or Custom in **Settings → Providers → Agent (ACP)**. Codex and Claude Code use their installed CLI and a local ACP adapter managed through Providers. If needed, choose **Install Codex and Claude Code Adapters** in Providers. Installation requires Node.js 22 or newer and npm. Palette keeps the adapters in its own Application Support folder. Antigravity uses `agy acp`. For Custom, choose a trusted adapter executable and enter each argument on a separate line. Arguments are stored in preferences, so keep secrets out of them.

Sign in through the agent itself. Chat does not require an AI Tagging API key. The agent and its adapter run as your Mac user and can have their own tools and network access.

Opening Chat starts a local session for a named agent so the composer can show its available models and effort levels. Use **Connect** for a custom executable. For Codex, Palette prefers the CLI bundled with ChatGPT on macOS and falls back to the standalone CLI. Your global Codex settings stay unchanged.

Click the model badge next to Send to open the popup. Use Left and Right Arrow to preview agents in the row of icons at the top. Press Return or click an agent icon to confirm. Switching agents starts a new chat and keeps your draft. Use the gear to manage agents. Use search to filter the lists. Press Down or Up Arrow to highlight a model, then press Return to select it.

The composer shortens long model names. Hover to see the full name or open the model list. Use the gauge next to Send to set the thinking level. Model and effort options come from the connected agent and apply to the current session. Check the selections again after reconnecting. Use **+** to insert prompts or omit the current selection or Space from a request. These choices affect the prompt only. They do not restrict the agent’s MCP permissions.

Select references or open a Space, then open **Chat** beside **Info** and **Similar** in the inspector. Ask for a palette comparison or suggestions for grouping a collection. Return sends your prompt and Shift-Return adds a line. Palette launches a separate agent session with Scrollable MCP. It does not control an agent's desktop app. By default, the agent receives the current Space name, its identifier and selected capture IDs. It can retrieve other library content through Scrollable MCP. Your agent provider may receive that content and charge for requests.

**Activity** groups plans, agent-provided thinking updates and tool calls for each reply. Expand a step to inspect its details. The summary shows how many calls failed. Choose **Failed calls only** to see those attempts and any error messages the agent supplied. Reply tables wrap text and switch to labeled fields in narrow inspectors. Permission requests stay visible outside the group.

**Settings → Providers → Library MCP → Organize** enables changes to tags and Space membership through the in-app MCP connection. This connection does not enable Add or Move to Trash. Tools provided by the agent itself are separate. Chat shows plans, progress and tool events when the adapter supplies them. Use Stop to cancel an active turn.
Open **Chat history** at the top of Chat to search previous questions, answers and Space names in this library. Select a conversation to continue it with the same agent. Check the current Space and selection before sending a follow-up. When an agent can’t resume its session, Palette includes recent conversation text with your next message.

**New chat** keeps your draft and starts a separate conversation. Completed questions, final answers and their library context stay on this Mac in ~/Library/Application Support/Scrollable/Chat History. Activity and permission decisions are excluded. Deleting a chat here removes only Palette’s local copy. The agent may retain its own history.

Provider artwork comes from [Lobe Icons](https://github.com/lobehub/lobe-icons) under its [MIT license](mac/AgentIcons/LICENSE).

## Search the Library by meaning

Library search uses words and on-device meaning by default. Meaning can find related concepts in saved text, notes, tags, and image subjects identified by macOS Vision. Palette caches image labels and embeddings locally and reuses them in future searches. Best Match puts word matches first and adds up to 200 locally ranked meaning matches. Use **Settings → Providers → Search → Use in library search** to switch to words only. If local embeddings are unavailable, search falls back to words.

Open **Similarity Graph** (⌘2) to explore your whole library or one Space. Search by name, note or tag, then narrow the results by content type.

- In **Styles**, click a stack to filter by that style. The number between two stacks counts captures with both traits. Click it to see the overlap. **+ Style** lists the other available filters.
- In **Captures**, click a thumbnail to see its closest connections. Image matches combine layout, palette and texture with style cues from notes, tags and descriptions. Palette uses the local EmbeddingGemma model when available. Hover over a match for the reason. Drag to move connected items or pinch to zoom.
- The canvas shows a sample. The strip below it lets you browse all matches or the focused group. Command-click or use **+** to keep individual captures across filters. Use the checkmark beside a focused capture to select its whole group. **Similar** searches from those references and **Add to Space** saves the selection. Changing Spaces clears the selection.

After saving a capture, use its receipt to file it into a Space, add a general note or tags, or pin it. A repeated link save adds tags and Spaces to the existing capture and preserves its saved context.

For a link card, open **Cover image** to choose saved artwork, upload your own image, refresh the page image, or take a website screenshot. Set the default cover and title visibility in **Settings → Appearance → Link previews**. That pane also controls whether saving or refreshing can fetch a declared cover from another website.

## Give an external agent context

External MCP clients connect separately from in-app Chat. Open **Palette → Connect AI Agents…** for the paths to the running app and its current vault. For a local MCP client that accepts JSON, use absolute paths:

```json
{
  "mcpServers": {
    "scrollable": {
      "command": "/absolute/path/to/Palette.app/Contents/Helpers/scrollable",
      "args": ["mcp", "serve", "--vault", "/absolute/path/to/your/library"]
    }
  }
}
```

**Settings → Providers → Library MCP** provides setup for Claude Code, Codex, Antigravity, and other clients. For a project-specific Antigravity connection, add the server to `.agents/mcp_config.json` in that project. **Test connection** checks the bundled helper independently. [Antigravity MCP configuration](https://antigravity.google/docs/cli/mcp/)

Use `scrollable://connect-agents` to open MCP settings from a launcher. `scrollable://settings/sync` opens the Sync pane, and the legacy `scrollable://inbox` link opens Library. Use ⌘1 for Library and ⌘2 for the Similarity Graph.

Use `scrollable://new?content=…` or `scrollable://new?url=…` to save a note or a web link immediately. Percent-encode each value. Optional `title` and comma-separated `tags` are saved with the capture. Use `scrollable://capture` when the capture should open for review.

A read-only connection can search captures, read details, and list Spaces and tags. Right-click a project Space in Palette and choose **Copy Space ID**. Paste the ID into your connected agent's chat or project instructions. Ask it to query that Space for liked and disliked references and cite the sources. The ID stays the same when you rename the Space. Search results belong to the selected vault. Your MCP client's provider may receive the content it retrieves.

In **Settings → Providers → Library MCP**, enable local meaning search to find related concepts within a Space and filter by preference. Read a result's capture URI to retrieve its note, saved article, source, tags, Spaces and like/dislike choice. The response identifies whether local embeddings or keyword search supplied the result.

The same vault setting enables meaning in `capture search`, `capture find`, and the MCP tool `scrollable_find`. Best Match keeps word hits first and then shows meaning-only hits. Use `--words-only` in the CLI or `words_only: true` in MCP to limit a request to words.

`capture search` returns up to 20 matches by default. Use `--limit N` for a different cap, or start with `--offset 0` to get a continuation cursor and the full match count.

For visual inspiration, call `scrollable_get` with capture IDs and `include_images: true`. It returns a preview alongside each available image or PDF and its saved context. Read a returned file URI with `size: 0` for the managed original. The bundled helper also supports `mcp skill --body` and `read LINK --md` for agents running shell commands. [Agent guide](docs/agent-guide.md)

To compare images, call MCP’s `scrollable_find_similar_images` with an `id` and up to 19 more distinct `reference_ids`. Pass `space` to search within a Space or `exclude_space` to skip images already filed there. Both accept a name or a stable ID. References can come from anywhere in the library. Set a `preference` filter (`like`, `dislike` or `neutral`) and a `limit` from 1 to 20 as needed.

```sh
scrollable capture similar FIRST_ID --reference SECOND_ID --exclude-space SPACE_ID --limit 10 --vault PATH --json
```

For layout alone, pass `mode: "composition"` or `--mode composition`. Lower distances indicate closer matches within the same comparison model. Visual results include numerical signals for color, layout, texture and, when available, context and preference. The comparison response omits note text, tags and descriptions. Use `scrollable_get` for saved details and previews.

The CLI and MCP use the local visual and text comparison. Palette can also rerank results with EmbeddingGemma 2, so the app’s order may differ.

## Test

Run `cargo test --locked` for the Rust store, CLI, and MCP integration checks.

Browser extensions are deferred. Paste a page link into Palette, or drag in images and files to retain their originals.
