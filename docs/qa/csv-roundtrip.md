# Build 144 CSV round trip

## Data settings in Preview 260

Build 144 presents Import from CSV, Export to CSV, and Import from Resurf 1.0 as separate actions. The CSV action opened the file picker and Cancel returned to Data. Selecting the migration action returned to the main window in this session, with no usable migration window observed. No reset action was invoked.

Scrollable now groups its three transfer actions in one card. CSV options and review appear after choosing a file. Changing an option refreshes the review. Import requires matching reviewed options and the same library identity. A disposable native run selected a synthetic CSV, changed Create missing spaces, imported one row, and exported one row with the same capture ID, title and exact Markdown bytes. A folder with synthetic Resurf 1 markers displayed the migration guidance. The fixture does not establish native 1.x ingestion. The Backup pane continues to provide manual backup and opening existing backups. The reference Reset actions remain open.

In the native Resurf Data settings, **Export to CSV** exported six synthetic image captures, 18 assets and zero notes. Each capture had an original PNG and additional generated files. Scrollable previewed six valid rows, imported six, then skipped all six on retry. Its export had six rows and 42 columns.

Compared by capture ID, both exports had the same six titles, kinds, original filenames and byte-identical original PNGs. In Resurf's native import sheet, selecting Scrollable’s CSV showed six valid rows, zero invalid and zero hosted assets. With default duplicate handling and preserved IDs, Import reported zero created, zero updated, six skipped and zero failed.

The first comparison found that Scrollable counted only new rows as valid in its native preview. The CSV service now reports both the parsed valid rows and those eligible for import. Duplicate rows contribute to the displayed valid count. A regression covers both counts and the concurrent retry result.

This check covers primary images, identity and default duplicate handling. Scrollable regenerates display thumbnails and does not carry over Resurf’s derived image data or AI metadata. Grouped posts need a full vault backup for lossless transfer.

## Hosted Markdown and assets

Build 144 previewed three valid rows and reported two hosted assets. The rows referenced Markdown, a same-origin redirect to a PNG, and a missing PNG. The import created two captures and reported one failure. A reference backup contained the 40 original Markdown bytes and the 68 original PNG bytes. The image retained the filename supplied in the CSV. Both successful reference captures went to recoverable Trash.

In Scrollable, enable **Download hosted notes and files** to preview eligible downloads and their origins. Preview leaves the network idle. **Download and Import** stages successful downloads for the Rust importer. The local CSV path takes precedence when a row supplies both a path and a URL. An unavailable staged download invalidates its row and leaves successful rows eligible. The Swift fixture matched the Markdown and redirected PNG bytes and rejected the missing file and the cross-origin redirect. The Rust fixtures check opt-in, duplicate detection, managed names and original bytes.

The packaged Preview 54 native Settings workflow previewed three valid rows and displayed the loopback origin. Download and Import reported two imported, zero skipped and one invalid. Library and Inbox each showed two captures. The packaged Rust helper confirmed both supplied IDs, the original 40 Markdown bytes, the 68 PNG bytes, the original PNG filename and the missing row’s absence.
