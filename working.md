# Scrollable working log

Target: reproduce the observable macOS screens and functions of Resurf 2.16.0 (144) in independent Swift and Rust code. Keep the library local, searchable, and accessible to agents through MCP. Record likes and dislikes as explicit user preferences.

## December 3, 2026

- Created the public Scrollable repository and assigned separate reference-analysis, storage, UI, and MCP work. Reference analysis supplies behavior specifications only. The app repository contains original source and synthetic test data.
- The first acceptance test follows a capture from the native app into a space, records a preference, retrieves it through MCP, and checks its state after restart.
- The reference matrix will distinguish observed behavior in build 144 from current publisher documentation. A passing component test does not establish screen parity.
- Open checks include first launch, capture, inbox, library, spaces, search, readers, settings, agent access, and recovery from trash. Final parity is unverified.

## Sources

- [Resurf product and screen references](https://resurf.so/)
- [Resurf guides](https://resurf.so/guides)
- [Agent setup](https://resurf.so/guides/connect-agents)
