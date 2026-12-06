#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
if ! command -v cargo >/dev/null && [ -x /opt/homebrew/opt/rustup/bin/cargo ]; then
    export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
fi
if ! command -v cmake >/dev/null && [ -x /Applications/CMake.app/Contents/bin/cmake ]; then
    export PATH="/Applications/CMake.app/Contents/bin:$PATH"
fi
if ! command -v cmake >/dev/null; then
    echo "CMake is required to build the local speech engine." >&2
    exit 1
fi
work="${SCROLLABLE_BUILD_DIR:-$root/.build}"
out="${1:-$root/dist/Scrollable.app}"
mkdir -p "$work" "$(dirname "$out")"
# Build into staging so compilation failures leave an existing app usable.
stage="$(mktemp -d "$(dirname "$out")/.scrollable-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Scrollable.app"
share="$app/Contents/PlugIns/ScrollableShare.appex"
widget="$app/Contents/PlugIns/ScrollableWidget.appex"
safari="$app/Contents/PlugIns/ScrollableSafari.appex"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources" "$share/Contents/MacOS" "$widget/Contents/MacOS" "$safari/Contents/MacOS" "$safari/Contents/Resources"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/cargo}"
export CLANG_MODULE_CACHE_PATH="$work/clang"
export MACOSX_DEPLOYMENT_TARGET=14.0
export WHISPER_DONT_GENERATE_BINDINGS=1
export GGML_NATIVE=OFF
CMAKE_BUILD_PARALLEL_LEVEL="${SCROLLABLE_JOBS:-2}"
export CMAKE_BUILD_PARALLEL_LEVEL
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
plugins="$(xcrun --sdk macosx --show-sdk-platform-path)/Developer/usr/lib/swift/host/plugins"
swift_options=(-sdk "$sdk")
if [ -d "$plugins" ]; then swift_options+=(-plugin-path "$plugins"); fi
# Set SCROLLABLE_UNIVERSAL=1 to package Apple silicon and Intel together.
archs=("$(uname -m)")
if [ "${SCROLLABLE_UNIVERSAL:-0}" = 1 ]; then archs=(arm64 x86_64); fi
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
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -D SCROLLABLE_PREVIEW_HELPER \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/ContentExtraction.swift mac-preview/*.swift -o "$stage/preview-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -D SCROLLABLE_MEANING_HELPER \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/LocalSearchIndex.swift mac/SemanticRanking.swift mac/VisualFeaturePrint.swift mac/ImageComposition.swift mac-meaning/*.swift -o "$stage/meaning-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -application-extension \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation \
        mac-share/*.swift -o "$stage/share-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -application-extension \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        mac/WidgetSnapshot.swift mac-widget/*.swift -o "$stage/widget-$arch"
    xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -application-extension \
        -module-cache-path "$work/swift-cache" -target "$arch-apple-macos14.0" \
        -Xlinker -e -Xlinker _NSExtensionMain -framework Foundation \
        mac-safari/SafariCaptureHandler.swift -o "$stage/safari-$arch"
done
xcrun lipo -create "$stage"/widget-* -output "$widget/Contents/MacOS/ScrollableWidget"
cp mac-widget/Info.plist "$widget/Contents/Info.plist"
xcrun lipo -create "$stage"/app-* -output "$app/Contents/MacOS/Scrollable"
xcrun lipo -create "$stage"/helper-* -output "$app/Contents/Helpers/scrollable"
xcrun lipo -create "$stage"/share-* -output "$share/Contents/MacOS/ScrollableShare"
cp mac-share/Info.plist "$share/Contents/Info.plist"
xcrun lipo -create "$stage"/meaning-* -output "$app/Contents/Helpers/scrollable-meaning"
xcrun lipo -create "$stage"/preview-* -output "$app/Contents/Helpers/scrollable-preview"
xcrun lipo -create "$stage"/safari-* -output "$safari/Contents/MacOS/ScrollableSafari"
cp mac-safari/Info.plist "$safari/Contents/Info.plist"
for extension in "$share" "$widget" "$safari"; do
    for key in CFBundleShortVersionString CFBundleVersion; do
        value="$(/usr/libexec/PlistBuddy -c "Print $key" mac/Info.plist)"
        /usr/libexec/PlistBuddy -c "Set $key $value" "$extension/Contents/Info.plist"
    done
done
cp browser/capture.html browser/capture.js browser/draft.js browser/menu.js "$safari/Contents/Resources/"
cp browser/manifest.safari.json "$safari/Contents/Resources/manifest.json"
cp mac/Info.plist "$app/Contents/Info.plist"
cp mac/AppIcon.icns "$app/Contents/Resources/"
cp docs/voice-model-notices.txt "$app/Contents/Resources/"
codesign --force --sign - "$app/Contents/Helpers/scrollable"
codesign --force --sign - "$app/Contents/Helpers/scrollable-meaning"
codesign --force --sign - "$app/Contents/Helpers/scrollable-preview"
codesign --force --sign - --entitlements mac-widget/Entitlements.plist "$widget"
codesign --verify --strict "$widget"
codesign --force --sign - --entitlements mac-share/Entitlements.plist "$share"
codesign --verify --strict "$share"
codesign --force --sign - --entitlements mac-safari/Entitlements.plist "$safari"
codesign --verify --strict "$safari"
codesign --force --sign - "$app"
bash mac-safari/verify-bundle.sh "$app"
if [ -e "$out" ]; then
    [ ! -L "$out" ] && [ -d "$out" ] && \
        [ "$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$out/Contents/Info.plist")" = "org.thekozugroup.Scrollable" ] || {
        echo 'Output is not a Scrollable app bundle.' >&2; exit 1;
    }
    mv "$out" "$stage/previous.app"
fi
if ! mv "$app" "$out"; then
    if [ -e "$stage/previous.app" ]; then mv "$stage/previous.app" "$out"; fi
    exit 1
fi
echo "$out"
