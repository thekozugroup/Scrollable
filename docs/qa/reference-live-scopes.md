# Resurf build 144 live MCP scopes

One Resurf helper, PID 84427, stayed running throughout. It bound to a disposable copy of the supplied synthetic vault using `resurf mcp serve --vault "$COPY" --allow-write`. The operator changed only public GUI switches while the probes addressed the copied vault. No vendor settings files or databases were inspected or changed directly. Switch changes in the operator's selected vault were visible in this helper on subsequent requests. This establishes propagation in this setup, without establishing how settings are stored or how independently identified vaults behave.

## Observed matrix

All stages advertised Find, Get, and Read. Write names below omit the `resurf_` prefix. A denial was an MCP tool error with `scope_denied` and the applicable `requiredPermission` and `requiredScope: vault.write`.

| Stage | Advertised writes | Create, submit, comment | Metadata update and organize | Comment-only update | Mixed metadata + comment | Trash / restore |
| --- | --- | --- | --- | --- | --- | --- |
| Initial Trash only | trash | Create denied; submit/comment unprobed | Organize denied; update unprobed | Unprobed | Unprobed | Both passed |
| All off | none | All denied | Both denied | Unprobed | Unprobed | Restore denied |
| Add only | create, submit, comment, update | All passed | Both denied | Add, edit, and delete passed | Denied for Organize | Restore denied |
| Organize only | update, organize | All denied | Both passed | Denied for Add | Denied for Add | Restore denied |
| All on | create, submit, comment, update, organize, trash | All passed | Both passed | Supported under Add; not repeated in this stage | Passed | Both passed |
| Add + Trash | create, submit, comment, update, trash | All passed | Both denied | Passed | Denied for Organize | Both passed |
| Add + Organize | create, submit, comment, update, organize | All passed | Both passed | Passed | Passed | Both denied |
| Organize + Trash | update, organize, trash | All denied | Both passed | Denied for Add | Denied for Add | Both passed |
| Final Trash only | trash | All denied | Both denied | Denied for Add | Denied for Organize | Both passed |

A fresh read after each mixed payload probe verified the denied requests left both fields unchanged and allowed requests changed both fields. The existing note body survived. Revocation took effect on the same PID, including direct calls to tools previously advertised. `markdown` was rejected on `resurf_update` as `invalid_input`.

`resurf_update` uses `add_comments: [string]`, `update_comments: [{id, text}]`, and `remove_comments: [string]`. `resurf_trash` accepts `id`, optional `action: "trash" | "restore"`, and optional integer `if_version`. `resurf_submit` accepted a text item with `request.requestID`, `request.items[].id`, and `request.items[].content: {kind: "text", text: "..."}`; omission of `requestID` returned `invalid_input`.

## Startup ceiling

During the all-on stage a separate Resurf helper started without `--allow-write` advertised only Find, Get, and Read. All six direct write calls returned `scope_denied`. Build 144 rejected `--allow-add`, `--allow-organize`, and `--allow-trash` as unknown options. This check concerns MCP startup arguments. The publisher documents ordinary CLI writes separately. [Resurf agent access guide](https://resurf.so/guides/agent-access)

## Scrollable comparison

An independent pass6 debug-helper run used an owned fresh vault and the app's own `agent-permissions.json` format. One process stayed up for all eight combinations. The prefixed discovery and scoped write results matched the reference matrix for probes common to both runs. This current binary exposed `scrollable_trash` and accepted comment-only updates. Comment edit and removal were verified by annotation readback; Scrollable uses annotation keys and returns annotations. The earlier baseline omitted the prefixed Trash tool and comment editing/removal, so those omissions do not describe this later build.

A separate Scrollable control verified that a scoped `--allow-add`, `--allow-organize`, or `--allow-trash` flag alone leaves the process read-only. Combining `--allow-write --allow-add` limited effective writes to Add even with all three vault permissions enabled.

## Final restoration

After unlock, the operator confirmed Add off, Organize off, and Move to Trash on. On the original PID, discovery returned Find, Get, Read, and Trash. Create, Submit, and Comment were denied for Add. Metadata Update and Organize were denied for Organize. Comment-only Update was denied for Add, and the mixed Update was denied for Organize. Trash and Restore both succeeded. A fresh Get after restore matched the prior active record's ID, note body, title, pin, tags, Spaces, and comments. The lifecycle timestamp advanced as expected.

The helper exited after the probe closed stdin. The disposable probe vault and logs were removed. The reference app and mount were left open with the operator-confirmed baseline settings.


## Trash receipts in Preview 152

Build 144 advertises the Trash tool as destructive and idempotent and uses the same output-envelope schema as Find and Get. Its success receipt returns the capture and one outcome: `trashed`, `restored`, or `unchanged`. The downloaded Preview 152 matches the discovery projection, validation and permission errors, and repeated Trash and Restore outcomes on a disposable note. Both helpers reported each app's current revision on stale requests and kept it stable across unchanged operations.

Scrollable also keeps its original raw capture text block for compatibility. Structured receipts carry its own URIs and monotonic revision. The deletion date has whole-second precision. The synthetic archive opened as Inbox in the reference and initially imported as Archived in Scrollable. The replay set both copies to Inbox before measuring the Trash lifecycle.
