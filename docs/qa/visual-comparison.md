# Native visual comparison

## Library toolbar material in Preview 327

Build 144 and the downloaded Preview 327 showed the empty Starred view with Inspector closed at 1280 × 800 points. The reference theme was changed to Dark for the capture and restored to System afterward. The new Preview uses native glass for the Library toolbar capsules on macOS 26 and later. The macOS 14 deployment target still type-checks with the existing material fallback.

On the light History capsule, the root-mean-square red-channel error fell from 13.36 to 0.50 across a 9 × 75 pixel strip clear of the glyphs. On the sidebar sample it fell from 26.50 to 24.01 across a 17 × 75 pixel strip that intersects the Create glyph. The downloaded Preview toggled Inspector and opened the Create picker by clicking the glass controls. The dark pair still shows different base colors, glyphs, and window-control placement. The 60 KiB private comparison has SHA-256 `8cc7fb4a1e5c812124cd1c2bb6bcd459014e59f6206a3d0701030ad8122ed18c`.

## Starred toolbar with Inspector open and closed in Preview 326

On the same Mac, both apps showed an empty Starred view in a 1280 × 800-point window at 2× in light appearance. The window position was held constant. Toggling Inspector moved the title 125 points to the left in both apps. With Inspector closed, the title and count occupied about 61 points in Build 144 and 66 points in Scrollable at the center scan line. The retained group widths are close, but the reference uses a brighter rim and different glyphs. The two apps also place the macOS window controls differently. With Inspector open, Build 144 leaves the toolbar band above it blank and Scrollable shows the panel title and close control there. The right-side grouping still reflects the excluded AI controls.

The private 116 KiB comparison shows Build 144 closed and open, followed by Preview 326 open and closed. SHA-256 `3f62284624d592ebfed3f1b9fbc41a31309d40679cc06657fdcd88d98900f1f8`. Dark appearance and populated states require separate comparisons.

## Library history controls in Preview 316

The retained Build 144 accessibility tree shows 28 × 28 pt Back and Forward controls in a 1280 × 800 pt Library window. Preview 315 reported 6.5 × 11.5 pt bounds for each control. Preview 316 reports 28 × 28 pt for both. A disposable foreground run navigated from Library into a Space, clicked inside the top-left corner of Back to return to Library, and clicked inside the corresponding corner of Forward to reopen the Space. Accessibility presses and centered clicks also navigated successfully. The control origins still differ from Build 144 by at most 3 points on either axis in the captured windows.

## Library toolbar actions in Preview 317

Build 144 measured 28 × 28 pt for Create capture, Collapse sidebar, Filter and Search. Preview 316 reported 10.5 × 10.5, 15 × 12, 13 × 8, and 12.5 × 13 pt respectively. Preview 317 reported 28 × 28 pt for all four. Mouse clicks three points inside their top-left corners opened the capture picker, collapsed the sidebar, toggled the filter bar, and opened search. The Inspector's capsule remains 34 pt tall. Center clicks toggled the inspector and reopened the sidebar after collapse.

The retained Build 144 and foreground Scrollable Starred screenshots both measure 1280 × 800 pt at 2×. The sidebar's Create and Collapse icons occupy similar positions. The two toolbar groups still differ in border treatment. Scrollable uses macOS traffic lights and retains the narrower right-side group after removal of the AI and Assistant controls. The private two-row toolbar crop occupies 52 KiB. SHA-256 `3445fd2c0cdc8f1d3e65c2b6144561e7926a36899c6b1b09bd1b1d56d3a47bcf`.

## Library toolbar chrome in Preview 322

The retained Build 144 image and both downloaded Scrollable builds show Starred in a 1280 × 800 pt window at 2×, with the inspector closed. Widths were measured on the horizontal centerline. Fill values are neutral 8-bit sRGB.

| Measurement | Build 144 | Preview 321 | Preview 322 |
| --- | ---: | ---: | ---: |
| Sidebar group width | 64.5 pt | 57 pt | 64 pt |
| History group width | 64 pt | 57 pt | 64 pt |
| Sidebar fill | 236 | 229 | 236 |
| History fill | 239 | 237 | 239 |
| Group top stroke | 1 px | 2 px | 1 px |

The top strokes are 1 pixel lower in Scrollable. Clicks three points inside the measured targets opened Capture, Filter and Search, collapsed the sidebar, and navigated back and forward. A center click opened and closed Inspector. The downloaded app also rendered the revised geometry in dark appearance. Right-side control placement still differs. The private 52 KiB light comparison is `qa-private/comparison/preview322-library-toolbar.png`, SHA-256 `94af2f0148fe8bab79ed7272d90d5a0b982c1cba08f790ffde1cee06f8a8459d`.

## Evidence and limits

Compared window-scoped screenshots of Resurf 2.16.0 build 144 and Scrollable, both showing an empty Starred view. The reference window is 2560 × 1600 pixels (1280 × 800 points at 2×); Scrollable is 1640 × 1224 pixels (820 × 612 points at 2×). Measurements below are approximate screenshot coordinates in points, not pixel-match targets. Window sizes, sidebar contents, and library counts differ. Neither image establishes behavior during resizing or interaction. The reference screenshots remain outside the repository.

The prior native QA documented an empty Library at 1280 × 800 points with a 220-point sidebar and an Add capture action. The paired screenshots here show empty Starred, not empty Library, so they do not verify that Library state. The Scrollable inspector screenshot is a populated, selected-note state; there is no matching reference inspector capture.

## Findings

1. **Toolbar structure:** The reference has one approximately 52-point-high top bar, with back/forward at its left, the current view centered, and grouped controls at the right. Scrollable has a 52-point app-title row plus a roughly 38-point view toolbar, so its content starts around y=90 rather than y=52. Compare at equal window sizes before changing control spacing; the extra row itself is visible regardless of width.
2. **Sidebar geometry and selection:** Sidebar boundaries are approximately x=224 in the reference and x=220 in Scrollable, a 4-point difference. The reference selection is neutral gray, about 36 points tall, with a filled bookmark-shaped icon; Scrollable uses a pale blue, approximately 30-point row with an outlined star. The five primary destinations appear in the same order. Match the selection treatment and icon language only if that visual direction is intended; these are observations, not interaction tests.
3. **Empty-state clarity:** The reference uses a view-specific heading and a secondary sentence explaining how to populate Starred; Scrollable uses a generic heading and no supporting line. Both place an icon above the heading. Add a concise Starred-specific explanation and check its spacing against a same-sized capture. Their different icon shapes and stroke weights are visible, but should not be treated as a request to copy assets.
4. **Canvas and typography:** The reference content surface is light gray, while Scrollable's is white. The reference view title is medium gray and less prominent; Scrollable's title is darker and bolder. Sidebar labels in Scrollable appear darker, while the reference mutes unselected destinations. Confirm colors and type hierarchy with matching appearance settings and window dimensions before tuning exact values.
5. **Controls:** The reference groups top controls in rounded outlined capsules and places compact icon-only sort/display controls at the bottom center. Scrollable uses ungrouped toolbar icons and a larger labeled bottom pill; its shuffle control is also uncontained. The reference has a separate lightning control visible at top right; Scrollable does not show an equivalent in this state. Verify intended control availability and grouping, not merely icon shape. Both views show a count beside the title.
6. **Inspector:** Scrollable's existing selected-note screenshot shows a large preview, title, actions, preference icons and metadata in a right pane. At the bottom of that 1440 × 1074 image, content continues beyond the visible edge; the screenshot alone does not establish whether it can be scrolled. Request a matching reference selection before drawing conclusions about inspector geometry, typography or missing controls.

## Captures needed from the parent

- Empty Starred was compared at matching dimensions in the follow-up below. A live candidate capture would add native window chrome evidence.
- Capture both empty Library views under the same conditions, with no selection and the same inspector visibility, to check the documented empty-library action and layout.
- Capture both with a comparable synthetic note selected, inspector open, matching window dimensions and comparable space/tag state. Include the complete inspector at the top and a second capture after scrolling to the bottom if necessary.
- Capture the Display popover in each app from the same library state if comparing layout options and control spacing.

The publisher's [Mac navigation guide](https://resurf.so/guides/mac-navigation) describes the three-pane structure and sidebar destinations; its [layout guide](https://resurf.so/guides/layouts) describes the bottom Display control. These current public guides are supplementary and are not evidence of build-144 pixel geometry.

## Empty Starred at matched dimensions

The follow-up compares the retained build 144 window with production `LibraryView` mounted in an unordered, nonactivating panel. Both images are 2560 × 1600 pixels at 2× (1280 × 800 points). Scrollable uses light appearance, an empty synthetic vault, isolated defaults and a closed inspector. Its render excludes native titlebar and window chrome. The reference has one unstarred capture, so sidebar counts differ.

| Visible geometry in points | Build 144 | Scrollable |
| --- | --- | --- |
| Sidebar outer edge | x = 224 | x = 224, including 4-point resize strip |
| Toolbar divider | y = 52 | y = 52 |
| Toolbar title and count, OCR bounds | x ≈ 716, y ≈ 19, 69 × 19 | x ≈ 714, y ≈ 20, 74 × 13 |
| Empty icon and text, combined visible bounds | x ≈ 633, y ≈ 357, 238 × 94 | x ≈ 663, y ≈ 356, 178 × 95 |
| Empty block center | x ≈ 752, y ≈ 404 | x ≈ 752, y ≈ 403 |

The empty-state width reflects different copy and icon artwork. The heading is about three points higher in Scrollable, and the helper text starts at the same height. The reference groups more actions at top right. Both footers now show separate Sort and Display icons. Scrollable uses the Sort menu for ordering and the Display popover for layout. The retained evidence shows the closed controls. It does not establish the reference popover contents. The earlier extra toolbar row and missing explanation are absent in the current candidate.

The retained populated Grid evidence at 1280 × 800 and 1728 × 1009 already places the first cover at x = 256, y = 84.5 in both apps. The new empty-state comparison supports retaining the shared sidebar, header, and content insets. No geometry correction was indicated.

The reference-independent `tests/starred_render_fixture.swift` compiles with the same production source list as the Settings fixture, excluding the app entry point. Run its executable with an output PNG argument and `SCROLLABLE_VAULT` set to a disposable path. It checks the unordered panel dimensions and visible empty-state heading and guidance. The optional image arguments print comparison measurements. The side-by-side image is retained privately.

## Preview 33 empty Library

Foreground screenshots of the downloaded Preview 33 and installed build 144 showed zero active captures and used 2,560 × 1,600 pixels each at 2×. Both showed a single top toolbar, the five sidebar destinations in order, a central Add capture action, the global shortcut hint, and footer Sort and Display controls. The reference also showed its synthetic Trash count and Smart Space. Scrollable showed its empty Spaces actions and vault name.

The apps differed in their sidebar row positions, Library artwork, shortcut spacing, inspector icon, and appearance of the toolbar groups. Build 144 also showed an AI Actions button in the toolbar. The comparison records the current empty layout. It adds no full-screen or acceptance claim.

## One-Mac review

The installed Build 144 showed its synthetic Trash through macOS accessibility immediately after launch. It exited before a click could open Library. Keep the earlier screenshots and accessibility records as the reference for states they actually show. A live-only interaction stays open if the reference cannot be held in that state. The review uses Scrollable's own artwork and controls.

After Preview 155, Build 144 again exposed its Trash and sidebar at launch. The first attempt to open Library lost the application process. The new macOS crash report identified `EXC_BREAKPOINT` in Swift's `_assertionFailure`. No Library frame was captured and no test data or permissions changed.

| Screen states | Paired evidence | Next comparison |
| --- | --- | --- |
| Welcome and setup | Six preserved Build 144 pages, paired finish renders, a live Scrollable shortcut run, and a same-size comparison of the first welcome screen. [Onboarding](../onboarding.md) | Verify each tutorial state and position of focus. |
| Library and navigation | Empty Library and Starred, populated Grid at two widths, Inbox reader, Trash and restore. [Native QA](native.md) | Compare Tags, empty and populated Spaces, and dark appearance with matching fixture content. |
| Display and sorting | Four layout choices, tile size and spacing controls, and sort behavior. [Display and sort](display-sort.md) | Capture populated Masonry and Justified with both control panels open. |
| Capture | Global panel, region workflow, note, links and grouped photos. [Capture comparison](capture-comparison.md) · [Region capture](capture-region.md) | Compare the review and error states for multiple files and voice. Live recording is open. |
| Reader and inspector | Note, PDF annotation, movie reopen, and image similarity evidence. [PDF](pdf-native.md) · [Movies](movie-resume.md) · [Similarity](similar-inspector.md) | Compare transport states, longer content and narrow-window inspector behavior. |
| Settings and agent handoff | MCP route and control hierarchy, plus live native attachment handoff. [MCP settings](mcp-settings.md) · [Handoff](reference-handoff.md) | Compare expanded disclosures, keyboard focus and empty-selection feedback. |

The current Scrollable welcome rendered at 1640 × 1160 pixels in light and dark appearance. It displays the packaged Scrollable icon, the app name, and both setup actions. The light rendering was reviewed against the preserved light Build 144 welcome at the same dimensions. Scrollable uses a single indigo panel for its icon and keeps its direct Library action. A matching dark reference image and foreground window chrome remain open.

### All six first-run pages

Reviewed six light appearance pairs on one Mac. A disposable fixture opened each Scrollable page in an unordered 820 × 580-point panel. The six Build 144 images were the earlier foreground captures. The first reference was 2× and the other five were 1×. Both sides were displayed at the same point size for review.

| Page | What the comparison established |
| --- | --- |
| Welcome | Scrollable uses its bundled app icon and offers a direct path to the Library. Both screens show a primary setup action. |
| Capture tutorial | Both show the shortcut, a neighboring lesson and a Try it control. Scrollable places the pagination closer to the cards. Its disposable fixture displayed unavailable login-item status. No shortcut or login item was invoked in this review. |
| Screen access | Build 144 shows access on. The first Scrollable fixture showed access off. The authorized render comparison below measures the matching state. |
| AI | Both show an optional setup step and a way to proceed without credentials. Scrollable shows its standard provider form. Build 144 shows a list of providers and a verification action. |
| Fifth page at initial comparison | Build 144 offers optional community links. The earlier Scrollable build displayed its local folder picker there. Preview 192 adds the optional community page. |
| Finish | Scrollable shows the selected vault and opens the Library. Build 144 shows its trial and license options. |

The fixtures established rendered content and dimensions. They did not activate the controls, verify focus, or start a live microphone or login-item check. The fixed acceptance counts are unchanged.


### Screen capture access on

Compared the preserved light Build 144 capture with an offscreen rendering of the Scrollable screen-access view at 820 × 580 points. A disposable source copy starts on that page with permission represented as granted. No macOS permission or app profile changed.

| Label center in points | Build 144 | Scrollable |
| --- | --- | --- |
| Screen capture is on | (643.0, 120.0) | (648.4, 119.1) |
| Continue | (676.0, 534.0) | (674.6, 533.6) |
| Preview status | (265.0, 418.0) | (264.0, 357.9) |

Both screens show the granted state, one Continue action, and a System Settings note. The preview differs in composition and status placement. Scrollable shows a viewfinder illustration and progress dots. Its body text still explains how to grant access. The reference body confirms that capture is ready. The simulated render provides no evidence of granting or revoking permission, focus, or the Continue transition. This does not change the fixed acceptance sample.

Build 144 PNG SHA-256: `ae204ac7b9ed04a889ee2e485f3d351f82c308107467ba5cb22e3416bde8c823`. Scrollable 2× PNG SHA-256: `db0555b5b593f756c1a8f15128116694379864eda66f13db3e60994c1f664029`.


Preview 153 confirms readiness in the granted state. The updated fixture enters from the capture tutorial with access off and uses the production reactivation handler to simulate a grant. The initial entry makes one permission preflight without requesting access. The simulated grant changes the visible instruction and calls the announcement once. Repeated reactivation leaves the announcement count at one.

At 820 × 580 points the preview's heading centered at (648.4, 118.5) and Continue at (674.6, 533.6), each within six points of Build 144. Both bodies now confirm readiness. Scrollable retains its own illustration, progress dots, and status position. The 1640 × 1160 render SHA-256 is `1fefb879efc83444c390516648780cabb35da624dd857221c2539793b2845413`. VoiceOver output and the macOS permission prompt remain unverified.

## Tags from Trash

Build 144 opened its Tags pane while Trash stayed selected. The pane exposed a search field and seven synthetic tags. Selecting a tag with no active captures opened an empty active Library with a tag filter and the normal Sort and Display controls. The Sidebar Tags pane and the filtered Library both remained accessible. Navigating away from the filtered result could still trigger the Swift assertion seen on the unfiltered Library. No captures or permissions were changed.

In Preview 163, selecting a tag from Trash kept Trash selected and showed the trashed note with that tag. Scrollable uses a searchable popover. Preview 164 routes the selection to the active Library and records the prior Trash view in navigation history.

The downloaded Preview 164 app opened the tagged active note and excluded a trashed note with the same tag and an active control with a different tag. Back restored Trash. Forward restored the filtered Library. Clearing the tag showed both active notes. Selecting the same tag from Inbox independently kept Inbox selected. The Build 144 comparison used an empty result because the chosen reference tag had no active captures. Populated results and matching current screen imagery remain open.

### Selecting multiple tags

From the empty filtered Build 144 Library, choosing a second synthetic tag kept both selected and left the picker open. Clicking the second tag again removed it while keeping the first. Both reference selections returned zero results, so this probe did not distinguish intersection from union. The Build 144 CLI documents and defaults to matching all selected tags. The reference's earlier selection was restored.

Scrollable uses the same Rust intersection as its CLI, with independent tag toggles in its native popover. Existing Smart Spaces with a single tag can still open, and a newly saved multi-tag Smart Space stores the array of selected tag names. Preview 166 restores tag rules from a Build 144 backup. [Import QA](smart-spaces.md#tag-rule-import-in-preview-166) · [Reference navigation guide](https://resurf.so/guides/mac-navigation)

## Populated Author filter in Preview 167

Both apps opened the same saved Author and tag view from a Build 144 backup. The saved view returned zero. Removing the tag as an unsaved change showed the same one synthetic quote. The Display control exposed Grid, Masonry, Justified, List, Size, Gap, and Show names in both apps. Selecting Masonry and Justified respectively kept the quote visible with Display open. Build 144 used buttons to select layouts and Scrollable used radio controls. Revert restored the tag and returned both views to zero results.

This comparison used live accessibility trees. A one-quote view establishes control availability and result continuity across layout changes. Matched-size screenshots and multi-card layout geometry remain open.

## Adjustable wall margins in Preview 168

With the known reference quote visible and the Display popover open, lowering Gap from 32 to 20 moved the first Masonry card approximately 12 points left and 12 points up at the same window size. At 20, the first Grid, Masonry, and Justified covers all started about 20 points from their wall edges. Reopening List showed its two density choices. The reference returned to Grid, the original 32-point gap, and the saved Author and tag rule.

Scrollable used 32-point Grid margins and 14-point Masonry and Justified margins regardless of the slider. Preview 168 uses the saved Gap for all three wall modes, both around the wall and between cards. The Display slider shows the current spacing in points. Grid still fits complete columns into the available width. List retains its own insets and density. Full multi-card matching remains open because the reference image Smart Space exited with a Swift assertion when opened in this session.

In the downloaded Preview 168 app, changing Gap from 32 to 20 moved the first Masonry card 12 points left and up. Grid and Justified each kept the 20-point setting and the quote visible. List showed Comfortable and Compact without the gap slider. The reference and candidate windows had different dimensions, so the screenshots compare movement within each window. They leave absolute positions and multi-card geometry open.

## Populated wall geometry in Preview 171

Build 144 imported six synthetic PNGs into an empty regular Space through Media Capture. The regular Space opened all six without the Swift assertion seen in the image Smart Space. Newest-first order was teal, purple, yellow, blue, green, red. Both Display measurements used 100% size and a 32-point gap. The reference window was 1280 × 800 points.

| Available wall width inside the margins | Build 144 Masonry | Build 144 Justified |
| ---: | --- | --- |
| 742 points, inspector open | Three columns about 226 points wide | Rows of three with cover heights about 184 and 188 points |
| 992 points, inspector closed | Four columns 224 points wide | Rows of four and two with cover heights about 191 and 220 points |

Preview 170 used a base of 155 points for Masonry columns and Justified rows. At the same logical widths its geometry would yield four and five Masonry columns, and Justified splits of four plus two and all six in one row. Preview 171 uses 220 points internally at the displayed 100% while retaining existing saved slider values. The Swift fixture checks both measured widths, exact row membership and cover heights within half a point. It also checks that a 12:1 panorama starts a new row when adding it would shrink the previous row below half the target height. The extreme-ratio policy is a Scrollable edge case.

Scrollable keeps its own card captions, file-type presentation and window controls. Those choices affect absolute vertical placement. The paired comparison checks column widths, row grouping, cover sizes and spacing.

The independently downloaded Preview 171 app showed all six captures in the same order and at the same Display settings. Its 1118 × 749-point window had about 830 points inside the wall margins with the inspector closed. Masonry used three columns around 255 points wide. Justified formed two rows of three at about 208 and 213 points of cover height. Preview 170's live Justified layout had used five plus one at this width. The Swift fixture compares both exact reference widths. The live candidate used a different window width, so measurement of the rendered apps at equal sizes remains open. The six reference captures moved to recoverable Trash, the regular Space returned to zero captures, and both apps quit.

## File badges in Preview 172

Build 144 showed a PNG badge on the upper-left of a synthetic image in Masonry. Switching **Show file type** off hid the badge and kept the filename and image in place. Justified exposed the same control. A quote without primary media showed no badge in Grid even with the setting on. The comparison restored the switch and saved view. The synthetic PNG went to recoverable Trash, returning the regular Space to zero captures.

Preview 172 uses one attachment-extension badge for Grid, Masonry, and Justified. The card accessibility value includes the extension while the setting is on. A capture without a primary file or extension has no badge. List continues to present its own rows. A cached link cover by itself does not supply a file extension. The file-type toggle changes only the overlay in each wall mode, so it does not change the card height.

The downloaded app reported the accessible value PNG on the same synthetic image in Masonry, Justified, and Grid. Turning the switch off and back on in Masonry removed and restored that value. List showed the saved date and exposed density controls. The Swift Display fixture verified case-insensitive extensions, a sidecar-only link, a quote and an extensionless file. The paired reference evidence covers PNG and the quote. Live reference checks with other media formats remain open.

## Sidebar, inspector width and Display in Preview 173

The Build 144 Starred view showed a 220-point sidebar with a four-point resize strip and a 250-point inspector. Its selection began 8 points from the left edge and was 36 points high. Primary destinations repeated every 38 points below the 52-point toolbar. The revised Scrollable sidebar follows those measurements and uses the app's own icon in the workspace control. A live check reset the sidebar from 280 to 220 points and restored the selected destination with Back and Forward. The final candidate reported a 250-point inspector and verified accessibility resizing from 250 to 260 and back.

Build 144 showed Grid, Masonry, Justified and List in a two-by-two Display panel with illustrated tiles. The revised candidate used that arrangement and activated all four layouts in a synthetic vault. The three wall layouts showed the file-type switch and spacing. List showed Comfortable and Compact. The Display fixture passed. Slider artwork, paired dark appearance and a full equal-size comparison remain open.

## Main toolbar in Preview 176

Build 144 groups Filter and Search, places AI Actions in a separate circle, and groups Assistant with Info. Back and Forward share an outlined capsule on the opposite side of the title. Scrollable uses the same grouping and order in its 52-point header. Opened Filter, focused Search, opened and dismissed AI Actions, and hid Info in the candidate's Starred view. The remaining gaps include the exact filter panel, Assistant-window confirmation, and same-size render comparison.

## Inline Filter bar in Preview 177

Build 144 opens Type, Tags, Color, Space and Add filter below the toolbar. Applying Note in Starred replaces the Type label with a removable selection and shows the filtered empty message. Removing it restores the unselected Type control. Tags opens a searchable picker. Add filter lists Author, Source, Meaning, Date, Status and Has.

Scrollable exposes those entry points in the same order. In a synthetic vault, Command–Slash opened the bar. Applying Image hid the only note and showed the filtered empty message. Closing the bar kept the filter active, and removing the chip revealed the note again. A tag could be selected from the searchable picker and removed. Selecting an empty Space hid the note, and removing the Space restored it. Filter submenus still use native menus, Space selection uses the existing navigation route, and Meaning opens the separate search window. Article, Product, Voice note and Social categorization still needs paired fixtures.

## Assistant presentation in Build 144

From Starred with Info visible, opening Assistant replaced the 250-point Info pane with a 420-point Assistant pane in the same window. The header exposed New chat, History and Close assistant. With no provider configured, the pane showed **Finish Assistant setup** and **Open AI settings**. Closing Assistant restored the 250-point Info pane. The check used the installed app and sent no request.

## Inline Assistant in Preview 178

The packaged candidate opened Assistant in the Library at 420 points using Command–J. Closing the pane restored the 250-point Info inspector. Opening with Assistant off showed the setup prompt and settings action. Empty History showed **No conversations yet.**

With a task-local Ollama fixture, Review Request showed the synthetic question, zero capture excerpts, and the loopback destination. The first fixture lacked the local-model lookup endpoint and returned HTTP 501. After adding the endpoint, the candidate received and showed the answer. New chat cleared the composer. History restored the answer after the pane was closed and reopened. The current history keeps successful exchanges for the current Library session and clears when the vault changes. Persistent and multi-turn history, a configured Build 144 comparison, and paired dark appearance remain open.

## Vault-scoped Assistant history in Preview 179

The packaged app upgraded a Preview 178 vault, reviewed a single synthetic capture excerpt, and received a response from a loopback fixture. After quitting and relaunching with Assistant disabled, History opened the original question, answer, source title, capture ID, and exact excerpt. No hosted provider received the fixture.

Rust schema 32 stores each completed exchange separately in the vault database. The storage check covered 42 exchanges over two pages, idempotent retries, wrong-vault rejection, and backup restore. History operations are internal RPC routes. Local replicas still use capture sync. A configured Build 144 comparison and multi-turn conversations remain open.

## Assistant follow-ups in Preview 180

The packaged candidate sent an initial synthetic question to a loopback fixture. A second review displayed the prior question and answer. The fixture verified their exact text and user and assistant role order in the follow-up request. The pane displayed both answers in order. After a full restart with Assistant disabled, one History entry opened the two-turn conversation.

Rust schema 33 keeps existing standalone exchanges as individual conversations and groups new follow-ups under the first exchange. Storage tests exercised migration, retry, group ordering and paging. Request fixtures covered all five providers, including Gemini's model role. Requests review and include up to three prior turns, with previous answers limited to 4,096 UTF-8 bytes each. A configured Build 144 comparison and live hosted-provider follow-ups remain open.

## Inline Meaning and Type in Preview 181

In Build 144, Starred → Filter → Add filter → Meaning opened a 280 × 196-point editor below Add filter. It showed a text area, Cancel and Save. Saving `synthetic cobalt geometry` kept the Starred destination, displayed a removable Meaning chip, selected Best match, and showed the meaning-specific empty message. Removing the criterion restored Newest first and the original Starred empty state. The Type picker showed Note, Quote, Color, Link, Product, Article, PDF, Image, Video, Audio, Voice note, File and Social in that order. Product applied a removable Type chip and showed the filtered empty state. The check restored the starting Starred view.

Scrollable now has an inline Meaning editor, keeps the query in the current Library filter, and uses the existing local meaning ranker. The criterion combines with text and Type, and saves with a Smart Space. The Type menu includes the 13 observed choices and retains Scrollable’s additional stored kinds. Product, Article, Voice note and Social select exact stored kinds. Classification of new web captures and imported audio or links needs separate paired evidence.

The packaged candidate displayed only the corresponding synthetic capture for each of Product, Article, Voice note and Social. In Starred, the Meaning editor took keyboard focus and Return saved the query. The result showed the chip, Best Match and the meaning-specific empty message. Saving to a synthetic Smart Space kept the criterion. Returning to Starred restored all five fixtures and Newest first. Paid-account screens were outside this comparison. The reference uses a custom Type popup. Scrollable still uses a native menu.

## Searchable Type picker in Preview 182

Build 144’s Type picker opens with a focused search field and 32-point icon rows. The observed popup was approximately 240 × 397 points at 2×. The first row was highlighted on open. Typing `art` narrowed the options to Article. Down then Return selected Quote in a fresh picker. Mouse clicks added and removed individual types. The picker stayed open, and the chip displayed the first selected name and an additional count. Searching for an absent type displayed No matches. Escape dismissed the popup, and removing the Type chip restored the unfiltered Starred view.

Scrollable uses a searchable SwiftUI popover with the observed row dimensions and order. Rust combines selected kinds with OR, and intersects that set with the other active criteria. Smart Spaces preserve multiple kinds and still read previous single-kind rules. Scrollable-specific kinds remain available below the reference entries. Build 144’s automatic classification and native backup format for multiple types still need paired evidence.

A separate Build 144 probe recorded the next filter states. Color opens a saturation and brightness plane, a hue strip, preset swatches, a hex entry, and an eyedropper. Space opens a focused Search spaces field. Selecting two regular Spaces in Starred kept Starred selected, kept the picker open, and displayed an additional-count chip. The probe cleared the criteria and restored the original view.

The final candidate’s popup body started at the Type chip’s leading edge in the foreground comparison. It retains the macOS popover arrow and translucent material. Down and Return selected Quote with the popup open. Search, mouse toggling, dismissal, and accessible remove worked with synthetic captures. After quitting and reopening the app, the saved Article and Quote Smart Space returned only those two captures.

## Searchable Space filter in Preview 183

In Build 144, Space opened a focused Search spaces field. Selecting QA Indigo and QA Saffron kept the picker open and Starred selected. The chip read Space, QA Indigo 1204 +1. Clearing the chip restored the starting view. The observed Starred view was empty, so that interaction established control and navigation behavior. It did not establish the reference membership logic on a populated fixture.

Scrollable uses its existing Space ID membership query. Matching any selected Space is combined with the active scope and other filters. A sidebar Space remains a required destination membership. Saved Smart Spaces retain the ID list and any required Space from an older rule. The Rust fixture covers the union, its intersection with a required Space and Starred, invalid saved values, persistence, and rename stability.

A separate Color probe found that typing `#E63D2F` leaves the unfiltered state until Return. Return applied Red and Best match while keeping the popup open. Selecting Taupe applied `#8C7054` and retained the popup. Escape and Remove restored the starting Starred view. Several preset swatches were named with live capture counts, indicating that the popup includes vault-derived colors.

The packaged candidate narrowed Search spaces to Indigo and applied it with Return. A second selection returned the two matching starred captures and excluded the unstarred capture in Saffron. Inbox cleared the criteria and Back restored both. Save, accessible Remove, and Revert worked in the Smart Space. After the app quit, its Rust helper read both persisted Space IDs and the Starred scope from the fixture vault. In the Indigo sidebar destination, filtering by Saffron produced an empty result. Removing the criterion restored Indigo’s capture and kept the sidebar destination selected. The candidate retains the macOS popover arrow and material.

## Inline Color picker in Preview 184

Build 144 shows a roughly 240 × 335-point panel with a saturation and brightness plane, hue strip, two swatch rows, hex entry, eyedropper, and selected-color footer. Typing `#E63D2F` left the view unchanged until Return. Return showed a Red chip and Best match without closing the panel. Taupe applied `#8C7054` immediately. Escape dismissed the panel and Remove restored the unfiltered Starred view. The reference’s final seven swatches included colors associated with vault captures.

Scrollable’s picker uses the existing explicit hex filter and keeps previously saved named filters readable. It shows up to seven swatches derived from a sample of 64 recent eligible captures, with counts within that sample. The picker uses separate HSV editing state and applies pointer edits on release. Build 144’s live drag timing, swatch selection algorithm, and distance function remain open. The SwiftUI panel retains the macOS popover arrow and material.

A separate Build 144 check recorded the remaining Add filter entries. Status offers Pinned, Untagged, Not enriched, and Unopened. Has offers Has a note, Has comments, and Has a reminder. Date offers Today, This week, Last week, This month, Last month, and Custom range. Source opens Search sources and showed No sources in the empty Starred view. These are observed menu states. Calendar boundaries and populated Source behavior still need paired checks.

With three synthetic starred colors, the candidate left all three visible while typing the coral hex. Return isolated Coral and selected Best Match. The Taupe preset applied its exact hex and kept the picker open. Invalid hex kept the last applied color and showed an input error. Remove and Any colour restored all three and Newest first. A saved named Red criterion still returned Coral. In the final build, accessibility actions changed hue and brightness and applied the resulting hex. The eyedropper invocation and Escape left the active color in place. Successful screen sampling and paired pointer drag timing remain open.

## Calendar Date filter in Preview 185

Build 144’s Add filter → Date showed the five calendar presets and Custom range. Selecting Last week closed the submenu and applied a removable Date, Last week chip in Starred. The custom picker displayed a month grid with month navigation and Pick the first day. Selecting December 3 changed the prompt to Pick the last day. Selecting December 5 applied Dec 3 – Dec 5 and dismissed the picker. The test removed the criterion and restored Starred.

Scrollable uses local calendar boundaries and stores an explicit interval with saved rules. The current periods end at selection time, rounded to the next second, following the observed Build 144 Today export. Previous periods end at the next calendar period’s start. A custom range covers both selected local days. The standalone Swift check covered all five presets, the 23-hour daylight-saving day, and reversed custom endpoints. Existing legacy relative and imported absolute rules remain readable. Build 144 boundary and later reopen behavior for the four new presets remain open.

Status and Has were checked separately in Build 144. Pinned applied a Status, Pinned chip. Has comments applied a distinct Has, Comments chip alongside it. Scrollable uses the matching Has menu labels. The grouped submenu and chip presentation remain open. Resurf’s Not enriched membership rule is still unverified.

The packaged Scrollable candidate showed all five Date presets. Last week selected only its expected synthetic capture. Picking December 3 left that criterion active until December 5 was selected. The custom range admitted December 3 and December 5 and excluded December 2 and December 6. Saving the Smart Space retained the exact UTC bounds. Returning to Starred restored six captures. Scrollable’s calendar opens from the filter strip as a macOS popover, while the reference places it beside the custom-range submenu.

The Preview 287 reference recheck opened Date by hovering its row and opened the calendar by hovering Custom range. In the 1280 × 800-point Library, the Date submenu opened to the right of the Add filter panel, aligned to the Date row. At the trailing edge, the calendar opened to the left of its Custom range row. Both parent menus remained visible. The private crop has SHA-256 `7b3b259437383e5999e5b9197dc5a03ab795ff5fe9ef5c91c4db3a54d6ee82f0`. This recheck confirms layout and hover behavior. It used the empty Starred view and dismissed the menus without selecting a date.

### Cascading Date picker in Preview 288

Scrollable opens Date and Custom range on hover or activation in Add filter. The calendars and presets open beside their owning rows, with room for a left-side calendar near the trailing edge. The 1280 × 800-point comparison showed both parent menus in both apps. Panel materials, label weight, and the lower edge of the Add filter panel still differ. The date chip's existing menu remains available for editing an active range. The paired crop has SHA-256 `e3328a48ef4f97172f0a157e6f05572404c24f10e5b3594b53853ffa0d4a9ebf`.

In Build 144, a disposable starred note from December 6 was excluded by December 3–5 and included by Today. The note moved to recoverable Trash, restoring the original active and pinned counts. Scrollable's six-note test retained exactly December 3, 4, and 5 after the same custom selection, and only December 6 after applying Today. The native test used Escape after picking a first day and reopened the calendar before applying the complete range. A Rust read independently confirmed the selected membership for both date windows. The two fixtures provide the same December 6 inclusion and exclusion checks. Build 144's populated membership at the two custom endpoints remains open.

## Grouped Status and Has in Preview 186

Build 144’s Add filter menu is a column of icon rows. Status opens a second column. Selecting Pinned applies the Status, Pinned chip, closes the secondary column, and retains the main menu without its Status row. Has can then add a separate criterion. Clicking an active Status chip removes it. The comparison took place in Starred and restored the starting view.

Scrollable groups existing Status and Has predicates under separate removable chips. Legacy Smart Spaces with more than one predicate in either group retain the full conjunction, with a count in the chip. Removing a group leaves the other group intact. The added popovers keep the macOS arrow and material. The candidate’s More filters submenu retains Scrollable’s Preference and Area filters. Build 144’s Not enriched membership and populated Source picker remain open.

The universal candidate opened four synthetic captures. Pinned left two results and kept the Add filter menu open. Adding Has comments left the single capture with both properties. Clicking the Status chip restored both commented captures. Opening a saved view applied two Status and two Has predicates and returned the one matching capture. The Date menu still exposed all six options, and selecting Today applied its chip. The Build 144 app reopened to Starred but exited during two attempts to enter the populated Library. No populated Source comparison was recorded.

## Author picker in Preview 187

The Library opens Author beside Add filter, with keyboard focus in Search authors. Filtering by `voss` kept the matching synthetic author, and Return applied that author to the current view. The foreground fixture returned one authored note and excluded the other author and the unauthored captures. Saved Author rules still use the existing Rust registry and canonical author names. The candidate uses a native popover. Matching the reference picker geometry and verifying alternate keyboard navigation remain open.

Build 144 still exited on entering the main populated Library after declining window restoration. Its saved Author and tag view opened. Temporarily removing the tag showed one quote, but Source still displayed No sources. Revert restored the saved rule. A reference view containing a capture with a source is still needed to verify how the Source picker groups and names entries.

A separate Starred comparison with Build 144 showed the Author panel aligned with the top of Add filter. The field used a search icon and the author appeared in a pill-shaped row. Selecting it applied a removable Author chip and retained the Starred destination. The temporary criterion was cleared. Scrollable's popover uses a titled search field and standard window material.

Automated paste into the nested Author panel unexpectedly created a note in the disposable Library. Direct text entry could narrow the author list. A Library shortcut guard and a single-popover layout both reproduced the paste failure. Neither candidate shipped. Paste routing and a matching side-by-side panel remain open.

## In-window Add filter in Preview 188

An instrumented Preview 187 build showed that the Add filter popover closed before SwiftUI dispatched Paste to the capture wall. Moving Add filter and its Author column into the Library window keeps the text field active. In the foreground fixture, pasting `Reed` narrowed the author list and left the capture count unchanged. Return applied the filtered capture. Clearing the Author chip restored the original list. An independent paste from the focused capture wall still saved one note. The Status submenu still applied Pinned and showed its removable chip.

### Author keyboard scrolling in Preview 275

The Library Author picker uses a plain search field and a pill highlight, following the observed Build 144 presentation. Its list scrolls to the highlighted result as the arrow keys move it. A foreground run used two disposable libraries and 14 synthetic authors. Eleven Down presses placed the last tested row 441 points below the search field in Preview 274 and 209 points below in Preview 275, inside the scrolling list. Return applied the intended author and closed the picker in both versions. This verifies the Scrollable change. Exact Build 144 geometry and live reference arrow navigation remain open.

## Populated Source filter in Preview 189

Build 144 captured three synthetic links in an empty regular Space. Source showed `example.com` with a count of two for the bare and `www` hosts, and `example.org` with a count of one. Selecting `example.com` kept that Space active and returned two captures. Add filter hid Source while the criterion was active. A saved Smart Space reopened with the originating Space and Source chips and the same two results. The three fixture links moved to recoverable Trash, leaving the regular Space empty. The empty saved view `QA Scrollable Source Host` remains in the reference. No backup was exported, so its serialized rule remains unverified.

Scrollable builds the hostname list from the current Rust filters and uses the same predicate for results, counts, selection, and saved views. It keeps the legacy YouTube rule for earlier Smart Spaces and the YouTube command. Build 144's behavior for app-only metadata, internationalized hosts, and native backup import of Source rules remains open. The Not enriched option admitted both newly captured example.com links. That test did not include enriched controls.

The universal candidate displayed the same two host rows and counts. Pasting a nonmatching value showed No matches while the Library still held three captures. Pasting `example.com` and pressing Return selected the same two cards. Saving the rule, leaving for Starred and reopening the Smart Space retained both results and the Source chip.

## Source Smart Space import in Preview 190

A native Build 144 backup contained `sources: ["example.com"]` and a single `spaceIDs` entry in its saved Source rule. The candidate imported the rule, the regular Space, and three synthetic links copied from that backup. Preview identified all five records and left the destination unchanged. Import preserved the links' Trash state. Restoring the three captures in the disposable destination returned the two example.com links and excluded example.org. The packaged app displayed the imported Space and Source chips. A second import skipped the same three captures and two spaces. The filtered donor copy stayed byte-for-byte unchanged.

Build 144's Not enriched filter admitted the two fresh example.com links and excluded the restored synthetic Saffron note with saved AI suggestions. Removing the filter showed that note again. The note was returned to recoverable Trash. A Starred Smart Space export recorded `status: ["unenriched"]` and `isPinned: true`. The comparison leaves accepted and cleared enrichment states open.

## Not enriched filter in Preview 191

On a disposable vault upgraded to schema 34, the signed candidate opened the Library's Filter bar and showed **Not enriched** under **Add filter → Status**. The Status chip showed **Not enriched** and the Library showed one fresh note. A note with pending suggestions and a note with an accepted title suggestion stayed out of the results. The filter was saved as a Smart Space. After quitting and relaunching, opening that view restored the chip and the same one-note result.

The observed Build 144 baseline covers fresh links, a note with pending suggestions, and a saved rule in Starred. Scrollable also treats an accepted suggestion as enrichment after the last pending suggestion is removed. Discarding an unapplied review makes a capture eligible again. The accepted marker is stored in the vault and included in full backups. Local replica tests cover ordinary capture and Space exchange. They do not exercise replication of the accepted marker.

A regression imports the observed Build 144 status and pin rule. A source capture with a valid generation timestamp and no clear timestamp remains enriched. An unchanged reimport can add that fact to an earlier receipt without replacing the capture, while preview keeps the receipt read-only. The accepted and cleared states still need paired Build 144 checks. Reviews accepted before schema 34 have no local accepted marker to migrate.

## Onboarding community in Preview 192

The preserved Build 144 light reference and signed Preview 192 foreground window each measured 820 × 580 points. The two link rows fill a centered 400-point column. The row actions and bottom pill centers were within six horizontal points and two vertical points in the comparison. The Scrollable version uses its GitHub issue tracker and release notes, with native symbols and project-specific wording. The link rows leave the page visible. The primary community action opens the issue tracker and advances, and Skip or Return advances directly to folder selection.

A fresh disposable vault passed the no-credentials path from Welcome through Capture, Screen Capture, AI, Community, and local Library. The candidate tested Return and direct Skip, and verified both destinations separately on the web. The browser handoff and hosted-key setup were outside the live check. The 2× candidate image SHA-256 is `cfbdff14994a542442c9d740fd86af9304e286ce4ff09fa40b25a7c1bcccb7c3`. The preserved reference and candidate image stay in local QA evidence.

## Sidebar Tags and empty Space in Build 144

The light Starred reference showed seven synthetic tags. The Tags picker started eight points into the content area, aligned to the Tags row, and kept Starred selected. Its 280-point panel held a focused search field on a 40-point header and wrapped hashtag chips below it. An unmatched query showed **Create tag**. The paired comparison used the existing synthetic tag names. No tag was created in the reference library.

The empty regular Space showed **This space is empty** and instructions for dragging captures to the Space or picking it in a capture's Space menu. Opening a populated Smart Space then caused Build 144 to exit with SIGTRAP. This pass captured the empty state and left the populated comparison open.

The signed Preview 193 candidate showed the same first four tags across three rows. Its 28-point chips use six-point horizontal and eight-point vertical spacing. The panel surface and text weight still differ from Build 144. The search field took focus, an unmatched query showed a Create tag action, and Escape dismissed the panel. Typing `alder` and pressing Return left the picker open and returned the two matching captures. The third capture stayed out of the results. A second unmatched query created a tag through Return, and an independent CLI process listed it without any matching capture. The Rust regression verified reopen and retention after removing the last capture membership. Shared-folder replicas still exchange capture-assigned tags only.

## Empty regular Space in Preview 194

Build 144 and the signed Preview 194 candidate were captured in light appearance at 1,280 × 800 points. Both showed **This space is empty**, instructions for assigning captures, and a file-drop and paste hint. In the retained crops the candidate heading was approximately 15 points lower, and its tray symbol differs. The candidate used the existing Library drop and paste handlers. This native run switched to a populated regular Space with a single synthetic note and back to an empty Space. It checked the empty state and result continuity. A separate live drop and paste exercise and the populated Build 144 Smart Space comparison remain open.

### Empty regular Space geometry in Preview 196

Preview 196 uses an independently drawn native tray symbol and aligns the empty state vertically. In matching 1,280 × 800-point light windows, the heading was 0.5 points to the right and 2 points above Build 144. The packaged candidate exposed the title and Command-V hint through Accessibility. The surrounding Space sidebar and inspector retain their separate comparison status.

### Sidebar Tags appearance in Preview 199

The signed candidate used the same four leading synthetic tags and 1,280 × 800-point light window as the retained Build 144 capture. Two sampled panel points matched neutral RGB 254, and the sampled first chip matched neutral RGB 236. Preview 193 measured 236 for the panel and 219 for that chip. Tag labels now use regular weight with a 16-point hashtag. The panel shadow and divider still differ in the retained crops. Foreground Accessibility checks passed search focus, four tag labels, and Escape in light and dark. No paired Build 144 dark image was captured.

### Sidebar Tags dark appearance in Preview 201

Build 144 and Preview 201 showed the same four leading synthetic tags in 1,280 × 800-point dark windows. The sampled outline and first chip matched at neutral RGB 106 and 65. The panel sampled at 50 in Build 144 and 49 in Scrollable. The divider sampled at 60 and 57. The paired crops still differ around the glyphs and shadow. A foreground check in both appearances verified that Search tags took focus, the four labels appeared, and Escape dismissed the picker. The candidate's light panel sampled at 254 and its first chip at 235.

#### Sidebar Tags divider in Preview 268

The retained Build 144 dark panel sampled at neutral RGB 60 along the divider under Search tags. An offscreen render of the Scrollable Tags component using the sidebar's dark surface and divider also measured 60 at 2×. An inline-filter control with the same surface and the standard divider measured 59. The candidate rendered the same four synthetic tag labels. This comparison measures the divider and does not cover the foreground focus, outer border, or shadow in Preview 268. The private side-by-side image has SHA-256 `e1fd463af80fd0a25d115352992fa63f071d47c7187c6638d8f1b46728e3c3a7`.

#### Foreground sidebar Tags in Preview 272

The same four synthetic labels appeared in a 1,280 × 800-point dark Scrollable window at 2× scale. Compared with the retained Build 144 crop, Preview 271 was two points shorter at the lower edge. Its neutral panel fill and divider measured RGB 48 and 58. Compositing the panel before applying the shadow and adding two points below the content brought those samples to RGB 50 and 60, matching Build 144. The sampled tag chip remained RGB 65 in both apps. The lower outline sampled at 106 in Scrollable and 112 in Build 144. The caret and shadow still differ. The private side-by-side image has SHA-256 `1deb0035c7033d85e7d53bb758ebde5874b0e0337f93d0de1140e9e59b589eda`.

Native checks used two disposable captures. The search field took focus. Return applied the matching tag. Escape closed the picker before and after applying a tag, and the selected filter remained active. These checks passed in light and dark. A separate Preview 271 check used two Down events and Return to select the second tag. A direct synthesized Escape event gave a false failure. Session-level keyboard input reproduced dismissal on Preview 271 and the candidate, so the proposed keyboard code change was reverted. A live Build 144 arrow-key comparison remains open.

#### Dark Tags outline in Preview 274

Opening Tags in a 1,280 × 800-point dark Scrollable window exposed the search field and produced a 2× capture from a disposable library. The most common value across 300 central pixels of the lower outline moved from RGB 107 in Preview 272 to 111, matching the retained Build 144 crop under the same sampling rule. The panel and divider measured 50 and 60 in all three images. The upper outline still measured 107 in Scrollable and 111 in Build 144. The full outline, caret, and shadow still need comparison. The private paired crop has SHA-256 `d0940548bce9d354fcd7d18456812bb6f1ad635d341841a41c26290e23235c3f`.

### Display panel in Preview 202

Paired 1,280 × 800-point Starred windows showed the Display panel in light and dark with Masonry selected, Size at 100%, and Gap at 32 points. The dark panels measured approximately 278 points wide in both apps. The top was near y=302 in Build 144 and y=316 in Scrollable. Build 144 used filled controls with right-aligned in-track values for Size and Gap. Scrollable used standard sliders with separate values. The candidate switch group sits further left. The four layout tiles and their artwork remain visibly different. This comparison exercised opening the panel. The reference appearance returned to System afterward.

### Display controls in Preview 203

Size and Gap use filled tracks with their values at the trailing edge. Show names and Show file type have left-aligned labels and right-aligned switches. Foreground checks in light and dark adjusted Size from 100% to 101% and Gap from 32 to 34 points through Accessibility, then reversed each change. Clicking at the midpoint produced 140% and 24 points. Both switches changed and restored state, and choosing List hid Size. The candidate crops retain differences in layout tile artwork, switch widths, and keyboard focus indication.

### Display layout tiles in Preview 204

At the same window size and settings, the four preview windows now have the reference's tinted inner surfaces, subtle borders and shadows. The revised Grid and Masonry cards better match the measured offsets and spacing. The header action and selected label use the smaller type measured in Build 144. In both appearances, the native check activated Grid, Justified, List and Masonry, read each selected state through Accessibility, then applied Grid everywhere from Starred and confirmed it in Library. Fine differences remain in tile contents, text weight and control geometry.

The Build 144 Accessibility controls expose Size from 60% through 220% and Gap from 8 through 48 points for Grid, Masonry and Justified. At 32 points, the reference track fills 60%. Preview 204 still uses a 4–44-point range. Neither app exposes those sliders in List.

### Display Gap range in Preview 205

The shared range for the Display panel, Appearance settings, and library wall is now 8–48 points. Older saved values of 4 or 6 display and lay out at 8. Values already inside the range keep their spacing. The wall fixture verifies the limit handling and the existing Grid and Justified geometry. Build 144 advanced Gap from 32 to 36 with one Accessibility increment, then returned to 32. Preview 205 still uses two-point increments.

### Display pointer and Accessibility input in Preview 206

At 53.2% of the slider width, Build 144 and Scrollable both set Size to 145.12% and Gap to 29 points. Native Accessibility moved Size from 100% to 116% in both apps and Gap from 32 to 36 points. It also moved Gap from 29 to 33, clamped 47 to 48, and stopped at 8 on decrement. Scrollable keeps its existing hardware arrow-key steps. Directly focusing Build 144's slider and sending left and right keys produced no change, so hardware-key parity remains unverified. This comparison does not cover the separate Appearance settings sliders.
