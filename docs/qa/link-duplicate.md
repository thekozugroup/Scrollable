# Duplicate link receipts

The public guide describes an Already saved receipt that adds new tags and Spaces to the original capture. [Resurf receipt guide](https://resurf.so/guides/receipt)

## Build 144 behavior

Tested public `link --no-enrich` and `capture submit` on separate disposable synthetic vaults with a loopback URL. Submit used distinct request IDs. Compared capture IDs and read back the original by ID.

| Change | Direct link | Submit |
| --- | --- | --- |
| Same URL, host or scheme ASCII case, added `utm_source` | Reused | Reused |
| Fragment, path case, query value case | New | New |
| Same URL after public MCP Trash | New | New |

Both entry points merged all three tags and Spaces, kept the original primary Space and URL, and left the capture in Inbox. In this sequence direct save updated the title to the last supplied title. Submit kept the title supplied on the first reuse. Both kept the description supplied on the first reuse. Additional direct saves reused for the other standard UTM fields, uppercase `UTM_SOURCE`, `gclid`, `fbclid`, and reordered distinct query keys. Adding `ref` yielded a new capture.

## Scrollable app RPC

`save_or_organize_link {url, title?, body?, space?, spaces?, tags?, triage?, reader_article?}` returns `{outcome: "saved" | "reused", capture: Capture}`. Use `capture.id` with `receipt_update`. Use one non-null `space` selector or the ordered `spaces` array. `tags` is an array of strings. `triage` is `inbox`, `later`, or `archive` and applies on new saves. Reuse adds memberships and tags and preserves the original capture fields.

Reader input is `{source_url, final_url, text}` with strings. A new link persists its article in the save transaction and rejects a stale source. Reuse fills an empty reader cache only when the source exactly matches the stored URL and preserves an existing matching article. Read it via `reader_article {id}`. The operation performs no retrieval over the network. CLI and MCP entry points retain their own behavior.

The lookup scans active link rows in insertion order and chooses the earliest canonical match if older workflows produced duplicates. It applies the measured normalization above and preserves the original order of repeated values for the same query key. Redirect resolution, social-specific identity, and unmeasured URL normalization are outside this contract.

`cargo test --test link_duplicate --test reader_articles` covers concurrent capture, additive organization, rollback, Trash, URL variants, archive filing and article reads after reopening a vault.
