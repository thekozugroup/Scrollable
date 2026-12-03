# Reference method

The supplied Resurf helper is a universal Mach-O executable with arm64 and x86_64 slices. Craft Anything CLI 0.6.1 on macOS arm64 identified and decompiled the arm64 entry point with its built-in engine. Ghidra was detected but was not needed for this narrow check. No licensing, authentication, or security logic was inspected.

The helper's public `--help` describes commands for searching, capturing notes, links and files, opening captures, managing Spaces and tags, inspecting vaults, and serving MCP. At that initial inspection only the help was checked. The [complete CLI help inventory](reference-cli-inventory.md) and [MCP contract inventory](reference-mcp-inventory.md) record later runtime probes.

A clean-room AI interface test supplied only a short public-help summary and no target. It did not produce an answer: the configured Codex backend rejected its selected model as unavailable to the ChatGPT account (`model_not_found`). Answer quality could not be assessed.

## Rust Anything executable comparison

Rust Anything 5.1.1 ran `app record` against Resurf build 144's bundled CLI and `app replay` against the packaged Scrollable helper. The macOS arm64 tool archive matched the publisher's SHA-256. Both helpers targeted disposable vaults containing the same synthetic note ID and title. The four cases were a known query, an empty-result query, a one-item list, and get by ID. Commands requested JSON.

**Full output matched in 0/4 cases.** Resurf find wrapped ranked results with an interpretation and refinements. Scrollable's legacy find command returned an array. The list and get commands also differed in fields such as file metadata. Two reference search responses varied between recordings. Formatting and changing metadata also contribute to a raw-output mismatch.

A second run projected each result into an ordered list of capture IDs and titles before recording. **All 4/4 projections matched.** Each command ran both implementations. This measures retrieval of those two fields on this fixture. Rust Anything was used for behavioral recording and replay. Its use did not translate any Resurf function into this source tree. [Rust Anything 5.1.1](https://github.com/erkamyaman/rust-anything/releases/tag/v5.1.1)
