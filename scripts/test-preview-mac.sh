#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd -P)"
meaning_only=false
if [ "${1:-}" = "--library-meaning-only" ]; then
    meaning_only=true
    shift
fi
if [ "$#" -ne 1 ] || [ ! -x "$1" ]; then
    echo "Usage: $0 [--library-meaning-only] /path/to/built/scrollable" >&2
    exit 2
fi
helper="$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"
scratch_root="${SCROLLABLE_TEST_TMPDIR:-/private/tmp/ai-development}"
mkdir -p "$scratch_root"
work="$(mktemp -d "$scratch_root/scrollable-preview-test.XXXXXX")"
server_pid=""
stop_server() {
    if [ -n "$server_pid" ]; then
        kill "$server_pid" 2>/dev/null || true
        wait "$server_pid" 2>/dev/null || true
        server_pid=""
    fi
}
cleanup() {
    stop_server
    rm -rf "$work"
}
trap cleanup EXIT
mkdir -p "$work/prefs"
export CFFIXED_USER_HOME="$work/prefs"
trap 'exit 130' INT
trap 'exit 143' TERM
ulimit -c 0
mkdir "$work/source" "$work/tmp"
export TMPDIR="$work/tmp/" CLANG_MODULE_CACHE_PATH="$work/clang"
export SCROLLABLE_TEST_TMPDIR="$work"
export SCROLLABLE_SWIFT_CACHE="${SCROLLABLE_SWIFT_CACHE:-$work/swift-cache}"
if [ -z "${DEVELOPER_DIR:-}" ] && [ -d /Applications/Xcode.app/Contents/Developer ]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
swift=(xcrun swiftc -D SCROLLABLE_FIXTURE -j 2 -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macos14.0"
       -module-cache-path "$SCROLLABLE_SWIFT_CACHE")
cp "$root"/mac/*.swift "$work/source/"
src="$work/source"
tests="$root/tests"

# These integration fixtures use the same source set and real helper as the app.
sources=()
for source in "$src"/*.swift; do
    if [ "$(basename "$source")" != ScrollableApp.swift ]; then sources+=("$source"); fi
done

# Link integration tests to one local build of the app sources. Each executable
# still runs in its own process with its own bundle, arguments and helper.
module="$work/native"
mkdir "$module"
"${swift[@]}" -enable-testing -module-name PaletteNative -emit-module \
    -emit-module-path "$module/PaletteNative.swiftmodule" -emit-library \
    "${sources[@]}" -o "$module/libPaletteNative.dylib"
build_native_fixture() {
    local name="$1" output="$2" file target
    shift 2
    local files=()
    for file in "$tests/$name.swift" "$@"; do
        target="$module/$(basename "$file")"
        { echo '@testable import PaletteNative'; cat "$file"; } > "$target"
        files+=("$target")
    done
    "${swift[@]}" -I "$module" -L "$module" -lPaletteNative "${files[@]}" -o "$output"
}

run_library_meaning_fixture() {
    # A separate bundle gives the cancellation fixture its synthetic ranker only.
    meaning_app="$work/LibraryMeaningFixtures.app"
    mkdir -p "$meaning_app/Contents/MacOS" "$meaning_app/Contents/Helpers"
    cp "$helper" "$meaning_app/Contents/Helpers/scrollable"
    cp "$tests/library_meaning_ranker.py" "$meaning_app/Contents/Helpers/scrollable-meaning"
    chmod +x "$meaning_app/Contents/Helpers/scrollable-meaning"
    build_native_fixture library_meaning_native_fixture "$meaning_app/Contents/MacOS/library_meaning_native_fixture"
    SCROLLABLE_VAULT="$work/library-meaning-vault" "$meaning_app/Contents/MacOS/library_meaning_native_fixture"
    build_native_fixture image_similarity_style_fixture "$meaning_app/Contents/MacOS/like_this_meaning"
    "$meaning_app/Contents/MacOS/like_this_meaning" "$work/like-this-meaning" --meaning
}

if $meaning_only; then
    run_library_meaning_fixture
    exit
fi

echo "Checking macOS app sources"
"${swift[@]}" -typecheck "$src"/*.swift
echo "Running media and agent fixtures"
"$root/scripts/test-media-capture.sh" "$helper"

run_fixture() {
    local fixture="$1"
    shift
    "${swift[@]}" "$@" "$tests/$fixture.swift" -o "$work/$fixture"
}
build_native_fixture command_bar_fixtures "$work/command_bar_fixtures"
"$work/command_bar_fixtures"
run_fixture ai_provider_fixtures "$src/AIProvider.swift"
"$work/ai_provider_fixtures"
run_fixture search_cache_fixture -D SCROLLABLE_MEANING_HELPER "$src/LocalSearchIndex.swift"
"$work/search_cache_fixture" "$work"
run_fixture library_wall_fixtures "$src/LibraryImages.swift" "$src/LibraryWallGeometry.swift"
"$work/library_wall_fixtures" "$work"
run_fixture visual_style_descriptors "$src/ImageComposition.swift"
"$work/visual_style_descriptors"
SHARE_FIXTURE_ROOT="$work" SHARE_SWIFT_CACHE="$SCROLLABLE_SWIFT_CACHE" "$tests/run_share_fixtures.sh"

# Bundle fixtures that use VaultRPC so Bundle.main resolves the supplied helper.
fixture_app="$work/PreviewRPCFixtures.app"
mkdir -p "$fixture_app/Contents/MacOS" "$fixture_app/Contents/Helpers" "$fixture_app/Contents/Resources"
ln -s "$root/mac/AppIcon.icns" "$fixture_app/Contents/Resources/AppIcon.icns"
ln -s "$helper" "$fixture_app/Contents/Helpers/scrollable"
run_fixture chat_markdown_fixture -D SCROLLABLE_PREVIEW_HELPER "$src/ChatMarkdown.swift" "$src/ContentExtraction.swift"
"$work/chat_markdown_fixture"
mkdir -p "$work/acp-vault"
run_acp="$fixture_app/Contents/MacOS/acp_fixture"
build_native_fixture acp_fixture "$run_acp"
"$run_acp" "$work/acp-vault" "$helper"
run_batch="$fixture_app/Contents/MacOS/ai_tagging_batch_fixture"
build_native_fixture ai_tagging_batch_fixture "$run_batch"
"$run_batch" "$work"
mkdir "$work/share-pdf"
build_native_fixture share_pdf_fixture "$fixture_app/Contents/MacOS/share_pdf_fixture" "$root/mac-share/ShareDraft.swift"
"$fixture_app/Contents/MacOS/share_pdf_fixture" "$work/share-pdf"


build_native_fixture semantic_native_fixtures "$fixture_app/Contents/MacOS/semantic_native_fixtures"
"$fixture_app/Contents/MacOS/semantic_native_fixtures" "$tests/fixtures/semantic-corpus.json" "$work/semantic"
build_native_fixture image_similarity_style_fixture "$fixture_app/Contents/MacOS/image_similarity_style_fixture"
build_native_fixture image_similarity_multi_anchor_fixture "$fixture_app/Contents/MacOS/image_similarity_multi_anchor_fixture"
"$fixture_app/Contents/MacOS/image_similarity_multi_anchor_fixture" "$work"
image_similarity_args=("$work/image-similarity-style")
if [ -x "$(dirname "$helper")/scrollable-meaning" ]; then image_similarity_args+=("$helper"); fi
"$fixture_app/Contents/MacOS/image_similarity_style_fixture" "${image_similarity_args[@]}"
"${swift[@]}" -D SCROLLABLE_MEANING_HELPER "$src/LocalSearchIndex.swift" "$src/ImageComposition.swift" "$src/VisualFeaturePrint.swift" "$tests/image_style_relevance.swift" -o "$work/image_style_relevance"
"$work/image_style_relevance" "$work/design-cards"
"$work/image_style_relevance" "$work/layout-stress-cards" --stress
build_native_fixture style_context_fixture "$work/style_context_fixture"
"$work/style_context_fixture" "$work"
build_native_fixture graph_fixture "$fixture_app/Contents/MacOS/graph_fixture"
"$fixture_app/Contents/MacOS/graph_fixture" "$work"
run_library_meaning_fixture
build_native_fixture text_highlight "$fixture_app/Contents/MacOS/text_highlight"
SCROLLABLE_VAULT="$work/text-vault" "$fixture_app/Contents/MacOS/text_highlight" "$work/text-vault"

build_native_fixture space_drag_fixture "$fixture_app/Contents/MacOS/space_drag_fixture"
SCROLLABLE_VAULT="$work/drag-vault" "$fixture_app/Contents/MacOS/space_drag_fixture" "$work/drag-vault"

build_native_fixture stack_drag_fixture "$fixture_app/Contents/MacOS/stack_drag_fixture"
SCROLLABLE_VAULT="$work/stack-drag-vault" "$fixture_app/Contents/MacOS/stack_drag_fixture"
build_native_fixture sidebar_fixture "$fixture_app/Contents/MacOS/sidebar_fixture"
SCROLLABLE_VAULT="$work/sidebar-vault" "$fixture_app/Contents/MacOS/sidebar_fixture"
build_native_fixture stack_keyboard_fixture "$fixture_app/Contents/MacOS/stack_keyboard_fixture"
SCROLLABLE_VAULT="$work/stack-keyboard-vault" "$fixture_app/Contents/MacOS/stack_keyboard_fixture"

build_native_fixture capture_space_drop_fixture "$fixture_app/Contents/MacOS/capture_space_drop_fixture"
SCROLLABLE_VAULT="$work/assign-vault" "$fixture_app/Contents/MacOS/capture_space_drop_fixture" "$work/assign-vault"

run_fixture screenshot_permission_fixture "$src/ScreenshotPermission.swift"
"$work/screenshot_permission_fixture"

build_native_fixture screenshot_source_fixture "$work/screenshot_source_fixture"
"$work/screenshot_source_fixture"

build_native_fixture widget_snapshot_fixture "$work/widget_snapshot_fixture"
"$work/widget_snapshot_fixture" "$work/widget-fixture"
build_native_fixture duplicate_space_native_fixture "$work/duplicate_space_native_fixture"
"$work/duplicate_space_native_fixture"
build_native_fixture global_capture_fixture "$work/global_capture_fixture"
"$work/global_capture_fixture"

build_native_fixture voice_capture_fixture "$fixture_app/Contents/MacOS/voice_capture_fixture"
mkdir "$work/voice"
SCROLLABLE_VAULT="$work/voice/vault" "$fixture_app/Contents/MacOS/voice_capture_fixture" "$work/voice"

build_native_fixture sync_folder_fixture "$fixture_app/Contents/MacOS/sync_folder_fixture"
mkdir "$work/folder-check"
for phase in configure replace retry reselect; do
    SCROLLABLE_VAULT="$work/folder-check/vault" "$fixture_app/Contents/MacOS/sync_folder_fixture" "$work/folder-check" "$phase"
done
mkdir "$work/stale-check"
SCROLLABLE_VAULT="$work/stale-check/vault" "$fixture_app/Contents/MacOS/sync_folder_fixture" "$work/stale-check" stale
mkdir "$work/guarded-race"
SCROLLABLE_VAULT="$work/guarded-race/vault" "$fixture_app/Contents/MacOS/sync_folder_fixture" "$work/guarded-race" guarded-race

build_native_fixture link_draft_fixtures "$fixture_app/Contents/MacOS/link_draft_fixtures"

build_native_fixture display_sort_fixtures "$fixture_app/Contents/MacOS/display_sort_fixtures"
SCROLLABLE_VAULT="$work/sort-vault" "$fixture_app/Contents/MacOS/display_sort_fixtures" --offscreen-controls

build_native_fixture capture_tutorial_fixture "$fixture_app/Contents/MacOS/welcome"
SCROLLABLE_VAULT="$work/Synthetic Library" "$fixture_app/Contents/MacOS/welcome" "$work/access.png" "$work/welcome.png"
build_native_fixture onboarding_final_fixture "$fixture_app/Contents/MacOS/onboarding_final"
SCROLLABLE_VAULT="$work/Synthetic Library" "$fixture_app/Contents/MacOS/onboarding_final" "$work" "$work/onboarding-final.png"

build_native_fixture copy_hint_fixtures "$fixture_app/Contents/MacOS/copy_hint_fixtures"
mkdir "$work/copy-hint"
"$fixture_app/Contents/MacOS/copy_hint_fixtures" "$work/copy-hint"
"${swift[@]}" -D SCROLLABLE_PREVIEW_HELPER "$root/mac/ContentExtraction.swift" \
    "$root/mac-preview/PreviewMain.swift" -o "$work/scrollable-preview"
run_fixture image_preview_fixtures
"$work/image_preview_fixtures" "$work/scrollable-preview"

build_native_fixture pdf_roundtrip "$work/pdf_roundtrip"
"$work/pdf_roundtrip" "$helper" "$work/pdf"

start_server() {
    local server="$1" portfile="$2"
    python3 "$server" "$portfile" > "$work/server.log" 2>&1 &
    server_pid=$!
    for ((attempt = 0; attempt < 50; attempt++)); do
        if [ -s "$portfile" ]; then return; fi
        if ! kill -0 "$server_pid" 2>/dev/null; then break; fi
        sleep 0.1
    done
    cat "$work/server.log" >&2
    return 1
}
SCROLLABLE_VAULT="$work/link-vault" "$fixture_app/Contents/MacOS/link_draft_fixtures" "$work/link-vault"

cat > "$work/update-server.py" <<'PY'
import sys
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

archive = b"PK\x03\x04" + b"*" * 65535

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        redirects = {"/redirect": "/ok", "/denied": f"http://localhost:{self.server.server_port}/ok"}
        if self.path in redirects:
            self.send_response(302)
            self.send_header("Location", redirects[self.path])
            self.end_headers()
            return
        bodies = {
            "/ok": archive,
            "/wrong-hash": archive[:-1] + b"!",
            "/short": archive[:-1],
            "/long": archive + b"!",
            "/bad-zip": b"NOPE" + archive[4:],
        }
        if self.path not in bodies:
            self.send_error(404)
            return
        self.send_response(200)
        self.end_headers()
        self.wfile.write(bodies[self.path])

with HTTPServer(("127.0.0.1", 0), Handler) as server:
    Path(sys.argv[1]).write_text(str(server.server_port))
    server.serve_forever()
PY
run_fixture update_fixtures "$src/UpdateRelease.swift" "$src/UpdateInstall.swift"
start_server "$work/update-server.py" "$work/update-port"
"$work/update_fixtures" "http://127.0.0.1:$(cat "$work/update-port")" "$work"
stop_server
echo "All macOS preview fixtures passed."
