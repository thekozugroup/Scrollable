# Public-interface evidence for legacy migration

Checked December 3, 2026 UTC. Scope includes the shipped app manifest, public helper commands and MCP schemas, publisher documentation, and user-visible files from a synthetic backup.

## Resurf 1.0 discovery specification

| Step | Public contract |
| --- | --- |
| Identify a candidate root | Look for both a `captures` directory and `.config/vault.json` beneath the user-selected folder. The migration guide calls the usual folder `Resurf Vault`, but users may have renamed or relocated it. These markers support recognition and a migration message. They do not validate the record schema. |
| Locate a candidate | The publisher says its importer can discover old vaults from the previous app's config and lists their names and paths. The same flow offers a manual folder picker. The public guide does not specify the discovery config's location or layout, so a clean-room tool can support explicit folder selection without guessing where to scan. |
| Preview | The publisher describes a read-only scan that shows capture counts, Spaces to create, and counts for notes, files, and AI summaries. It also describes warnings for unavailable iCloud files and insufficient free space. A marker-only implementation can report the format and the next step. It cannot report verified record counts. |
| Copy and retry | The vendor flow copies into a separate library. Imported captures remain when a run stops, and retries skip previously transferred captures. The vendor describes preserving captures, dates, notes, files, tags, Spaces, generated summaries, pins, and Later state. It treats the old Archive as active library content. These are documented behaviors. No legacy record samples were available to derive on-disk mappings or a stable duplicate key. |

The discovery contract comes from the publisher’s August 8, 2026 migration article and the October 19, 2026 import guide. A fixture with just the two markers can test recognition and zero writes. Such a fixture provides no validation of record parsing. [Migration article](https://resurf.so/blog/migrate-from-resurf-1) · [Import guide](https://resurf.so/guides/import)

The migration article links public [Apple Silicon](https://resurf.so/download/mac?legacy=arm64) and [Intel](https://resurf.so/download/mac?legacy=x64) installers. The publisher labels them “2.0 beta” and identifies them as the final Electron release. Both endpoints returned HTTP 429 to anonymous HEAD requests on December 3 UTC, so installer availability beyond the published links and the actual bundle versions remain unverified. No legacy installer was downloaded or run.

No publisher-provided legacy sample vault, legacy capture-record schema, or public export demonstrably produced by Resurf 1 was located. The current CSV guide publishes an inline link/note/image example and a template link. The template endpoint also returned HTTP 429 to HEAD. The inline example establishes CSV interchange fields, not a native legacy vault format. [CSV format and template](https://resurf.so/guides/csv-format)

Until a permissioned, genuinely old user-data fixture or a publisher schema is available, Scrollable should recognize the folder and direct users through Resurf 2’s documented migration. Verify the new library in Resurf 2, then import its unzipped backup or use the documented CSV route. [Scrollable vault import](../resurf-vault-import.md)

## Legacy installer acquisition follow-up

On December 3, 2026 at 23:42–23:43 UTC, one HEAD request to each official legacy route and one GET to the Apple Silicon route returned HTTP 429 from Vercel. None included a `Retry-After` or redirect destination. The GET body was discarded. The search stopped after these bounded checks. [Official migration article and download links](https://resurf.so/blog/migrate-from-resurf-1)

On December 5, both official routes still returned HTTP 429 for HEAD. The installed reference app reported build 144 for this checkpoint. [Publisher download links](https://resurf.so/blog/migrate-from-resurf-1)

The public GitHub API returned HTTP 200 for [the publisher-named account's public repositories](https://api.github.com/users/deeplakhani/repos?per_page=100) and a [Resurf repository search for that account](https://api.github.com/search/repositories?q=resurf+user%3Adeeplakhani). Neither identified a Resurf release repository. Publisher material reviewed for this check linked no alternate legacy mirror. This does not rule out an unlisted publisher distribution route.

No legacy bundle or app-generated vault was obtained. A future live comparison needs a publisher-provided installer or a publisher-authorized fixture. Coordinate any launch and the build-144 migration UI with the owner of the Mac session. Use an isolated local profile and distinct disposable folders for the legacy empty vault, populated vault, and build-144 destination. Keep the legacy and native apps from running at the same time. Record the legacy bundle version, hashes and public exports, then compare build 144’s preview, imported fields, and retry behavior. Keep the original legacy fixture unchanged.

For transfer now, use build 144’s **Settings → Data → Import from Resurf 1.0** on a local copy of a real legacy vault. Verify the migrated captures, create a Resurf 2 backup, extract it, then use Scrollable’s **Settings → Data → Resurf 2.x vault** preview and import. The existing build-144 mixed backup checks only the final 2.x-to-Scrollable step. There is no direct v1 record importer based on this evidence. [Publisher import guide](https://resurf.so/guides/import) · [Scrollable import instructions](../resurf-vault-import.md)

## Build 144 public-surface checks

| Surface | Observed result |
| --- | --- |
| Shipped app Info.plist | Bundle ID `so.resurf.app.mac`, version `2.16.0`, build `144`, minimum macOS `14.3`. |
| Bundled helper version | `resurf --version` reported `2.0.0`. This is the helper version in the native app. |
| Native fixture manifest | The synthetic user-visible backup contains `System/shared/vault.json` with numeric `schemaVersion: 1` and `app.minimumSupportedVersion: "2.0.0"`. A usable native vault with that manifest returned zero captures in the new disposable copy. |
| Legacy marker-only negative probe | The same helper’s `vault stats --vault` rejected a folder containing the two documented legacy markers. It returned `vault_invalid` and identified the native manifest path. This checks how the native CLI handles the probe. It does not test the vendor migration UI or a legacy vault produced by Resurf 1. |
| Public CLI inventory | Top-level help and `capabilities --json` expose native capture, search, comment, space, tag, index, and vault commands. The capabilities envelope identifies `resurf.cli/v1` and reports 20 named command records, with no legacy migration command. |
| Public MCP discovery | The helper's read-only stdio session negotiated `2025-06-18`, identified itself as `resurf` version `2.0.0`, and advertised `resurf_find`, `resurf_get`, and `resurf_read`. No migration tool appeared in that session. |

Each data probe supplied a separate disposable synthetic `--vault`. The native probe used only a copied synthetic manifest. The legacy probe used an empty synthetic marker directory and an empty JSON object. The MCP process received only initialization and tool discovery messages. [CLI command inventory](../reference-cli-inventory.md) · [MCP schema inventory](../reference-mcp-inventory.md)

The publisher's current vault guide describes year/month capture folders in `Library`, metadata in `capture.json`, Markdown bodies in `note.md`, and originals and generated files under `files`. The build-144 mixed backup independently exercises this 2.x layout. Its numeric schema version and the helper’s interface version are separate from the product version. Neither identifies an Electron-era vault. [Publisher vault layout](https://resurf.so/guides/vault) · [Mixed backup evidence](mixed-backup.md)

## Tooling availability

| Tool | Local observation on December 3, 2026 UTC | Upstream |
| --- | --- | --- |
| Craft Anything CLI and MCP | Installed app and `craft-anything-cli --version` both reported `0.6.1`. The configured MCP command is that bundled executable with argument `mcp`. A read-only local handshake reported `craft-anything` version `0.6.1` and MCP `2025-06-18`. This chat's live toolset discovery returned 37 Essentials tools enabled. No Resurf target was opened. | GitHub latest release `v0.6.1`, published **2026-11-12 01:41:22 UTC**. [Release](https://github.com/storytold/craft-anything/releases/tag/v0.6.1) |
| ArtCraft MCP wrapper | Separate npm package `@artcraft-mcp/craft-anything`, with executable `artcraft-craft-anything`. The local Codex connection uses the direct bundled CLI. The wrapper was not installed or run for this check. | npm latest `1.0.0`, published **2026-11-27 19:55:43.145 UTC**. [Package metadata](https://registry.npmjs.org/@artcraft-mcp%2fcraft-anything/latest) |
| Rust Anything | The command was absent from the current shell PATH. The public macOS arm64 archive downloaded successfully, matched GitHub's SHA-256, and its extracted executable printed `rust-anything 5.1.1`. This check ran only `--version`. | GitHub latest `v5.1.1`, published **2026-12-02 14:46:11 UTC**. npm latest `5.1.1`, published **2026-12-02 14:51:51.489 UTC**. [Release](https://github.com/erkamyaman/rust-anything/releases/tag/v5.1.1) · [npm metadata](https://registry.npmjs.org/rust-anything) |

The Rust Anything arm64 archive digest was `c9c3b1d9d0e8ad52a14dc2f975e690e875562dfae24ae27b3cbc845331603963`. The earlier project replay used public process inputs and outputs. Comparison results establish only the assertions made by that replay. [Existing CLI replay notes](cli.md)

## Direct legacy import evidence check

A follow-up used one bounded anonymous GET to each download linked by the publisher. Both returned HTTP 429 from Vercel with `Content-Type: text/html; charset=utf-8`. The Apple Silicon response was 25,137 bytes and the Intel response was 25,117 bytes. Neither exposed a redirect destination or retry interval. The responses contained no installer. [Official Apple Silicon link](https://resurf.so/download/mac?legacy=arm64) · [Official Intel link](https://resurf.so/download/mac?legacy=x64)

The publisher's release history identifies genuine Electron-era releases, including 1.103.0-beta.1, but the reviewed public material yielded no legacy package, updater feed URL, or sample vault. The checked-in synthetic fixtures are native build 144 backups. The migration and import guides describe copied notes and files, preview counts, and retry behavior without defining legacy record fields or attachment paths. [Release history](https://resurf.so/changelogs) · [Migration article](https://resurf.so/blog/migrate-from-resurf-1) · [Import guide](https://resurf.so/guides/import)

Direct parsing remains unimplemented. The existing marker check still directs the user to migrate a copy with Resurf 2. A vendor-published schema with representative note and attachment examples, or a minimal app-generated legacy vault with provenance, would provide the missing evidence. No app was launched, no private endpoints were probed, and the downloaded error pages were discarded.

A later anonymous HEAD request on each of the same official legacy links returned HTTP 429 with an HTML content type and no redirect in the response. The direct legacy import check still needs a documented schema or a real app-generated 1.x vault.

## Legacy fixture availability

A recheck of both legacy Mac URLs returned HTTP 429 with a Vercel challenge and no redirect. The mounted and installed copies both identify as 2.16.0 (144). No publisher-provided 1.x fixture was found. A synthetic 1.x vault with a note, original attachment, tag and Space would allow the documented Build 144 migration to be checked on a disposable copy. The resulting 2.x backup can then be imported into Scrollable and compared field by field. The separate 1.x import remains unverified. [Legacy migration guide](https://resurf.so/blog/migrate-from-resurf-1) · [Import guide](https://resurf.so/guides/import)

The Preview 75 fixture search rechecked both publisher endpoints and received the same HTTP 429 challenge. The publisher identifies their payload as the final Electron release, labeled 2.0 beta. A usable copy of that release or a representative pre-Swift vault would allow the comparison to continue. [Apple Silicon download](https://resurf.so/download/mac?legacy=arm64) · [Intel download](https://resurf.so/download/mac?legacy=x64)
