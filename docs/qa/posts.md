# Multi-asset posts

The [Resurf social-posts guide](https://resurf.so/guides/social-posts) describes grouping several photos or videos from one post in one library tile. Scrollable's Media Capture review groups local files when **Group as one post** is enabled. Ordinary multi-file import continues to create separate captures. This work does not fetch social media.

## Store and agent API

Call `save` with `{title, kind: "post", attachments: [{path, kind}, ...]}`. Input order becomes the stored display order. The capture returned by save, read, and list has an ordered `attachments` array containing absolute managed paths and per-item kinds. Its legacy `file` field points to the first attachment. Existing single-file captures expose a one-element array with their capture kind. Each member also provides nullable `original_filename`. Local imports default to the input basename. Callers passing a generated temporary path can use `original_filename` on that member or alongside a legacy `file` input. Older vault rows keep null until a file is replaced.

On `update`, omitting `attachments` keeps the collection. An explicit array replaces it, and an empty array clears it. A legacy `file` update on a multi-file capture is rejected so it cannot inadvertently discard siblings. A collection supports up to 64 files. The store stages every file before writing the capture.

MCP `scrollable_get` provides a read URI on each attachment. Read position N with `scrollable://file/<id>/attachment/<N>`, with zero-based indexing. The original URI ending in `/attachment` still reads position zero. The same URI works with MCP `resources/read`, which returns native text or base64 blob contents and advertises the indexed URI template. The existing 1 MiB inline limit applies per file.

Vault backup preserves the entire collection. Replica peers need a build that understands multi-asset records. CSV cannot encode multiple attachments and the exporter rejects such an export before publishing its destination. Use a vault backup as the lossless transfer. The Resurf directory importer retains its single-primary-file limit.

## Verification

`cargo test --locked --test posts` checks ordered managed bytes, rollback, backup restore, local replica exchange and removal, CSV refusal, and MCP enumeration and reads with legacy URI compatibility. The publisher guide establishes grouping semantics. It does not establish attachment ordering or media extraction behavior in build 144.


For the native review and reader regression, run `scripts/test-media-capture.sh /absolute/path/to/built/scrollable`. The script reuses that helper and runs an in-process Swift harness against a disposable fixture vault. It verifies six separate captures with the review defaults, then reopens a grouped PNG, text, and PDF sequence in its reviewed order. It also checks native image and PDF loading and byte-for-byte preservation. Set `SCROLLABLE_TEST_TMPDIR` to use a verified local scratch root or `SCROLLABLE_SWIFT_CACHE` to reuse an existing local Swift module cache.

## Build 144 native media review

On 3 December 2026, starting with an empty active Library and 11 items in Trash, the running reference app's Create capture → Media → Add Files flow was exercised with two new synthetic PNGs. The file picker selected QA-blue.png followed by QA-amber.png. The review showed “2 files selected” with blue then amber previews, individual Remove buttons, Add Files, Copy all and Capture. No grouping control was exposed in that review's accessibility tree or visible panel.

Capture returned “2 saved to Inbox Images.” The Inbox showed two selected captures, QA-amber.png then QA-blue.png, and Library and Inbox counts were 2. This is evidence that this local two-file path creates two separate captures; it does not establish grouped social-post behavior. Both newly created captures were moved to recoverable Trash using the selected-items action. Inbox returned to 0 and Trash increased from 11 to 13. No existing capture or setting was changed.
