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
