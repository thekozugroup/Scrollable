# Updated and opened capture sorting

The public Resurf 2.16.0 build-144 helper and the downloaded Scrollable Preview 6 helper were exercised with explicit disposable pass7 vaults. The Preview 6 ZIP matched the SHA-256 published in GitHub release metadata. No application window was opened. [Preview 6 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.6)

| Check | Build 144 observation | Preview 6 observation |
| --- | --- | --- |
| Find by update date | Two newly saved notes sorted by creation order ascending and reversed descending. A later title edit moved the older note to the top for descending. A later pin moved the other note to the top. Creation dates stayed the same. | Explicit CLI sorts by updated and opened returned unsupported errors. |
| Repeated pin | Reapplying the same pin preserved the prior update date. | The released helper lacks sortable update dates. |
| Find by opened date | The two unopened notes stayed in creation order for both directions. Explicit non-interactive open returned `interaction_required`. | MCP opened sort returned a structured unsupported-sort error. |
| MCP find | Updated ascending returned the earlier update first and descending returned the later update first. Both opened directions selected the same unopened first item. The brief items in this probe did not expose dates. | Updated and opened were advertised but unsupported. |
| Search limit and display | Limit 1 showed one item, total 2 and a next cursor. Limit 201 returned `invalid_input`. CLI showed ISO UTC created and updated dates. Unopened items omitted the open date. | Existing lexical paging remained available. |

## Scrollable implementation

Schema v12 follows the v11 Space appearance migration and stores local history separately from capture content. Existing captures start with their creation date as the update baseline and no open timestamp. Actual changes to core capture fields, Space membership, and annotations update the history. Core-field comparisons and membership comparisons preserve timestamps for repeated no-op requests. Save and update responses read the persisted record after changes. Normal reads and search leave open history unchanged. Existing automatic due-item triage can advance the update date when it changes state.

Opening a native reader records a local open event without changing the update timestamp. Peek and previews skip the event. The Display menu offers Recently Updated and Recently Opened. CLI and MCP sort by either timestamp in both directions, with filters applied before pagination. Unopened captures follow dated captures and stay in creation sequence. CLI displays ISO UTC dates and omits absent opens. MCP exposes ISO date fields alongside existing raw fields.

The independent tests verify persistent history after reopen, real edits, duplicate pin/unpin and Space writes, side-effect-free ordinary reads, live ordering, cursor paging, and active versus all-state results. Reference behavior after a populated native open, exact tied-date ordering across clients, and interactive Display behavior remain unmeasured.


CSV export writes the update timestamp with millisecond precision. CSV import and replica apply restore the supplied update timestamp after writing capture content and relationships. Older records without an update timestamp use creation time for new captures and normal edit tracking for existing captures. Open history stays local and survives incoming updates. Replica revisions and their retry checks still track content changes independently of open history.

CSV and replica transfer preserve the updated timestamp in milliseconds. Open history is local to each Mac. Preview 7 reads earlier formats. Preview 6 uses a strict replica parser and does not understand the new updated timestamp on published records. Upgrade all peers before syncing a Preview 7 vault. The full database backup retains local open history.

## Resurf 2.16.0 CLI follow-up

The installed build 144 helper and Scrollable matched capture ID order in 24 grouped Find and List cases. The cases crossed two date fields, two directions and three scopes over cursor pages of disposable synthetic vaults. Tied dates used ascending capture IDs. Ascending open time put unopened captures first, and descending put them last. Scrollable applies that order in its grouped CLI while the native and MCP sort rules stay as documented above. Restart a history-sort cursor issued before this change at page one.

New 2.x vault imports retain `lastOpenedAt` in local history when supplied. Scrollable exposes it as `openedAt`. Earlier imports gain no timestamp from this change. The Rust regression verifies the imported milliseconds, tied order, tag filtering and paging.

Preview 81 also uses the existing Resurf import receipt for subsecond creation order in grouped Find and List. Three Build 144 notes saved within a single second exposed a difference between the reference creation order and Scrollable's import sequence. The grouped commands now use the receipt's original timestamp to order those captures. Native captures use their stored creation date and sequence. A vault without import receipts keeps the existing indexed sort. Restart a creation-order cursor if its results changed after updating.

## MCP history sorting in Preview 91

MCP Find now shares the grouped CLI ordering for Updated and Opened. Equal timestamps sort by ascending capture ID in either direction. Opened ascending places unopened captures first. Opened descending places them last. The ordered result fingerprint rejects a previous cursor when the order of its underlying results changes.

The live Build 144 check used a disposable nine-capture backup with controlled timestamps, exact ties, and three unopened captures. It covered Updated and Opened in both directions across active, deleted, and all captures, using two-item pages. Preview 90 matched six of 12 ordered walks. The Preview 91 implementation matched all 12, with no repeated or omitted IDs. The Rust fixture also checks a filtered one-item cursor walk and the existing Library and legacy ordering.
