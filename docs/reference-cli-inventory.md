# Build 144 CLI and MCP inventory

## Method and count rules

Inventory date: 3 December 2026. Evidence is the supplied Resurf 2.16.0 (144) helper's `--help` at every command node, `capabilities --json`, live MCP discovery, and the public guides linked below. Positive and negative probes used only the supplied synthetic fixture with an explicit `--vault`; no UI, network-dependent capture, binary inspection, or personal vault was used. The helper reports CLI version 2.0.0 and `resurf.cli/v1`. The Scrollable comparison uses its public `--help` and existing [CLI QA](qa/cli.md); support is not a claim of complete contract equivalence.

Count a path ending in an executable command as one help leaf, including both `find` and `capture find`, or both `note` and `capture create`, because both appear as separate tree paths. Do not count group nodes, top-level aliases, global flags, MCP tools, or resource templates as CLI leaves. There are **31 help leaves** under **40 help nodes**, including root and eight groups. There are **20 named capability entries**; they describe operations, not every help leaf. In particular, `capture.submit`, `install.cli`, `mcp.skill`, top-level `read`, and several concrete entry paths do not appear as separate capability entries. Capability aliases are counted separately below. No total should be inferred by adding these overlapping counts.

## Complete help tree

```text
resurf
├── find [QUERY]
├── note --title TITLE (--body TEXT | --stdin)
├── link URL
├── file PATH
├── open ID [--allow-ui]
├── read LINK
├── capabilities
├── capture
│   ├── create --title TITLE (--body TEXT | --stdin)
│   ├── submit --request JSON_PATH [--attachment-paths JSON_PATH]
│   ├── find [QUERY]
│   ├── list
│   ├── get ID...
│   ├── search QUERY
│   ├── update ID
│   ├── pin ID
│   ├── unpin ID
│   ├── open ID [--allow-ui]
│   └── reveal ID [--allow-ui] [--file FILE_ID]
├── comment
│   └── add ID --text TEXT
├── index
│   ├── status
│   └── rebuild
├── install
│   ├── completions [--shell zsh|bash|fish] [--output PATH]
│   └── cli [--force] [--dry-run]
├── mcp
│   ├── serve [--vault PATH] [--allow-write]
│   └── skill [--body]
├── space
│   ├── list
│   └── create NAME [--color COLOR] [--icon ICON]
├── tag
│   └── list
└── vault
    ├── list
    ├── current
    └── stats
```

Top-level help separately lists eight aliases: `edit`, `list`, `get`, `search`, `spaces`, `tags`, `stats`, and `vaults`. Capabilities' 15 alias mappings additionally classify `file`, `find`, `link`, `note`, `open`, `pin`, and `unpin` as operation aliases; `pin` and `unpin` are concrete `capture` subcommands in help, not extra top-level help aliases. `capture find` and `find` have the same displayed options. Alias mapping in capabilities is an operation mapping, not proof that every alias accepts the same arguments.

## Inputs and contracts

Most non-MCP operations advertise `--vault`, `--json`, `--md`, `--format pretty|json|md`, `--compact`, `--no-color`, `--non-interactive`, `--request-id`, and `--verbose`. `--request-id` is described as an echoed trace ID; verbose diagnostics go to stderr. `mcp serve` and `mcp skill` have their own narrower options. These common flags are help-derived, not individually exercised on all leaves.

| Operation | Build 144 public contract | Scrollable public CLI comparison |
| --- | --- | --- |
| Find | Optional query; repeatable type, tag, Space; all/any membership; lifecycle, pin and triage filters; relevance/created/updated/opened sort; order; cursor; 1–200 limit, at most 50 with context; optional context and paths. | `find` and explicit JSON find are present; local matching, output, ranking, sort choices and cursor format are not identical. See CLI QA. |
| List/search/get | List has filters, created/order and cursor; search takes query and `--words-only`; get takes ordered IDs with content/context, compact and require-all. | `capture list`, `search`, `get` and aliases exist with partial contract parity. Scrollable also exposes offset. |
| Create | `note`/`capture create`: title, body or stdin; description, tags, Spaces, source URL and app. `link` and `file`: URL/path plus metadata, optional create-spaces and no-enrich. | Note, link, file and `capture create` entry points exist. The grouped command accepts the measured metadata and preserves multiline Markdown. Enrichment and full responses differ. [Creation QA](qa/cli.md#markdown-note-creation) |
| Submit | `capture submit --request PATH` accepts a versioned request of up to 100 items per page; optional attachment-ID-to-path JSON. Per-item results are advertised. | `capture submit` accepts versioned requests and returns per-item results. The MCP endpoint has its own validation and permission scope. |
| Update | ID plus pin, triage, additive/removal tags and Spaces, `--if-version`, title, description, source URL/app and quote attribution. | Scrollable accepts these fields and checks the local revision in its write transaction. Structured updates can clear the title. Revision progression differs. [Update QA](qa/cli.md#versioned-capture-updates) |
| Pin/unpin | `capture pin ID` and `capture unpin ID` are separate help leaves. | Both leaves use the existing pin state and have paired lifecycle tests. |
| Open/reveal/read | Open and reveal require UI access where applicable; reveal can select a file. `read` accepts a Resurf link. | Scrollable adds vault-scoped open and Finder reveal in Preview 59. `read ID` has a different input and output contract. [Capture UI commands](qa/cli.md#capture-open-and-reveal) |
| Comment | `comment add ID --text TEXT`. | Add exists; Scrollable additionally advertises `comment list`. |
| Index | Status and atomic rebuild of the reference automation index. | Preview 57 exposes `index status` and `index rebuild` over Scrollable’s SQLite vault. [Paired and recovery checks](qa/cli.md#index-status-and-rebuild) |
| Installation | Shell completions and a CLI-link installer, with dry-run/force for the latter. | Both entry points are available in Preview 60. [Install commands](qa/cli.md#install-commands) |
| Spaces/tags/vaults | Space list/create (color and icon), tag list, vault list/current/stats. | Space list/create, tag list, and vault list/current/stats exist. `vault current` accepts `--vault PATH` or the `SCROLLABLE_VAULT` environment variable. [Vault identity QA](qa/cli.md#current-vault-identity) |
| Capabilities/MCP | `capabilities` exposes command metadata; `mcp serve` starts read-only unless `--allow-write`; `mcp skill` prints a guide. | Both discovery commands and the MCP guide resource are available. The server starts read-only and accepts scoped local write flags. |

Capabilities lists scopes `vault.read`, `vault.write`, and `ui.open`; output formats pretty, JSON and Markdown; and error classes with distinct exit codes. Its capture types include note, quote, color, link, product, PDF, image, video, audio, voice note and file. These are advertised values, not proof that all are creatable by every command.

## MCP discovery

With the synthetic vault and no `--allow-write`, discovery returned three tools: `resurf_find`, `resurf_get`, `resurf_read`. With `--allow-write` and that fixture's existing settings, it returned eight: those three plus `resurf_create`, `resurf_submit`, `resurf_update`, `resurf_organize`, and `resurf_comment`. `resurf_trash` was not advertised in this fixture; that is not evidence the build lacks it under another permission setting. The single listed resource was `resurf://skill`; three templates were `resurf://handoff/{id}`, `resurf://open/{id}`, and `resurf://file/{captureId}/{fileId}`. Discovery exposed `ids` as required for get; `uri` for read; `request` for submit; `id` for update and organize; and `id` plus `text` for comment. Create accepts optional fields and validates the content choice at call time.

The [agent-access guide](https://resurf.so/guides/agent-access) describes read access and separate Add, Organize and Trash permissions. It also says CLI access is not governed by those MCP switches. The [handoff guide](https://resurf.so/guides/send-to-agent) describes vault-local handoff links and a 30-day limit. These are current public documentation, not additional runtime proof for this pinned build.

## Representative observable cases

All runtime cases below used the synthetic fixture and explicit `--vault`. Exit codes refer to this observed helper, not Scrollable.

| Case | Observed result |
| --- | --- |
| `find Synthetic --words-only --json` | Exit 0; `capture.find`, `ok: true`; one item and page `returned: 1`, `total: 1`, `hasMore: false`. |
| `find zzzznonexistent --words-only --json` | Exit 0; zero items and zero page counts. |
| `find --limit 0 --json` | Exit 2; `invalid_input`. |
| `capture list --cursor bad --json` | Exit 2; `invalid_input`. |
| `capture get missing --json` | Exit 3; `not_found`; data contains an item failure. |
| `capture get missing --require-all --json` | Exit 3; `not_found`; no `data` item list. |
| `capture open missing --non-interactive --json` | Exit 4; `interaction_required`; no UI was opened. |
| `read file:///etc/passwd --json` | Exit 2; `invalid_input`; no arbitrary file content returned. |
| `space list`, `tag list`, `vault current`, `index status` with `--json` | Exit 0; respectively returned spaces, tags, current-vault metadata, and index status. No index rebuild was requested. |
| MCP disabled write calls | Prior synthetic session observed `scope_denied`, required permission, and `vault.write`; Scrollable now returns comparable structured denial for its prefixed create/submit/comment/update/organize tools. Live reference permission changes and enabled Trash were not measured. |

Prior synthetic write observations and their limits are recorded in [agent writes QA](qa/agent-writes.md); [CLI QA](qa/cli.md) records a four-case projected JSON comparison. Neither establishes full response equality.

## Prioritized implementable gaps

1. **`capabilities --json` for Scrollable.** Provide machine-readable metadata for the actual Scrollable CLI, scopes, flags, schemas and aliases. This is local and read-only; advertise only implemented behavior. Positive test: parse the envelope and verify known commands. Negative test: unsupported flags fail clearly. It should not claim reference schema identity.
2. **`capture pin ID` and `capture unpin ID` aliases.** Map to existing capture update behavior while preserving explicit vault selection and output/error conventions. Positive test: pin then unpin a synthetic capture and read it back. Negative test: missing ID and unknown capture fail without mutation. These aliases are narrower than full metadata/version parity.

Further priorities, requiring more design or evidence: CLI batch submission with atomic retry and per-item outcomes; metadata/version checks; Markdown output; and index or installation commands appropriate to Scrollable's own implementation. UI-opening and file-reveal commands require explicit UI testing. Successful handoff behavior, live reference revocation, Trash enabled, network link enrichment, bulk request replay, all output flags, version conflicts, CLI installer effects, completions output, and index rebuild behavior were not tested here.
