#!/bin/bash
set -euo pipefail
app="${1:?Pass the built Scrollable.app path}"
extension="$app/Contents/PlugIns/ScrollableSafari.appex"
info="$extension/Contents/Info.plist"
resources="$extension/Contents/Resources"
plist=/usr/libexec/PlistBuddy
test "$("$plist" -c 'Print CFBundleIdentifier' "$info")" = org.thekozugroup.Scrollable.Safari
test "$("$plist" -c 'Print NSExtension:NSExtensionPointIdentifier' "$info")" = com.apple.Safari.web-extension
test "$("$plist" -c 'Print NSExtension:NSExtensionPrincipalClass' "$info")" = ScrollableSafariCaptureHandler
for key in CFBundleVersion CFBundleShortVersionString; do
    test "$("$plist" -c "Print $key" "$info")" = "$("$plist" -c "Print $key" "$app/Contents/Info.plist")"
done
for resource in manifest.json capture.html capture.js draft.js menu.js; do
    test -s "$resources/$resource"
done
test "$(plutil -extract manifest_version raw "$resources/manifest.json")" = 3
codesign --verify --deep --strict "$app"
for image in \
    MacOS/Scrollable Helpers/scrollable Helpers/scrollable-meaning Helpers/scrollable-preview \
    PlugIns/ScrollableShare.appex/Contents/MacOS/ScrollableShare \
    PlugIns/ScrollableWidget.appex/Contents/MacOS/ScrollableWidget \
    PlugIns/ScrollableSafari.appex/Contents/MacOS/ScrollableSafari; do
    test -x "$app/Contents/$image"
    test "$(xcrun lipo -archs "$app/Contents/$image")" = "$(xcrun lipo -archs "$app/Contents/MacOS/Scrollable")"
done
echo "Safari metadata, resources, seven executable paths, and bundle signature verified"
