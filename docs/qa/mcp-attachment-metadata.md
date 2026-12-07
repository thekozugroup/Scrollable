# MCP attachment metadata

`scrollable_get` retains its existing attachment fields and adds `sizeBytes`, a content-signature `mimeType`, and `checksum` in `sha256:` form for managed regular files. Recognized image signatures and PDF are identified from bytes; unknown formats use `application/octet-stream`. Preview resource links refer to the original attachment URI and original MIME type; preview image blocks retain their own MIME type. Existing attachment paths remain for compatibility. No new path is added.

Checksum reads share an 8 MiB budget per Get. Attachments too large for the remaining budget omit `checksum`; size and MIME remain available. Unavailable, replaced or unsafe files omit metadata rather than exposing another path. Size and checksum describe the file read, not a historical import checksum; concurrent same-size writes can change bytes during the read. Existing per-Get capture and preview limits remain in effect. This does not add reference-derived sidecars or the reference's full `files` schema.

The `mcp_attachment_metadata_is_bounded_and_matches_original_bytes` fixture checks PNG and PDF MIME, byte counts and SHA-256, ordered attachments, managed URIs and omission for an over-budget file. The MCP integration suite covers managed-file boundaries and existing Get behavior. [Reference comparison](reference-image-context.md)

## Imported image Read in Preview 255

The paired replay called Read on a portrait, a landscape, a PDF thumbnail, the PDF original and an OCR sidecar at original size, 128 pixels and the default size. All nine image calls matched Build 144's text and image block order and dimension labels. The three original images and both resized PDF thumbnail responses also matched image bytes. Four resized photo responses had different JPEG bytes. The PNG thumbnail reports the imported 927 × 1200 dimensions for the original and measures 927 × 1199 for the default-size preview. The PDF and OCR calls retained their original response shape.

Read uses saved dimensions only for an original with a matching imported file ID and checksum. Older imports use encoded dimensions until a repeat import fills in the receipt. Resized images use the rendered dimensions. The existing `resources/read` response remains a single resource.

## Preview 13 packaged check

On December 3, 2026, MCP Get and Read used a disposable copy of the synthetic mixed reference vault and its candidate import. The signed build 13 candidate helper SHA-256 was `abad088d81aca7de250397a2ba8bdd75222f30e5b0df7df1241b92aa3d719fc8`; the build 144 reference helper SHA-256 was `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. Both returned original resource links with `image/png` and `application/pdf` respectively. Read with size 0 returned identical originals; their Get metadata agreed with the bytes:

| Synthetic original | Bytes | SHA-256 |
| --- | ---: | --- |
| PNG | 3,558 | `2251fbf65349aee23651b7d3d927867553d890c5650406cff70af1840113203e` |
| PDF | 49,426 | `591c0c6d615a20b5ac9a348cfd5b8aa9e7e3d1bdcae8cb6bd41299020f8058b9` |

The reference PNG metadata also included 720 × 360 dimensions and used `originalFilename`; the candidate omitted dimensions and used `original_filename`. The reference exposes additional derived file metadata; this check did not establish parity for sidecars, multi-file captures, large-file checksum budgets, preview image quality, or raw response schemas. [Read replay](cli.md#preview-13-signed-candidate-replay)

## Original file list and orientation follow-up

Build 144 public CLI and MCP were exercised on synthetic 80 × 40 PNG and JPEG originals and an 80 × 40 JPEG with EXIF orientation 6. A `--no-enrich` import exposed originals with filename, MIME, size and checksum but no dimensions. A subsequent normally enriched import of the rotated JPEG reported width 80 and height 40: the encoded dimensions, not the rotated display dimensions. This single orientation case does not establish behavior for every format or orientation.

Scrollable MCP Get additionally exposes `fileCount` and `files`, preserving `attachments`. Each entry contains a local attachment identifier, original or thumbnail kind, URI, original filename when known, and available bounded metadata. It adds no file paths to this list. A live comparison of the rotated synthetic JPEG found the new file list with the same filename, MIME, size and checksum; Preview 13 had no MCP `files` field. Reference IDs, timestamps, upload flags and derived sidecars remain unmatched.

PNG and JPEG dimensions now use the maintained [imagesize reader](https://docs.rs/imagesize/0.14.0/imagesize/), without pixel decoding. It reads at most 64 KiB per attachment and 4 MiB across one Get; unsupported, malformed, oversized-dimension or budget-exhausted inputs omit dimensions. The values are encoded-header claims, not proof that the entire image is valid. A live build 144 comparison of enriched synthetic PNG, JPEG and EXIF-6 JPEG, each 80 × 40, returned 80 × 40 for both helpers; repeating the three IDs in one Get also matched. Existing imported PDF thumbnails remain separate thumbnail entries; other reference-generated sidecars are not synthesized or exposed.

## Preview 14 packaged check

The signed Preview 14 helper (`af5f30b56fd4a3f708b732aecf54ded2f6ea4113cfd359e7d2e1a07348622dba`) and build 144 helper (`37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`) read synthetic PNG, JPEG and PDF originals in disposable vaults. MCP Get returned matching original MIME, byte count, checksum and filename for all three; PNG dimensions were 720 × 360, JPEG dimensions 80 × 40, and neither reported PDF dimensions. Each original resource link used the original MIME, and MCP Read size 0 returned byte-identical originals. The PNG and PDF hashes match the Preview 13 table; the 325-byte JPEG SHA-256 was `65e1554be0e54f7c6afa4e20f671e54bece09ae73b2716a8e8b10539d8c96fc1`. This check did not compare all sidecars, image decoding, large-file budgets or multi-file posts. [Read replay](cli.md#preview-14-signed-candidate-replay)

## Imported image palettes

Native Resurf 2.x import retains the listed `files/colors.json` as a managed attachment. MCP Get lists it as `kind: colors` with its URI, JSON MIME type, size and available checksum. MCP Read with size 0 returns the original bytes as an embedded JSON resource. The importer accepts a bounded JSON array up to 16 KiB and checks the listed size and any supplied digest. It includes the file's digest in duplicate detection. Vault backups and replicas preserve the palette. CSV exports still carry the original image. Vaults imported before this change keep their current records and a repeat import skips those records. The native reader continues to compute a local preview palette.

The build 144 helper and the development Scrollable helper both opened all six palette URIs in the synthetic mixed backup. All six returned `application/json` with identical bytes and matching reported sizes. The automated MCP test verified the resource after backup and replica transfer. OCR and extracted text sidecars remain open. [Reference comparison](reference-image-context.md)

## Imported OCR and PDF text

A new native backup import keeps the listed image OCR and PDF extracted-text sidecars as managed UTF-8 files. MCP Get exposes `ocr` and `extractedText` with `text/plain` and an attachment URI. MCP Read uses the existing 1 MiB inline resource limit. Import keeps up to 32 MiB in the attachment. When a capture has no separate note, the first 2 MiB become searchable in its body, stopping on a UTF-8 boundary. Existing imports retain their records on retry.

Build 144 and Scrollable returned the same 2,789 PDF text bytes and zero-byte OCR text by MCP Get and Read on the synthetic mixed backup. The PDF text SHA-256 was `01c6bc402c233b8ba67be706a6652dbe5598b4b7dba340d2da1f66c6a2256423`. The local regression fixture also read a nonempty OCR sidecar after backup and replication and found its indexed term. The PDF's original and thumbnail remain in their original attachment positions.

### Saved image text in Preview 321

MCP Get includes saved text from an image's body as a bounded plain-text section when there is no managed OCR attachment. The section has no file ID. Imported OCR continues to use its existing file ID and resource URI. A native Finder drop in the downloaded build saved a synthetic PNG containing **Letterpress study**. Fresh tool calls after app exit recovered that text and the exact original bytes. A separate packaged check recovered one reference's body, personal note, Like and Space ID together.

Build 144 accepted the same PNG through its public capture submit command. Its CLI Get and MCP Get each listed the original, with an empty context section list. A second synthetic PNG with the same words went through public `resurf file` with enrichment enabled. Get listed the byte-identical original and a colors sidecar, with an empty context section list. Scrollable's packaged OCR helper recognized the exact words in that PNG. These checks cover two CLI ingestion routes. The installed Build 144 GUI has no observed way to select a disposable vault. Native Build 144 Finder capture OCR remains unverified.

## Find context in Preview 65

The Build 144 helper and Scrollable returned the same projected OCR and extracted-text sections through CLI and MCP Find. The fixture used six images and one PDF from a disposable synthetic backup. One image carried 17 bytes of OCR and the other five carried empty OCR files. The PDF contained 200,000 bytes of synthetic Unicode text. Both helpers returned a 33,334-byte excerpt and marked the section truncated and the context incomplete. The MCP resource links returned identical complete text. Field names for internal attachment IDs, paths and revision metadata still differ.

Find context reads text through the existing managed attachment boundary. Missing or unsafe text files are marked unavailable. Each section has a 20,000-character limit and Scrollable also caps it at 256 KiB. The regression test checks a symlink pointing outside the vault and verifies that Find cannot read the target. The separate MCP Read limit stays at 1 MiB.
