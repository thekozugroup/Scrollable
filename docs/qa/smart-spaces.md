# Smart Spaces

## Starred Type rule import in Preview 201

In Build 144, Starred with the Article and Quote types selected saved as a Smart Space. Its native backup encoded `contentTypes: ["article", "quote"]`, `isPinned: true`, `sort: "created"` and `randomSeed: 0`. Scrollable restores both Type choices and the Starred criterion. The imported rule includes either type and requires the capture to be starred.

The reference-exported rule previewed and imported as one valid view. A disposable Scrollable vault returned the starred article and quote, excluded an unstarred article and a starred note, and skipped the existing view on retry. The source rule kept its hash. The signed native candidate opened the imported sidebar view and showed two captures with the Type and Pinned chips. The Rust integration test also rejects a rule containing an unknown type. Other exported Type values remain unverified.

Build 144's saved redirected web capture has a cached reader and a raw type of `link` in its synthetic backup. After rebuilding an isolated copy, the Build 144 helper returned it under `--type link` and returned zero under `--type article`. The saved Smart Space rule and this reader fixture do not establish how Build 144 persists a capture that appears under Article in the native filter.

## Build 144 backup import in Preview 148

The synthetic reader backup contains **QA Smart Nebula Edited 1204** as a JSON-encoded saved query. It records one text criterion, an interval labeled Today with explicit start and end timestamps, random sort and seed zero. The import preserves that saved interval and the seed. Scrollable uses its own random ordering and current search settings. The imported view admitted a matching note at the start timestamp, excluded a matching note at the end timestamp and excluded an unrelated note inside the interval. The source hashes stayed identical. Repeat import preserved local rename and deletion, including after restoring a Scrollable backup. Unsupported active criteria are reported before import. Imported Smart Spaces follow the existing local storage behavior for Smart Space definitions.

The downloaded native app opened the saved view from its sidebar, showed the imported text filter and Random sort, and rendered the single in-range matching note. The two controls were absent and the view showed no pending Revert action on open.

## Like This import and Back in Preview 154

Build 144's native backup includes the saved image view even after its anchor goes to Trash. The rule stores `similarTo` as a capture ID, `sort` as `relevance`, and a neutral `randomSeed` of zero. Preview 153 rejected the rule. Preview 154 restores the original anchor as a Visual Like This filter. A malformed anchor is still reported in the import preview.

The downloaded app opened the imported view with no results and a generic anchor label while all three synthetic captures were in Trash. After restoring the three captures in the disposable Scrollable vault, the view showed the anchor name and ranked the near image before the checkerboard, matching the earlier Build 144 observation. The CLI returned the same pair. Preview, import, and unchanged retry read only the selected synthetic fixture.

Open a saved Smart Space from a Library with a Like This filter, then press Back. Preview 153 lost the prior filter. The downloaded Preview 154 restored the prior anchor, match order, and mode in separate native Visual and Composition checks. Reference Back behavior and equivalence of distance scores remain open.

## Tag rule import in Preview 166

Build 144 created a Smart Space from two selected synthetic tags. The native backup contained their names in `tags`, `sort: "created"`, and `randomSeed: 0`. Preview 165 rejected the view. Preview 166 imports both names and uses the ordinary newest-first order. It leaves malformed tag values and unsupported sorts in the preview's invalid count.

The same backup improved from five valid Spaces and one invalid rule to six valid Spaces. The saved view retained both names, an unchanged retry skipped all six Spaces, and the hash of the original Space registry stayed identical. The Rust regression also checks a backup rule with a malformed second tag and verifies that the imported filter admits an active note with both tags and excludes an active note with just one.

## Author rule import in Preview 167

Build 144 reopened a saved Smart Space with a synthetic author and a tag. Its backup stores one `authorIDs` entry and the selected tag. The exported author registry resolves the ID to the display name. Scrollable imports the name and tag into the existing conjunctive filters. Unknown author IDs and rules with multiple authors appear as invalid in preview.

Using the complete backup, Preview 166 previewed six valid Space definitions and one invalid. The new importer restores all seven and skips all seven on retry. The imported view initially returns zero, matching the opened Build 144 view. Adding three synthetic notes to the destination verifies that a matching author alone and a matching tag alone are both insufficient. The source author and Space registries retain their hashes.

### Like This history in Preview 157

A foreground fixture hosted the production Library view in a disposable vault with two images and one note. Library started with a Composition anchor and one matching image. Opening a saved note Smart Space showed one note. Clicking Inbox showed all three captures without either filter. Two Back actions restored the Smart Space, then the Library anchor, Composition mode, and result. Two Forward actions restored the Smart Space, then the unfiltered Inbox. This followed actual native sidebar and toolbar controls. The Build 144 Library still needs a stable reference session for the paired interaction.

## Native saved view comparison

In Resurf 2.16.0 build 144, typing a query displayed a Meaning chip. Combining it with Type: Note enabled **Save as smart space**. A naming popover appeared near the filter bar. The saved view persisted when navigating away and back. Its sidebar menu offered edit and delete. Edit exposed the name and a color palette. Changing filters exposed **Revert** and **Save**, and a Today date filter persisted. This run began with zero active captures and Sync off. The resulting synthetic saved view was renamed to **QA Smart Nebula Edited 1204**. [Resurf release history](https://resurf.so/changelogs)

In Scrollable, a native test opened a three-note vault, searched for `nebula` and saved the two-result search from the naming popover. Changing the query to `unrelated` showed one other note and exposed **Revert** and **Save**. Revert restored the two results. Adding the test Area reduced the search to one match. Saving, visiting Inbox, and returning retained the Area and query. A second matching note saved via the Rust helper appeared after navigating away and back, while the note outside the Area stayed excluded.

The independent Rust implementation stores the name, stable ID and criteria in schema 18. Native views retain the query, scope, type, Space, Area, tag, preference, source, pin and rolling date criteria. SQLite backups retain the saved views. Local folder replication copies captures without the view definition. Tests cover migration, input validation, backup, replica isolation and deletion of a disposable view. The reference also offers color, author, enrichment, opened state, note/comment/reminder presence, a broader date selector and an editable sidebar color. Those controls and exact geometry remain open. [Resurf sync guide](https://resurf.so/guides/sync)

## Status, presence and date filters after Preview 26

Scrollable now offers Untagged, Unopened, Has Note, Has Comments and Has Reminder. Has Note uses the capture's separate user note. Has Comments requires a comment. Has Reminder requires a future Later date. Today follows the Mac's local calendar, and Custom Range includes the selected end day. Tests combine the filters before paging and verify that a capture saved exactly at the next day's boundary is excluded.

A native test selected Has → Comments and a one-day custom range, and only the commented note remained. The capture with just a highlight was excluded. Return saved the view from the naming popover, and the Rust helper reopened the same comment filter and date bounds from the vault. Color, author, enrichment status, further date presets and exact screen placement remain open.

## Hex color filters

In build 144, the Library contained two synthetic PNGs with solid coral and navy fills. Entering `#E63D2F` in Search offered a color action. Applying it showed only Coral and selected Best match. Escape kept the active Color chip. Removing the chip restored both images and Newest first. Opening Color from the toolbar filter bar alone did not expose a picker in the observed window. The two test images were moved to recoverable Trash after the comparison.

Scrollable accepts a hex color from Library Search or Filters → Color. The active chip can be removed after closing Search. Smart Spaces can store the hex filter. Rust combines color with Library scope and the other filters before paging. It ranks by the closest sampled swatch or dominant color. New and existing image captures use a bounded thumbnail decode on macOS, and previously imported Resurf palettes work from their managed metadata. Resurf's relevance threshold and color distance function remain unverified.

## Named color actions

In the Build 144 Library, typing `yel` offered Yellow before the text search action. Selecting that row or pressing Return on a canonical color suggestion applied a Color chip and left Search open with the prompt **Add another filter…**. Escape closed Search and retained the chip. Clearing the filter returned the Library to Newest first. `grey` offered Gray below the text search action. `#FFDD00` offered a color action, while `#fd0`, quoted `"yellow"`, and `yellow swatch` offered text search. The live reference Library remained empty and its Trash stayed at 90.

Preview 78 uses a separate native color suggestion list and stores applied names in Rust-backed Smart Space filters. Its alias suggestion is clickable. Direct CLI and MCP color queries retain their independently tested rules. Exact command-palette ordering, multiple active color chips, and color-ranking boundaries remain open.

The packaged Preview 77 offered no named action for `yel`. Preview 78 accepted Return, showed the single yellow PNG, retained the chip through Escape, and restored all four captures when cleared. Clicking Gray from `grey` selected the gray PNG. The quoted query returned the text note, and compound and abbreviated hex input offered no named or hex action. Clicking a full hex action selected the yellow PNG. The Rust regression also checked named-color Smart Space persistence and Select All.

## Submitted Library text search

Build 144 leaves the Library on its existing results while the user types. Return on the **Search for** row applies a text criterion and closes the panel. Reopening shows an empty field with **Add another filter…** while the earlier criterion remains active. Entering a second text search combines the criteria and shows the first followed by **+1**. Escape clears a nonempty draft and closes the panel on the next press. It keeps applied criteria. Clicking the applied text chip clears the text criteria while leaving the Yellow color chip in place. Switching to Inbox and returning to Library clears the unsaved text criteria.

Native Preview 78 filtered as the user typed. Preview 79 separates draft and applied text, adds a clickable **Search for** action, and keeps canonical color suggestions above that row and aliases below it. Smart Spaces preserve multiple submitted criteria. Existing saved queries still open as one criterion. This comparison covers text and color rows. Full command and source ordering remain open.

The packaged candidate used a disposable three-note Library. The first term returned two notes, the second narrowed the result to one, and clearing restored all three. Escape discarded the draft and then closed Search. Clicking the quoted action found its one note. Opening Inbox and returning to Library cleared the unsaved criterion. A saved two-criterion Smart Space reopened with **+1** and the same matching note. The test also confirmed that text and Yellow could coexist and that removing text kept Yellow. Build 144's live Library stayed empty with 90 entries in Trash.

The signed Preview 34 UI used the same two synthetic PNGs. Return applied the coral hex suggestion, Escape left the chip visible, and clearing it restored both images. Filters → Color applied navy. Saving that filter as a Smart Space reopened the navy-only result with the same chip. The downloaded build's MCP Find returned just Coral for the coral hex on the same fixture.

## Sidebar appearance in Preview 92

Build 144's sidebar context menu opened an edit popover with a name field and 20 color buttons. The view started with a gray icon. The reference popover was dismissed without a change.

Scrollable's editor offers 20 swatches and a default color action. The sidebar shows the chosen tint. The editor uses Scrollable's palette and window layout. The stored sidebar color is separate from the capture color filter. Schema 27 upgrades an existing vault with no sidebar color. A full vault backup retains the chosen color. Preview 91 and earlier cannot open the upgraded vault.


The native candidate changed a disposable Smart Space from Rose to Cobalt. Reopening the editor showed Cobalt selected and the original search text. Resetting to the default kept the same matching capture and removed the stored tint. The independently downloaded Preview 92 helper upgraded a real Preview 91 vault and preserved its existing search term and capture-color filter. The Rust fixtures also checked invalid colors, clearing the tint, renaming without clearing it, and backup and restore.

## Author filter in Preview 94

Build 144 exposes **Author** under Library → Filter → Add filter. It opens a searchable picker with the placeholder **Search authors…**. The picker showed **No authors** in the empty reference Library. On a later launch the synthetic quote appeared. Searching for `Ceramicist` found QA Ceramicist 1204. Applying it displayed the Author chip and left the associated quote in the one-result Library. The Save as smart space action opened its naming dialog. The test canceled it and cleared the filter. Reference persistence of the populated author filter remains open.

Scrollable exposes **Author…** in the Library filter menu and a removable Author chip. The chooser searches the existing Rust author registry by name or alias and saves the canonical author name. A Smart Space can store the filter with its existing criteria. No schema migration is needed. The persistence check verifies that Library paging, count and Select All return precisely the same author-filtered results and that backup preserves the filter.

The foreground fixture loaded four captures. Searching for `Ceramicist` reduced the chooser to Avery Clay. Selecting Avery reduced the Library to Coil vessel reference and Matte glaze reference. Saving the filter as Studio ceramics QA, opening Inbox, and returning to the Smart Space showed the same two results and the canonical Author chip.
