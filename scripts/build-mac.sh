#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
if ! command -v cargo >/dev/null && [ -x /opt/homebrew/opt/rustup/bin/cargo ]; then
    export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
fi
work="${SCROLLABLE_BUILD_DIR:-$root/.build}"
out="${1:-$root/dist/Palette.app}"
mkdir -p "$work" "$(dirname "$out")"
# Build into staging so compilation failures leave an existing app usable.
stage="$(mktemp -d "$(dirname "$out")/.scrollable-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Palette.app"
share="$app/Contents/PlugIns/ScrollableShare.appex"
widget="$app/Contents/PlugIns/ScrollableWidget.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources" "$share/Contents/MacOS" "$widget/Contents/MacOS"
cp mac/Info.plist "$app/Contents/Info.plist"
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
build="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$app/Contents/Info.plist")"
if [ -n "${SCROLLABLE_RELEASE_TAG:-}" ]; then
    case "${SCROLLABLE_RELEASE_TAG#v}" in
        "$version"|"$version-preview.$build") ;;
        *) echo "SCROLLABLE_RELEASE_TAG does not match version $version and build $build." >&2; exit 1 ;;
    esac
    /usr/bin/plutil -replace ScrollableReleaseTag -string "$SCROLLABLE_RELEASE_TAG" "$app/Contents/Info.plist"
fi
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/cargo}"
export CLANG_MODULE_CACHE_PATH="$work/clang"
export MACOSX_DEPLOYMENT_TARGET=14.0
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
plugins="$(xcrun --sdk macosx --show-sdk-platform-path)/Developer/usr/lib/swift/host/plugins"
swift_options=(-sdk "$sdk" -j "${SCROLLABLE_JOBS:-2}")
if [ -d "$plugins" ]; then swift_options+=(-plugin-path "$plugins"); fi
# Set SCROLLABLE_UNIVERSAL=1 to package Apple silicon and Intel together.
archs=("$(uname -m)")
if [ "${SCROLLABLE_UNIVERSAL:-0}" = 1 ]; then archs=(arm64 x86_64); fi
if [[ " ${archs[*]} " == *" arm64 "* ]]; then
    embed_build=(xcrun swift build --package-path "$root/mac-embedding" --scratch-path "$work/embedding"
        --cache-path "$work/swiftpm-cache" --manifest-cache local --force-resolved-versions
        --triple arm64-apple-macosx14.0 -c release -j "${SCROLLABLE_JOBS:-2}")
    "${embed_build[@]}"
    embed_bin="$("${embed_build[@]}" --show-bin-path)/scrollable-embed"
    cp "$embed_bin" "$app/Contents/Helpers/scrollable-embed"
    notices="$app/Contents/Resources/GemmaEmbedLicenses"
    mkdir -p "$notices"
    for notice in LICENSE NOTICE THIRD_PARTY_NOTICES; do
        cp "$work/embedding/checkouts/gemma-embed-swift/$notice" "$notices/"
    done
    codesign --force --sign - "$app/Contents/Helpers/scrollable-embed"
fi
for arch in "${archs[@]}"; do
    target="$arch-apple-darwin"
    if [ "$arch" = arm64 ]; then target=aarch64-apple-darwin; fi
    if [ "$arch" = "$(uname -m)" ]; then
        cargo build --locked --release --jobs "${SCROLLABLE_JOBS:-2}"
        helper="$CARGO_TARGET_DIR/release/scrollable"
    else
        cargo build --locked --target "$target" --release --jobs "${SCROLLABLE_JOBS:-2}"
        helper="$CARGO_TARGET_DIR/$target/release/scrollable"
    fi
    cp "$helper" "$stage/helper-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/*.swift -o "$stage/app-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -D SCROLLABLE_UPDATE_HELPER \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/UpdateRelease.swift mac/UpdateInstall.swift -o "$stage/update-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -D SCROLLABLE_PREVIEW_HELPER \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/ContentExtraction.swift mac-preview/*.swift -o "$stage/preview-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -D SCROLLABLE_MEANING_HELPER \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/LocalSearchIndex.swift mac/SemanticRanking.swift mac/VisualFeaturePrint.swift mac/ImageComposition.swift mac/ImageStyleRank.swift mac-meaning/*.swift -o "$stage/meaning-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -application-extension \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation \
        mac-share/*.swift -o "$stage/share-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -application-extension \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/WidgetSnapshot.swift mac-widget/*.swift -o "$stage/widget-$arch"
done
xcrun lipo -create "$stage"/widget-* -output "$widget/Contents/MacOS/ScrollableWidget"
cp mac-widget/Info.plist "$widget/Contents/Info.plist"
xcrun lipo -create "$stage"/app-* -output "$app/Contents/MacOS/Scrollable"
xcrun lipo -create "$stage"/helper-* -output "$app/Contents/Helpers/scrollable"
xcrun lipo -create "$stage"/update-* -output "$app/Contents/Helpers/scrollable-update"
xcrun lipo -create "$stage"/share-* -output "$share/Contents/MacOS/ScrollableShare"
cp mac-share/Info.plist "$share/Contents/Info.plist"
xcrun lipo -create "$stage"/meaning-* -output "$app/Contents/Helpers/scrollable-meaning"
xcrun lipo -create "$stage"/preview-* -output "$app/Contents/Helpers/scrollable-preview"
for extension in "$share" "$widget"; do
    /usr/libexec/PlistBuddy -c "Set CFBundleShortVersionString $version" "$extension/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set CFBundleVersion $build" "$extension/Contents/Info.plist"
done
# Canonicalize the widget identifier before AMFI evaluates its signed plist.
/usr/bin/plutil -convert binary1 "$widget/Contents/Info.plist"
cp mac/AppIcon.icns "$app/Contents/Resources/"
cp -R mac/AgentIcons "$app/Contents/Resources/"
codesign --force --sign - "$app/Contents/Helpers/scrollable"
codesign --force --sign - "$app/Contents/Helpers/scrollable-meaning"
codesign --force --sign - "$app/Contents/Helpers/scrollable-preview"
codesign --force --sign - "$app/Contents/Helpers/scrollable-update"
/usr/bin/plutil -convert xml1 -o "$stage/widget-entitlements.plist" mac-widget/Entitlements.plist
codesign --force --sign - --entitlements "$stage/widget-entitlements.plist" "$widget"
codesign --verify --strict "$widget"
codesign --force --sign - --entitlements mac-share/Entitlements.plist "$share"
codesign --verify --strict "$share"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [ -e "$out" ]; then
    [ ! -L "$out" ] && [ -d "$out" ] && \
        [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$out/Contents/Info.plist")" = "org.thekozugroup.Scrollable" ] || {
        echo 'Output is not a Palette app bundle.' >&2; exit 1;
    }
    mv "$out" "$stage/previous.app"
fi
if ! mv "$app" "$out"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "$out"; fi
    exit 1
fi
echo "$out"
