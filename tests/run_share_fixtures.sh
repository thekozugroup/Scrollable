#!/bin/bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd -P)"
root="${SHARE_FIXTURE_ROOT:-/private/tmp/ai-development}"
mkdir -p "$root"
scratch="$(mktemp -d "$root/share-fixtures.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/tmp"
export TMPDIR="$scratch/tmp/" CLANG_MODULE_CACHE_PATH="$scratch/clang"
# Disable core dumps for fixture failures.
ulimit -c 0
cache="${SHARE_SWIFT_CACHE:-$scratch/swift}"
xcrun swiftc -j 2 -swift-version 5 -parse-as-library -module-cache-path "$cache" \
    -target "$(uname -m)-apple-macos14.0" "$repo/mac-share/SharedAttachment.swift" \
    "$repo/mac-share/ShareDraft.swift" "$repo/tests/share_fixtures.swift" -o "$scratch/share-fixtures"
codesign --force --sign - "$scratch/share-fixtures"
codesign --verify --strict "$scratch/share-fixtures"
"$scratch/share-fixtures" "$scratch" "$@"
