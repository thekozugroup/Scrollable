# macOS preview updates

Choose **Scrollable → Check for Updates…**. The window checks the public Scrollable GitHub release list and compares its newest supported version with the running bundle. Check Again retries failed or stale checks. Public previews use `CFBundleShortVersionString` and the numeric `CFBundleVersion` as the preview number. New packaging must keep the preview’s build number in sync with its tag.

If a newer release is available, **Release Notes** opens its GitHub page. **Download ZIP…** asks where to save the archive. Scrollable accepts the expected universal ZIP name and repository URL, checks the published byte count and SHA-256 digest, and saves the verified archive with macOS quarantine metadata. If the release omits a valid digest, the notes are available and the download button is absent. Failed or canceled downloads discard staging and leave the chosen destination and running app intact.

## Manual installation

1. Use **Show Archive in Finder** and quit Scrollable.
2. Extract the ZIP and move the new `Scrollable.app` to a local folder you choose. Keep the previous app until the replacement opens successfully.
3. Open the new app. The vault stays at its existing location. The updater does not launch the downloaded app, install into Applications, or change Gatekeeper settings.

A matching digest verifies the bytes against GitHub’s release metadata. It does not provide a separate publisher signature or Apple notarization. If macOS blocks the ad-hoc-signed preview, the previous app remains available.

## QA

- A local HTTP server served a synthetic ZIP and release feed. Tests checked draft exclusion, version comparison, no update at the installed version, missing digest, mismatched artifact origin, allowed and denied redirects, correct archive bytes, existing destination preservation, altered ZIP bytes, short and overlong transfers, and HTTP failure.
- Read-only public discovery returned `v0.1.0-preview.4` and SHA-256 metadata for `Scrollable-macOS-universal.zip`. No public artifact was downloaded by the fixture test.
- The packaged preview’s native Check for Updates menu opened a window displaying its actual build version. A live release check reported it current. Replacing an installed app through Finder remains unverified.

The [publisher update guide](https://resurf.so/guides/updates) informed the menu location. The [GitHub release API](https://docs.github.com/en/rest/releases/releases#list-releases) supplies the public release metadata.

## Reference and installation assessment

The [Resurf update guide](https://resurf.so/guides/updates) describes automatic downloads, installation on quit or restart, and a manual Check for Updates entry. Scrollable currently provides manual discovery and a verified download; it does not install or restart automatically.

On December 3, 2026, GitHub release metadata identified preview 12's universal ZIP as 10,112,327 bytes with SHA-256 `abf1c0d72306f20f0105e7a4a621937b365c7f6e6a84c898d40442f39a26c9d3`. A disposable download matched that digest. The extracted app identified itself as `org.thekozugroup.Scrollable`, build 12; `codesign --verify --deep --strict` passed, but the signature was ad hoc with no team identifier and `spctl --assess --type execute` returned `rejected`. This was an assessment of the extracted release, not a launch attempt or an ordinary-user installation. The downloaded ZIP in this command-line check did not acquire browser quarantine; the in-app downloader applies quarantine separately.

A matching GitHub digest proves the artifact matches the release metadata, not a separately authenticated developer identity. The observed ad-hoc signing and failed system assessment do not support claiming a safe unattended replacement and restart under normal macOS policy. The supported preview flow therefore keeps installation explicit: extract into a separate folder and retain the old app until the new copy opens. No Gatekeeper or quarantine setting was changed. An ordinary-user upgrade through the app and Finder remains unverified; it requires a GUI lease and a normally downloaded, quarantined release. Developer ID signing and notarization, plus a verified rollback design, are prerequisites to evaluating automatic replacement without weakening system protections.

## Preview 14 to Preview 15 live verification

On December 3, 2026, a scratch Swift executable compiled with production `mac/UpdateRelease.swift` used the default GitHub endpoints and redirect policy. The check with installed version `0.1.0-preview.14` found `0.1.0-preview.15`. A second check at version 15 returned no update. The production downloader accepted all 10,511,083 bytes of `Scrollable-macOS-universal.zip`, and an independent SHA-256 calculation matched the published `2c9bee5b27c072ea9a13279a54647ea2e851c3b03be8c72d4212beb306bedf28`. ZIP integrity testing and extraction passed. [Preview 15 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.15)

The extracted bundle identified itself as `org.thekozugroup.Scrollable`, version `0.1.0`, build `15`. Strict deep signature validation and the seven-executable bundle check passed. The app was ad-hoc signed with no team identifier. Read-only `spctl --assess --type execute` rejected it with exit status 3. The harness exercised the downloader, while the native save panel and its quarantine-writing step were outside the harness. No app launch, in-place replacement or security settings change occurred.

**Reference metadata.** The installed Resurf bundle's public Info.plist read `2.16.0`, build `144`. The publisher's changelog likewise listed `2.16.0`. The documented helper `--version` reports the CLI version, and the recorded public command inventory has no app-update discovery command. The publisher documents live discovery through the app menu or General settings, so reference discovery and installation remain unmeasured. [Resurf changelog](https://resurf.so/changelogs) · [Update guide](https://resurf.so/guides/updates) · [Build 144 CLI inventory](../reference-cli-inventory.md)

## Preview 15 to Preview 16 live verification

On December 3, 2026, a scratch harness compiled with production `mac/UpdateRelease.swift` discovered `0.1.0-preview.16` from version 15 and returned no update when queried at version 16. The production downloader accepted all 10,703,294 bytes. An independent SHA-256 check matched `5654f03c674faf7051a9ba24dfd264b47413bdef3009830e1f153a44b1b8141d`. ZIP integrity and extraction passed. The extracted app reported version 0.1.0, build 16. Strict deep signature verification and architecture checks passed for all seven executables, with arm64 and x86_64 present. [Preview 16 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.16)

The signature was ad hoc with no team identifier. Gatekeeper assessment rejected the extracted app with exit status 3. The accessible keychain search reported zero valid code-signing identities. No app was launched, no archive was installed, and no security settings were changed.

**Reference discovery.** The installed Resurf bundle still reported 2.16.0 build 144, and the official changelog listed 2.16.0. Build 144's documented helper exposes the CLI version and capture edits, but no app-update query. Its public guide documents a native update menu and says automatic installation can occur on quit. The reference app was left closed because this check had no verified synthetic-only launch route with the existing automatic-update preference preserved. The changelog and bundle metadata are the read-only observations. Live reference discovery, installation and restart remain open. [Resurf changelog](https://resurf.so/changelogs) · [Update guide](https://resurf.so/guides/updates)

## Preview 17 to Preview 18 live verification

The production updater discovered Preview 18 from Preview 17 and reported no update from Preview 18. It downloaded and verified the 10,901,216-byte archive. Independent ZIP integrity and SHA-256 checks passed. This exercised the production network and digest path through a scratch harness. Finder installation of a normally quarantined download and restart remain open. [Preview 18 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.18)

The same production path discovered Preview 19 from Preview 18 and reported no update from Preview 19. The 10,923,494-byte archive passed the updater's digest check, independent SHA-256 verification and ZIP integrity testing. [Preview 19 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.19)

Preview 19 discovered Preview 20 and Preview 20 reported no update. The production updater verified 11,004,782 bytes. The archive matched an independent release download and passed ZIP integrity testing. Normal installation and restart remain open. [Preview 20 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.20)

## Build 144 and Preview 25 discovery

Resurf **Settings → General → Updates** showed version **2.16.0 (144)** and Automatic updates on. **Check now** changed the status to **You're up to date**. No release or installation action was offered, and the app quit with its update setting unchanged.

Scrollable's production updater discovered Preview 25 from Preview 24 and reported no newer release for Preview 25. The 11,082,918-byte download matched both the uploaded ZIP and a separate GitHub download. The updater's restart and installation comparison remains open. [Preview 25 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.25)

## Preview 29 to Preview 30 native download and launch

Preview 29's **Check for Updates…** window offered Preview 30. Its native save panel wrote the verified 11,672,749-byte archive to a disposable local folder. Independent SHA-256 matched the public release and Finder selected the archive through **Show Archive in Finder**. Apple Archive Utility extracted build 30, and macOS quarantine metadata remained on both the ZIP and the extracted app. [Preview 30 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.30)

Opening that bundle from Finder started a translocated Scrollable process. The app exposed no observed Library window, two Apple Event requests timed out, and the sampled process had not progressed past the dynamic loader entry point. A separate Gatekeeper assessment rejected the extracted bundle. The task terminated only the test process. This establishes native download and extraction. The install, usable restart, and paired Resurf install cases remain open.

The production client later discovered Preview 31 from Preview 30. Its verified download matched a separate GitHub download byte-for-byte. Checking at Preview 31 found no newer release. [Preview 31 release](https://github.com/thekozugroup/Scrollable/releases/tag/v0.1.0-preview.31)

## General settings update check in Preview 237

Build 144 showed the installed version and an Automatic updates switch in **Settings → General → Updates**. Clicking **Check now** changed the label in the same row to **You're up to date**. There was no newer build to install. Preview 236 opened the standalone updates window from that row. Preview 237 checks the feed inline and shows the installed version, progress, result and retry control. When a newer release exists, **View update** opens the verified ZIP workflow. The app menu continues to open that window directly.

The downloaded Preview 236 bundle had no signing team and failed Gatekeeper assessment with exit status 3. This Mac has no valid code-signing identities. A signed restart and automatic install-on-quit are still open. The preview retains manual verified downloads with quarantine metadata. [Resurf update guide](https://resurf.so/guides/updates) · [Apple notarization](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

## What’s new in Preview 306

The Build 144 workspace menu offers **What’s new**. It opens a native sheet with the publication date, release heading, categorized changes, and **Open full changelog**. The paired Scrollable sheet opens from the same menu and loads the latest public Scrollable title, date, and notes through the existing release client. It shows notes when the running preview is current. Scrollable’s release entries use the published text and do not have Resurf’s change badges. The foreground check exercised the menu, the sheet, its changelog control, and Escape. The browser destination was left unopened.

The update window explains preview signing before download. The existing verified ZIP and manual installation path continues to apply. The host reported zero valid code-signing identities, and signed installation and automatic restart remain open.
