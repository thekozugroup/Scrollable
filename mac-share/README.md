# Native Share extension

The macOS Share extension accepts a single file or image, a web link, or plain text. Choose **Open Capture Draft**, then review the file name and capture fields in Scrollable. **Save** copies the attachment into the selected vault. **Cancel** discards the staged copy. A failed save keeps the draft available for retry. If Scrollable quits before review finishes, it offers the oldest published share when the library next opens.

The extension copies regular files in 1 MiB chunks, up to 256 MiB, into a private inbox under the account’s Library/Application Support folder. Its sandbox entitlement grants write access to that inbox. Provider file representations are copied before their completion callback returns. The handoff URL contains a UUID. The host resolves it within the inbox and rejects symbolic links and unexpected URL fields.

For a live check, use a host that provides a macOS Share menu, such as Finder or Preview. If Scrollable is missing, the user may need to enable the bundled extension under System Settings → General → Login Items & Extensions → Sharing. Then share a disposable file and confirm that the editor appears. Test Save and Cancel with separate shares. Ad-hoc signing and an in-process provider harness verify the build and handoff code. They do not establish that macOS registered the extension or that a particular host exposes it.

## Read-only verification

Run `tests/run_share_fixtures.sh` to compile and ad-hoc sign the in-process regression harness. It uses synthetic text, a reserved `example.invalid` URL, a generated PNG fixture, and disposable local files. It verifies the type-provider handoff, UUID URL parsing, published-draft recovery, cleanup, rejection of symlinks, and the 256 MiB limit.

Use `/usr/bin/pluginkit -m -A -D -v -i org.thekozugroup.Scrollable.Share` to locate registered copies. Inspect the matched extension's Info.plist to see which types it advertises. Registration alone does not establish host availability.

Pass `--probe-host` to enumerate AppKit's proposed sharing services for the same synthetic inputs. The probe calls the deprecated public `NSSharingService.sharingServices(forItems:)` query so it can run without showing a menu or invoking a service. Its results apply to the probe process and current macOS session. For host-specific verification, inspect the Share picker in Finder or Preview using a disposable fixture and dismiss it without choosing a service. That checks whether the host offers Scrollable without sending a payload.
