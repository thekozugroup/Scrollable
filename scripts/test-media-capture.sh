#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
if [ "$#" -ne 1 ] || [ ! -x "$1" ]; then
    echo "Usage: $0 /path/to/built/scrollable" >&2
    exit 2
fi
helper="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
scratch_root="${SCROLLABLE_TEST_TMPDIR:-/private/tmp/ai-development}"
mkdir -p "$scratch_root"
work="$(mktemp -d "$scratch_root/scrollable-media-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/prefs"
export CFFIXED_USER_HOME="$work/prefs"
export TMPDIR="$work/"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
app="$work/MediaCaptureFixtures.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$work/fixtures" "$work/source"
ln -s "$helper" "$app/Contents/Helpers/scrollable"
cp "$root"/mac/*.swift "$work/source/"
sources=()
for source in "$work"/source/*.swift; do
    if [ "$(basename "$source")" != ScrollableApp.swift ]; then sources+=("$source"); fi
done
module_cache="${SCROLLABLE_SWIFT_CACHE:-$work/swift-cache}"
xcrun swiftc -D SCROLLABLE_FIXTURE -swift-version 5 -target "$(uname -m)-apple-macos14.0" -module-cache-path "$module_cache" \
    "${sources[@]}" "$root/tests/media_capture_fixtures.swift" "$root/tests/agent_selection_fixtures.swift" -o "$app/Contents/MacOS/MediaCaptureFixtures"
"$app/Contents/MacOS/MediaCaptureFixtures" "$work/fixtures"
