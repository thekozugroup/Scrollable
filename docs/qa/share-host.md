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
