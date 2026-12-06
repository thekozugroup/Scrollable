# Scrollable MCP write contract

This implementation uses the independent [reference MCP inventory](../reference-mcp-inventory.md) and Scrollable's store. Verification used synthetic local vaults and the Scrollable MCP subprocess.

- **Create** accepts exactly one of nonblank Markdown or an HTTP(S) link, optional title, description, source app and source URL, up to 100 tags and 50 space names. A link's source URL, when supplied, must match its link URL. URL values are stored locally. The tool does not access arbitrary paths or fetch URLs.
- **Update** edits title, description, source app, source URL, quote attribution on quotes, pin, triage, tags, spaces, and comments. Empty description, source app, source URL and attribution clear those fields. Titles must be nonblank. Comment-only changes require Add. Metadata and organization require Organize. Mixed patches require both. Editing an anchored comment preserves its anchor. Removing that comment removes the corresponding highlight.
- **Organize** applies pin, triage and tag/space deltas without changing the body. Later defaults to 24 hours if no due date is supplied. Archiving or returning to Inbox clears the due date.
- **Space resolution** accepts exact names and unique ASCII case-insensitive matches. Missing additions fail by default. Set `create_spaces: true` to create missing names. Removals still require known names.
- **Trash** exposes `scrollable_trash {id, action?, if_version?}` with the Trash scope. It defaults to soft trash and accepts an explicit restore action.
- **Version checks** accept the local integer `version` returned by `scrollable_get` as `if_version`. Checks, capture edits, metadata, space membership and comment mutations run in one SQLite write transaction. A stale version or invalid related edit leaves the capture unchanged.
- **Taste preferences** accept `neutral`, `like` and `dislike` on Create and Update. Create uses Add permission. Update uses Organize permission and accepts the same version check. The preference can be read back through Get or used as a Find filter.
- The existing success capture remains in MCP text content. Invalid values, unresolved records and stale versions return structured errors. The historical JSON-RPC rejection for arbitrary `file_path` is preserved.

Local description and source app are durable in schema v9 and included in vault backups. Vendor Space IDs, reference version values, empty titles, network enrichment, arbitrary file paths, note editing, and irreversible capture deletion are outside this contract.

The focused MCP tests verify default space rejection, explicit creation, case resolution, metadata, clearing, invalid URLs, stale versions, comment edits, and rollback across related records. Existing integration tests cover permission ceilings, concurrent organization and managed-file boundaries.

The same-session scope matrix covers all eight vault configurations under each of the eight launch ceilings, including a read-only launch. Every scope flip checks discovery, authorization for all six write tools, and continued read access. The matrix uses the executable's scoped flags and live vault preferences. Additional checks cover mixed-field rejection before mutation, highlight editing and deletion, default Trash, explicit restore, and a stale Trash version.

## Tool action hints in Preview 197

Create, Submit, Comment, Organize and Update advertise action hints when the client's launch ceiling and the current vault permission allow discovery. The eight-by-eight permission matrix verifies these hints for all six writes, including Trash, alongside execution and read access.

Create and Submit report `openWorldHint: false` because these Scrollable MCP paths store links locally. Build 144 advertises external effects for those tools. Scrollable Organize reports `idempotentHint: false` because repeated Later calls can recalculate a deadline in the absence of `due_at`. Build 144 advertises Organize as idempotent. Successful write response envelopes still require comparison before expanding output schemas. [Build 144 discovery](../reference-mcp-inventory.md#resurf_create)

## Capture write receipts in Preview 198

Create, Organize, and Update advertise structured output and return the capture with its current version in `data.capture`. The version is recorded in the same write transaction as the mutation. Create reports `outcome: created`. The other two report `outcome: updated`. The original text block and absent success error flag remain compatible with existing clients.

The Build 144 replay used a copied synthetic vault. Trash returned the same envelope in the text and structured channels for trash, repeated trash, restore, and repeated restore. Create, Organize, Update, Comment, and Submit were unavailable at that live MCP access setting. Independent Build 144 CLI probes verified Create and Update receipts with `data.capture` and `data.outcome`. The CLI Comment receipt included both a capture and a comment. A direct success-envelope comparison for the remaining MCP writes is still open. [Build 144 protocol inventory](../reference-mcp-inventory.md#outputs-and-resources)

## Comment receipts in Preview 250

`scrollable_comment` advertises the familiar output envelope. A successful call returns the capture summary and inserted comment in `structuredContent`. The text block retains the original annotation JSON. The comment insertion and capture summary with its comment count come from one SQLite write transaction. The tool accepts up to 10,000 Unicode characters. Blank text, NUL and text exceeding the limit return `invalid_input`, a missing capture returns `not_found`, and permission failures still return `scope_denied`.

A disposable Build 144 vault confirmed `comment.add`, `data.capture`, `data.comment`, and a count of one in the public CLI, along with `not_found` for a missing ID. The current reference MCP configuration advertised Trash as its only write tool. The Scrollable MCP comparison covers the receipt fields and persisted comment. The reference's MCP success payload and exact annotation fields remain open. [Build 144 Comment discovery](../reference-mcp-inventory.md#resurf_comment)
