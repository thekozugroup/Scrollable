# Native Share extension

Share one local PDF to **Scrollable** from Finder or Preview to save it directly to the active library. If the app cannot finish, the PDF stays pending and Scrollable offers **Retry**. Other supported files, images, links and text use **Open Capture Draft**, then **Save** or **Cancel**. A failed manual save keeps the draft for retry.

The extension copies regular files in 1 MiB chunks, up to 256 MiB, into a private inbox under the account’s Library/Application Support folder. Its sandbox entitlement grants write access to that inbox. Provider file representations are copied before their completion callback returns. The handoff URL contains a UUID. The host resolves it within the inbox and rejects symbolic links and unexpected URL fields.

If Scrollable is missing from a host’s Share menu, open the copy of Scrollable you intend to use. In System Settings, open **General → Login Items & Extensions → Sharing** and check whether Scrollable is available and enabled. Reopen the host’s Share menu after changing the setting. Use one retained app copy for testing so removing a temporary app does not also remove its registration. For a live check, share a disposable PDF and confirm the saved capture and file bytes in a test library.

## Read-only verification

Run `tests/run_share_fixtures.sh` to compile and ad-hoc sign the in-process regression harness. It uses synthetic text, a reserved `example.invalid` URL, a generated PNG fixture, and disposable local files. It verifies the type-provider handoff, UUID URL parsing, published-draft recovery, cleanup, rejection of symlinks, and the 256 MiB limit.

Use `/usr/bin/pluginkit -m -A -D -v -i org.thekozugroup.Scrollable.Share` to locate registered copies. Inspect the matched extension's Info.plist to see which types it advertises. Registration alone does not establish host availability.

Pass `--probe-host` to enumerate AppKit's proposed sharing services for the same synthetic inputs. The probe calls the deprecated public `NSSharingService.sharingServices(forItems:)` query so it can run without showing a menu or invoking a service. Its results apply to the probe process and current macOS session. For host-specific verification, inspect the Share picker in Finder or Preview using a disposable fixture and dismiss it without choosing a service. That checks whether the host offers Scrollable without sending a payload.

## Apple Preview host check

Preview 5 was tested on macOS with an 80-page synthetic PDF. The system Share picker showed Scrollable after enabling the extension in Sharing settings. Open Capture Draft opened the packaged editor with the original filename and attachment visible. Save advanced the library from three captures to four. The resulting PDF had the source SHA-256, `591c0c6d615a20b5ac9a348cfd5b8aa9e7e3d1bdcae8cb6bd41299020f8058b9`. Cancel was exercised on the earlier failed handoff and cleared the unpublished draft. The setting was restored after the check.

Build 144's original extension was also offered and invoked on the same document. No new original library record could be confirmed during the check.
