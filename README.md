# Scrollable

A local inspiration library for macOS. Save images, source links, files, and notes. Use Spaces as project groups, and add the same reference to multiple Spaces. Each reference has one general note and a Like or Dislike preference. Search the library by meaning or image similarity and give development agents the matching context over MCP.

The native interface uses SwiftUI, AppKit, Vision, PDFKit, and AVFoundation. The Rust helper owns the SQLite vault and full-text index. Imported files are copied into the vault.

[Download the universal macOS preview](https://github.com/thekozugroup/Scrollable/releases). These previews use ad-hoc signing.

## Build and open

On macOS, install a Rust toolchain and Xcode, then run the build script.

```sh
./scripts/build-mac.sh
open dist/Scrollable.app
```

The script builds for the current Mac architecture, bundles the Rust helper, and signs the result locally. Set `SCROLLABLE_UNIVERSAL=1` with both Apple Rust targets installed to build Apple silicon and Intel slices. Set `SCROLLABLE_BUILD_DIR` to redirect build caches. Pass the desired output bundle path as the first argument. The deployment target is macOS 14 or newer.

From a stable bundle location, run `Scrollable.app/Contents/Helpers/scrollable install cli --dry-run` to preview a link in `~/.local/bin`. Run without `--dry-run` to create it. Run `scrollable install completions --shell zsh` for zsh, or choose `bash` or `fish`. Both commands print any shell setup required.

Import CSV files or compatible extracted library archives from **Settings → Data**. [Library archive import](docs/archive-import.md)

To sync between Macs with iCloud Drive, keep a separate local Scrollable vault on each Mac. In **Settings → Sync**, turn on **Sync using a shared folder** and select the same dedicated iCloud Drive folder on each Mac. Your local vault stays available when the shared folder is offline. **Local exchange completed** means Scrollable finished exchanging changes with the selected folder on this Mac. iCloud Drive handles uploads and downloads separately.

On first launch, choose a library folder. The default is `~/Library/Application Support/Scrollable/Library`. The vault contains the database and imported attachments. Use Library settings to switch folders. Before upgrading an existing library, make a backup and update all Macs that share its replica. New stacks support names, ordered members, and drag or paste from the library.

Press **⌘⇧C** in another app to open the capture panel, or **⌘N** in the Library to start a capture. Select multiple files to import them as individual references. Select the resulting captures and use **Add to Spaces** to file them in one or more projects. Open a capture's Info panel to edit its general note and preference.

## Search the Library by meaning

Library search matches words by default. To also find related concepts, turn on **Settings → Experiments → Use in library search**. Best Match keeps word matches first and adds up to 200 locally ranked meaning matches. The Library still applies your current filters and sort. If local embeddings are unavailable, search falls back to words. Turn the setting off to use words only.

After saving a capture, use its receipt to file it into a Space, add a general note or tags, or pin it. A repeated link save adds tags and Spaces to the existing capture and preserves its saved context.

For a link card, open **Cover image** to choose saved artwork, upload your own image, refresh the page image, or take a website screenshot. Set the default cover and title visibility in **Settings → Appearance → Link previews**. That pane also controls whether saving or refreshing can fetch a declared cover from another website.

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

**Settings → MCP** provides setup for Claude Code, Codex, Antigravity, and other clients. For a project-specific Antigravity connection, add the server to `.agents/mcp_config.json` in that project. **Test connection** checks the bundled helper independently. [Antigravity MCP configuration](https://antigravity.google/docs/cli/mcp/)

Use `scrollable://connect-agents` to open MCP settings from a launcher. `scrollable://settings/sync` opens the Sync pane, and `scrollable://inbox` opens the active library's Inbox.

Use `scrollable://new?content=…` or `scrollable://new?url=…` to save a note or a web link immediately. Percent-encode each value. Optional `title` and comma-separated `tags` are saved with the capture. Use `scrollable://capture` when the capture should open for review.

A read-only connection can search captures, read details, and list Spaces and tags. Right-click a project Space in Scrollable and choose **Copy Space ID**. Paste the ID into your connected agent's chat or project instructions. Ask it to query that Space for liked and disliked references and cite the sources. The ID stays the same when you rename the Space. Search results belong to the selected vault. Your MCP client's provider may receive the content it retrieves.

In **Settings → MCP**, enable local meaning search to find related concepts within a Space and filter by preference. Read a result's capture URI to retrieve its note, saved article, source, tags, Spaces and like/dislike choice. The response identifies whether local embeddings or keyword search supplied the result.

The same vault setting enables meaning in `capture search`, `capture find`, and the MCP tool `scrollable_find`. Best Match keeps word hits first and then shows meaning-only hits. Use `--words-only` in the CLI or `words_only: true` in MCP to limit a request to words.

`capture search` returns up to 20 matches by default. Use `--limit N` for a different cap, or start with `--offset 0` to get a continuation cursor and the full match count.

For visual inspiration, call `scrollable_get` with capture IDs and `include_images: true`. It returns a preview alongside each available image or PDF and its saved context. Read a returned file URI with `size: 0` for the managed original. The bundled helper also supports `mcp skill --body` and `read LINK --md` for agents running shell commands. [Agent guide](docs/agent-guide.md)

To compare a saved image, call `scrollable_find_similar_images` with its `id`, or run `scrollable capture similar ID --vault PATH`. Pass `space` to MCP or `--space NAME|ID` to the CLI to restrict matches to a project. The anchor image can come from anywhere in the library. Both accept a preference filter (`like`, `dislike`, or `neutral`) and a limit. Vision is the default. For layout comparison, pass `mode: "composition"` to MCP or `--mode composition` to the CLI. Results include a capture URI, the comparison model and its distance. Lower distances indicate closer matches within a model.

For layout references, choose **Composition** in the Library's Similar inspector or the image preview. Agents can pass `mode: "composition"` to MCP and `--mode composition` to the CLI. This mode compares the arrangement of contrast and edges. Compare distances within the same mode.

## Test

Run `cargo test --locked` for the Rust store, CLI, and MCP integration checks.

Browser extensions are deferred. Paste a page link into Scrollable, or drag in images and files to retain their originals.
