# Vault-wide library organization verification

The Saved filter sends the same Unix timestamp to the vault's list, count, and ID selection queries. Cmd-A retrieves matching IDs across the vault without loading capture bodies. When the library shows collapsed stacks, it selects the first matching capture in each collapsed stack. Expanded stacks select all matching members. Search, date, kind, preference, tag, and non-Library scope views show matching captures individually.

Batch actions use the selected IDs, including IDs beyond the loaded page. Copy for Agent reads those IDs in batches of up to 16 captures. Copy Space for Agent uses all active IDs in that space, including collapsed stack members, independently of the current view's filters. It formats original saved body text, source URL, capture link, tags, preference, and attachment name where available. The final Markdown is assembled in memory for the macOS pasteboard.

## Verified

- The macOS Swift sources type-checked for arm64 and macOS 14.
- All 13 Rust tests in the organization and store suites passed.
- The date boundary test verified inclusive matching for list and count.
- The cross-page fixture contained 1,002 matching captures with distinct, nonempty bodies. The ID-only query returned all of them despite the 60-item page argument. Bounded reads preserved order and returned each body. The oldest capture retained its original source URL and preference. One atomic star action reached all 1,002 and left an out-of-space capture unchanged.
- Separate tests verified atomic rollback, persisted membership changes, and stack ungrouping without capture loss.

The native keyboard, stack visibility, and clipboard interactions were reviewed in code and type-checked. They have yet to be exercised in the staged app. The Rust fixture verifies full record retrieval and bulk persistence through the same endpoints used by the UI.
