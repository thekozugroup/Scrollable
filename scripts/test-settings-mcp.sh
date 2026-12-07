#!/bin/bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd -P)"
if [ "$#" != 1 ]; then
    echo "Usage: $0 /absolute/path/to/settings-mcp.png" >&2
    exit 2
fi
case "$1" in /*) output="$1" ;; *) echo "Pass an absolute PNG path." >&2; exit 2 ;; esac
scratch_root="${SCROLLABLE_TEST_TMPDIR:-/private/tmp/ai-development}"
mkdir -p "$scratch_root"
work="$(mktemp -d "$scratch_root/scrollable-settings-test.XXXXXX")"
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/prefs"
export CFFIXED_USER_HOME="$work/prefs"
trap 'exit 130' INT
trap 'exit 143' TERM
ulimit -c 0
mkdir "$work/tmp" "$work/vault" "$work/source"
export TMPDIR="$work/tmp/" SCROLLABLE_VAULT="$work/vault"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
cp "$repo"/mac/*.swift "$work/source/"
sources=()
for source in "$work"/source/*.swift; do
    if [ "$(basename "$source")" != ScrollableApp.swift ]; then sources+=("$source"); fi
done
xcrun swiftc -D SCROLLABLE_FIXTURE -j 2 -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos14.0" \
    -module-cache-path "${SCROLLABLE_SWIFT_CACHE:-$work/swift-cache}" \
    "${sources[@]}" "$repo/tests/settings_mcp_fixtures.swift" -o "$work/settings-mcp"
suite="org.thekozugroup.Scrollable.QA.Settings.$(uuidgen)"
"$work/settings-mcp" "$work/vault" "$work/settings-mcp.png" "$suite"
cp "$work/settings-mcp.png" "$output"
