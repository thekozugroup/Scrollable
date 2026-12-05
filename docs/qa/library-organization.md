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

## Library appearance settings

Build 144 Appearance showed Masonry as the selected default, a **Use everywhere** action for per-view layouts, Comfortable list density, 100% card size, 32-point spacing, Show names on, and Show names in Justified off. The reference settings stayed unchanged. [Publisher layout guide](https://resurf.so/guides/layouts)

Preview 41 shares card size, gap, list density, and name visibility between Appearance and Library Display. In a disposable three-note vault, selecting List as the default preserved a Grid override. Display showed the 130% size and 20-point gap selected in Appearance. **Use everywhere** cleared the Grid override and Display showed the default List layout with Compact selected. Justified initially hid names independently of the general toggle. Changing its toggle in Display updated Appearance. The native fixture covers conversion and bounds for the card-size setting. Compact row measurements and the geometry of reference settings still need paired checks.

### Populated List in Preview 87

Build 144 showed two note thumbnails, titles, relative saved ages and an action control in both List densities. At 2× display scale the row centers were about 152 pixels apart in Comfortable and 88 pixels in Compact, or 76 and 44 points. Note previews measured about 40 × 30 and 16 × 12 points. The List Display popover showed density controls. Tile size, names, file type, and gap were available in Grid. The test restored the original Grid and Comfortable settings. Both test notes returned to recoverable Trash and the original Library and Trash counts returned to 0 and 93.

Scrollable List uses the measured row heights and preview sizes, visible saved ages, row actions, and the existing library selection and reader actions. The List-specific controls hide grid-only settings. Scrollable retains its own row typography, selection style and preview rendering. The Grid, Masonry and Justified visual comparison remains a separate check.

The native candidate rendered two note rows 152 pixels apart in Comfortable and 88 in Compact on the same 2× display. Its row action menu exposed reader, agent, favorite and Trash commands. Clicking the row opened the expected saved note. The independent Preview 87 download also exposed the new row actions and density settings and restored the Compact setting on launch. The measurement covers note previews. Populated List comparison for every capture type and the full window layout remain open.

## Inbox layout

Build 144 displayed **Layout · List** in Inbox, Later, and Archive. The Inbox popover offered only List and Masonry. The reference test did not change the layout.

Preview 42 adds both choices to the three triage views. With no saved view or global layout, they use List. A global List or Masonry can be overridden for each view. Grid and Justified resolve to List in triage views. With three disposable captures, the packaged app changed Inbox from Masonry to List, showed the correct note in each of Later and Archive, and retained the List override when returning to Inbox. One capture remained visible in its reader during the Inbox switch. The reference popover's layout and its behavior across populated scopes remain open comparisons.

## Library overview inspector

Build 144 shows capture count, size, vault location and backup actions when Library has no selection. In packaged Preview 45, the inspector showed zero captures in an empty disposable vault. After adding a 93-byte synthetic PNG and refreshing, it showed one capture and 93 bytes. Selecting the image opened its Details inspector. Closing and reopening the overview from the toolbar restored the correct controls and backup timestamp.

The new **Back Up…** control produced a restorable copy in a temporary folder and updated **Last backup** only after a successful write. SQLite `quick_check` returned `ok` on the copy. The Rust fixture verified that scoped file size uses all matching captures regardless of pagination and excludes Trash unless that scope is active. The size measures regular managed files once per view. The reference's exact size accounting and populated overview layout remain open.

## Library selection keys

The published macOS shortcut guide describes selection mode and shortcuts for pinning, choosing Spaces, tagging, scheduling, and renaming. Preview 110 uses Shift–Command–S for selection mode. A click toggles a card while the mode is active. Escape clears the selection and exits the mode. With captures selected, P pins, S opens the Space picker, T opens Add Tag, and L opens Save for Later. R opens a title-only editor for one selected capture. A batch Space assignment adds memberships and preserves each capture's previous Spaces. A batch reminder applies one date to all selected captures. [Resurf keyboard shortcuts](https://resurf.so/guides/keyboard-shortcuts#in-the-library) · [Resurf Space assignment](https://resurf.so/guides/spaces)

The installed Build 144 Trash view showed a separate Select Items mode. Selecting four previous synthetic images produced a four-item counter and a Restore Selection button. The supported Restore Selection action reduced Trash from 109 to 105. Build 144 exited during the subsequent populated Library and Inbox checks. The macOS log reported a duplicate capture key on each exit. The temporary restoration left those four synthetic records active in the reference library. Live comparison of the selection shortcuts and populated layouts remains open.

A later backup exported directly from the reference app contained 112 records with 110 unique IDs. Two active images had older metadata-only records in a different calendar month. Build 144's public CLI listed seven active rows with five unique IDs from the extracted backup. Removing only the two older folders from a separate disposable copy made the CLI return five active rows with five unique IDs. The installed reference vault stayed untouched. The test recovered both images through Scrollable import. It did not launch Build 144's native Library against the repaired copy, so recovery of that native screen remains unverified. [Duplicate image import](../resurf-vault-import.md#image-records-duplicated-after-a-saved-date-move)

### Trash selection in Preview 138

Build 144 opens the selection bar before any capture is checked. **Select All** selected all 105 discarded captures while 24 cards were available in the accessibility tree. The bar showed the total and enabled **Restore Selection**. Escape preserved the selection. **Done Selecting** dismissed it. The Trash inspector exposes **Restore All** and **Empty Trash**.

Scrollable opened the bar empty, enabled **Restore Selection** after one check and selected all 65 synthetic trashed notes. Escape preserved the selection and **Done Selecting** closed the bar. Restoring the selection returned all 65 notes, including five beyond the first page. In a separate vault, **Restore All** from the inspector returned another 65 and disabled after Trash emptied. Both runs preserved their active control. The Rust regression also checked that repeated restore-all preserves Space and tag memberships, pin, and reminder.

Build 144's **Delete selection forever** armed a second click and displayed **Delete 105 forever**. The reference test stopped at the first click and left all 105 captures in Trash. Scrollable's permanent deletion, file cleanup, replica replay and 30-day retention are open. Permanent deletion needs a durable deletion record that old replica revisions cannot resurrect, plus retryable managed-file cleanup that coordinates with snapshots and older peers. [Resurf Trash guide](https://resurf.so/guides/trash)

### Permanent Trash deletion in Preview 139

Build 144's **Empty trash** changed to **Delete all forever?** after one click. The test closed the app with the confirmation armed and all 105 captures still in Trash.

Scrollable snapshots the IDs on the first click. Changing selection cleared the count-specific confirmation and preserved all three synthetic captures. Confirming the next single selection deleted just that capture. **Empty Trash** then deleted the two confirmed remaining captures and preserved the active control. The vault rejects a batch containing an active capture, removes managed files after committing and retries an interrupted cleanup on reopen. CSV import with preserved IDs cannot revive a retired capture.

In local replica tests, both the existing peer with an offline restore and a newly added peer applied the deletion despite older published revisions. Upgrade all peers before enabling this workflow on a shared vault. Earlier exports, backups and published history can retain older copies. Automatic expiry after 30 days and reclamation of shared history remain open. [Resurf Trash guide](https://resurf.so/guides/trash)

### Trash retention in Preview 140

Build 144 exposed **30 days left** in the Trash card accessibility labels. Its guide describes permanent deletion after 30 days. Scrollable stores a deadline when a capture enters Trash. Repeated Trash actions and unrelated edits keep it. Restore clears it. Each Library refresh retires expired captures through the existing managed-file cleanup and replica deletion path. [Resurf Trash guide](https://resurf.so/guides/trash)

The foreground candidate showed **30 days left** for a fresh note and **1 day left** for a note with one hour remaining. Starting the app retired a third note whose deadline had passed. The SQLite check confirmed the deletion record and the survival of both unexpired notes and an active control. The test changed only its disposable vault's deadlines.

Vaults upgraded to schema 30 give existing Trash a full 30-day window from migration. New Resurf vault imports use the source deletion date. Native CSV interchange still skips rows marked deleted. Preview 140 publishes deadlines with trashed capture revisions. Upgrade peers before syncing this build. Local tests covered the cutoff, restore and re-trash, reopening a migrated vault, import provenance, and receipt of a deadline that differs from the local default. Shared replica history and physical iCloud delivery remain open.

### Trash expiry without a Library window in Preview 141

The same MCP stdio session read a capture before its deadline and returned `not_found` after it. CLI Get returned `not_found` for a second expired capture. A local sync with an unchanged folder inventory published the due deletion in that call. A fresh peer received the deletion. When an already-published restore was available, sync applied it before expiry and the active capture survived.

Shared-folder history still retains old revisions and deduplicated attachment blobs. Reclaiming those objects requires coordination with offline writers and a complete view of references from every surviving revision. Local expiry tests do not cover that reclamation or iCloud delivery.

## Library Peek in Preview 123

Select one capture and press Space, or choose Peek from its actions. The preview follows the order of loaded cards in the current Library view. Use Left and Right or click the filmstrip to change captures. Space and Escape close the preview. Return or Open Capture opens the selected item in the full reader. [Resurf Open and peek guide](https://resurf.so/guides/peek)

A foreground Scrollable build tested three synthetic notes on one Mac. Arrows stepped through the notes with the preview content focused. Space and Escape dismissed the sheet and preserved the original Library selection. Selecting another note in the filmstrip and pressing Return opened that note. A read-only vault query showed an open timestamp only for the explicitly opened note. The comparisons cover note workflows. Build 144 live interaction, hovering to start a preview, and media playback behavior remain open.

## Peek entry and media in Preview 124

Hover a card or List row to reveal its Peek button. With no selection, Space uses the hovered capture. A single selected capture takes precedence. Video Peeks start muted and loop. Audio Peeks show a waveform without creating a player. The native media fixture verified muted playback, wrapping to the start of a synthetic video, and quiet and loud sections of a synthetic audio clip. Full-reader autoplay, pause, skip, and reopening checks also passed. [Resurf Peek guide](https://resurf.so/guides/peek)

## Open Beside in Preview 125

Option-click, Option–Return, and the capture menu open a reader beside the Library when its content area can fit both columns. Another selection updates the reader. Escape closes the reader and preserves the selection. At widths below 750 points, Scrollable opens its full reader. The native display fixture covers the cutoff and the Option modifier. Resurf's guide describes opening in place in a narrow window. [Resurf Open and peek guide](https://resurf.so/guides/peek)

Foreground testing with three synthetic notes verified Option-click, Option–Return, the context menu, switching notes by clicking another card, and closing with Escape. Inbox still opened its own preview. The narrow cutoff passed in the fixture. A foreground check below the cutoff remains open. The installed Build 144 showed Trash and exited during the attempt to open its populated Library. The live reference comparison remains open.

## Main reader navigation in Preview 127

Opening a Library capture replaces the Library content pane with the reader. Escape and **Back to Library** return to the last visited selection. Previous and Next follow the loaded Library order and stop at the ends. Use the Go menu, Option–Command–Left or Right, or plain Left and Right when content such as a note editor has no focus. Home, End, Command–Up and Command–Down select the first and last loaded captures in Library. [Resurf navigation guide](https://resurf.so/guides/next-and-previous)

A foreground run used four notes with a two-note Stack. Full reader navigation visited the three visible cards, skipped the collapsed member, and disabled Next at the last card. The Go menu moved to the previous note. Plain Right preserved the open note when its text control had focus. Opening through the expanded Stack followed its member order and returned to the expanded Stack. The native fixture verified navigation in a reordered and filtered list. The reference guide is the comparison for these shortcuts. Live Build 144 navigation and paging past the loaded Library results remain open.

## Reader navigation across pages in Preview 128

Next loads more Library results when the open capture is at the loaded edge. It skips hidden members of collapsed Stacks and stops at the last visible result. In the 124-capture foreground fixture, one Next command moved from capture 60 to capture 121 because every member on the intermediate page was hidden. Previous returned to capture 60. The last result disabled Next, and Escape returned to that result's Library selection.

For Recently Opened and Least Recently Opened, the Rust store captures the ordered IDs in the same read transaction as the first page. Later pages fetch slices of those IDs so the reader's own open events cannot shift the offsets. Captures that leave the active filter are omitted. The foreground Recently Opened check stepped from capture 55 to 56 and back while recording the opens. The Rust fixture covers both sort directions and omission of an item moved to Trash. Live Build 144 paging remains open.

## Peek navigation across Library pages

In Preview 142, press End and Space in a Library with 61 numbered notes and a 60-item first page. Peek opens at note 60 with Next disabled. Right Arrow leaves the same note selected.

With the fix, the native Right Arrow and Next Capture button each moved from note 60 to 61 in separate launches without using Load More. Next disabled at 61 and Left Arrow returned to note 60. Escape closed the sheet and pressing Space again reopened note 60, the original Library selection. On a second vault, one Right Arrow moved from note 60 to 121 across 60 hidden members of a collapsed Stack. The full reader still crossed that page with one Next action. Read-only comparisons of the vault's open timestamps before and after each Peek agreed. Live Build 144 paging remains open.

For the Preview 143 comparison, the installed Build 144 opened to Trash with 105 captures. Its process exited after the Library shortcut. The check changed no captures or permissions. It did not reach a Peek state or confirm the cause of the exit.
