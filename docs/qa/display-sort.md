# Native Display sorting

The public Mac guides put sorting in Display (Command-L), expose Best Match during search, and describe a reset to Newest First on sidebar navigation. They describe layout preferences per Space and view. They do not specify a saved global or per-view manual sort preference. The build 144 CLI probe verified ascending and descending date orders. The retained build 144 Starred screenshot shows separate Sort and Display footer controls. It does not show the open menus or relaunch behavior. [Sort and shuffle](https://resurf.so/guides/sort) · [Layouts and sorting](https://resurf.so/guides/layouts) · [Build 144 sort probe](sort-history.md)

Scrollable starts with Newest First and resets to it when the destination changes, including Back and Forward. Manual sorts last in the current destination. Entering a text search starts at Best Match, and clearing it restores the current browsing order. Navigation with a query kept in place resets the order to Newest First. Scrollable stores layout preferences separately and uses neither global nor per-view saved manual sorts. The footer Sort menu offers both directions for capture dates and titles. The adjacent Display popover keeps layout controls and Command-L. The shuffle button and undo remain separate. Title Z–A uses the Rust `title_desc` order before pagination.

The preview test runner compiles the native view and runs the headless sort fixture. The fixture verifies RPC order values, navigation resets, search transitions, fresh-model defaults, and shuffle/undo. The offscreen Starred render verifies both footer icons. The opt-in offscreen fixture below additionally checks keyboard event handling.

## Downloaded Preview 8 and offscreen interaction

The [public Preview 8 archive](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.8) matched SHA-256 `126bcc6b705d92d4d26e77dc8b61ecd0bb8d6e38494475265e72ba55bce7064f` and the extracted app passed deep strict code-sign verification. In a fresh disposable vault, its packaged helper sorted three synthetic notes as Alpha, Mango, Zulu with `title`, and Zulu, Mango, Alpha with `title_desc`.

The nonactivating harness compiled the release tag's production `LibraryView` and used the downloaded helper. It injected a synthetic Cmd-L event into the hidden hosting view through `performKeyEquivalent`. The event was handled. No Display popover or Sort hierarchy was observable through the hidden panel's accessibility tree, so this run establishes shortcut dispatch only. The release source's two-step Sort menu was inspected as the outer footer Menu containing a Sort picker; its menu and items were not activated. There were no physical clicks or keystrokes, and the packaged main app and vendor app were not launched.

The optional `--offscreen-controls` fixture argument uses a never-ordered panel and isolated SwiftUI preferences. For this run the release source was compiled with `SCROLLABLE_FIXTURE` and a scratch `TMPDIR`; the runner used an explicit disposable `SCROLLABLE_VAULT`. No real defaults or widget snapshot was used. A foreground check is still needed to confirm the Display popover appears and the two-step Sort selection works in the downloaded app.

## Build 144 direct sort controls

Opening **Sort** from the Library footer showed **Newest first**, **Oldest first**, **Recently updated**, **Title A–Z**, **Title Z–A**, and **Random** in that order. Choosing **Recently updated** updated the footer label. Navigating to Starred and back to Library reset the sort to **Newest first**.

Scrollable now opens its six common choices directly from **Sort** with the current choice marked. **Best Match** also appears while searching. Open **More sort options** for the existing update and open history orders. The Rust query and pagination logic is shared with the previous controls.

Packaged Preview 50 opened all six choices in one click. **Title A–Z** changed the three-note order from Amber, Indigo, Cedar to Amber, Cedar, Indigo. Opening Starred reset the sort. **More sort options → Recently Opened** updated the footer label. The native fixture verified all query routes, active search, shuffle and undo, and the Command-L Display binding.
