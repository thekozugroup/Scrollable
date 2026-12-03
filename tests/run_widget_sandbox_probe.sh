#!/bin/bash
set -euo pipefail
repo="$(cd "$(dirname "$0")/.." && pwd -P)"
root="${WIDGET_FIXTURE_ROOT:-/private/tmp/ai-development}"
scratch="$(mktemp -d "$root/widget-sandbox.XXXXXXXX")"
fixture=
identifier="org.thekozugroup.Scrollable.WidgetProbe.$(/usr/bin/uuidgen)"
container="$HOME/Library/Containers/$identifier"
test ! -e "$container"
trap 'if [ -n "$fixture" ]; then rm -rf "$fixture"; fi; rm -rf "$scratch"; if [ -d "$container" ] && [ ! -L "$container" ]; then rm -rf "$container"; fi' EXIT
mkdir "$scratch/tmp"
export TMPDIR="$scratch/tmp/" CLANG_MODULE_CACHE_PATH="$scratch/clang"
umask 077

# Reproduce the production rule at an isolated home-relative filename.
# This avoids opening or overwriting the live widget inbox.
fixture="$(mktemp -d "$HOME/Library/Application Support/Scrollable-Widget-QA.XXXXXXXX")"
relative="${fixture#"$HOME"}"
mkdir "$fixture/Widget" "$fixture/Vault"
printf '%s\n' '{"fixture":"synthetic-widget"}' > "$fixture/Widget/resurface.json"
printf '%s\n' 'synthetic sibling' > "$fixture/Widget/sibling.json"
printf '%s\n' 'synthetic vault' > "$fixture/Vault/scrollable.sqlite3"
cp "$repo/mac-widget/Entitlements.plist" "$scratch/Entitlements.plist"
key='com.apple.security.temporary-exception.files.home-relative-path.read-only'
/usr/libexec/PlistBuddy -c "Set :$key:0 $relative/Widget/resurface.json" "$scratch/Entitlements.plist"
cat > "$scratch/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleIdentifier</key><string>$identifier</string></dict></plist>
PLIST
xcrun clang "$repo/tests/widget_sandbox_probe.c" \
    -Wl,-sectcreate,__TEXT,__info_plist,"$scratch/Info.plist" -o "$scratch/widget-probe"
codesign --force --identifier "$identifier" --sign - --entitlements "$scratch/Entitlements.plist" "$scratch/widget-probe"
codesign --verify --strict "$scratch/widget-probe"
"$scratch/widget-probe" "$fixture/Widget/resurface.json" "$fixture/Widget/sibling.json" "$fixture/Vault/scrollable.sqlite3"
