# MCP image context

`scrollable_get {ids, include_images: true, size?}` preserves ordered capture metadata and appends native MCP image blocks for managed visual attachments, including the first page of a managed PDF. The default long edge is 512 pixels. Requests accept 128–1024, at most 20 IDs including duplicates, and an aggregate 8 MiB of decoded image bytes. Omitted previews carry per-attachment warnings. Partial gets keep available images. `require_all` stops before returning any preview when a capture is missing.

`scrollable_read {uri, size?}` uses a default 2048-pixel image preview when the packaged renderer is installed. Explicit sizes are 128–4096; size 0 returns recognized original image bytes with their MIME type up to 8 MiB. Open/handoff and original PDF reads keep their existing behavior. `resources/read` on a generated PDF preview URI returns a PNG blob at a 512-pixel maximum edge. A standalone Rust executable without the bundled helper keeps the legacy file behavior when size is omitted. Explicit resized reads require the renderer.

Rust opens the registered managed attachment relative to the vault's files directory, refuses symlinks and nonregular files, and passes an already-open file descriptor through stdin. The packaged ImageIO helper never receives the attachment path. It emits JPEG for image previews and PNG for PDF first pages, preserves aspect ratio, and avoids upscaling. Preview source input is limited to 64 MiB. PDF previews use the registered thumbnail when imported from a supported Resurf backup. Native PDFs and earlier imports without a stored thumbnail render the first page. The original PDF URI still reads the PDF through the existing resource route.

## Verification

The [build 144 observations](reference-image-context.md) informed the request and response limits. The synthetic image integration tests cover duplicate IDs, mixed and missing IDs, require-all, malformed data, symlink refusal, size validation, and aggregate budget accounting. Existing attachment resource tests cover legacy URI behavior.

A bundle-layout smoke test used the real native helper with local synthetic assets. The 720×360 PNG was byte-identical at size 0. JPEG previews measured 128×64, 512×256 and 720×360. A synthetic 400×200 PDF produced a 128×64 PNG first page. A 20-ID noisy image batch returned 7 JPEG blocks totaling 7,462,147 decoded bytes and 13 budget warnings while preserving all 20 metadata items. Preview encoding and bytes are implementation-dependent.

## Build 144 differential on the mixed backup before thumbnail preservation

The comparison used a disposable extraction of `qa-private/fixtures/build144-mixed-backup.zip`. Build 144 opened the extracted synthetic vault. Scrollable imported it through `resurf_import` into a separate vault. The candidate Rust binary and the real Swift renderer ran side by side in an app-bundle layout. Both servers received MCP initialization and sequential `tools/call` requests. Dimensions were measured after Base64 decoding. Each Get used the same ordered captures and left Ink in Trash.

| Request | Amber, both | Trashed Ink, both | Reference PDF thumbnail | Candidate PDF preview | Note |
| --- | --- | --- | --- | --- | --- |
| Get, default or 512 | JPEG 512×256 | JPEG 256×512 | PNG 396×512 | PNG 396×512 | No image |
| Get, 128 | JPEG 128×64 | JPEG 64×128 | PNG 99×128 | PNG 99×128 | No image |
| Get, 1024 | JPEG 720×360 | JPEG 320×640 | PNG 792×1024 | PNG 612×792 | No image |
| Read, 128 | JPEG 128×64 | JPEG 64×128 | PNG 99×128 | PNG 99×128 | |
| Read, 512 | JPEG 512×256 | JPEG 256×512 | PNG 396×512 | PNG 396×512 | |
| Read, 1024 | JPEG 720×360 | JPEG 320×640 | PNG 792×1024 | PNG 612×792 | |
| Read, default | JPEG 720×360 | JPEG 320×640 | PNG 927×1199 | PNG 612×792 | |
| Read, 0 | PNG 720×360 | PNG 320×640 | Stored PNG 927×1199 | Error for generated preview | |

| Original Read at size 0 | MIME | Decoded bytes | SHA-256 |
| --- | --- | ---: | --- |
| Amber, both | image/png | 3,558 | `2251fbf65349aee23651b7d3d927867553d890c5650406cff70af1840113203e` |
| Trashed Ink, both | image/png | 2,772 | `0a33ecb0c16cf3c264f5e1c14708f7d398c76868bfd290cbed9192882bf0f137` |
| Anchor Book, both | application/pdf | 49,426 | `591c0c6d615a20b5ac9a348cfd5b8aa9e7e3d1bdcae8cb6bd41299020f8058b9` |
| Anchor Book thumbnail, reference only | image/png | 34,163 | `519f5363797442b2584eba5950575d06c726c97013fc6eb004ca2fce9c05cfaa` |

Copied file URIs from each Get response into the corresponding Read tool. On build 144, the image file IDs were `file_original` and the PDF thumbnail used `file_thumb`. On Scrollable the original attachment URI ends in `/attachment/0`. For PDFs, use the returned `attachments[].preview_uri` or the preview resource link. Reading the original PDF URI at every tested size returned the same PDF blob on both servers. Scrollable generates the first-page PNG at up to one pixel per PDF point, which accounts for the smaller output at 1024 and above. The PNG flag is selected for PDF previews. PNG image originals use JPEG for resized previews. Resized encodings differed byte for byte.

The fixture contained no managed XML attachment. Scrollable serves managed `.xml` files as bounded `application/xml` resources. Build 144 exposed JSON color sidecars as `application/json`; Scrollable's importer currently leaves those derived sidecars out. The candidate has no original bytes for its generated PDF preview. Use the original PDF URI for size 0.

## Imported PDF thumbnails

New Resurf imports preserve the registered `files/thumb.png` for a PDF as a managed `pdf_thumbnail` attachment. The PDF remains primary. The importer verifies the registered size and any supplied checksum, rejects escaping or symlink paths, and bounds thumbnail input to 8 MiB, 8192 pixels per edge, and 16 megapixels. Backup and local replica copy the ordered attachment set, preserving both originals and their roles.

Read the PDF's `attachments[0].uri` at size 0 for the original PDF blob. Read its `preview_uri` at size 0 for the original thumbnail PNG. Get and resized Read use that PNG as their source and return one preview per PDF. Native PDFs and previously imported records with no managed thumbnail still render a first-page preview. Their preview URI at size 0 returns an error. Reimporting an unchanged record from an earlier release skips it and preserves local edits.

The mixed-backup comparison was rerun through both servers using the packaged native renderer. Anchor Book's thumbnail and original PDF matched the reference SHA-256 hashes above. The imported thumbnail matched reference MIME and dimensions at 128 (99×128), 512 (396×512), 1024 (792×1024), and default Read (927×1199). At size 0 both servers returned the original 927×1199 PNG. Mixed Get returned three previews, including trashed Ink and the PDF thumbnail. The mixed import regression also verifies byte-for-byte attachment preservation after backup reopen and local replica sync. Resized PNG bytes may differ by encoder.

## Source file IDs in Preview 137

MCP Get adds `files[].sourceId` when an imported attachment matches exactly one receipt entry by stored kind and SHA-256. Continue using `id` and `uri` to address files in Scrollable. Matching uses the existing Get checksum and omits the source ID when the checksum budget runs out or the bytes have changed.

Build 144 and Scrollable returned the same source ID and checksum for all seven originals in the synthetic mixed backup. The batch included six PNGs, one PDF, and the trashed Ink image. The regression checks the imported image, OCR and palette IDs in the original vault and a full backup. It also checks omission in a replica without the import receipt and after changing the original bytes.
