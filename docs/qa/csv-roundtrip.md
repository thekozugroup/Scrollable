# Build 144 CSV round trip

In the native Resurf Data settings, **Export to CSV** exported six synthetic image captures, 18 assets and zero notes. Each capture had an original PNG and additional generated files. Scrollable previewed six valid rows, imported six, then skipped all six on retry. Its export had six rows and 42 columns.

Compared by capture ID, both exports had the same six titles, kinds, original filenames and byte-identical original PNGs. In Resurf's native import sheet, selecting Scrollable’s CSV showed six valid rows, zero invalid and zero hosted assets. With default duplicate handling and preserved IDs, Import reported zero created, zero updated, six skipped and zero failed.

The first comparison found that Scrollable counted only new rows as valid in its native preview. The CSV service now reports both the parsed valid rows and those eligible for import. Duplicate rows contribute to the displayed valid count. A regression covers both counts and the concurrent retry result.

This check covers primary images, identity and default duplicate handling. Scrollable regenerates display thumbnails and does not carry over Resurf’s derived image data or AI metadata. Grouped posts need a full vault backup for lossless transfer.
