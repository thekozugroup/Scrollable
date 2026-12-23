#!/usr/bin/env python3
"""Verify a published universal Palette preview before running packaged smoke tests."""

import argparse
import plistlib
import subprocess
from pathlib import Path


def verify(app, build):
    if int(build) >= 339:
        badges = app / "Contents/Resources/AgentIcons"
        for icon in ("codex-color", "claude-color", "antigravity-color", "gemini-color", "opencode", "hermesagent"):
            if not (badges / f"{icon}.png").read_bytes().startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValueError(f"Invalid provider badge {icon}")
        if not (badges / "LICENSE").is_file():
            raise ValueError("Missing provider icon license")
    base_id = "org.thekozugroup.Scrollable"
    extensions = {"Share": "com.apple.share-services",
                  "\u0052esurfaceWidget": "com.apple.widgetkit-extension"}
    if int(build) < 313:
        extensions["Safari"] = "com.apple.Safari.web-extension"

    def bundle(folder, identifier, point=None):
        info = plistlib.loads((folder / "Contents/Info.plist").read_bytes())
        if info["CFBundleIdentifier"] != identifier or info["CFBundleVersion"] != build:
            raise ValueError(f"Bundle ID or build differs in {folder.name}")
        if point and info["NSExtension"]["NSExtensionPointIdentifier"] != point:
            raise ValueError(f"Unexpected extension point in {folder.name}")
        executable = folder / "Contents/MacOS" / info["CFBundleExecutable"]
        return executable

    if int(build) >= 340:
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        if any(info.get(key) != "Palette" for key in ("CFBundleDisplayName", "CFBundleName")):
            raise ValueError("Unexpected display name")
        icon = app / "Contents/Resources" / (info["CFBundleIconFile"] + ".icns")
        if icon.read_bytes()[:4] != b"icns":
            raise ValueError("Missing or invalid app icon")
    binaries = [bundle(app, base_id)]
    plugins = {}
    for folder in (app / "Contents/PlugIns").glob("*.appex"):
        info = plistlib.loads((folder / "Contents/Info.plist").read_bytes())
        plugins[info["CFBundleIdentifier"]] = folder
    expected = {f"{base_id}.{suffix}": point for suffix, point in extensions.items()}
    if set(plugins) != set(expected) or len(list((app / "Contents/PlugIns").glob("*.appex"))) != len(expected):
        raise ValueError(f"Unexpected extensions in {app.name}")
    for identifier, point in expected.items():
        binaries.append(bundle(plugins[identifier], identifier, point))
    helper_names = ["scrollable", "scrollable-preview", "scrollable-meaning"]
    if int(build) >= 330:
        helper_names.append("scrollable-update")
    binaries.extend(app / "Contents/Helpers" / name for name in helper_names)
    for binary in binaries:
        archs = subprocess.check_output(["/usr/bin/lipo", "-archs", binary], text=True).split()
        if set(archs) != {"arm64", "x86_64"}:
            raise ValueError(f"Expected arm64 and x86_64 in {binary.name}, found {archs}")
    if int(build) >= 332:
        embedding = app / "Contents/Helpers/scrollable-embed"
        if subprocess.check_output(["/usr/bin/lipo", "-archs", embedding], text=True).split() != ["arm64"]:
            raise ValueError("Expected an Apple silicon embedding helper")
        for notice in ("LICENSE", "NOTICE", "THIRD_PARTY_NOTICES"):
            if not (app / "Contents/Resources/GemmaEmbedLicenses" / notice).is_file():
                raise ValueError(f"Missing embedding notice {notice}")
        binaries.append(embedding)
    subprocess.run(["/usr/bin/codesign", "--verify", "--deep", "--strict", "--all-architectures", app],
                   check=True)
    print(f"Build {build} passed verification for {len(binaries)} universal executables.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("build", help="numeric CFBundleVersion")
    args = parser.parse_args()
    try:
        verify(args.app, args.build)
    except (OSError, KeyError, ValueError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Release verification failed: {error}\\n")
