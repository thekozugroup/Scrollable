# Vault-wide library organization verification

The Saved filter sends the same Unix timestamp to the vault's list, count, and ID selection queries. Cmd-A retrieves matching IDs across the vault without loading capture bodies. When the library shows collapsed stacks, it selects the first matching capture in each collapsed stack. The open stack pane lists all members in stored order, including members beyond the current page. Search, date, kind, preference, tag, and non-Library scope views show matching captures individually.

Batch actions use the selected IDs, including IDs beyond the loaded page. Copy for Agent reads those IDs in batches of up to 16 captures. Copy Space for Agent uses all active IDs in that space, including collapsed stack members, independently of the current view's filters. It formats original saved body text, source URL, capture link, tags, preference, and attachment name where available. The final Markdown is assembled in memory for the macOS pasteboard.

## Verified

- The macOS Swift sources type-checked for arm64 and macOS 14.
- All 13 Rust tests in the organization and store suites passed.
- The date boundary test verified inclusive matching for list and count.
- The cross-page fixture contained 1,002 matching captures with distinct, nonempty bodies. The ID-only query returned all of them despite the 60-item page argument. Bounded reads preserved order and returned each body. The oldest capture retained its original source URL and preference. One atomic star action reached all 1,002 and left an out-of-space capture unchanged.
- Separate tests verified atomic rollback, persisted membership changes, and stack ungrouping without capture loss.

The native keyboard, stack visibility, and clipboard interactions were reviewed in code and type-checked. They have yet to be exercised in the staged app. The Rust fixture verifies full record retrieval and bulk persistence through the same endpoints used by the UI.

## Native stack drag and paste

Drag a capture onto another capture to create a stack, or onto a stack tile or its open side pane to append. Command-click selections append in selection order. Range selections and Select All use library order. Copy for Agent keeps the Markdown representation and adds an internal capture payload. Open a stack and use Paste Captures or Command-V from the library results to append it. The pane stays open while users select or drag captures in the library. The store moves members from another stack atomically and keeps a member already present in its existing position.

The internal type is separate from the sidebar Space drag type and external file, URL and text types. Its process and vault-session identifiers reject clipboard data from another vault, a prior vault session, or a prior launch. The store validates missing or trashed captures transactionally. The synthetic fixture uses a unique private pasteboard and the production helper to check creation, append, move, stable order, foreign-session rejection, and rollback for stale members. Live gesture dispatch and external file-drop behavior still need a packaged UI check.

## Library card opening

Build 144 Appearance displayed **Single click** selected and offered **Double click**. One click opened a synthetic note. Command-click selected the same note without opening it. The note moved to recoverable Trash after the test. The reference preference stayed on Single click.

Preview 40 adds **Settings → Appearance → Library interaction**. Its initial value is **Single click**. In a packaged foreground test, a single activation opened the synthetic note in Scrollable's reader sheet, and Command-click added the second note to the active selection. After choosing **Double click**, one pointer click selected the card and two opened the reader. The display fixture checks both click counts and selection modifiers. Reference double-click interaction and the two apps' different reader presentations remain open comparisons. [Publisher Appearance guide](https://resurf.so/guides/appearance)
