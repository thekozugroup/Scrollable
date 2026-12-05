# Resurf build 144 Space metadata

Measured December 3, 2026 UTC using Resurf 2.16.0 (144), bundled helper 2.0.0. Every data command used `--vault` pointing at a disposable copy of the synthetic vault plus `--json --non-interactive`. The UI-export evidence came from the existing synthetic build-144 mixed backup. The GUI and user settings were outside the check.

## Public CLI

`space --help` and `capabilities` advertise `space create` and `space list`. Create takes a name and optional `--color` and `--icon`. The capability scopes are `vault.write` for create and `vault.read` for list. An explicit `space rename A B` probe returned `invalid_usage` and did not rename a Space. The publisher documents name, color, and icon editing in the Mac **Edit space…** UI. Name saves on Return and color and icon save on selection. The CLI probe establishes no rename persistence or replication semantics. [Publisher Spaces guide](https://resurf.so/guides/spaces)

| Operation | Observed JSON data |
| --- | --- |
| Create | `data.outcome` is `created` or `existing`. `data.space` contains `id`, `name`, `sortOrder`, `createdAt`, and `updatedAt`. It includes `color` and `icon` if supplied. |
| List | `data.spaces` is an array of the same Space record shape. The records appeared in ascending `sortOrder`, starting at 10 and increasing by 10 per creation in this fixture. |
| Default | Omitting both options omitted both keys from the CLI result and registry record. Supplying an empty option value stored the empty string. |
| Invalid name | Whitespace alone returned `invalid_field` with `details.field: "name"`. Leading and trailing whitespace was trimmed on a valid name. |

Creating `" Probe Default "` stored `Probe Default`. Repeating with the normalized name, lowercase spelling, and uppercase spelling surrounded by spaces returned `existing` with the original name, ID, order, and timestamps. Requested color or icon changes on repeated create were ignored. SHA-256 of `System/shared/spaces.json` remained identical across a repeated write with different color and icon. Use create as an idempotent lookup-or-create operation.

## Accepted values

Help describes an accent color in hex notation and an app icon name or emoji. The following inputs were actually accepted and persisted verbatim by the CLI.

| Option | Accepted values |
| --- | --- |
| Color | `#ABCDEF`, `ABCDEF`, `#abc`, `#12345678`, `red`, `#G12345`, `" #00FfFa "`, and the empty string. |
| Icon | `folder`, `star`, `square.and.arrow.up`, `🧪`, `👩🏽‍💻`, `😀😀`, `fake_scoped_name_42`, `white space`, and the empty string. |

The probes found no syntax or enum validation for those values. They do not establish an exhaustive allowed set, a UI picker inventory, or how unsupported values render.

## UI-exported vault data

`System/shared/spaces.json` in the build-144 mixed backup is an array. The two synthetic UI-created Spaces, **QA Layout** and **QA Type**, have `icon: "folder"`, no `color` key, and `needsUpload: true`. Their `sortOrder` values are 10 and 20. The same `needsUpload` field appeared on CLI-created registry records but was omitted by CLI list and create responses. No UI-created custom color or icon was present in this backup.

The Amber capture's `capture.json` references those records by ID in `organization.spaceIds` and designates **QA Layout** via `organization.primarySpaceId`. Display names and appearance belong to the shared Space registry. [Mixed backup evidence](mixed-backup.md)

## Empty Space import in Preview 147

Build 144's public helper created two ordinary Spaces in a disposable copy of the empty backup. Its capture list returned zero records and its Space list returned both names, two icon values and one color. Preview 146 imported zero Spaces from that folder. The Preview 147 preview reported two new Spaces and zero captures with no destination change. Import reported two Spaces and zero captures, and the Space name, color and icon projections matched both records. A retry skipped both and source hashes stayed identical. The integration test also verifies that a retry preserves a local rename and deletion, Smart and deleted registry entries are not created as empty ordinary Spaces, and the remaining empty Space arrives at a local replica.

In the downloaded Preview 147 app, Settings → Data accepted the folder through the native picker, displayed zero valid captures and two new Spaces, and enabled Import. The confirmation showed both counts. After confirmation, Settings reported two imported Spaces and the downloaded CLI listed both in that disposable vault.
