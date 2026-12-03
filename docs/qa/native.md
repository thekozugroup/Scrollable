# Native QA on Apple silicon

## Reference

Resurf 2.16.0 (144) launched from the supplied read-only disk image. Its initial library was empty. Sync was set to This Mac. The app successfully exported a ZIP backup of the empty vault.

The 1280 × 800-point library had a 220-point sidebar. The empty view offered Add capture. The Display popover initially selected Masonry and also offered Grid, Justified, and List. The capture picker offered Note, Quote, Link, Media, and Record. Choosing Note opened an editor inside the main window. Saving the synthetic note incremented both the Library and Inbox counts to one.

## Scrollable

Tested a packaged arm64 build on macOS 27.2 using a separate disposable vault. Created a space from the sidebar, opened New Capture in that space, entered a title, body, and two tags, and saved. Selecting the card exposed its inspector. Selecting Like updated the inspector selection.

A separate MCP process negotiated protocol version 2025-06-18 and searched for the note by full-text query, space, and positive preference. It returned exactly one result with both tags. Reading its ID returned the saved body.

The first native run crashed when SwiftUI proposed an infinite width to the masonry layout. The repaired build reopened the same vault and completed the flow above.

![Scrollable showing the synthetic note and its preference](library-inspector.png)

## Scope

This verifies one native-to-agent workflow. Scrollable's original note editor and card inspector still differ visibly from the reference. Microphone recording, cross-device sync, remote AI responses, and every keyboard shortcut have not been verified on the reference.
