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

## Released preview

The tagged preview opened the synthetic vault on Apple silicon. Its empty Starred view and the original window both measured 1280 × 800 points. Both accessibility trees reported a 220-point sidebar. The original uses a tinted canvas, a shallower content header and icon-only bottom controls. The preview still had a taller header and visible Sort and Display labels.

The original selected the first Inbox row and displayed a 640-point preview beside it, including its note body. Scrollable opened a list. Selecting a row revealed its inspector, Like/Dislike and reader actions. The synthetic quote retained Dislike when moved to Trash. Restoring it returned the Trash count to zero. In the original, deleting the single test note changed the Inbox count to zero, displayed Undo and eventually showed the note in Trash with 30 days remaining.

The reference Later picker offered four numbered choices at the time of the test: 6 pm today, 9 am tomorrow, Saturday at 9 am and Monday at 9 am. Custom date selection was also offered. Preview 1 has a date picker. Notification delivery and natural-language date entry remain unverified.

## Post-preview packaged build

At 1280 × 800 points, ⌘2 selected the first Inbox capture and displayed its saved body beside the list without a second click. The sidebar showed two library items and one Inbox item. Selecting Tomorrow with key 2 removed the quote from Inbox. Later showed the same quote and its body. The numbered preset choices matched the four times observed in build 144. ⌘6 opened the Spaces directory and ⌘3 opened Starred. The original's Go menu included all six destinations and back, forward, next and previous navigation.

The Display popover initially selected Masonry, offered Grid, Masonry, Justified and List, and exposed tile size, names, file type and gap. Selecting List disabled both tile sliders. Matched control availability is one acceptance check. Matching populated wall geometry and reader width still require side-by-side measurements.

## Reference history follow-up

In the live 2.16.0 build 144 library, ⌘[ moved from Starred back to Inbox. Inbox became the selected sidebar item, the heading showed six captures, and Forward became enabled. ⌘] returned to Starred, with zero items, and disabled Forward at the end of history. Scrollable's same two shortcuts had previously been exercised between those destinations in the packaged preview.
