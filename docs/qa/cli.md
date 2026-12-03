# CLI compatibility with Resurf build 144

## Measurement

Used the bundled helper from Resurf 2.16.0 (144), which reported CLI 2.0.0. The comparison used public help, exit status, and command output. All probes supplied an explicit disposable vault path and used non-interactive mode. The initial empty directory returned `vault_invalid`. A copy of the existing synthetic QA vault manifest let the helper initialize capture data from a synthetic text file. File creation used `--no-enrich`.

| Surface | Build 144 observed | Scrollable |
| --- | --- | --- |
| `file PATH` | Copied the text file, assigned tags and an existing Space, and returned `capture.create`. A missing Space was rejected. | Copies a regular file into managed storage. Supports title, repeatable tags and spaces, and explicit `--create-spaces`. File kind uses extension. |
| `capture list`, `list` | Returned capture summaries and a page with total, returned count, and next cursor. | Returns summaries with matching page fields. Supports repeatable type, tag, and space filters, pin, triage, lifecycle, created order, and path output. Type filters match any supplied kind. Tag and space filters require all supplied values. |
| `capture get`, `get` | Returned results in input order. A missing ID returned a failed item and a nonzero exit. `--require-all` omitted all results on failure. | Same batch and exit behavior. `--include content` and `--include context` expose the stored body. `--compact` omits the body and comment array. |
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

The compatibility surface requires `--vault PATH`. It accepts JSON output and attachment paths. Unsupported options such as Markdown output, updated/opened sorting, sync-version checks, description, source application, attribution, and Space color or icon fail explicitly. The helper's search ranking, text sidecars, and vendor URIs have no equivalent in this CLI. Cursors bind to the current filter and order and use offsets, so intervening writes can shift later pages.

## Verification

`cargo test --test cli_compat --test mcp_cli --test library_scale --test organization` covers explicit vault targeting, attachment copy, membership changes, aliases, comments, stats, partial failures, cursor progression, and legacy output. The full suite is blocked by overflowing integer literals in `tests/store.rs`. A separate transfer run reached an unrelated CSV triage round-trip assertion in `tests/transfer.rs`.
