# Preview 7 Space identity upgrade

Passed on the arm64 host through fresh public RPC invocations of both helpers. The source was the packaged Preview 7 helper, SHA-256 `8a6e90fca528c8b12844e0202efec49f245c108ede6c127793a5eb6730908b45`. The candidate was the pass8 debug helper, SHA-256 `5f99bec77bac148b59a131176fe66f0f2168491765eb592d669673a1936c875e`.

## Reproduce

1. In two new vaults A and B, use the Preview 7 helper to call `add_space` for Research and Archive. Create them in reverse order on B. In A, save a note with `body: "Initial body"`, `preference: "like"`, `favorite: true`, `tags: ["upgrade"]`, and `spaces: ["Research", "Archive"]`. Add a highlight with `start: 0`, `length: 7`, and `quote: "Initial"`. Save a file with `preference: "dislike"` and `spaces: ["Archive"]`.
2. Sync A, B, A, B against the same empty shared folder using Preview 7. Verify each vault has schema 12, the same capture IDs, and the same note membership and annotation.
3. Open A with the candidate without syncing. Call `rename_space` with `{"name":"Research","new_name":"Research Renamed"}`. Check that the Space keeps its migrated identity and every file in B remains byte-identical while B is offline at schema 12.
4. Open B with the candidate before either peer syncs. Read each migrated Space ID and compare it to A's pre-rename migration. Update the existing note body to `Initial body; edited by the second upgraded peer`.
5. Sync A, B, A, B with the candidate and check the settled state again. Call `backup` on B with a new external destination, then open that destination with fresh candidate processes.

Each operation used `HELPER rpc --vault VAULT` with a JSON object containing `op` and `args` on stdin. Sync used `{"op":"sync","args":{"path":"/absolute/shared/folder"}}`. Schema version, database integrity and the two `spaces.sync_id` values were inspected with read-only SQLite connections to the synthetic Scrollable vaults.

## Results

- Preview 7 published and applied two captures. Both old peers reached zero pending work with no conflicts.
- Each migration produced schema 13 independently. The Research ID was `979d6300fd9884ff8d8e03391d524fed8e88cd5560788f065ba2444db3b7b20c` and the Archive ID was `66f4804ee23ddc092d1bae43cb88186aa541187fff7c1cc8a4aa17e59a9f4123`. Research Renamed kept Research's ID.
- The renamed Space reached B, and the edited note reached A. Both peers settled with zero published, applied, conflicted, invalid, or deferred records on repeat sync. Each vault contained exactly the original two active capture IDs, zero trashed captures, and only the renamed Research and original Archive spaces.
- Membership order, highlight, tags, pin, and both preferences survived. The attachment SHA-256 was `bbd2a897e6849fc7124d483697470fa8ba032dcfb219c95bf25481f45227cd04` on both replicas and in the restored vault.
- The backup reported one managed attachment. Reopened backup reads preserved both capture records and Space IDs. The attachment path resolved inside the backup, the highlight matched, and the SQLite integrity check passed.

This covers the staged upgrade with B offline during A's rename and both peers upgraded before they next sync. It leaves old/new concurrent sync and GUI backup controls outside the measured sequence. Owned scratch was removed.

## Catalog-only sync timing

On the same arm64 Mac, the pass8 debug helper created 1,000 empty Spaces via public RPC and synced them to an empty local folder. Wall time included a fresh helper process per call. Initial publish took 8.03 s. After one warm-up sync, 10 unchanged calls took 12.8 ms median (12.5–13.4 ms), with zero published or applied records. Leaving one malformed visible file in the catalog raised the median to 54.0 ms over five calls. These measurements are from the review build and use local storage with no captures, attachments, or cloud-provider latency.
