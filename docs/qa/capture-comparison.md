# Capture comparison: menu bar, screenshot and voice

Reference target: Resurf 2.16.0 build 144. The publisher guides below describe current behavior and are not version-pinned. They supply comparison targets, not proof that build 144 or Scrollable passes them. This review uses retained QA and public guides.

## Fixed acceptance sample

The four menu-bar and voice checks in [the acceptance sample](acceptance.md) remain open: each requires the observable action in both apps. The existing candidate feature list in [the coverage ledger](../coverage.md) is implementation evidence, not an interactive result. [Native QA](native.md) explicitly leaves reference microphone recording unverified. No retained evidence found for a paired global-shortcut, selected-screen-region, microphone-approved recording, or microphone-denial recovery test. Do not award credit solely for guide text, source inspection, a keyboard mapping fixture, or a permission prompt.

The separate Capture-area check “Save multiple files as one post” also remains open. [The retained build 144 media review](posts.md) measured two local PNGs producing two separate captures and confirmed their review order; the candidate fixture measured a grouped local post. These are different actions and do not establish matching grouped-post behavior.

## Next comparisons

| Scenario | Published expected observation | Minimum useful paired check |
| --- | --- | --- |
| Global capture | From another app, Command-Shift-C opens the capture widget; Command-Shift-F opens Quick Search. Closing the main window leaves capture and search available while the app runs. [Capture widget](https://resurf.so/guides/capture-on-mac), [shortcuts](https://resurf.so/guides/keyboard-shortcuts), [menu bar](https://resurf.so/guides/menu-bar) | In each app, close the main window, focus another app, invoke capture, and record what opens. Test search separately. Record configured shortcut and collisions. |
| Menu actions | The menu offers New capture, Screenshot, Note, Link, Media, Voice, Color, Open app and Search; Open app restores the window. The guide also lists Settings, support, roadmap and Quit. | Record actual entries and exercise Open app after closing the window. Menu presence alone does not prove a capture was saved. |
| Screenshot selection and save | Command-Shift-2, the menu, or S in the widget begins region selection; Escape cancels. The result waits in Media for review and explicit save. If a browser was frontmost, the page is retained as a changeable or removable source. [Screenshots](https://resurf.so/guides/screenshots) | On a synthetic screen region, check cancel produces no capture; then select and explicitly save a region and verify its contents after reopening. Test source separately with a synthetic browser page. |
| Screenshot permission | When Screen Recording is unavailable, the guide describes an explanatory card and an Open Settings action; it says the screenshot continues after permission is granted. | Record denial and recovery state in each app only in a controlled environment; do not infer permission recovery from a successful authorized capture. |
| Voice save and discard | Choosing Voice starts recording; pause/resume is available; Command-Return or the checkmark saves, X discards, and closing the widget while recording discards. [Voice notes](https://resurf.so/guides/voice-notes) | With an approved microphone and synthetic spoken phrase, save, reopen, and play the recording. Separately test pause/resume and discard without retaining unintended audio. |
| Microphone denial | The fixed sample requires recovery after denial, but the voice guide does not specify the exact denial UI. | In an isolated controlled permission state, record the actual denial message, available recovery action, and a subsequent successful recording after permission is restored. Do not change a user's existing permission state for this test. |
| Transcription | The guide says transcription follows saving; on-device is default, with cloud optional and explicitly configured. | Test independently of the recording check, with a known local model and synthetic audio. Note model availability and actual transcript; no provider or download is implied by an audio-save pass. |

The guide describes a six-mode picker with letter navigation, Escape/back behavior, an explicit save and a receipt; it also describes color picking and duplicate-color handling. These are additional comparisons, not substitutes for the four fixed checks. Current guide details and exact build 144 labels, keyboard focus, permission dialogs, recording lifecycle, and shortcut conflicts remain unmeasured here.

## Build 144 UI spot check

A CUA click on the Library’s **Create capture** button (labeled ⌘N) opened an anchored popover. Its accessibility tree exposed five buttons in order: Note (N), Quote (Q), Link (L), Media (M), and Record (R). Escape dismissed the popover. The Library still showed 0 items.

A CUA Command-Shift-C sent to a focused blank TextEdit document did not produce a picker in the Resurf accessibility tree. System-wide delivery was unverified. This leaves the paired global-shortcut check open.

## Preview 9 UI spot check

The packaged 0.1.0 build 9 ran from a disposable copy with an empty synthetic vault and a separate preferences home. Command-Shift-C sent by CUA to blank TextEdit did not expose a picker in the Scrollable accessibility tree. System-wide delivery was unverified.

Clicking **Create Capture** opened a popover with the same five buttons, in the same order and with the same letter shortcuts as Build 144 (Note N, Quote Q, Link L, Media M, Record R). The picker was still in the accessibility tree immediately after CUA sent Escape. The Library showed 0 captures, and the app was closed without saving.

## Signed Preview 10 and build 144 session-key check

With blank TextEdit confirmed as the frontmost app, a session-level Core Graphics Command-Shift-C key-down/up opened capture in both builds. Each app ran alone for its check. Build 144 opened a separate system dialog with Note, Quote, Link, Media, Voice, Screenshot, Search, and Open App. Closing it returned to the unchanged Library (0 items, 14 in Trash). Scrollable 0.1.0 build 10 opened its Library window with the capture popover (Note, Quote, Link, Media, Record). Escape dismissed it and left 0 captures. The candidate Library close was attempted before the shortcut, but its closed state was unconfirmed.

Separately, clicking **Create Capture** in the signed universal build 10 opened the five-action Library popover. Escape removed it from the accessibility tree on the first check and it stayed absent on a later, settled check. This matches the build 144 Library popover dismissal. Neither test saved a capture or started a recording.

## Global capture panel measurements

At the observed display scale the build 144 dialog occupied about 380 × 213 points, excluding its shadow. The header occupied the first 40 points, with the close control centered near (358, 20). Note, Quote and Link occupied the first row of a three-column grid. Media, Voice and Screenshot occupied the second row. The tile centers were approximately x = 63, 190 and 317 and y = 74 and 142. The footer began near y = 177, with Search and Open App centered near x = 98 and 288. Note was selected initially. The observed key labels included N for Note, F for Search, O for Open App and Esc to close. The remaining key labels were not verified.

## Signed universal Preview 11

With the task-owned blank TextEdit document frontmost, a session-level Command-Shift-C opened **Quick Capture**. macOS reported a separate 380 × 213 pt window on layer 3 alongside the existing 1280 × 800 pt Library window on layer 0. The two rows contained Note, Quote, Link and Media, Voice, Screenshot, respectively. Search and Open App occupied the footer. Accessibility exposed eight actions plus Close, with keys N, Q, L, M, V, S, F, and O. Escape removed the panel from both accessibility and the settled on-screen window list.

A second session shortcut opened the panel again. The accessibility button click returned an error, so N opened the separate **New Note** window. Clicking **Cancel** closed it and left the Library at 0 captures. Library Command-N still opened the five-action popover with Note, Quote, Link, Media, and Record.

The Note control exposed AXButton and AXPress. A native AXPress returned AX error -25200, although the New Note draft opened. A session-level mouse click on the tile also opened a draft. Both were cancelled and the synthetic database contained zero captures. Accessibility clients can observe an error after a successful action.

## Signed Preview 12 Note accessibility action

The global panel's Note control reported role **AXButton**. Listing actions returned 0 with **AXPress**. Performing that native action returned 0 and opened a separate **New Note** window. Clicking **Cancel** closed it. The disposable vault contained zero capture rows at shutdown.

## Picker keyboard implementation check

The global panel routes unmodified N, Q, L, M, V, S, F and O key-down events to the corresponding actions and C to the existing color sampler without adding a tile. In a draft, Escape or Command-[ returns to the picker while retaining that draft window; dismissing the picker or beginning a new capture session discards the unsaved draft. The draft retains the vault selected when it opened, and saving refuses a changed vault.

A non-foreground AppKit fixture passed synthetic `NSPanel.sendEvent` key-down events for the letter keys and both draft-back shortcuts, and checked that closing invokes a separate dismissal callback. Existing direct button and `performKeyEquivalent` checks also passed. These are in-process synthetic events, not physical keyboard delivery, and do not establish the Preview 13 foreground behavior. Editing a draft, returning, reopening it, then dismissing or saving it still needs a paired foreground check with an isolated vault. No GUI lease was used for this fixture.

## Quick Search in Preview 217

Build 144 opened a 1120 × 840-point overlay without reopening the Library in Background mode. It showed a centered 760 × 540-point search surface. An empty query showed recent captures in three columns. A synthetic unmatched query showed **No matches**, and Escape dismissed the overlay. The reference's original visibility setting was restored after testing.

Scrollable uses the same overlay dimensions and a separate native panel. The global shortcut, capture picker and menu bar Search action share that route. The search field uses the Rust vault's literal search and keeps the Library query independent. The native test closed all windows, invoked the shortcut from Finder with neither app icon present, saw both synthetic captures, filtered to one with a typed query and opened it with Return. It reopened the overlay, verified the unmatched state and dismissed it with Escape. Paired visual evidence still shows differences in material, icons and card rendering. Exact ranking, Space-name matching, Copy payloads and click behavior need more paired verification.

## Quick Search collections in Preview 218

In Build 144, querying an ordinary Space name returned a Space button above the capture grid. A query that also matched capture metadata returned both the Space button and matching cards. A matching empty Space or Smart Space still appeared above No matches. Opening an ordinary Space or Smart Space kept Quick Search open, added the collection title and a close control, and reset the search field. The active Library destination remained unchanged. The example with an ordinary Space name and one capture term returned the card without a collection button.

Scrollable finds and opens both collection types in Quick Search. The Rust test covers current membership, rename, two- and three-character terms, combined capture and Space terms, and a query within a collection. The native fixture found one synthetic member capture through the Space name, opened the ordinary Space, returned to the matches, and opened a Smart Space with saved text and membership filters. Both collection views excluded the unrelated capture. The 73 focused Rust tests passed, including the existing CLI and MCP cases. Exact ranking, the collection header and tile styling, meaning and Like This collections, and clipboard formats still need paired checks.

## Quick Search keyboard and chips in Preview 219

Build 144 used Tab to turn the active collection suggestion into a chip and clear the search field. The field kept focus. Tab without a suggestion moved focus to Close. Return opened a matching capture, including when the query also suggested a Space. With zero capture matches, Return committed the typed term as a text chip. With one Space selected, another Space suggestion could still become a second chip. Removing a chip kept the current search text. Escape dismissed the overlay. In the three-column grid, Down entered the first result, a second Down moved to the next row, Left moved from the fourth result to the third, and Up from the first row cleared selection.

Scrollable's candidate repeated Tab, two Space chips, literal text chips, chip removal with live text, Return and Escape on a synthetic library. With two Spaces selected, only the capture in both Spaces appeared. A targeted Rust regression test verifies intersecting filters and rejects nested requests. All 73 existing and new assertions in the selected Rust suites passed. The completion cue is a separate Tab control. Build 144 displays its suggestion inline in the field. The paired tests did not exercise a live input method, clipboard formats or every saved Smart Space filter.

## Quick Search header in Preview 220

In Build 144, filter chips precede the search field in a single row. The completion cue shows a dash, the suggested collection name, and a Tab badge beside the typed text. If collection buttons appear, the divider sits below them. Scrollable now uses the same arrangement. Both apps retained field focus after completing a Space. In the candidate, removing a chip preserved the current query. Tab with no completion moved focus to Close, including when a long query left too little room for a visible cue. Adding a chip beyond the viewport scrolled it into view and kept its remove button visible. The empty state keeps the header at the top.

The native fixture tested two intersecting Spaces, a text chip, removing chips, Return, Escape and overflow with a long Space title. A foreground screen capture confirmed the inline cue and the newest chip after scrolling. Panel material, card rendering, and the precise treatment of collection icons still differ. Live input method behavior, clipboard formats, and Quick Search meaning and Like This results remain open.

### Quick Search clipboard probe

Preview 220's native Copy action on a synthetic PNG wrote `public.file-url`. The URL pointed into the disposable vault and the file's SHA-256 matched the imported PNG. The managed filename differed from the display title. Copy on a synthetic note wrote `public.utf8-plain-text` with the exact note body. Each test started with an empty clipboard and cleared the synthetic payload after checking it.

The Build 144 probe found the synthetic PNG in Quick Search. Hover and Down changed the tile's visual state, but the probe exposed no Copy control or tile context menu. Command-C did not change the clipboard. The reference's Copy route and payload formats remain unverified. The probe does not establish that the reference lacks a Copy action.

A follow-up moved the pointer across four positions on the same card and queried the overlay's available accessibility actions. No Open or Copy buttons appeared in those states. With the result selected by Down and the search field still focused, Space and plain C appended to the query. Neither action produced a clipboard payload or opened a separate preview. This establishes the field-focused route for this fixture. Other focus states and pointer actions remain open. The publisher's card shortcut notes concern the Library. [Keyboard shortcuts](https://resurf.so/guides/keyboard-shortcuts)

### Saved meaning and Like This in Quick Search

Build 144 found the previously saved synthetic Like This Smart Space by name. Tab applied it as a chip and cleared the field. Its missing anchor produced an empty result. Preview 220 reproduced the missing-anchor case with its own isolated library. A second saved Like This Smart Space returned an exact image twin, excluding the anchor and the fixture's notes. A saved `bike` meaning filter returned the bicycle repair note and excluded the astronomy control. The text in the repair note used `bicycle`. Build 144's populated Quick Search ranking and saved meaning results remain open.

## Quick Search panel appearance in Preview 221

Paired-window captures used the same unmatched query, Mac, and 2× display. Both windows measured 1120 × 840 points and both search panels measured 760 × 540 points. At two unoccupied locations in the search surface, Build 144 measured RGB 150/150/150 in light and 30/30/30 in dark. Preview 221 sampled 150/151/151 and 151/151/151 in light, and 30/30/30 at both locations in dark. The panel keeps a native material and takes its border and controls from the active appearance. The lower control uses the Scrollable app mark. System appearance was restored after the reference captures. These samples cover the reference's unmatched state on this display. They leave exact card visuals, live input methods, and material behavior over other backgrounds open.

## Quick Search cards in Preview 222

Build 144 showed three columns, with square image art and compact inset text cards. Down marked the known PNG result selected and kept the search field focused. The selected card darkened and retained its artwork and title. A single pointer click on that synthetic result dismissed Quick Search.

Scrollable now keeps the artwork and title visible during selection and hover. Separate light and dark native runs checked the selected trait and opened the synthetic image. A targeted pointer event dismissed Quick Search and opened the matching Library capture. The light-mode fixture showed an imported custom link cover, video poster, and PDF thumbnail. All artwork came from the local vault. A link without a saved cover used its host. Scrollable preserves Copy in the card menu. Copy payloads were previously verified in Preview 220. This pass did not replace the occupied system clipboard. The reference Copy route, broader result ordering, and matching reference link and media-card fixtures remain open.

### Paired link, PDF and video cards in Preview 328

The same synthetic link, PDF and video appeared as single results in Build 144 and in the downloaded Scrollable preview on the same 2× display. Scrollable used a disposable import of the retained fixture. Build 144 showed a chain glyph without a cover for the link, a trailing arrow at the title, and rounded corners on PDF and video previews. Preview 327 showed a host badge in the link card and square fitted PDF corners. Its video poster measured 106 × 60 points. Preview 328 matched the PDF corner treatment and link cues. The video poster measured 188 × 106 points, within half a point of the Build 144 width. Its top edge was one point lower.

Down selected the first result and kept its artwork visible. Return on the selected video closed the downloaded overlay in light and dark appearance. One light selected-card sample measured RGB 214/214/213 in Build 144 and 221/221/221 in Preview 328. The paired dark reference cards and link covers with saved images still need comparison. Picking the link in Build 144 closed the overlay and the reference app then exited on the previously observed duplicate capture ID. The three synthetic reference captures were returned to Trash and checked by ID.

The private 300 KiB light comparison contains the Build 144, Preview 327 and Preview 328 captures in that order. SHA-256 `c64369329c68b4b31234a296c86acd143e3c49e093b9ca43d7d179a26d15590d`.

## Saved result ordering in Preview 223

Quick Search now applies a saved similarity or meaning order before limiting the result list. Additional filters intersect with that order. If several active chips specify an order, the earliest such chip controls it. An explicit saved sort, including a seeded shuffle, takes precedence over its ranked IDs. Word queries without an ordered chip retain their existing ranking.

In the native fixture, the saved Like This Smart Space returned an exact image twin first and a newer contrast image second. The source image stayed excluded. Typing the contrast image's title left that result alone. Rust fixtures covered both ranked filter types and the 24-result limit, alongside empty ranks, additional query filtering, multiple saved orders, and explicit sort. The fixture verifies Scrollable's ranking preservation. A populated paired Build 144 comparison remains open.

## Wrapped collection suggestions in Preview 224

Build 144 displayed four matching collections in the first row and a fifth in the second for the broad `QA` query. The accessibility positions differed by 40 points between rows. Scrollable now wraps suggestions with the same row step. Its result grid starts below the last suggestion row, so all buttons have room to operate.

The isolated native fixture reused the five synthetic reference names and added three long names to force a third row. The last button appeared above the grid and could be selected. Selection created a chip and kept the expected capture visible. Build 144 also returned four synthetic image results for `QA Date` in the order Contrast, Near A, Near B, Anchor. This records one observed order. Identical populated input and broader ranking comparisons remain open.

## Native Quick Search image ranking in Preview 225

On one Mac, the installed Build 144 and Preview 225 opened their native search overlays. The comparison copied the four existing synthetic image captures into a disposable Scrollable vault. The import accepted all four with zero invalid records. It used the complete image records for two IDs with duplicate metadata in the reference vault. Build 144 read its existing fixture. Neither the fixture contents nor its sync settings were edited.

| Query | Build 144 | Preview 225 |
| --- | --- | --- |
| `QA Date` | Contrast, Near A, Near B, Anchor | Near B, Near A, Contrast, Anchor |
| `QA Date Near` | Near A, Near B | Near B, Near A |
| `QA Date Contrast` | Contrast | Contrast |
| `QA Unmatched fixture` | No matches | No matches |

Repeating `QA Date` after other queries reproduced each app's order. The four-image subset also retained each app's order for `date` and `date qa`. Build 144 quit when opening the populated Library and reported a duplicate capture ID. Its standalone search still returned the four images. The repeated result establishes the mismatch for these images. The duplicate records and prior date edits leave field priority and tie-breaking unresolved.

The accessibility positions followed the visible card order from left to right and top to bottom in both apps. In Build 144, Down selected Contrast, Right selected Near A, and Down moved to Anchor on the next row. The filled query moved Contrast ahead of Near B compared with the reference overlay's empty-query results. Preview 225 retained the same order for those four captures in the empty and filled states.

### Keyboard focus when opening by URL

With the Library already open, Preview 225 could leave the Library focused after opening `scrollable://search`. The overlay showed results, but the first arrow keys and Escape did not act on the overlay. Clicking the search field allowed Down to select the first card.

The local native build now restores focus to Quick Search after the window-opening action. A disposable four-image library verified both an empty URL and a prefilled URL. Both focused the search field without a click. Reopening the visible overlay kept the query. Typing, moving with Down, Right and Down, and dismissing with Escape all passed. Return opened the selected capture and closed the overlay. The ranking comparison above remains open.

### Modification-time ordering for text queries

On the existing synthetic library, 16 distinct populated Build 144 queries returned at least two of the seven measured captures. In each result subset, the returned order agreed with descending capture modification time. The empty-query subset agreed with descending creation time. The test used the complete records when an image had duplicate metadata. Those records explain the earlier four-image order. The comparison did not establish the relative priority of a title match and a body match.

Scrollable now uses modification time within the existing literal relevance groups in Quick Search. This ordering applies before the 24-result limit. Empty searches still use creation time. Explicit collection sorts and saved meaning and similarity ordering retain their precedence.

The native app with the rebuilt Rust helper matched the Build 144 four-image order in all 16 overlay observations. The run covered recents, short substrings, a partial file extension, reversed term order, narrow queries, and repeated queries. All 62 focused Rust tests passed, including a regression that brings an older modified capture onto the first page. The seven-capture field-priority matrix and the reference's exact tie-break rule remain open.

## Quick Search filters

The installed Resurf 2.16.0 Build 144 suggested Image, Note, Pinned, dates, source sites, tags, and sort filters in the standalone Quick Search panel. Preview 227 showed **No matches** for the Image query on a synthetic vault that contained images. Build 144 offered **Red** followed by **Reddit** for red, and normalized the short hex query #f00 to #FF0000. The red word, the explicit color:red query, and the applied Red and #FF0000 chips returned the same three synthetic red images and excluded the contrast image. Clicking a suggestion cleared the query. Tab applied Image. Image and Note stayed visible together, and applying Blue after Red produced an empty result on the fixture. Recent replaced the active Random chip.

Scrollable uses the existing Rust capture filters and native chip controls. Built-in suggestions favor exact and prefix matches. Named and hex color searches use the existing color index. A plain color word can also find text. An explicit color query uses the color filter. A date chip uses the same local calendar rules as Library. Random assigns a seed when the chip is selected, so further typing keeps the current shuffled order. The reference also displayed Screenshot, Reading, and Recipe suggestions. Their populated matching rules remain open. Source host variants, complete suggestion ranking, and exact filter artwork still need paired coverage.

The universal Preview 228 candidate passed the foreground check on a disposable library with three synthetic images and a pinned tagged note. Tab applied Image. Red narrowed the image result set, and color:blue selected the blue image after clearing chips. Click applied #FF0000, Pinned, a tag, Today and Random. Recent removed Random. The test checked chip removal and the returned capture titles by accessibility. It did not change permissions or use microphone or cloud services.

### Screenshot and Reading facets

Build 144's capabilities list labels Screenshot, Reading and Recipe as facets. Its CLI rejects all three as capture type arguments. Applying Screenshot in Quick Search returned the same ordered image results as Image for four imported PNGs, a saved region screenshot, and a separate URL-backed JPG. That comparison supports implementing Screenshot as an image filter without inventing a new capture origin.

Reading returned a link with saved reader sidecars and excluded a plain bookmark and a PDF. Two new loopback links with identical article text both appeared under Reading, including a page with structured Recipe metadata. Article returned neither. Recipe returned neither and also excluded an unrelated note tagged recipe. Those controls leave Recipe's positive match rule open. Place and Person appeared as suggestions, but no populated fixture for either was exercised. The previously trashed controls were returned to Trash, as were the three new synthetic captures.

Preview 228 lacked both confirmed suggestions. The Rust store now applies Screenshot via the existing image kind and Reading via a saved reader row whose source matches the capture URL. The targeted regression verifies both image controls, excludes PDF and bare bookmarks, and confirms that changing a link's URL clears its eligibility.

The universal Preview 229 candidate passed native click and Tab application, capture inclusion and exclusion, and chip removal. The suggestion row starts at the same position in the two window-scoped renders. The candidate symbols, label weight, and Tab cue placement retain visible differences.

### Quick Search header in Preview 230

Paired 1120 × 840-point overlays matched the Screenshot and Reading suggestion button bounds exactly. Screenshot measured 102.5 × 36 points and Reading 84 × 36. Preview 229's targets were 28 points high. The Close button's target grew from 18 × 18 to 32 × 32 points. It now aligns horizontally with Build 144 and sits two points higher with suggestions shown. After applying Screenshot, the chip title and search field's left edge matched. The field itself remains wider.

Window-scoped renders show a compact Tab badge and the revised glyphs, text weight and swatches. The Red suggestion remains two points wider and the Reddit mark differs. The native checks passed Tab, pointer application, removing a chip while retaining typed text, and focus throughout. A separate long-name fixture passed completion, chip clipping, live typing and replacement of the active sort. Live input-method composition remains open.

An independent functional probe found additional differences. Build 144 kept both Note and Image results when both suggestions were selected. Reading plus Image excluded both controls. Reading plus Screenshot returned the union in either tested selection order. Scrollable currently intersects those chips. These probes do not establish the complete grouping or visual-order rule. The temporary control was returned to recoverable Trash.

### Quick Search groups in Preview 231

In Build 144, Image plus Note returned both types in either order. Screenshot plus Reading returned images and the saved reader link in either order. Adding Image to those two facets retained the images. Adding Note instead excluded both groups. Reading plus Link retained the reader link, while Reading plus Image returned neither. YouTube, Reddit, GitHub, Figma, and Twitter retained the reader link when combined with Reading. An Image or Note type combined with the YouTube facet had no results. The text, date, and Pinned controls narrowed independently. Typing Image again with that chip active kept the query as typed and offered no duplicate Image suggestion. The restored synthetic reader returned to Trash after each comparison.

Preview 230 reproduced the erroneous empty results for Image plus Note and Reading plus Screenshot. The candidate now combines alternatives inside each explicit type or facet group and intersects the groups with other filters. The Rust test verifies the query before pagination, plus the existing rank, literal and collection tests. The probes used only synthetic controls. Complete source classification and exact chip display order remain open.

The universal candidate matched all 17 foreground projections, including both orders of the types and facets, a literal narrowing term, Pinned, source suggestions, and hiding a repeated Image suggestion. The comparisons check which synthetic content classes appear. They do not compare all returned IDs or ranking across different fixture sizes.

### Applied chip order in Preview 232

Build 144 presented collections, tags, types, facets, typed terms, palette colors, date, status, and sort in that order in the measured combinations. Within the tested collections, types, and facets, it displayed labels alphabetically across reversed selection orders. It preserved the insertion order of typed terms and palette colors. Selecting a new date replaced the previous range. A wide chip row placed the search field on the next 40-point row. When enough space remained after a wrapped chip, the field followed it on that same row.

Preview 231 displayed chips in selection order, kept two dates, and scrolled the chips horizontally. The candidate matched 20/20 paired chip sequences and every measured search-field row. The native checks also verified Tab, mixed-type results, a long chip label, removal with typed text preserved, focus and Escape. Scrollable preserves request order for the Rust ranking rules. The Rust store tests passed. Exact text-field bounds, chip colors, and live input method handling remain open.

### Quick Search result actions in Preview 233

Build 144 showed **Open** above **Copy** while the pointer hovered over the synthetic PNG or note. Each target measured 100 × 28 points, with a six-point gap. Moving the pointer away hid the buttons. Down selected a result while the search field retained focus and the buttons stayed hidden.

Pointer clicks on Copy left Quick Search open and briefly changed the button to **Copied**. The clipboard contained `public.file-url` for both captures. The image URL resolved to the original PNG with matching SHA-256. The note URL resolved to `note.md`, with exactly the 16 Markdown bytes returned by the public CLI. In the same reference vault, invoking Copy through Accessibility exited on a duplicate capture ID before copying. These observations cover pointer interaction on two capture types. The checks started and ended with an empty system clipboard.

The Scrollable arm64 candidate matched both pointer payloads byte for byte and matched the measured control sizes and gap. The controls share a horizontal center with Build 144 and sat about one point lower for the PNG. The window capture showed a different Open button blue. The note export stayed readable after the panel closed. Keyboard focus, Down, clicking Open and reopening then dismissing with Escape passed. Other capture types and the reference Accessibility action remain open.

### Quick Search quote copy in Preview 234

Build 144's inline Copy on an existing synthetic attributed quote placed `public.file-url` on the pasteboard. The URL opened `note.md` with exactly the 46 Markdown bytes returned by the public CLI. Preview 233 placed the same body on the pasteboard as `public.utf8-plain-text`. Preview 234 uses the note's file copy path for quotes. The pointer checks used an initially empty clipboard and cleared each synthetic payload after inspection.

### Quick Search inline text cue in Preview 235

Build 144 showed an inline **Enter to add** cue next to an unmatched two-character query and a query with a matching image. The cue truncated on longer terms, including after a collection chip, and was absent for empty, one-character and overflowing queries. A collection suggestion used the shortened suggestion label and Tab badge in that same space. The reference search field's measured width was 260 points. Preview 234 lacked the text cue and used the full field width for the suggestion label.

On the reference, Return committed the unmatched literal with and without an existing chip. Tab applied a collection suggestion and retained field focus. With a matching capture, Return closed Quick Search. The existing reference QA vault hit its duplicate capture ID while opening the Library, so this pass could not confirm display of the opened result. Scrollable retains its existing Return actions and uses the measured width for the cue. The underlying text field remains wider.

### Quick Search field in Preview 241

In the 1120 × 840-point overlays, Build 144 measured a 260 × 36-point editable field. Its window-relative origin was (228, 126) with no chips and (318.5, 126) after applying Screenshot. Preview 240 exposed an accessibility field 658 × 21 points with no chips and 571.5 × 21 with Screenshot. Preview 241 matches both measured bounds. The AppKit field keeps a single centered line while focused or resting so the query and completion cue share a baseline. The cue can extend four points beyond the field.

The wrapping threshold keeps 260 points available for the search field. Close keeps its trailing alignment, and a long query scrolls within the field. This comparison covers field geometry and the exercised keyboard states. Full result-card styling and live input method composition remain open.

### Quick Search card styling in Preview 242

Compared the same PNG title at 2× display scale using the retained Build 144 images and a disposable Scrollable library. The candidate moved the artwork up two points, returned the title to regular weight, and reduced the card corner radius. The title bounds in the sample matched Build 144's 245-pixel width and 285-pixel offset below the card top. The artwork's first colored row moved from 51 to 47 pixels below the card top. Build 144 measured 48. Scrollable's square artwork view remains 106 points. The two fixtures used different checkerboard pixels, so the position of individual colored edges is approximate.

At the sampled light-appearance point, idle RGB changed from 145 to 143, against Build 144's 142. Selected RGB changed from 134 to 131, against Build 144's 130. Note and quote previews gained one point of line spacing. The Scrollable foreground fixture exercised three columns, Down and horizontal navigation with the search field focused, Return into a selected PNG, and Escape. Synthetic cursor events did not activate the hover controls on this run. Dark result colors, media variants and full pointer states need paired evidence.

### Quick Search backdrop in Preview 245

The retained Build 144 window captures have zero alpha at the outer corners and a local shadow next to the panel. Preview 244 still fills the surrounding window with 40% black. Preview 245 uses a clear click target outside the panel and gives the panel its own shadow. With a disposable note, the foreground candidate showed a clear surround, retained search-field focus during Down selection, and dismissed on a coordinate click outside the panel. The foreground light captures still differ in the panel's material. In the reference overlay, Open and Copy stayed on the first card when Right moved keyboard selection to the second. Pointer position was uncontrolled during this observation. Full pointer entry and exit and dark appearance remain open.

### Quick Search light material in Preview 246

The paired foreground comparison used the same unmatched query, display scale, and window capture path. At three empty 8 × 8 pixel sample blocks, Build 144 and Preview 246 measured 254/255 JPEG luminance. Preview 245 measured 185/255 at all three points. The light panel uses a near-white tint over macOS material. The foreground candidate retained search-field focus, displayed the no-matches state, and closed on an outside click. At two exterior sample blocks, Preview 246 measured 237 and 255, compared with 227 and 251 in Build 144. The shadow falloff, dark foreground, varied backgrounds, and full hover states need separate comparisons.

### Quick Search copied Markdown in Preview 247

The native Accessibility Copy action published a Markdown file for a synthetic local note and an attributed quote. Preview 246 reused a single `note.md` URL, so the quote replaced the bytes at the earlier note URL. Preview 247 stores each distinct body in a temporary folder keyed by its SHA-256 digest. Both copied URLs had the `note.md` filename and contained the expected bytes after the second copy and panel dismissal. A repeated body reuses its path. The existing Build 144 pointer evidence establishes the file URL format. The reference behavior for sequential copies and the candidate's missing-file feedback remain unverified in this pass.

### Quick Search Escape in Preview 251

Both apps showed the same empty-result text for a synthetic unmatched query. At the same display scale in light appearance, the panel occupied the same bounds. The reference had a stronger shadow, a visible circular badge behind its logo, and a slightly higher empty-state heading. Dark appearance was observed in Scrollable only during this pass.

Build 144 cleared typed text on the first Escape and kept the field focused. A second Escape closed the panel. With a committed literal chip and an empty field, the first Escape closed it. Preview 250 closed on the first press even with text present. Preview 251 clears the field first, keeps applied chips, and closes when the field is empty. The Close button and outside click continue to close the panel directly. Input-method composition has separate handling and was untested in this pass.

### Light Quick Search panel in Preview 252

Build 144 and the candidate showed the same synthetic unmatched query at 2× scale. The revised candidate brings the heading and helper text closer to the reference's positions, adds the visible gray 34-point circle behind the Scrollable mark, and strengthens the panel edge and shadow. The button opened the disposable Library after closing Quick Search. Search-field focus remained on the query throughout the screen comparison. The reference still has a darker shadow just under the panel and small differences in the search icon and heading weight. The pass covered one light window background. Dark appearance and input-method composition remain open.

### Quick Search state on reopen in Preview 253

Build 144 restored a committed literal filter and a second uncommitted query after closing Quick Search with its Close button and reopening from the macOS URL handler. Preview 252 created a fresh search after closing. Preview 253 restores the draft and applied filters for the active Library during the same app session.

The native candidate reproduced the filter, draft, and focused search field after reopening. Opening a URL with an explicit query started a fresh search. Escape cleared that query and closed on a second press. A second disposable Library opened through the workspace chooser had an empty Quick Search field after the switch. Restoration across a full app quit and reference behavior for an explicit launcher query remain unverified.

### Light Quick Search shadow in Preview 293

The retained Build 144 empty-result and filled-grid captures have the same exterior alpha profile. The comparison used 2240 × 1680 window PNGs captured without a compositor border and sampled the exterior every four pixels. Scrollable's two light shadow layers reduced exterior alpha root-mean-square error from 2.427 to 1.147 on the 0–255 scale. Four centerline edge profiles improved from 2.622 to 1.188. At the bottom center, the five sample values were 54, 39, 25, 17 and 8 in the candidate, compared with 54, 40, 26, 17 and 6 in Build 144. The outer corners remained transparent.

A foreground run opened the panel with a synthetic unmatched query and confirmed field focus. The first Escape cleared the query and kept the panel open. The second dismissed it. Dark centerline alpha matched Preview 292 at every sampled point. The light alpha comparison leaves small differences in the shadow tail. It does not cover new foreground states in Build 144 or the remaining search icon and text differences.

### Dark Quick Search in Preview 254

The retained 2× Build 144 window capture shows an opaque RGB 30/30/30 panel at two empty locations, a badge fill near 45/45/45, and a brighter edge at the top than at mid-side. The background outside the panel and local shadow is transparent. Preview 253 used dark material with a translucent black tint and rendered noticeably lighter over the bright comparison background. Preview 254 gives the dark panel a fixed charcoal surface, a subtler badge fill, and brighter top and bottom edges. The surround still uses the existing transparent click target.

The live candidate showed the same unmatched query as the retained reference and a visually closer dark panel. The first Escape cleared the query and kept focus. The second dismissed the panel. The foreground candidate screenshot and retained reference PNG use different compositing paths, so their exterior shadow alpha and exact control colors were outside this comparison. The reference magnifier and Close control still differ slightly.
