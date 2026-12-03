# Resurf reference matrix: 2.16.0 (144)

This is a behavioral research aid, not a claim that Scrollable has parity. The reference bundle identifies itself as Resurf 2.16.0, build 144. Its bundled CLI reports version 2.0.0. Current publisher guides and screenshots are useful references but are not pinned to that build; features and appearance may have changed. No original implementation, assets, or private data belong in this repository.

Evidence labels: **Measured** means directly checked against the supplied bundle or CLI. **Published** means the publisher describes it, without verification on build 144. **Gap** means behavior remains unverified. A shipped help description is measured help text, not proof the operation succeeds.

| Area | Reference behavior | Evidence |
| --- | --- | --- |
| Identity | App version 2.16.0, build 144; bundled command reports 2.0.0. | Measured: bundle metadata and `--version`. |
| Navigation | Sidebar has Library, Inbox, Starred, Tags, Trash, and spaces grouped into areas; library occupies center, information pane right. `⌘1`–`⌘6` navigate places. | Published: [Mac navigation](https://resurf.so/guides/mac-navigation); build 144 GUI gap. |
| Capture | Menu bar offers Screenshot, Note, Link, Media, Voice, Color; capture widget and quick search have global shortcuts. | Published: [menu bar](https://resurf.so/guides/menu-bar), [shortcuts](https://resurf.so/guides/keyboard-shortcuts); build 144 GUI gap. |
| Inbox | Inbox, Later, Archive are separate lists. On Mac, S assigns, A archives, L schedules later, D trashes; wide windows show a preview. | Published: [Inbox](https://resurf.so/guides/inbox); build 144 GUI gap. |
| Spaces | A capture can belong to multiple spaces; areas group spaces; deleting a space preserves captures. | Published: [spaces](https://resurf.so/guides/spaces); build 144 GUI gap. |
| Layout and selection | Grid, Masonry, Justified, List; layout is per view. Arrow keys select; Return opens; Space peeks. | Published: [layouts](https://resurf.so/guides/layouts), [shortcuts](https://resurf.so/guides/keyboard-shortcuts); build 144 GUI gap. |
| Reader | Link opens as live page; reader can extract article; a capture can open beside the library when space permits. | Published: [reader](https://resurf.so/guides/reader), [open and peek](https://resurf.so/guides/peek); build 144 GUI gap. |
| Search and CLI | Bundled help advertises `find`, note/link/file creation, capture operations, comments, spaces, tags, vault inspection and MCP. `find` advertises text, type, tag, space, triage, pinned and lifecycle filters, pagination and JSON/Markdown. | Measured: shipped `--help`, `find --help`, `note --help`, `vault --help`; operation success gap. |
| Invalid vault | An explicitly selected empty synthetic directory returns `vault_invalid`, exit 1, JSON schema `resurf.cli/v1`, and reports a missing `System/shared/vault.json` manifest. | Measured: `find --vault <empty-synthetic-directory> --non-interactive --json`. This does not establish a valid vault format. |
| Agent permissions | MCP access defaults to read-only; Add, Organize and Move to Trash are separate switches. Publisher says CLI access does not follow those switches. | Published: [agent access](https://resurf.so/guides/agent-access), [CLI guide](https://resurf.so/guides/command-line); build 144 runtime gap. |
| Local data | Publisher describes per-capture metadata, optional note text and files, plus library-wide data. | Published: [vault guide](https://resurf.so/guides/vault); build 144 storage and compatibility gap. |
| AI and sync | Optional AI provider and optional device sync are documented. | Published: [guides index](https://resurf.so/guides); configuration, failure handling and build 144 gap. |

## Screenshot references

- [Publisher product tour: library and Similar inspector](https://resurf.so/_next/image?q=85&url=%2Fproduct-tour%2Fcarousel%2F2026-10-25-layers%2Flibrary-similar-poster.webp&w=3840): actual public image linked from the [product page](https://resurf.so/), depicting a selected image in a space and the Similar inspector. It is not established as build 144.
- [Publisher Inbox screenshot](https://resurf.so/guides/shots/inbox%402x.webp): actual public image linked from the [Inbox guide](https://resurf.so/guides/inbox); the guide identifies a list, capture preview and triage bar. It is not established as build 144.
- Parent-owned interactive comparison is required for build-144 screenshots. No GUI was launched in this analysis, and public images must not be copied into the project as assets.

## Follow-up checks

The first inspection covered help output and rejection of an empty synthetic directory. Later QA produced a valid disposable reference vault from the empty backup exported by build 144. Direct MCP discovery, basic search and read, and an archive mutation were exercised there. All five write tools were subsequently exercised in a separate disposable copy. See [protocol observations](agent-qa.md) and [write operations](qa/agent-writes.md).

The six onboarding screens, Library and Inbox counts, empty Starred, the Display popover, the five-action capture picker, the in-place note editor, and deletion into Trash were observed in the supplied app. Refer to [native QA](qa/native.md), [onboarding](onboarding.md) and the [current coverage ledger](coverage.md) for the scope of those observations. The matrix above records the initial inventory.
