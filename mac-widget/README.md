# Resurface widget

The WidgetKit extension is `org.thekozugroup.Scrollable.ResurfaceWidget` inside `org.thekozugroup.Scrollable`. Its timeline kind is `ScrollableResurface`. Enable **Share captures with Resurface widget** in General settings to publish capture titles, IDs, dates, and Inbox count. Sharing defaults off. Widget gallery previews use a placeholder.

A signed deployment can set the same `ScrollableWidgetGroup` Info.plist value and corresponding App Group entitlement on both targets. Sign both targets with authorization for that group. The publisher and reader prefer the configured container when macOS returns it. The ad-hoc preview leaves the group unset. It uses `~/Library/Application Support/Scrollable Widget/resurface.json`, with a single-file read-only exception on the widget. Scrollable writes the snapshot atomically with a 0700 directory and 0600 file.

Switching vaults or turning sharing off removes snapshots synchronously and invalidates pending publication. WidgetKit controls when it displays a refreshed timeline. A stale tile may remain visible temporarily. Its link opens a capture only if sharing is enabled, the active vault matches the current snapshot, and that snapshot contains the capture. The link includes a hash of the canonical vault path and the database file’s device and inode. Replacing the database file invalidates links from the previous copy, even when the vault path and capture IDs stay the same.

`tests/run_widget_sandbox_probe.sh` signs a helper with the same filename-only exception pattern at an isolated home-relative path. On macOS 27.2 it read the fixture and received access-denied errors writing it or reading a sibling file and sibling vault. macOS may retain protected metadata for the helper’s unique sandbox container. Verification covered the sandboxed helper and the signed extension binary. It did not exercise the system gallery or a live timeline.

The selection uses up to 100 oldest active captures and rotates on three-hour slots. There is no cover or open-history weighting.

[Apple’s temporary file exception documentation](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/AppSandboxTemporaryExceptionEntitlements.html) · [App Group authorization on macOS](https://developer.apple.com/documentation/xcode/accessing-app-group-containers)
