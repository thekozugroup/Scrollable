# Reference method

The supplied Resurf helper is a universal Mach-O executable with arm64 and x86_64 slices. Craft Anything CLI 0.6.1 on macOS arm64 identified and decompiled the arm64 entry point with its built-in engine. Ghidra was detected but was not needed for this narrow check. No licensing, authentication, or security logic was inspected.

The helper's public `--help` describes commands for searching, capturing notes, links and files, opening captures, managing Spaces and tags, inspecting vaults, and serving MCP. These are documented interface capabilities; individual operations were not exercised.

A clean-room AI interface test supplied only a short public-help summary and no target. It did not produce an answer: the configured Codex backend rejected its selected model as unavailable to the ChatGPT account (`model_not_found`). Answer quality could not be assessed.
