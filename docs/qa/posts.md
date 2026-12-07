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

### Media review receipt in Preview 319

The packaged Preview 318 file picker accepted one PNG and one PDF. The review showed the two basenames in order. Saving created exactly two captures and closed the review without a batch confirmation. Preview 319 labels the action **Capture** and shows **2 saved to Inbox**. **Show 2 in Inbox** opens Inbox and selects both new captures. A fresh MCP process reported each original basename and returned the original PNG and PDF bytes. The source fixture also verified that a retry aggregates successful capture IDs without re-saving a file from the earlier attempt.

The retained Build 144 test used two PNGs and displayed **2 saved to Inbox Images**. The Scrollable replay used a PNG and a PDF. The product-specific receipt wording, the remaining panel styling, and a controlled single Finder drop remain open. A private capture of Scrollable's review and receipt occupies 80 KiB. SHA-256 `d2e9ffd55f2a3b21c26e998dcc0c53a077c8c2828cc933c15ed1c0c5ca0091a7`.

### File source in CLI and MCP

Build 144's helper read the previously captured `Amber.png` from a disposable copy of a synthetic backup. CLI List, Find and Get and MCP Find summary and Get all returned `source.kind` as `file` and `source.fileName` as `Amber.png`. The reference also reported `inApp` in its source metadata.

Scrollable records the basename when Media Capture saves a picked file as its own capture. It keeps this source distinct from the editable title and the current attachment name. Schema 28 preserves the stored value in backups, replicas and CSV transfer. Captures saved before the change have no inferred file-picker origin. Grouped posts and generated screenshots keep their existing source handling.

The Library and File menu's **Import Files** picker uses the same provenance path. A native fixture imported two picked files, including a Unicode basename with a space, and then ran an unmarked import. CLI Get returned each picked basename and left the unmarked import without picker provenance. The same packaged Rust helper preserved the basename through a title edit in CLI Find and Get and MCP Find and Get. Build 144 evidence covers its Media picker. A separate Library import route remains unverified in Build 144.

### Finder drop and image text in Preview 320

The independently downloaded app opened a new disposable vault on macOS 27.2. One drag from Finder saved one image, showed **Saved to Inbox**, and raised the Library count to one. CLI Find returned that image from its recognized **Native Drop** text. A fresh MCP process returned the original 4,056-byte PNG with SHA-256 `4fc2c71b8349633e9e807bcba916370180e773fca3d8b6c4846e417721171179`.

A separate native test source sent one file URL per drag and received two accepted drops after dismissing the first receipt. Scrollable counted one capture after the first and two after the second. Both original files and search hits verified. Build 144's public CLI saved the first submission of those bytes and reused it when the request, item and attachment IDs changed. The Build 144 Finder duplicate behavior remains unverified. The native helper fixture also recognized a generated image within the three-second deadline. Larger images and a wider range of type sizes, languages and layouts remain open for OCR comparison.

## Build 144 public grouped-ingestion check

The installed bundle reported build 144 and its helper passed strict signature verification. The probe used a disposable copy of the empty synthetic vault and two locally generated 1×1 PNGs. It ran public `capture submit --request PATH --attachment-paths PATH --vault VAULT --json --non-interactive` and inspected the resulting user-visible capture files.

| Input | Observed result |
| --- | --- |
| One item with `content.kind: "post"` and two assets | Exit 2 and `invalid_input`. The error identified `items.[0].content.kind`. |
| Two ordered items with `content.kind: "asset"` and one singular `asset` each | Exit 0, two distinct capture IDs with sequence 1 and 2. Each capture was an image with one `original` file, ID `file_original`, with byte-identical input content. The two records had no source URL. |
| One link item pointing at an unreachable loopback URL | Exit 0, one link with the exact supplied URL and zero registered files. This checked plain link submission only. |

The publisher describes a separate social-media flow reached by saving a supported social URL and choosing media. It also describes that group as a stack of captures: new media from the same post can join it. A manually created stack also groups separate captures. Scrollable's local grouped post is one capture with ordered managed attachments. A single tile does not establish equivalence between those storage models. [Social posts](https://resurf.so/guides/social-posts) · [Stacks and posts](https://resurf.so/guides/stacks)

The public CSV guide accepts a `social` type and lists an export-owned `files_json` column. It supplies no authored multi-file example and instructs users to omit the export-owned JSON columns when building a CSV. It provides no observed directory-record mapping for grouped posts. [CSV format](https://resurf.so/guides/csv-format)

For implementation, the measured submit sequence can order a batch of captures, but it says nothing about ordering inside a grouped social tile. The repeated `file_original` ID is capture-scoped, so identity for those originals needs both capture and file ID. The observed local PNG records provide no source URL to preserve. Grouped social import would need a genuine exported example to establish where the parent URL, any per-asset URLs, member order and identities are recorded, and whether the assets live on one capture or on separate stack members. This check produced no such record, so the directory importer remains unchanged and rejects unsupported multi-primary records. No social request, asset redistribution, GUI, or disk mounting was involved.

## Local social-media save

The private app RPC `save_social_post {source_url, handle?, assets:[{path,kind}]}` takes an HTTPS post URL, an optional account handle, and 1–32 already-reviewed local assets with absolute paths. Kinds are `image` (PNG, JPEG, GIF, WebP) and `video` (recognized MP4 or MOV header). The total input is limited to 256 MiB. Place all files directly in one private scratch directory before calling the RPC. On macOS and other Unix systems the directory must be owned by the helper’s effective user and grant no group or other permissions. A fresh directory with mode `0700` satisfies this requirement. Each input is opened relative to the same directory descriptor with nonblocking and no-follow flags. The helper rejects FIFOs, symlink leaves and multi-directory batches. This RPC currently requires Unix. The helper snapshots bytes into the vault, checks the format signature and image dimensions, and does no fetching or media decoding. The caller is responsible for reviewing the selected files and their provenance. A file path or media signature cannot prove that an asset came from the supplied post.

The accepted URL shapes are X/Twitter `/<handle>/status/<decimal-id>`, Instagram `/p/<code>/` and `/reel/<code>/`, Threads `/@<handle>/post/<code>` on threads.com or threads.net, and Pinterest `/pin/<decimal-id>/`. Shorteners, arbitrary domains, credentials, ports, and other routes are rejected. Query and fragment are discarded, and recognized host aliases are normalized. Each saved capture stores a canonical URL and preserves the original filename. Account handle names the stack when provided at creation.

The result is `{post_id, stack_id, capture_ids, added, reused}`. `post_id` is a platform-qualified post ID. `stack_id` is null for a singleton. `capture_ids` follows first occurrence in request order for distinct byte digests, and the two counts refer to that list. Read the whole stack in display order using `stack_selection {stack: stack_id}`. Existing stack members stay in order. New members append in request order within each transaction. Trashed matches are reused without restoration. A user-removed member stays removed. If the original stack was deleted or promoted, a repeat of existing media still reuses it, and a request containing new media fails atomically.

The native link draft can pass `metadata: {title?, body?, tags?, spaces?, triage?}` when saving its photos. These fields apply to newly added captures. Existing matches keep their edits. The Rust helper validates the metadata in the same transaction as the files and Stack.

An immediate SQLite transaction commits identity, captures and stack membership together. The files are synced before the transaction and staged files are cleaned on handled failure. A hard process termination before commit can leave unreferenced managed files, as with other single-file saves. Retry remains safe at the database level.

The private tables are provisioned atomically on first use and do not consume a `user_version` migration slot. A database backup preserves both the index and stack. Replica and CSV transport the captures through their existing pathways, but neither transports stack membership or the social identity index. Recapturing a copied post in those vaults may therefore create duplicates. Cross-device stack and post identity reconciliation is outside this local RPC.

## Chromium to macOS review

The Chromium popup can inspect the active, user-selected X permalink and offer a separate photo review. The native sheet takes the canonical post and an ordered list of allowed CDN photo URLs. It offers **Save Link** and **Save Photos** and makes a CDN request only after Save Photos. Downloading uses an ephemeral session without cookies or redirects. The app limits each file to 32 MiB, the entire post to 128 MiB, and hands the Rust helper a batch of files in one private task directory. Normal link capture is always available.

Synthetic fixtures cover browser discovery, dispatch and encoding, native route validation, and the Rust batch's ordered storage, replay, rollback, local backup recovery and filesystem boundaries. Live Chromium handoff, site video and Safari social inspection remain open.

[Paired Preview 19 test](reference-social.md) saved a real public X post in both native apps. Each created one named stack with three ordered images. Scrollable was opened with the ordered media URL route. Its Chromium source now requests the original rendition from validated X image URLs. Discovery from a real X tab and direct detection on a pasted link remain open.

## Native pasted-link capture

When the user saves one supported X permalink, Scrollable checks the public page for numbered photos. This check sends the permalink to X without cookies, uses a bounded HTML response, and parses it without running page code. A valid photo group offers **Save Photos**, **Save Link**, and **Back** in a standalone window. Back preserves the draft and Close discards it. Remembering the choice sets the default for later links. **Settings → General → Social link capture** changes that default. Unsupported pages, a missing photo group, or an unavailable page follow the ordinary link path. Multiple pasted or dropped URLs follow the batch link path.

The native fixture exercised cancellation, a vault change while discovery was pending, draft metadata, and a remembered photo choice. The discovery fixture also verified the three original CDN URLs from the public NASA Hubble post. [Reference and candidate comparison](reference-social.md)

When a submission contains both reused and newly saved photos, the receipt opens the first new photo in reviewed order. The Rust fixture verifies a reused first photo followed by a new one, and the Swift fixture verifies the receipt targets the new ID. Receipt actions apply to the displayed capture.
