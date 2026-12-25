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

Use **Palette → Check for Updates** to install a newer published build. The updater verifies the release archive and replaces the app in its current writable folder. A published macOS release should include `Palette-macOS-universal.zip` with `Palette.app` at the archive root. Previews through 339 use the compatibility archive `Scrollable-macOS-universal.zip` with `Scrollable.app` at its root. Both packages contain the same signed app. Set `SCROLLABLE_RELEASE_TAG` to the release tag when building. The tag must match the version and preview build number in the app’s Info.plist.

From a stable bundle location, run `Palette.app/Contents/Helpers/scrollable install cli --dry-run` to preview a link in `~/.local/bin`. Run without `--dry-run` to create it. Run `scrollable install completions --shell zsh` for zsh, or choose `bash` or `fish`. Both commands print any shell setup required.

Import CSV files or compatible extracted library archives from **Settings → Data**. [Library archive import](docs/archive-import.md)

To sync between Macs with iCloud Drive, keep a separate local Palette vault on each Mac. In **Settings → Sync**, turn on **Sync using a shared folder** and select the same dedicated iCloud Drive folder on each Mac. Your local vault stays available when the shared folder is offline. **Local exchange completed** means Palette finished exchanging changes with the selected folder on this Mac. iCloud Drive handles uploads and downloads separately.

Existing libraries and preferences carry over. The CLI, MCP tools and `scrollable://` links keep their names. If you move the app, update any absolute paths in external clients.

On first launch, choose a library folder. The default is `~/Library/Application Support/Scrollable/Library`. The vault contains the database and imported attachments. Use Library settings to switch folders. Before upgrading an existing library, make a backup and update all Macs that share its replica. New stacks support names, ordered members, and drag or paste from the library.

The vault’s `files` folder contains managed attachments. Files already referenced by the database remain part of the library even when their names begin with `.tmp-`. New managed files use a `file-` prefix. Back up the whole vault to preserve the database and its attachments together.

Palette stores derived search vectors separately from the originals. It converts older cached vectors to a compact format as you search. If a cache entry is missing or damaged, Palette can rebuild it from the library.

Press **⌘⇧C** in another app to open the capture panel, or **⌘N** in the Library to start a capture. Select multiple files to import them as individual references. Select the resulting captures and use **Add to Spaces** to file them in one or more projects. Open a capture's Info panel to edit its general note and preference.

Click a capture once to select it in the Library. Double-click to open it. The collapsed sidebar keeps destination icons and Space shortcuts available. Batch imports show progress and report how many files were added, already saved, or failed.

Scroll through the Library under the floating controls. For solid buttons, turn on **Reduce transparency** in macOS Accessibility settings. In the image viewer, use the slider below the image to zoom and the arrows beside the slider to fit the image to the window. Press Escape to return to the Library.

In **Settings → Capture → Import**, choose **Keep Original**, **High Quality**, **Balanced**, or **Smaller**. The built-in [OxiMedia](https://github.com/cool-japan/oximedia) Rust encoder compresses compatible opaque PNGs as JPEG. Other supported media can use locally installed FFmpeg. Palette keeps the source format when conversion is unavailable or does not produce a smaller usable file.

Select an image and open **Similar** to compare it with your library. On Apple silicon, the first comparison downloads about 865 MB of [quantized EmbeddingGemma 2 weights](https://huggingface.co/ggml-org/embeddinggemma-2-GGUF). The app caches the weights and computes image embeddings on your Mac with Metal. Intel Macs use the built-in Vision comparison. In **Similar** or the reader’s **Find Similar Images** carousel, use a result’s actions menu to add it to a Space, keep it in the current collection, or use it as another search reference. Up to eight images contribute equally to ranking. Similar compares tone, color, texture, visual subjects and layout at two scales. A complete set of local embeddings can refine the closest matches. Use **Add Collection to Space** to file the reference images and kept matches together. Use **Info** in the same sidebar to edit the capture’s general note, tags, authors, and other metadata.

Under **Settings → Providers → AI Tagging**, choose **Codex (ACP)** or **Claude Code (ACP)** to use your agent’s sign-in and default model. You can also configure an image-capable OpenAI, OpenRouter, or custom HTTPS endpoint. Each ACP request starts a separate session with no Palette MCP server. The agent may retain the submitted image or text in its history. Saving an agent as the provider applies to individual, batch and automatic tagging. **Test Connection** sends a generated image to check the key and model. In a capture’s Info pane, **Suggest AI Tags & Style…** sends one thumbnail or a short saved excerpt for review.

In the Library’s **…** menu, choose **Tag New or Untagged with AI…** to skip anything that already has tags, or **Retag Entire Library with AI…** to analyze everything. The selection menu offers the same choices for selected items. Check the count and model before starting. Retagging adds suggestions and preserves existing tags and notes. To tag future imports and saves, enable **Automatically tag new captures in this library** in AI Tagging. Each eligible capture can incur a separate provider charge.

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

Open **Similarity Graph** from the sidebar to explore themes across images and text. Filter by Space or capture type. Image connections use visual traits such as palette, contrast, texture, and composition. Dragging a node pulls its neighbors before they settle.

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

Use `scrollable://connect-agents` to open MCP settings from a launcher. `scrollable://settings/sync` opens the Sync pane, and `scrollable://inbox` opens the active library's Inbox.

Use `scrollable://new?content=…` or `scrollable://new?url=…` to save a note or a web link immediately. Percent-encode each value. Optional `title` and comma-separated `tags` are saved with the capture. Use `scrollable://capture` when the capture should open for review.

A read-only connection can search captures, read details, and list Spaces and tags. Right-click a project Space in Palette and choose **Copy Space ID**. Paste the ID into your connected agent's chat or project instructions. Ask it to query that Space for liked and disliked references and cite the sources. The ID stays the same when you rename the Space. Search results belong to the selected vault. Your MCP client's provider may receive the content it retrieves.

In **Settings → Providers → Library MCP**, enable local meaning search to find related concepts within a Space and filter by preference. Read a result's capture URI to retrieve its note, saved article, source, tags, Spaces and like/dislike choice. The response identifies whether local embeddings or keyword search supplied the result.

The same vault setting enables meaning in `capture search`, `capture find`, and the MCP tool `scrollable_find`. Best Match keeps word hits first and then shows meaning-only hits. Use `--words-only` in the CLI or `words_only: true` in MCP to limit a request to words.

`capture search` returns up to 20 matches by default. Use `--limit N` for a different cap, or start with `--offset 0` to get a continuation cursor and the full match count.

For visual inspiration, call `scrollable_get` with capture IDs and `include_images: true`. It returns a preview alongside each available image or PDF and its saved context. Read a returned file URI with `size: 0` for the managed original. The bundled helper also supports `mcp skill --body` and `read LINK --md` for agents running shell commands. [Agent guide](docs/agent-guide.md)

To compare a saved image, call `scrollable_find_similar_images` with its `id`, or run `scrollable capture similar ID --vault PATH`. Pass `space` to MCP or `--space NAME|ID` to the CLI to restrict matches to a project. The anchor image can come from anywhere in the library. Both accept a preference filter (`like`, `dislike`, or `neutral`) and a limit. Vision is the default. For layout comparison, pass `mode: "composition"` to MCP or `--mode composition` to the CLI. Results include a capture URI, the comparison model and its distance. Lower distances indicate closer matches within a model.

In Palette, **Similar** combines several visual signals in one ranking. The composition mode in MCP and the CLI isolates the arrangement of contrast and edges.

## Test

Run `cargo test --locked` for the Rust store, CLI, and MCP integration checks.

Browser extensions are deferred. Paste a page link into Palette, or drag in images and files to retain their originals.
