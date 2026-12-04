# Apple Preview host Share

| Build | Actual host action and result | Managed PDF |
| --- | --- | --- |
| Resurf 2.16.0 build 144 | In Apple Preview, opened the one-page synthetic **QA Preview Share 144.pdf**, then used the toolbar overflow **Share…** and selected **Resurf** in the system Share sheet. Library and Inbox each went from 0 to 1. The Library showed a PDF titled **QA Preview Share 144.pdf**. No separate save action was required. | Resurf’s capture context menu **Share → Save a copy…** exported bytes identical to the 595-byte source. SHA-256 was `cfa098add469ba10ac35bbf9ae4ffe41c8f1d2409d56fc97581578ac6ca22dfe`. |
| Published Scrollable Preview 5 | In the prior Apple Preview host check, selected **Scrollable** from the system Share picker, used **Open Capture Draft**, and clicked **Save**. The Library count increased from 3 to 4. [Host test](../../mac-share/README.md#apple-preview-host-check) · [Release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.5) | The managed 80-page synthetic PDF matched its source SHA-256, `591c0c6d615a20b5ac9a348cfd5b8aa9e7e3d1bdcae8cb6bd41299020f8058b9`. |

The build 144 run used the existing enabled extension and changed no macOS settings. Only its newly shared capture was moved to recoverable Trash. Library returned to 0 and Trash increased from 18 to 19.

## Single-PDF handoff

Scrollable now stages and submits one validated local PDF after the host's Share selection. The app opens the staged token and uses its active vault at receipt, without assigning a Space. If onboarding is pending, the PDF waits until a library is ready. A failed delivery leaves the PDF staged, and Scrollable offers Retry. The destination remains pinned across retries. Other input types and multi-item payloads continue through manual review.

The synthetic native fixture exercised the file provider, staged URL, pending recovery, concurrent app delivery and actual store receipt replay. It verified unchanged PDF bytes, one saved capture, preserved destination after failure, and no resurrection from replay after Trash. A packaged Apple Preview run still needs to verify host activation and the one-action result in a signed build.

## Signed Preview 13 direct-save availability

The signed build 13 Share extension registered at the disposable app path. Apple Preview opened a one-page synthetic PDF and showed the real system Share sheet. The sheet offered Resurf and **Edit Extensions…**, but did not offer Scrollable. No settings were changed. The Preview 13 direct-save behavior and its managed-byte hash remain unverified through Apple Preview.


### Registration and headless host probe

The retained Preview 13 app and its embedded Share extension both passed strict signature verification. Their bundle builds were both 13, and the Share extension advertised single-file support. Launch Services still listed earlier disposable candidates at paths that no longer exist. PluginKit initially had no active Scrollable Share registration. Registering a disposable copy of the containing app with Launch Services did not add a PluginKit match in this probe. Explicitly registering that copy’s embedded extension produced one match at the expected Preview 13 path, without a user-election marker. The test registration was removed afterward. No Sharing preferences or reference registrations changed.

An AppKit probe queried a synthetic local PDF, text and a web URL after registration. It returned neither Scrollable nor Resurf, even though the earlier Preview Share sheet had offered Resurf. The provider harness passed. Neither check invoked a Share service. AppKit’s public `perform(withItems:)` needs a service and may show a sharing window. A live check still needs a foreground lease and a user-enabled Scrollable Share extension. No packaging or activation-rule defect was demonstrated. [Apple AppKit documentation](https://developer.apple.com/documentation/appkit/nssharingservice/perform%28withitems%3A%29)

## Preview 14 host availability

On macOS 27.2, the retained downloaded Preview 14 bundle passed strict signature verification. The Share extension registered as `org.thekozugroup.Scrollable.Share`. Apple Preview displayed the one-page, 601-byte synthetic PDF. Its actual Share sheet offered Resurf and **Edit Extensions…** but omitted Scrollable.

**Edit Extensions…** opened the macOS Sharing extension sheet. The **Scrollable** switch was off. To run the activation check, turn on that switch, click **Done**, reopen Preview’s Share sheet, and choose **Scrollable** for the synthetic PDF. The switch was left off during this run. The disposable vault contained zero captures. No direct save or managed-file hash was observed.
