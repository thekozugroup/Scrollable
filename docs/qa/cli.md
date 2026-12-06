# CLI compatibility with Resurf build 144

## Measurement

Used the bundled helper from Resurf 2.16.0 (144), which reported CLI 2.0.0. The comparison used public help, exit status, and command output. All probes supplied an explicit disposable vault path and used non-interactive mode. The initial empty directory returned `vault_invalid`. A copy of the existing synthetic QA vault manifest let the helper initialize capture data from a synthetic text file. File creation used `--no-enrich`.

| Surface | Build 144 observed | Scrollable |
| --- | --- | --- |
| `file PATH` | Copied the text file, assigned tags and an existing Space, and returned `capture.create`. A missing Space was rejected. | Copies a regular file into managed storage. Supports title, repeatable tags and spaces, and explicit `--create-spaces`. File kind uses extension. |
| `capture list`, `list` | Returned capture summaries and a page with total, returned count, and next cursor. | Returns summaries with matching page fields. Supports repeatable type, tag, and space filters, pin, triage, lifecycle, created order, and path output. Type filters match any supplied kind. Tag and space filters require all supplied values. |
| `capture get`, `get` | Returned results in input order. A missing ID returned a failed item and a nonzero exit. `--require-all` omitted all results on failure. | Returns results in input order. In structured output, `--include content` includes note text. `--include context` includes saved media text and other context. `--compact` keeps explicitly requested content and omits comments. |
| `capture update`, `edit` | Pinning and tag addition persisted. The helper accepted `archived` but reported `inbox` on the fixture. | Maps pinning to favorites and `archived` to `archive`. Supports title, source URL, triage, and additive or subtractive membership changes. `later` schedules 24 hours ahead. |
| `comment add` | Saved the comment and returned it with the capture. | Uses the existing annotation store. |
| `comment list` | Public help exposed only `add`. The explicit list probe was rejected. | Scrollable extension. Returns comments in creation order and excludes highlights. |
| `space create`, `space list`, `spaces` | Repeating a create by name returned the existing Space. | Returns created or existing outcome. Space records use names as identifiers. |
| `tag list`, `tags` | Returned a list of tag names. | Returns stored tag names. |
| `vault stats`, `stats` | Reported capture, pin, deletion, tag, and Space totals plus counts by capture type. | Exposes the same aggregate keys from the selected store. |
| `capture search`, `search` | Returned word matches and a status for optional semantic search. | Returns word matches from the existing full-text index. |
| `vault list`, `vaults` | Returned the registered vault list, which was empty for the disposable setup. | Reports the explicit path if it contains a Scrollable database. Does not create or discover vaults. |

## Output and limits

The new grouped commands and aliases use the `scrollable.cli/v1` JSON envelope. The reference helper used `resurf.cli/v1`. Capture IDs, cursor tokens, local paths, and detailed metadata are native to each app. Existing `find`, `read`, `note`, `link`, `rpc`, and MCP output and permissions keep their prior contracts.

The compatibility surface requires `--vault PATH`. It accepts JSON output and attachment paths. Grouped Get, Find and List also accept Markdown. Grouped Find and List support updated and opened sorting. Cursors bind to the query and ordered results. [History sorting](sort-history.md#resurf-2160-cli-follow-up)

### Markdown note creation

`capture create` accepts `--body TEXT` or `--stdin`, an optional title and description, source URL and application, repeatable tags, and existing Spaces. It uses the shared Rust note transaction. With the same synthetic multiline Markdown, build 144 and the Scrollable source build returned the same fallback heading, description, note type, source app and URL, tag, Inbox state, and one Space. Get returned the same Markdown bytes. Both rejected an unknown Space with `not_found` and exit 3. IDs, the raw response and default source attribution remain product-specific. The existing `file` and `note` commands retain their outputs.

A later replay found differences in the fallback. Build 144 removed inline emphasis, link destinations, and inline code markers, collapsed repeated whitespace, and truncated after 80 characters plus an ellipsis. It derived no title from a leading fenced code block, empty heading, or horizontal rule. With an explicit blank title, it saved an untitled note. Scrollable's grouped command strips leading heading markers, keeps inline emphasis, and takes up to 120 characters. It rejects an explicit blank title. The legacy `note` command requires a title. These cases used synthetic stdin input and disposable vaults. Native title presentation remains a separate comparison.

Preview 159 derives titles for new notes in the Rust store. The grouped and legacy CLI commands matched Build 144 on 25 title cases, including emphasis, link labels, tasks, image-only lines, code fences, explicit blank titles, Unicode truncation, and the reference's CRLF handling. Both candidate commands preserved the complete Markdown bytes. The legacy command continues to return raw JSON. MCP uses the same derivation, and the native draft omits its title when the field is blank on a new URL-free note. The native Build 144 editor comparison remains open.

### Markdown capture reads

`capture get` and `get` accept `--md` or `--format md`. Note content is included by default. `--include context` adds file resources, annotations, and stored text sections. An ordered batch keeps failed items in place. Mixed results exit 6, all missing exits 3, and `--require-all` exits 3 with its diagnostic on stderr before printing any captures.

Seven paired runs used two synthetic Build 144 notes imported into a disposable Scrollable vault. They covered default content, reverse order, full context, compact with explicit content, mixed results, all missing, and require all. The comparison matched exit codes and Markdown after accounting for product-specific deep links, resource schemes, attachment paths, and comment IDs and provenance.

### Markdown List and Find

`capture list` (`list`) and `capture find` (`find`) accept `--md` and `--format md`. Find includes matching fields, excerpts, first-page refinements, and optional context. A filtered empty first page can report how many word matches existed before applying the type, tag, Space, triage or pin filters. The count retains the requested lifecycle scope. The Markdown output uses the same ranked page and cursor as JSON. Legacy unflagged `find` still returns its existing array.

The paired three-note fixture covered browsing, creation ordering, lexical search, text context, filtered and unfiltered empty pages, errors and two cursor continuations. The 16 projections compare Markdown after normalizing local cursor values, resource schemes, file paths, and Space identifiers in detailed sections. Each helper reports its supported search fields and meaning availability. The test checks exit codes and output stream for errors. It leaves structured Find alternatives and exact diagnostic wording open.

### Ranked Find alternatives

Build 144 and Preview 82 return a count and up to three ranked samples when the first filtered page has no matches and the query has results before those filters. The primary page stays empty. Ten paired JSON cases used eight imported synthetic notes and exercised type, pin, tag and Space filters, requested context, sort order, ordinary hits, empty queries, and lifecycle scope. Text samples matched capture ID, order, match field, excerpt, tags and Space names. Browse-only matched the count and sample size. Browse sample order and the active-only text-search restriction remain open. [MCP observations](../reference-mcp-inventory.md#resurf_find)

### Find lifecycle in Preview 85

Build 144 and Scrollable reject a nonblank Find query with `--deleted` or `--all-states`. This includes punctuation, a named color or a hex query passed as text. Structured CLI output returns `invalid_usage` with exit 2 and a hint to omit the query or drop the state filter. Markdown, path output, and the grouped command without an output flag put the diagnostic and hint on stderr. Omitting the query or passing only whitespace allows browsing. Active-state text matches continue to work. The legacy local `find --scope trash` command and internal store queries still support Trash text search.

The paired CLI check matched exit codes and error details, or compared the seeded result and the total for successful requests. It covered 14 cases, including an out-of-range limit, an invalid cursor with a deleted query, explicit creation order, and all three human-facing output paths. The MCP comparison checked nine corresponding projections. [MCP Find evidence](../reference-mcp-inventory.md#resurf_find)

A second fixture exercised populated browsing. Both CLI and MCP returned the same six deleted captures in order. Both apps returned the same nine all-state captures. One descending pair with identical creation timestamps remains in a different order. Ascending order matched for that pair.

### Imported creation-time ties

Build 144 sorts captures with identical creation timestamps by ascending capture ID in both directions. Preview 89 applies that tie-breaker to imported captures and keeps subsecond precision. Native captures retain their creation sequence. Restart a creation-order cursor if the update changes the ordered results.

The comparison used two disposable copies of a nine-capture Build 144 backup. The first kept the original saved dates. The second assigned every capture the same creation timestamp. Both helpers matched all 36 ordered projections from CLI Find and List and MCP Find. The checks covered ascending, descending, active, deleted, and all states. The independent Rust fixture also follows one-item CLI pages through both a subsecond boundary and an exact timestamp tie.

### Versioned capture updates

`capture get ID --json` includes the Scrollable vault revision. `capture update ID --if-version N` uses that revision with the shared Rust write transaction. The command can update description, source URL and app, and quote attribution along with the existing organization fields. In the paired test, both helpers saved the same description, source app, pin and tag on an imported synthetic note and returned the same preserved body. Stale revisions failed with `conflict`, exit 5, and the expected and current version values. The rejected change left the saved description intact. Build 144 stayed at version 1 after the write. Scrollable advanced from 2 to 3. Preview 150 matches Build 144 when the structured CLI clears a title or trims a replacement. Update, Get, Find, Search, List, MCP Get and MCP Find omit the cleared title. The saved note body stays available. The local replica regression verifies that an untitled capture can be delivered into a fresh vault.

In the Preview 155 follow-up, Build 144 accepted a second title edit using revision 1 after the first edit left revision 1 in place. It rejected an expected revision of 0 with `conflict`, exit 5. Scrollable advanced its revision after the first edit and rejected reuse of the initial revision with `conflict`, exit 5. It retained the first title. Both ran against disposable copies of the same synthetic note. Scrollable keeps its revision check so a writer cannot overwrite a newer edit with a stale revision.

### Missing selectors in Preview 274

Structured Find and List match Build 144's missing-tag suggestion and missing-Space message. Both use exit 3 and leave stderr empty. A disposable-vault comparison matched eight CLI errors and four MCP Find errors for an unregistered name and a blank selector. Rust Anything 5.1.1 also matched all four expanded successful read projections from a fresh imported note. Complete read envelopes and conflicting filter flags still differ. Scrollable accepts the native `post` kind.

## Verification

### Repeated and conflicting pin filters

Grouped Find and List and their short aliases accept repeated copies of either pin filter. Supplying both filters returns exit 2 and `invalid_usage` in JSON. Text formats put the diagnostic on stderr. A paired disposable-vault run matched 72 Build 144 cases across flag order, output format, and command spelling. The comparison checked status, JSON error payloads, and text diagnostics after normalizing the program name. Other conflicting filters still need separate comparison.

### Repeated and conflicting lifecycle filters

Find and List accept repeated copies of the same lifecycle flag. Distinct lifecycle flags return exit 2 and name both flags in order. Explicit `--json` emits an `invalid_usage` error. The default, Markdown, path and `--format json` invocations send this parser error to stderr. The paired replay matched 144 cases across grouped commands and aliases, including the active and deleted capture IDs returned by repeated flags. Diagnostics use the invoked program name.

### Triage filters in Preview 285

Build 144 Find and List use the last `--triage` occurrence, including `--triage=value`. They accept `inbox`, `later`, and `archived`. An invalid earlier value has no effect when a valid value follows. An invalid final value returns exit 2 and lists the three accepted statuses. Find and List use different diagnostic messages. Preview 285 matches this behavior for the grouped commands and short aliases. The update command continues to accept `archive` as an alias, and stored archive state keeps its existing representation. The paired replay matched 320 invocations across grouped and alias commands, two JSON spellings, Markdown, path output, and default output. Success checks compared counts in JSON and successful execution in text modes. Failure checks compared exit codes, output channels, and exact diagnostics with the program name normalized.

### Type, tag, Space, and ordering options in Preview 287

Build 144 accepts both `--flag value` and `--flag=value` for the type, tag, Space, match mode, sort, and order options. Repeated type, tag, and Space values accumulate. Repeated match mode, sort, and order use the last value after validating each occurrence. A parser error goes to the JSON envelope with `--json` and to stderr with the other tested output modes. An empty inline argument gives a missing-value error. A queryless Find converts relevance to creation order. Semantic and lexical relevance ordering for a text query is a separate comparison.

The replay created three synthetic notes, two tags, and two Spaces in an empty Build 144 vault, then imported the same capture IDs into Scrollable. It ran 1,568 invocations across the grouped commands and short aliases, explicit JSON, `--format json`, Markdown, and default output. It compared ordered capture IDs in successful structured results and exit status in successful text modes. Failures compared status, channel, message, details, and suggestions, with program names normalized. Preview 286 matched 343 projections. The Preview 287 candidate matched 1,538, including all grouped and explicit-format cases. The remaining 30 cases use the older bare `find` path, where valid raw JSON remains available for existing scripts and some invalid filters differ from Build 144.

### Bare Find filters in Preview 289

The bare `find` path now uses the shared type, tag, Space, sort, and order validation. Repeated type and Space values match any, and repeated tags match all. Sort and order options validate each occurrence and use the last supplied value. Missing selectors and invalid values follow the grouped command's error text and exit codes. Successful bare queries still return Scrollable's raw capture array, including with `--preference` and a text query in `--scope trash`.

Repeating the 1,568-case filter replay with new synthetic records reproduced the prior 1,538 matches in Preview 288. The Preview 289 source build matched all 1,568 projections. Bare successes were checked for successful execution. The dedicated Rust regression verifies result membership and the raw capture shape. Complete output equivalence and text relevance scores remain outside this replay.

`cargo test --test cli_compat --test mcp_cli --test library_scale --test organization` covers explicit vault targeting, attachment copy, membership changes, aliases, comments, stats, partial failures, cursor progression, and legacy output. The complete Rust suite and release results are recorded in [working.md](../../working.md).

## Reproducible Build 144 JSON read comparison

Preview 201 repeated the four-case replay against the installed Build 144 helper on separate copies of one synthetic note. Rust Anything 5.1.1 matched both Find projections, List and Get. No complete candidate response matched. Build 144 matched all four complete responses on this self-replay.

Use [the runner](../../scripts/replay-cli-parity.py) with Rust Anything 5.1.1 and two explicitly selected **synthetic** vaults. Both fixtures must contain the same capture ID and content. The runner copies them into its scratch directory, invokes both helpers with explicit vault paths, and removes the copies and private recordings when it exits. Its stdout contains counts, equality results and SHA-256 digests. Keep the scratch directory outside the checkout and cloud sync.

```sh
python3 scripts/replay-cli-parity.py \
  --rust-anything "$RUST_ANYTHING" --reference "$REFERENCE_HELPER" \
  --candidate "$SCROLLABLE_HELPER" --reference-vault "$SYNTHETIC_REFERENCE" \
  --candidate-vault "$SYNTHETIC_SCROLLABLE" --scratch "$SCRATCH" \
  --query "$MATCH_QUERY" --empty-query "$EMPTY_QUERY" --capture-id "$CAPTURE_ID"
```

The four cases are a known find, an empty find, a one-item list, and get by ID. The runner records and replays raw output, then repeats the procedure with an expanded projection. It checks the reference against its own recording and exits nonzero if any expanded candidate case differs. A raw mismatch remains diagnostic. [Rust Anything record and replay](https://rustanything.ai/docs/whole-apps/record-replay)

The public Preview 208 helper matched all four expanded projections in a fresh Rust Anything 5.1.1 run against installed Build 144 using the same one-note fixture. Build 144 matched 4/4 raw responses on self-replay. Preview 208 matched 0/4 raw responses. The cases establish the recorded read assertions and leave complete response compatibility open.

The Preview 268 source helper repeated that result on a newly created synthetic note in a disposable Build 144 library. Scrollable imported the same capture and matched both Find projections, List, and Get. It matched 0/4 full responses. Build 144 matched 4/4 on raw self-replay.

The Preview 125 helper matched all four projected cases in a fresh Rust Anything 5.1.1 run against the installed Build 144 helper. The Build 144 helper matched all four raw cases on self-replay. Scrollable matched zero complete envelopes. On this fixture, the Build 144 Get and List public responses both reported `inbox`, while the backup's `state.archivedAt` was populated. Scrollable imported the backup as `archived`. The replay projection excludes triage.

A fresh note in a separate disposable Build 144 vault reported `archived`, `inbox`, `later`, and `inbox` after four public update calls. Its saved `state.archivedAt` was present only when archived. The current import rule follows the saved state. This fresh run did not reproduce the older backup discrepancy.

| Replay | Reference | Scrollable |
| --- | ---: | ---: |
| Raw | 4/4 | 0/4 |
| Expanded | 4/4 | 4/4 |

| Expanded case | Shared SHA-256 |
| --- | --- |
| Find match | `368b2e299f2220e0f30db808c431c6a3dac1aede4d22e6330a02b8640925c545` |
| Find empty | `91dc59d381a980717e157b53a6a2a0473d4d8c7a710a4069f7904ac25e93cfef` |
| List one | `af74e9ea0a37ee6608c61391f1e58c66b8da5c61f0ed8bdc9d8e67efe97b2124` |
| Get one | `b8d109091b5218fe1366f22416b539358ecfdc966eccf8fff350cb64c125d84e` |

Explicit JSON reports case-insensitive tag and space name resolution, validates unavailable and ambiguous selectors, and computes find refinements across all matches before paging. Build 144's list accepts any of the specified spaces. Find defaults to any space and all tags, with explicit any/all overrides. Find and list accept compact; get keeps explicitly requested note/context in compact output. Imported capture creation times retain source precision from the import receipt. A separately labeled `sourceUpdatedAt` represents the recorded import source, independent of subsequent local changes.

Remaining raw differences include Scrollable's schema and URIs, vendor IDs and provenance, local source metadata, note sidecar file counts, and update/open timestamps for which there is no live local field. Scrollable exposes its own attachment IDs and author IDs. Search ranking and snippets derive from local data, and localized meaning diagnostics differ. The observed lexical cases supplied no confidence values. Semantic confidence and updated/opened sorting remain unavailable.

### Preview 21 replay

Rust Anything 5.1.1 ran the four cases against a disposable single-note build 144 vault and its import in the downloaded Preview 21. The find queries were `synthetic` and `zzqa-unmatched-144`. All four expanded projections matched. The raw comparison matched 0/4, and build 144's self-replay matched 2/4. The tool archive was verified against its published SHA-256. The vaults, executable and recordings were removed after the check.

## Capabilities and pin aliases

The [CLI inventory](../reference-cli-inventory.md) specifies vault-free capabilities discovery and the `capture pin ID` and `capture unpin ID` leaves. This implementation used the inventory as its sole reference. No reference helper or vault was accessed for these commands, and the inventory did not measure a raw pin/unpin response.

Scrollable `capabilities --json` returns its own versioned envelope with command paths, syntax, output formats, aliases, and vault/write requirements. It opens no vault and rejects unrelated flags. The advertised tree covers working Scrollable commands. For find, the syntax distinguishes the structured JSON and legacy array paths.

Both pin aliases require an explicit existing vault and use the same update operation as `capture update`. A successful response carries the updated capture in the Scrollable envelope. A missing or invalid argument exits 2 with `invalid_input` when JSON is requested. An unknown capture exits 3 with `not_found`. Tests cover discovery without vault creation, unsupported capability arguments, pin and unpin persistence, and invalid requests that preserve the capture.

## Preview 8 bundled-helper check

The actual Preview 8 helper from the candidate app had SHA-256 `556ac893b6b2411dd74b7aa1166e66d7eba9eb00c1f419df1e0a1357620e1fe4`. The local Preview 7 release bundle reported build 7 and its helper matched the previously recorded SHA-256 `8a6e90fca528c8b12844e0202efec49f245c108ede6c127793a5eb6730908b45`. Each Scrollable helper imported the same single synthetic note into its own disposable vault.

### Build 144 availability and historical comparison

The mounted helper exceeded the 8-second timeout during the **first direct find preflight**, using explicit synthetic vault, JSON and non-interactive arguments. It emitted zero stdout and stderr bytes. The process group was killed and reaped. The live build 144 run ended before Rust Anything could record or replay it. No retained build 144 recording workspace was available for this run. Preview 8 independently matched the recorded expanded SHA-256 values above for find match, list one, and get one. The tested empty query produced zero hits and matched Preview 7, but its projection digest differs from the historical digest. The projection includes the query text.

### Preview 7 to Preview 8 replay

Rust Anything 5.1.1 recorded the local Preview 7 release helper and replayed both bundled helpers using the single-note fixture. Cases were matching find, empty find, one-item list, single-ID get, and partial get with one missing ID. Both helpers used `--format json`. Each recorded command had an 8-second helper timeout and each Rust Anything phase had a 30-second process-group timeout.

| Replay against Preview 7 | Preview 7 self-replay | Preview 8 |
| --- | ---: | ---: |
| Raw | 4/5 | 1/5 |
| Expanded | 5/5 | 5/5 |

The expanded replay used the standard four-case projection and, for partial get, compared command, success flag, error code and ordered item IDs/statuses. Both helpers exited 6 for partial get and 0 for the other four cases. Raw replay is byte-sensitive and the Preview 7 self-replay already differed in one case. The table establishes agreement on the selected fields and exit codes.

## Preview 9 live public read replay

Rust Anything 5.1.1 ran the checked-in read runner against the responsive build 144 helper and the downloaded Scrollable Preview 9 bundle (bundle build 9, bundled helper SHA-256 `1f29619129aaa95a6b1d18ef7609cfa52093464363570c104fd755cb3ea7084f`). The reference vault was a disposable copy of the single-note synthetic fixture. Preview 9 imported that fixture via `resurf_import`. Both runners exited 0 using public commands with explicit vault paths.

| Replay | Build 144 self-replay | Preview 9 |
| --- | ---: | ---: |
| Raw | 4/4 | 0/4 |
| Expanded | 4/4 | 4/4 |

| Expanded case | Shared SHA-256 |
| --- | --- |
| Find `Synthetic` | `368b2e299f2220e0f30db808c431c6a3dac1aede4d22e6330a02b8640925c545` |
| Find `zzzznomatch` | `8e9952505b8b820bd383f79ee6e94f30b24e2592a52c62d610f83ac117af0780` |
| List one | `af74e9ea0a37ee6608c61391f1e58c66b8da5c61f0ed8bdc9d8e67efe97b2124` |
| Get one | `b8d109091b5218fe1366f22416b539358ecfdc966eccf8fff350cb64c125d84e` |

The live empty-query result matches the Preview 8 check that used the same text. The earlier historical digest used a different query. The separate stateful replay also passed. [Pin lifecycle replay](organization-replay.md)

## Preview 10 signed-candidate replay

The final app reported bundle build 10 and passed `codesign --verify --deep --strict`. Its bundled helper SHA-256 was `ade651068687a24271fa3eadf204411b7c354191ca1dfdb26cb54ddc85b9d7d8`. Rust Anything 5.1.1 reran the checked-in read script against live build 144 using isolated copies of the same synthetic note and its Scrollable import. Both the matching `Synthetic` query and the empty `zzzznomatch` query were repeated. The runner exited 0 and all four expanded SHA-256 digests matched the Preview 9 table.

| Replay | Build 144 self-replay | Preview 10 |
| --- | ---: | ---: |
| Raw | 4/4 | 0/4 |
| Expanded | 4/4 | 4/4 |

A separate raw Get confirmed a material Space identity difference. Build 144 puts a Space ID in `data.items[].capture.spaceIds`, while Preview 10 puts the Space name there for this imported note. A caller that persists this field as an opaque, rename-stable identifier cannot treat the schemas as interchangeable. The expanded read projection omits this field. The pin lifecycle projection resolves Space membership by display name. [Preview 10 pin lifecycle](organization-replay.md#preview-10-signed-candidate)

## Triage readback in Preview 10

Three state changes were sent to the public CLIs against disposable vaults. Both accepted `later`, `archived`, and `inbox`. Get returned `later` and `inbox` in both products. For the archived capture, build 144 returned `archived` and Preview 10 returned `archive`. This measures the public response spelling. Reminder scheduling was outside this test.

## Preview 11 signed-candidate replay

The candidate from source `7ca6a37` reported bundle build 11 and passed strict deep signature verification. The bundled helper SHA-256 was `21a690d62737c3a65fe8bd47018ccf791f91ea9b28738b58485270593c148e3f`. Rust Anything 5.1.1 replayed the four public read cases against live build 144 and the matching Preview 11 import. The runner exited 0. All four expanded digests matched the Preview 9 table.

| Replay | Build 144 self-replay | Preview 11 |
| --- | ---: | ---: |
| Raw | 3/4 | 0/4 |
| Expanded | 4/4 | 4/4 |

The raw reference self-replay also differed in one case. The expanded results establish agreement on the projected behavior. A separate MCP check on the same bundled helper confirmed that an emitted Space ID still selects the intended Space after rename. Archived captures returned `triage: "archived"`, and both `archive` and `archived` accepted as find filters produced the same three matches. [Preview 11 membership and pin checks](organization-replay.md#preview-11-signed-candidate)

## Preview 12 signed-candidate replay

On December 3, 2026, the checked-in read runner used Rust Anything 5.1.1 against build 144 and the signed Preview 12 helper. The supplied release source identifier was `4931e1336fa396a7311569592a7d94f6353f09df`; the candidate app reported bundle build 12 and passed `codesign --verify --deep --strict`. Reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. Candidate helper SHA-256: `e5d603c2f12ab075b69d76ee18dd0d5657fd9791bd2284a97b469092413f619d`. The runner used explicit disposable vault copies; the candidate fixture was imported from the synthetic reference copy.

| Replay | Build 144 self-replay | Preview 12 |
| --- | ---: | ---: |
| Raw | 4/4 | 0/4 |
| Expanded | 4/4 | 4/4 |

All four projected digests matched the Preview 9 table: matching find, empty find, one-item list, and get. The runner exited 0. This comparison covers the projected fields only; raw envelopes differ. [Preview 12 pin lifecycle](organization-replay.md#preview-12-signed-candidate)

## Preview 13 signed-candidate replay

The checked-in runner and Rust Anything 5.1.1 tested the signed Preview 13 bundle (build 13; strict deep signature verification passed) against live build 144 using disposable matching synthetic vaults. Candidate helper SHA-256: `abad088d81aca7de250397a2ba8bdd75222f30e5b0df7df1241b92aa3d719fc8`; reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. The runner exited 0. Reference self-replay was 4/4 raw and 4/4 expanded; candidate was 0/4 raw and 4/4 expanded. The four projected digests match the Preview 9 table. Raw envelope compatibility remains unestablished. [Pin replay](organization-replay.md#preview-13-signed-candidate) · [Attachment check](mcp-attachment-metadata.md#preview-13-packaged-check)

## Preview 14 signed-candidate replay

The checked-in Rust Anything 5.1.1 read runner exited 0 against build 144 and signed Preview 14 (build 14, strict deep signature verification passed), using disposable synthetic vault copies. Reference self-replay passed 4/4 raw and 4/4 expanded; Preview 14 passed 0/4 raw and 4/4 expanded. All four projected digests match the Preview 9 table. Candidate helper SHA-256: `af5f30b56fd4a3f708b732aecf54ded2f6ea4113cfd359e7d2e1a07348622dba`; reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. Raw envelopes differ. [Pin replay](organization-replay.md#preview-14-signed-candidate) · [Attachment check](mcp-attachment-metadata.md#preview-14-packaged-check)

## Preview 15 signed-candidate replay

Rust Anything 5.1.1 ran the checked-in read runner against build 144 and the signed build 15 bundle, which passed strict deep signature verification. Reference self-replay passed 4/4 raw and 4/4 expanded; Preview 15 passed 0/4 raw and 4/4 expanded, with all projected digests matching the Preview 9 table. The runner exited 0 on disposable synthetic vault copies. Candidate helper SHA-256: `0ff14278861b8e99884f402c8712a7b060d305281954ef62e507f4ade07afb29`; reference helper SHA-256: `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. Raw envelopes differ. [Pin replay](organization-replay.md#preview-15-signed-candidate) · [Packaged handoff](agent-handoffs.md#preview-15-packaged-handoff)

## Preview 17 signed-candidate replay

Rust Anything 5.1.1 replayed public Find, empty Find, List and Get requests from build 144 against the helper in the downloaded Preview 17 app. Reference self-replay passed 4/4 on raw and projected output. Scrollable passed 4/4 on projected output, and all four raw envelopes differed. Candidate helper SHA-256 is `ca543c0493ee1936bd1e1b9e96d51984d9cc6fde51c3c4c099f80f21181110fb`; reference helper SHA-256 is `37cbb52e149c1f7dc67f8100282b5a8ba5b38f944180c7e1d9a666ed02dbeb1a`. [Pin replay](organization-replay.md#preview-17-signed-candidate)

## Preview 51 historical replay

The mounted Build 144 helper timed out on its first direct Find call and returned no bytes. A separate six-second Get with the installed Build 144 helper also returned no bytes. Both commands used the explicit synthetic vault. The run then used the published expanded SHA-256 baselines from Preview 9's live Build 144 comparison. Rust Anything 5.1.1 replayed the four digest checks against the downloaded Preview 51 helper. Find for `Synthetic`, the negative Find control, List, and Get all matched (4/4). This checked historical projections and produced no new live raw comparison. The temporary tool, vaults and recordings were removed.

## Index status and rebuild

Build 144 initially reported a missing local automation cache in a disposable profile. After saving one note, it reported one live capture and one missing index entry. Rebuild populated the cache. Status then showed one indexed capture and zero missing, stale, or orphaned entries. An edit made its stored entry stale until reconciliation.

Scrollable keeps the word index inside the vault and updates it with each save. The two CLI commands require an existing vault. `index status --json` opens the database read-only and checks row coverage, saved reader text and tag mappings. Its `sizeBytes` measures pages used by the derived indexes. `index rebuild --json` reconstructs both full-text tables and tag mappings in one transaction and returns the rebuild time. The status reports that time after a successful manual rebuild. Status compares row coverage for the contentless capture index. It cannot detect every wrong term inside an entry with the correct row ID. Search by meaning is outside this command.

A paired live CLI check matched nine status fields after rebuild and recovered the same synthetic note through Find. A Rust fixture removed a capture index row, changed an indexed article, added an orphan and removed tag rows. It verified that a forced failure rolled back the rebuild and that a subsequent successful rebuild recovered metadata, article text, tags and search in Trash. The source capture was unchanged. A repeated rebuild and a later metadata edit also passed. [SQLite FTS5 recovery commands](https://www.sqlite.org/fts5.html#the_delete_all_command)

## Current vault identity

Build 144 returned the vault ID, name, path, schema version and `custom` environment. A folder rename preserved the reference ID and name. It accepted a symlink and reported the symlink path. An absent directory returned exit 7 and `vault_unavailable`. An existing folder without a vault returned exit 1 and `vault_invalid`.

Scrollable's `vault current` supports an explicit path and the `SCROLLABLE_VAULT` environment variable. With both supplied, the explicit path wins. It returns the vault’s resolved path, its schema, and a stored ID and name. A symlink and its target therefore report the same path. The first app or write-capable helper open upgrades a prior vault to schema 23 and assigns its identity in one transaction. Rename and backup preserve that identity. Independently created libraries receive different IDs. A copied library and its original have the same logical ID, so the canonical path is also needed to target a particular copy.

`vault current` opens the database read-only and never creates a vault. A pre-upgrade vault needs to be opened with the current app or helper before it has an ID. Preview 57 and earlier cannot open a vault after it upgrades to schema 23. JSON includes the selected identity and echoes the request ID. The pretty and Markdown flags return the name, ID and path as text.

## Capture open and reveal

Build 144 opened a synthetic note and returned an `opened` action with its capture URI. Reveal returned the path to its per-capture folder. With `--file primary`, it revealed a separate synthetic capture's primary file and returned the path. Asking for a note's primary file returned `content_unavailable`. Both operations rejected non-interactive calls without `--allow-ui` and returned `not_found` for an absent capture with it. Unsupported `--file` selectors failed before Finder dispatch.

Scrollable's CLI calls macOS with a vault-bound reader URL. The app verifies the resolved library path and database identity before and after loading the capture. The reader uses that library for its content and annotations. The app’s main library remains available behind the reader. The CLI reports success when macOS accepts the URL. Finder reveal without `--file` selects the vault’s shared `files` directory, since Scrollable stores captures in SQLite. `--file primary` selects the managed original. Primary attachment validation rejects paths outside the managed directory, symlinks and missing files. The captured command output and paths use Scrollable’s own schema.

The paired command checks matched the `interaction_required` and `not_found` codes and exit statuses. The Rust fixture checked missing primary files, invalid selectors and a symlink to a file outside the vault. A native route fixture exercised Unicode paths, duplicate query fields, a wrong-vault token and a replaced database.

The packaged reader opened the title and body from Library B, whose Unicode folder contained a note with the same ID as a different note in active Library A. Dismissing the reader showed Library A still selected. Finder selected the managed attachment from Library B, and readback matched the fixture bytes. The initial run had exposed an older registered app copy and an identity mismatch caused by path normalization. The final bundled helper addressed its own app path and verified the selected database independently of Unicode path spelling.

Rust Anything 5.1.1 recorded four Build 144 public CLI cases and replayed them against Scrollable. Both passed 4/4 projected command names, success flags, exit statuses and error codes. [Rust Anything release](https://github.com/erkamyaman/rust-anything/releases/tag/v5.1.1)

## Install commands

In separate disposable home directories, Build 144 and Scrollable matched 12 projected cases. Both installed default completions for zsh, Bash and fish, rejected a default unsupported shell, and wrote a custom relative output. The link installer cases covered dry-run, creation, an unchanged repeat, stale link replacement, regular-file conflict, forced regular-file replacement, and an executable earlier on PATH. The comparison checked exit status, request ID, output location or action, and relevant structured fields. Bash, zsh and fish passed syntax and command-context checks.

Scrollable generates shell suggestions for commands and flags from its capabilities. It leaves directories and special files at the link path in place, including when given `--force`. Build 144 removed an empty directory in that case. Scrollable requires an explicit choice to replace a regular CLI file and does not edit shell startup files.

## Find response size and cursor continuity

Build 144 reports `page_truncated` when it returns fewer results due to response size. With 92 synthetic captures and a request for 50, it returned 24–25 results at first for ordinary CLI Find and 8–12 with context, depending on the query. MCP returned all 40 long-note matches with `brief`, 24 with `summary`, and eight with `context` for the same query.

Scrollable budgets 22 KiB of compact JSON item data for each CLI and MCP Find page. It always includes the first result to make progress, keeps the match total, and issues the same warning code with requested and actual counts. The cursor advances by the number actually returned. Page sizes differ because the products return different fields. Across six paired CLI walks and three MCP walks, both helpers returned the same complete title sets with no duplicates or omissions. Scrollable's MCP `brief`, `summary`, and `context` modes each began with 15 results on this corpus. The reference's three presentation formats still differ. Tests cover context, non-ASCII body bytes, a single result exceeding the budget, and cursor continuation in both interfaces.

That first Scrollable measurement used a shared result shape for the three MCP modes. Preview 61 adds distinct presentation levels and the reference's default context limit. [MCP detail comparison](../reference-mcp-inventory.md#resurf_find)

### Changes between pages

In 46 paired CLI and MCP Find cases, Build 144 and Preview 64 matched on continuation or structured `conflict`. Adding or removing a match, replacing one match at the same total, and changing the order under Updated invalidated the cursor. An unrelated edit or an edit that preserved the ordered matches still allowed continuation. A separate Build 144 `capture list` case returned exit 5 after insertion. Scrollable verifies the list path with a Rust integration test.

New cursors bind to the ordered capture IDs. SQLite reads the IDs, first-page refinements, and page rows from the same transaction. Preview 63 CLI and MCP cursors can resume with their original inputs; they did not record a result fingerprint. A validation failure returns `conflict` and a suggestion to restart without the cursor. [Cost of cursor validation](performance.md#validating-a-cursor-over-6000-matches)

### Saved notes, highlights, and attachment text

Preview 65 matches the Build 144 projection for the stored capture note in the Find summary, and for comment and highlight text and markers in context. The fixture holds a separate original Markdown body, saved capture note, comment, and highlight. The CLI keeps its existing local annotation fields. Find context now lists OCR and extracted PDF text alongside their readable MCP resources. [Mixed-media comparison](mcp-attachment-metadata.md#find-context-in-preview-65)

## Ranked Search in Preview 100

The grouped command and `search` alias accept `--words-only`. Structured results add rank, match field, excerpt, and a meaning status. Explicit Markdown and pretty output use the same results and show a continuation cursor when available. The default JSON envelope, 50-row page, and cursor and offset options remain available. An older cursor still resumes when the result order agrees. Some imported captures now use their saved subsecond order. Restart pagination if that order changes. Scrollable reports `not_ready` for meaning on this command. The separate agent meaning tool and native Library setting retain their existing behavior.

Build 144 created six synthetic notes in a disposable vault. Scrollable imported those records with the same IDs and subsecond creation times. The ordered projection compared IDs, rank, match mode, field and excerpt. All 16 structured cases matched, covering title hits, body hits, whitespace, no results, two limits, and the default and words-only modes. Twelve words-only Markdown and pretty outputs matched after trimming trailing whitespace and the Scrollable cursor footer. Both out-of-range limits returned exit 2 with the same `invalid_input` details. Rust Anything 5.1.1 matched all eight projected Search cases, up from zero in Preview 99. Build 144 reports the capped returned count as the total. Scrollable reports the full match count so callers can continue on a cursor. Enabled Search meaning and complete capture metadata remain open.

### Search limits in Preview 161

`capture search` and `search` now default to 20 results. For an ordinary capped search, `total` equals the number returned, `hasMore` is false, and there is no continuation. JSON, Markdown, and pretty output follow that contract. To start a Scrollable Search with continuation, use `--offset 0`, then pass the returned cursor. This form reports the full match count and keeps existing cursor support and its default 50-row page size. Find retains its own paging.

The paired replay imported 27 Build 144 notes and matched 28 cases for default and explicit limits, empty results, out-of-range limits, and text formatting. It compared Search page fields, IDs, rank, match mode, field, excerpt, and words-only status. A separate walk used both Scrollable command spellings to retrieve all 27 IDs with consecutive ranks. Enabled reference meaning and full capture metadata remain open.

For queryless Find alternatives, Build 144 selected the first three entries in the measured filesystem enumeration. The same set and order appeared after building three vault copies in different insertion orders. CLI results were identical with no query, whitespace, ascending creation, and descending opened sort. MCP returned the same three in the original synthetic vault and one copy. Scrollable uses its SQLite creation order. This probe establishes the difference on APFS and leaves the portable ordering rule open.

A follow-up used two synthetic layouts spanning three years and two months with capture timestamps matching their folders. All 16 Build 144 CLI and MCP probes agreed with ascending year and month, followed by APFS enumeration within each month. The primary page was empty and the alternative count was eight. The two layouts used opposite insertion orders. In two deliberately inconsistent layouts with capture dates outside their folder months, neither whole-tree enumeration nor the older single-month result predicted the three sample IDs. This evidence supports the calendar-ordered walk only for valid dated layouts on this Mac. It does not establish a portable rule for imported captures from other filesystems.

### Imported browse samples in Preview 131

When a queryless Find has zero filtered hits, Scrollable can replay the order of an imported dated library. Import receipts record the source's calendar and directory order. A complete recorded layout must account for all eligible captures. Native, mixed, incomplete or undated results use Scrollable's newest-first fallback. An unchanged re-import can fill missing receipts from older imports. Previewing an import leaves receipts alone.

To reproduce the comparison, seed two disposable Build 144 vaults with the same eight synthetic notes under matching `Library/YYYY/MM` folders across three years. Create the folders in opposite insertion orders. Measure each month's directory enumeration in place. Import each fixture into a separate Scrollable vault and run structured CLI Find and MCP Find with an image type filter and limit one. Use the default arguments, a whitespace query, ascending creation, and descending last-opened sort. Both helpers matched the empty primary page, alternative count of eight, and all three ordered sample IDs in all 16 projections. Keyword ranking and primary browse ordering are separate paths.

## Batch Get errors in Preview 114

Both explicit JSON forms now return exit 6 for a mixed batch. Exit 3 covers batches with no matching IDs and a missing ID under `--require-all`. Mixed and all-missing batches keep the requested order and retain per-item errors. The top-level error gives the requested ID for a single failure or the failure count for a multi-item batch. MCP uses the same error in structured responses.

The paired check used two synthetic notes and one text attachment from an isolated Build 144 vault. With the same imported IDs, both apps agreed on top-level status, error payload, and ordered item IDs, success flags, and item errors in 14 CLI cases and 14 MCP cases. Cases covered success, one missing ID, mixed batches in both orders, all missing, fail-fast, and duplicate IDs. Both CLI JSON flags and MCP with and without image previews were exercised. Three additional batch cases used a real synthetic PNG and checked the status, error and item order at a preview size of 128 pixels. The MCP metadata projection also matched 27 field values across the notes and text attachment. [MCP Get fields](../reference-mcp-inventory.md#resurf_get)


### Preview 192 replay

Rust Anything 5.1.1 replayed a known Find, empty Find, one-item List and Get against the Preview 192 source helper and the installed Build 144 helper. Both targeted copies of the same one-note synthetic fixture. Scrollable matched all four expanded projections and zero complete JSON responses. Build 144 matched all four complete responses on self-replay.
