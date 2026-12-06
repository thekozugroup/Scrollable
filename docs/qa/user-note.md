# Per-capture user note

Schema 17 adds nullable `user_note` to captures. It is independent of body, reader text, highlights and comments. Older vaults migrate with null; existing body text and comments are never reinterpreted. Save/update and version-checked `receipt_update` accept a string or null; whitespace-only strings clear the note. Get and agent Markdown expose it separately.

CSV exports use the public `user_note` column and keep body in the existing note file. Import treats those as distinct fields; a missing column preserves the current note during duplicate update. Database backups preserve the column. New replica records include a nonempty note and preserve explicit clearing between upgraded peers. Older peers use strict replica parsing and can reject records with this new field; upgrade all peers before synchronizing captures with user notes. A null field is omitted from wire records for legacy hash compatibility.

`tests/user_note.rs` checks a version conflict, separation from the body and an existing comment, agent Get and Markdown, CSV export/import, backup restore, two local replicas and note clearing. Stack migration coverage checks the version 17 upgrade. No native UI or real cloud account was used.

The build 144 native backup and public Get response each place the receipt note in a top-level `userNote` string. The directory importer maps that field into `user_note`, and explicit CLI Get returns `userNote` separately from original `content.note`. A synthetic import verifies the original Markdown body, comment, description and dedicated note survive independently. [Build 144 export mapping](reference-receipt.md)

Keyword and optional semantic search include the dedicated note. The schema 17 migration rebuilds the existing capture FTS index with its extra field. The fixture checks separate body and note hits and index removal after the note is cleared and replicated. Build 144 rejected text search in Trash. The active-vault follow-up verified lexical matching on the dedicated note through CLI and MCP. [Active rationale search](search-ranking.md#active-rationale-search-in-preview-292)

## Build 144 Info note workflow

A synthetic quote in Starred displayed an **Add a note** card beneath its title. Clicking the card opened the **Write a note** editor in place. Command–Return saved two lines, and the idle card rendered inline Markdown. Escape also committed edited text and left the card in Info. Command–Shift–Return moved the draft into the taller right-hand **Note** pane. The original quote stayed in the center. Done returned to Info. A click elsewhere in the reader left the draft available and the last saved value unchanged. Submitting an empty draft cleared the separate `userNote`; public Get returned the original quote unchanged. The synthetic quote was unpinned and moved to recoverable Trash.

## Scrollable inspector in Preview 294

The native Info card opens its editor in place. It shares the draft with the expanded Note pane. The idle card renders Markdown while the Rust vault preserves the source bytes. Command–Return and Escape commit the draft. A failed or stale save leaves the draft visible. The voice reader's Notes tab uses the inline editor as well.

The native quote fixture exercised multiline entry, save using both keyboard commands, expansion with uncommitted text, a click elsewhere, and an empty save. The bundled MCP helper returned the original quote, the separate rationale, and the explicit Like. The packaged media fixture also exercised stale-edit rejection and handoff. The candidate retains its Library content when expanding, and the card starts lower in the inspector because the title actions and preference controls differ. Matching the surrounding Info pane and the reference reader transition remains open.

## Expanded note navigation in Preview 295

The same Build 144 quote was restored for a second comparison. Expanding its draft placed the source reader in the center. Back saved the draft, restored Info, and kept the source open. Escape did the same. Close saved and hid Info while keeping the source visible. Public Get confirmed each committed value. The reference quote was cleared, unpinned, and returned to recoverable Trash.

Scrollable keeps the source reader mounted while the Note pane changes to Info or closes. These exits share the existing version-checked save. The source reader has no capture traversal controls while the note is active. Back to Library returns to the existing selection. The surrounding reader and inspector styling remain open.

The foreground quote fixture exercised all three exits, reopened Info after Close, and returned to Starred with the capture still selected. MCP Get returned the unchanged source quote, the distinct rationale, and its explicit Like. The comparison covered a quote. Other reader types and full pixel parity remain open.

### Expanded quote presentation in Preview 318

The retained Build 144 capture places the title in the toolbar and renders the quote in serif type beneath an opening mark. The Preview 317 replay displayed a second title and a small sans-serif quote. Preview 318 removes that repeated reader title and renders the original quote in a centered, leading-aligned column with a serif opening mark. The recorded foreground replay found one in-body text position, compared with two in Preview 317. Back restored Info with the quote visible and Back to Library restored the selected capture. A fresh MCP process returned the exact original quote, separate personal note, and Like.

The three-row private crop shows Build 144, Preview 317, and Preview 318 at the same scale. The quote position is close, with differences in font metrics, toolbar controls, and Info layout. The crop occupies 36 KiB. SHA-256 `ac2215f673e3ace6ca60d563a348fcc232eda5215364d7e25ce658597ead6d7a`.

## Capture Info layout in Preview 296

The Info inspector now places the centered quote cover, editable title, and personal note above the Space, Tags, Authors, and Details sections. Its footer exposes Copy, bookmark, Trash, and the existing preference actions. Finder is available when the capture has a local file. The Info and Similar tabs use text labels and a separate Close control. Reader, Edit, AI, and Send to Agent remain available through Capture Actions.

For the quote fixture, the note card began at row 230 in the 660-pixel scaled candidate crop. The retained Build 144 crop begins at row 231. At the sampled vertical line, the fill averaged 227.0 in Scrollable and 227.1 in Build 144. The candidate had an assigned Space and tag. The retained reference showed those sections empty. Field contents, metadata rows, and footer controls still differ. The native candidate verified title editing, Like and Dislike, Details collapse and reopen, and Close. MCP Get preserved the original quote and separate rationale after the title and preference edits.

## Device and footer in Preview 298

The retained Build 144 quote shows **Type**, **Device**, and **Created**, in that order. Preview 298 displays the same rows when the device is recorded and uses the primary text color for the creation date. The paired light quote comparison uses empty Space and Tags sections. Scrollable restores the Copy and Finder controls on the left and uses circular buttons for the bottom actions. Like and Dislike remain available for preference retrieval. The reference has different section spacing, and the Scrollable header still includes its actions menu.

Native saves record the configured computer name at creation. Resurf imports use their saved source label, and CSV and folder sync carry known labels forward. Older native captures without provenance omit the Device row. A folder replica that receives an older record without a device keeps any origin it already knows. Upgrade all folder-sync peers before publishing revisions with the new field.

The foreground fixture showed the device and footer controls, persisted Like, and verified the computer name on a new capture saved through the native URL route. A separate disposable vault returned the same device through structured CLI and MCP Get. Without a managed original, Scrollable's Finder action reveals the vault's files folder. Finder selection and clipboard bytes were outside this check.

## Populated Space and Tags in Preview 299

The Build 144 quote showed a folder chip for its Space and a hashtag chip for its tag. Both offered inline removal. The plus buttons opened searchable chip pickers. Clicking a Space or tag added it and kept the picker open. Clicking it again removed it. The Space test preserved the capture's Inbox state. A search with no matching Space offered **Create space**. The synthetic reference capture was unpinned, cleared of the test memberships, and returned to recoverable Trash.

Scrollable uses the same attached chip and picker structure. The candidate replay toggled an existing Space and tag twice, created and attached one of each from search, removed the chips inline, and confirmed the Inbox state and remaining memberships after each step. The paired captures cover the light quote inspector. Scrollable's native popover arrow, vertical spacing, and per-picker recent choices still differ. Build 144 create confirmation and keyboard navigation across both apps remain unchecked.

## Capture Info alignment in Preview 300

The Library toolbar now hosts Capture Actions beside AI Actions when one capture is selected. The Info pane keeps Info, Similar, and Close, with adjusted header, section, and footer spacing. The note source reader also exposes Capture Actions after the expanded editor exits. Space opens under the attached chips, Tags stays above its section, and both pickers use an opaque native control background.

The light foreground replay checked Capture Actions in the main toolbar with Info open and closed, the Similar tab and return to Info, an 830-point window, and a saved Space assignment while the picker remained open. The retained Build 144 quote supplied geometry for Space, Tags, Authors, Details, Type, and Device. The popup arrow, some row spacing, and the two preference buttons remain visible differences. The expanded-note action path was outside the successful foreground replay.

## Source and comments in Preview 301

Build 144 shows Updated and an inline URL editor in Details, followed by a Comments section with an input and send control. Submitting a synthetic quote source created an Edit source button and a separate open-link action. Sending a comment placed it in a timestamped card. The reference capture was restored to recoverable Trash with its URL cleared and the synthetic comment removed. The Add scope used for fixture cleanup was restored to Off.

Scrollable adds the Updated row, inline HTTP(S) source editing, and an unanchored comment composer. The foreground test rejected a non-web URL, saved and cleared a valid URL, and posted a comment. MCP Get returned the source, comment, separate personal note, and explicit preference together. Source edits use the capture revision check and the existing article and cover invalidation. Comments use the existing ordered Rust annotation storage. The reference's On this Mac row, comment edit and removal UI, and exact layout remain open. Scrollable provides a visible save checkmark in the source editor.

## Local originals and source editing in Preview 302

Preview 302 puts an **On this Mac** row above URL when the capture has a readable original file. The path is truncated from the start, and the row exposes Copy path and Show in Finder. The reference also shows a path for text captures stored as Markdown files. Scrollable keeps those capture bodies in SQLite. In the URL editor, Return saves, Escape drops the draft, and the Accessibility action remains available to VoiceOver.

The public download displayed the local file row and both accessible actions for a synthetic text-file attachment. The keyboard replay rejected an invalid URL, saved a valid one, canceled an edit with Escape, and cleared the source. Readback preserved the original bytes and Like. The verification exercised the keyboard behavior and inspected the path controls. Clipboard bytes, Finder selection, and paired file-row geometry remain open.

## Comment actions in Preview 303

Right-clicking a Build 144 comment exposed Copy and Delete. The reference deleted the selected comment immediately. The comment menu and a single click exposed no edit action. After two synthetic comment replays, CLI readback confirmed the quote returned to recoverable Trash with zero comments, no pin, and no source URL.

Scrollable shows the same action names in a native context menu and exposes both as Accessibility actions. The downloaded build copied the exact comment text, and the test restored the previous clipboard. Deleting one comment left the other comment, a highlight, the personal rationale, and Like intact. MCP Get reflected the deletion. A stale Rust revision preserved a concurrently edited comment, and a successful deletion removed it from keyword search. The native menu's dimensions and destructive text color differ from Build 144.
