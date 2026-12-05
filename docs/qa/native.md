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

## Populated Grid at two window sizes

Six synthetic portrait, landscape and square PNGs were captured in build 144 and imported from its CSV export into Scrollable. Both libraries used Grid, 100% size, 32-point gaps, file-type chips and visible names. Each library was captured at native 2× resolution. Preview 4 source `aac8d16` corrected a three-point horizontal offset in the split divider and a half-point vertical offset below the header.

| Native window | Reference and Scrollable cover origins in x (points) | First two row origins in y (points) | Cover size |
| --- | --- | --- | --- |
| 1280 × 800 | 256, 512, 768, 1024 | 84.5, 312.5 | 224 × 168 points in both |
| 1728 × 1009 | 256, 550.5, 845, 1139, 1433.5 | 84.5, 341.5 | 262–262.5 × 197 points in the first row |

The occupied spans were measured from colored pixels on scan lines through the images. At the wider size, the lower edge of Scrollable's second-row cover differed by one physical pixel. The screen comparison also showed a different toolbar and ordering among some records with tied creation times. The sampled check covers populated-grid layout. Original screenshots remain private.

## Two spaces, Trash and restoration

In build 144, the native Library contained one synthetic image, Amber.png. The selection toolbar’s Add to space action kept its list open while QA Layout and QA Type were chosen. Both sidebar rows showed one item. Moving Amber to Trash reduced both counts to zero. Restoring Amber from Trash returned both counts to one and left Inbox empty.

Resurf exported that capture with the same two space names in its CSV. Scrollable imported the capture into a disposable vault with its original ID. To repeat the assignment from the same starting point, the test cleared its memberships and set its triage to Inbox. In the packaged app, Assign Spaces accepted both names, and opening each space showed Amber. After Move to Trash, QA Type showed zero captures. Restore from Trash returned Amber to both spaces. Neither app was asked to empty Trash.

The workflow comparison also exposed a display difference. Resurf showed the active counts next to space names. Preview 4 showed them only inside each space. The subsequent sidebar change uses one grouped database query covering all spaces, including zero-count spaces.

## Library keyboard zoom

In Resurf 2.16.0 (144), the Display popover exposed a continuous tile-size range from 60% to 220%. In Masonry, pressing `=` twice changed the native slider from 100% to 112% and then 125.44%. Pressing `-` returned to 112%. Shift-`=` increased it to 125.44% again. Command-`=` left it at 125.44%. A decrease from 61% and an increase from 219% left the slider at its current value. The test restored the original 100% setting.

Scrollable uses the measured 12% multiplier and reciprocal, with the same endpoints in Library Display and Appearance settings. The wall fixture verifies the numerical steps and bounds. The packaged native test used one saved synthetic note in Masonry. After focusing the Library wall, keyboard input produced slider readings of 112%, 125.44%, and 100%. The visible Display label rounds fractional percentages. Trackpad pinch and the card geometry at each zoom level still need paired measurements. [Resurf keyboard shortcuts](https://resurf.so/guides/keyboard-shortcuts#in-the-library)

Preview 129 adds continuous pinch zoom in Grid, Masonry, and Justified. The gesture previews the tile size and saves it on release. List excludes the gesture. The native display fixture checks 125% magnification, both size limits, and invalid magnification. The physical trackpad gesture and paired card measurements remain open. [Resurf layouts guide](https://resurf.so/guides/layouts)
