# Transfer a Resurf library into Scrollable

## Resurf 1.x (legacy Electron)

The publisher's migration guide identifies a legacy vault by its `captures` directory and `.config/vault.json`. It describes Resurf 2’s read-only preview, local file copies, and retry behavior. The downloadable installer labeled “2.0 beta” is the final Electron build. I found no public publisher sample vault or record-level format specification for Resurf 1.x. The guide establishes folder recognition and the supported migration workflow. [Resurf 1 to Resurf 2 migration guide](https://resurf.so/blog/migrate-from-resurf-1)

Scrollable recognizes those two legacy markers and stops with migration instructions before scanning records. To transfer a legacy library, preserve the original, use Resurf 2’s **Settings → Data → Import from Resurf 1.0** on a local copy, verify the migrated library in Resurf 2, and make a Resurf 2 backup. Extract that backup and use the steps below. No direct legacy record import or v1 fidelity claim is provided.

## Resurf 2.x folder

In Scrollable, open **Settings → Data → Resurf 2.x vault**. Choose the extracted folder containing `Library` and `System/shared/vault.json`. Review the preview and confirm **Import Valid Captures**. Preview reads the original files and checks the destination for conflicts without importing captures. Import copies originals into managed storage. The source stays read-only throughout.

This path targets the schema-1 folder layout observed in Resurf 2.16.0 (144). A manifest with a declared 2.x minimum supported version is required. The public vault guide documents the roles of `capture.json`, `note.md`, and `files`. The publisher’s CSV format describes a separate export path. [Vault layout](https://resurf.so/guides/vault) · [CSV format](https://resurf.so/guides/csv-format)

Supported records preserve IDs, titles, Markdown, source URLs and application names, tags, ordered space memberships, dates, archive and Later state, pins, soft trash, and plain comment text and creation dates. An untitled note gets a display title from its first nonblank Markdown text line. Original note and attachment bytes are checked against their recorded SHA-256 digests. The importer validates the listed image OCR, color, PDF thumbnail and PDF extracted-text sidecars.

Preview 66 saves supplied source kind, filename and capture device label in the import receipt. It retains the origin, contexts, field attribution and attributions recorded in the backup. The import receipt stores up to 8 KiB per supported metadata field. An unchanged source can fill a missing snapshot in a legacy receipt without replacing the local capture. Preview reads the receipt without updating it.

Preview reports valid, skipped, and invalid records. Import repeats validation and commits each capture, comments, and receipt together. Exact retries skip previously imported captures even after local edits. Changed source records, duplicate source IDs, destination ID collisions, traversal, symlinks, and unlisted files are rejected.

New imports preserve a registered PDF thumbnail alongside the original. Agent previews use its exact bytes at size zero. Backup and replica sync retain both. Native readers, original-file export, and CSV treat the PDF as one user attachment. New imports also keep the original image palette JSON, image OCR and extracted PDF text for MCP reads. For captures with no separate note, Scrollable indexes the opening OCR or PDF text. Existing imported records stay unchanged on retry. [Thumbnail QA](qa/image-context.md) · [Palette QA](qa/mcp-attachment-metadata.md#imported-image-palettes)

Video imports preserve the original and any registered PNG thumbnail, JPEG preview strip, and JSON preview metadata in the supported build 144 layout. The Library and WidgetKit snapshot can use the thumbnail. Library hover scrubbing uses the preview strip when its dimensions match the metadata. MCP can read the three preview files at their managed URIs. Backup and local replicas retain all four files. [Library video QA](qa/movie-resume.md#library-video-previews)

New imports preserve highlight and anchored comment text. For PDF annotations, Scrollable keeps the page and resolves the quote within that page. On supported page geometry, a retained rectangle can locate a repeated quote in the verified original PDF. In imported notes, the native reader hides the inline marker. A saved marker ID or unique surrounding text can locate a repeated quote. An unresolved quote remains visible in the annotation list. [PDF comparison](qa/pdf-native.md#imported-pdf-highlights-in-preview-134) · [Note comparison](qa/text-highlight.md#imported-highlights-in-preview-133)

New imports also retain up to 64 KiB of source annotation metadata per capture. Structured CLI and MCP Get and contextual Find expose the original annotation ID as `sourceId`, the original dates and attribution, and the saved anchor hints. The local annotation ID still addresses edits and deletes. After a local text edit the original update time remains available as `sourceUpdatedAt`. Full Scrollable backups preserve these receipts. Older imports lack the mapping from source IDs to local annotations. Replica transfer carries the local annotations, and source hints stay with the importing vault.

Imported file IDs and SHA-256 digests are recorded with the capture. MCP can open the original Resurf file URI when the currently attached bytes match the receipt. An unchanged re-import can recover file IDs for files already present in an older Scrollable vault. A newly imported link also keeps its verified HTML, Markdown, plain text and JSON reader files as managed resources. Existing imports can recover those links only if the corresponding bytes are present. A full vault backup keeps the IDs and files. Local replica exchange keeps the managed reader files and native Scrollable links. [MCP attachment links](qa/reference-handoff.md#imported-attachment-links-in-preview-67)

Saved link reader text becomes searchable offline content and stays separate from the user's note. The importer validates the registered HTML, Markdown and metadata sidecars. The current Reader uses plain text and the saved source URL. Product price metadata, HTML styling and original redirect destination are outside this transfer.

Preview 44 preserves the four PNG roles observed in Build 144 backups: page screenshot, Open Graph page image, custom cover, and favicon. It validates each role, path, size, recorded dimensions and supplied checksum. Cover files remain separate from original attachments. MCP Get uses the same role names and Read can return the original PNG bytes. A custom cover displays first. The imported screenshot selection stays available underneath it. An unchanged repeat import skips the capture. [Paired cover QA](qa/web-reader-redirect.md#native-backup-cover-import)

## Evidence and regression

The private synthetic `build144-mixed-backup.zip` contains nine records. Baseline preview accepted one and rejected eight: one PDF for its derived files, six images for color swatches, and one note for a missing title. The revised importer previews nine valid with zero destination captures, then imports nine with no skips or errors. Three are active and six are in Trash. A second import skips all nine.

The regression test checks all six original attachment files against the archived bytes and recorded SHA-256 digests. It checks both Markdown bodies against the archived files, the title fallback for `cap_39FEC59734734A49BB61`, and the memberships **QA Layout**, then **QA Type**, on `cap_20AF35C894FF471BBC72`. The PDF and that image match the earlier backup evidence. Pin, plain comment, conflict, and traversal behavior are covered by a separate implementation fixture. The mixed backup contains no pins or comments and provides no preference mapping evidence. [Mixed backup QA](qa/mixed-backup.md)

To rerun, extract only the trusted `Resurf Library` tree to an owned temporary directory. Set `SCROLLABLE_BUILD144_MIXED_VAULT` to that extracted folder and run `cargo test --test resurf_import`. The private backup is optional and is never read by default.

## Unsupported records and fields

The importer expects an extracted local folder. It accepts notes, quotes with Markdown, links, and supported file, image, PDF, audio, or video records with one original attachment. It rejects unknown file roles, multiple originals, author-linked records, unsupported comment fields, and unrecognized organization or lifecycle fields. Empty spaces, space colors and icons, AI metadata, preference mappings, other generated sidecars, and historical deletions remain outside this transfer. Scrollable displays dates at whole-second precision and keeps source timestamps and lifecycle dates in import receipts.
