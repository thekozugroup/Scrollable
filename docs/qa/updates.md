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
