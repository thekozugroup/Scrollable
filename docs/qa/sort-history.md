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
