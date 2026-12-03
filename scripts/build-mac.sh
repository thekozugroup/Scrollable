#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
cd "$root"
if ! command -v cargo >/dev/null && [ -x /opt/homebrew/opt/rustup/bin/cargo ]; then
    export PATH="/opt/homebrew/opt/rustup/bin:$PATH"
fi
work="${SCROLLABLE_BUILD_DIR:-$root/.build}"
out="${1:-$root/dist/Scrollable.app}"
mkdir -p "$work" "$(dirname "$out")"
# Build into staging so compilation failures leave an existing app usable.
stage="$(mktemp -d "$(dirname "$out")/.scrollable-build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
app="$stage/Scrollable.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$work/cargo}"
export CLANG_MODULE_CACHE_PATH="$work/clang"
export MACOSX_DEPLOYMENT_TARGET=14.0
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
sdk="$(xcrun --sdk macosx --show-sdk-path)"
plugins="$(xcrun --sdk macosx --show-sdk-platform-path)/Developer/usr/lib/swift/host/plugins"
swift_options=(-sdk "$sdk")
if [ -d "$plugins" ]; then swift_options+=(-plugin-path "$plugins"); fi
cargo build --locked --release --jobs "${SCROLLABLE_JOBS:-2}"
install -m 755 "$CARGO_TARGET_DIR/release/scrollable" "$app/Contents/Helpers/scrollable"
xcrun swiftc "${swift_options[@]}" -swift-version 5 -O -parse-as-library -module-cache-path "$work/swift-cache" \
    -target "$(uname -m)-apple-macos14.0" mac/*.swift -o "$app/Contents/MacOS/Scrollable"
cp mac/Info.plist "$app/Contents/Info.plist"
if [ -f mac/AppIcon.icns ]; then cp mac/AppIcon.icns "$app/Contents/Resources/"; fi
codesign --force --sign - "$app/Contents/Helpers/scrollable"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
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
