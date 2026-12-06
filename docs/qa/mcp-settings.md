# MCP settings checkpoint

The supplied build 144 accessibility observations place Assistant and client choice before Access, with Manual setup and Advanced disclosures. Scrollable now follows that order, preserves the per-vault Add, Organize and Move to Trash switches, and keeps its opt-in meaning-search switch under Advanced. The sample prompt and setup controls copy real text; Test connection still starts a read-only local MCP initialization. Client configuration continues to quote shell arguments and carries the write ceiling when any write scope is enabled.

A full native Swift type-check passed. A separate in-process fixture checked shell quoting for a vault path containing an apostrophe. No reference or candidate GUI interaction was performed for this checkpoint; visual spacing, VoiceOver order and actual client setup remain unverified. The full reference sidebar has additional panes; this focused change did not add controls for unimplemented settings.

## Preview 7 offscreen routing and visual check

The in-process fixture rendered the production `ScrollableSettings` and `AgentSettings` views at 820 × 700 points in an unordered AppKit window. The retained [candidate PNG](../../qa-private/comparison/settings-mcp-preview7.png) is 1640 × 1400 pixels. Rendering used a unique defaults suite and an explicit empty scratch vault. Vision OCR checked the rendered controls and sidebar order. It could not reliably read the short AI label beside its icon, so that row was checked against the production sidebar catalog and inspected in the PNG.

| Check | Build 144 or publisher evidence | Preview 7 offscreen observation |
| --- | --- | --- |
| Sidebar | Published order is General, Appearance, Account, Capture, Shortcuts, Voice, AI, Providers, MCP, Experiments, Sync, Backup, Data. | The other 12 panes follow the published order. Account is absent. MCP is between Providers and Experiments and visibly selected in the retained render. |
| Pane routing | The publisher says Settings reopens on the last pane and describes Settings → MCP and the Connect AI Agents menu entry. | Using the same isolated defaults suite, the fixture rendered General → MCP → General. The MCP route displays the MCP header and assistant controls. Returning to General restores the Library folder controls. Source review confirmed that the app menu selects the same `agents` route. |
| Pane content | The recorded build 144 AX observations put Assistant and client choice before Access and include Manual setup and Advanced disclosures. | The raster shows Assistant and the Codex picker, a sample prompt and copy button, Manual setup, Test connection, Access, Add, Organize, Move to Trash, and Advanced. Both disclosures are collapsed in the retained state. |

The fixture changes the route in a disposable defaults suite and draws the resulting views. It does not click sidebar buttons, start the app’s Settings scene, or measure live focus and VoiceOver traversal. The reference AX evidence establishes control hierarchy, so pixel geometry and live interaction parity remain unverified. No clipboard, setup, or connection action was invoked, and the empty fixture vault remained unchanged. No product code changed for this checkpoint. [Publisher Mac navigation guide](https://resurf.so/guides/mac-navigation)

Run `scripts/test-settings-mcp.sh /absolute/path/to/settings-mcp-preview7.png` to reproduce. Set `SCROLLABLE_TEST_TMPDIR` and `SCROLLABLE_SWIFT_CACHE` to reuse verified local scratch and module caches. The runner removes its temporary files and the fixture removes its defaults suite. The output PNG is intentionally retained.

## Preview 170 server diagnostics

**Test connection** starts the bundled helper for the selected vault with a read-only ceiling. It initializes MCP, lists tools, and verifies that Find, Get, and Read are available. The result shows the server version, available tool count, and read-only access. It identifies the state of the bundled server. A connected external client remains a separate check.

The offscreen settings fixture also runs the diagnostic when `SCROLLABLE_MCP_TEST_HELPER` points to an absolute helper path. The fixture confirmed the bundled server at version 0.1.0 with eight read-only tools, and a failed launch produced an error. A test result from a previous vault is discarded if the selected vault changes while the check is running. [Build 144 server test](reference-handoff.md#native-file-handoff-comparison)

In the paired macOS check, Build 144's **Advanced → Test** reported that the library was readable with server 2.0.0 and read-only access. The accessibility tree also reported a completion time of 30 ms. No provider connection or permission change was needed.

The independently downloaded Preview 170 opened with an empty disposable library. **Settings → MCP → Test connection** returned **Server 0.1.0 · 8 tools · Read-only** in the accessibility tree. Both apps quit after the test. Scrollable keeps its existing test placement and reports tool count in the result. The native selection link still requires a connected reference client.

## Preview 238 library connection status

Build 144 displayed **Connected** and **In use now** during a live local helper session with the selected vault. Scrollable's MCP pane displayed **Not connected**, **Connected** after a synthetic external client initialized, and **Not connected** after the client exited. A second vault reported zero sessions throughout. The built-in **Test connection** still reported eight read-only tools and left external session status unchanged. No installed client configuration or provider credentials were used. [Build 144 observation](reference-handoff.md#preview-237-native-vault-connection-probe)

The Rust process test covers a server before initialization, repeated initialization, simultaneous sessions, diagnostic exclusion, graceful exit, and SIGKILL. The next status read removes unlocked session files left by a crash. A status query leaves an unused vault empty. The pane reports a single library-wide status. Build 144's assistant-specific setup and recent-use display remain separate parity gaps.

## Preview 271 settings cards

The retained Build 144 foreground image and Scrollable's 660 × 660-point offscreen render show the same three groups. Assistant selection, connection controls, the prompt copy action and Manual setup sit in the first card. Access uses three descriptions with trailing switches. Advanced sits in its own card, and both collapsed disclosures use a trailing chevron. Scrollable's default Codex choice, the server-test label, switch size and the assistant-specific status and setup action differ. The private side-by-side image has SHA-256 `e0a6fb3a8b90d313aee1bce08b57e9e8fb21b8113509a6935f22e71b2601a6f8`.

The signed Preview 271 opened MCP Settings through the app link with a disposable library. The native Test connection button returned a read-only diagnostic. The Add switch wrote and restored the permission in the test library. Manual setup revealed the Codex command and its copy control. Accessibility exposed the sample Copy button. No client was configured, and the clipboard was left alone. The offscreen fixture also checked settings routing and the eight-tool bundled diagnostic.
