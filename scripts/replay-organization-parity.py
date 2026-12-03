#!/usr/bin/env python3
"""Replay the public pin lifecycle on isolated copies of matching synthetic vaults."""
import argparse
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile


def run(*args):
    result = subprocess.run(args, capture_output=True, text=True, timeout=120)
    if result.returncode:
        raise RuntimeError(f"{args[0]} exited {result.returncode}: {result.stderr or result.stdout}")
    return result.stdout


def lifecycle(helper, seed, capture_id, scratch):
    with tempfile.TemporaryDirectory(prefix="pin-case-", dir=scratch) as root:
        vault = Path(root) / "vault"
        shutil.copytree(seed, vault)

        def call(*argv):
            result = json.loads(run(helper, *argv, "--vault", vault, "--json", "--non-interactive"))
            if not result["ok"]:
                raise RuntimeError(result.get("error"))
            return result

        def state(expected_pin):
            capture = call("capture", "get", capture_id, "--include", "content")["data"]["items"][0]["capture"]
            pinned = [item["id"] for item in call("capture", "list", "--pinned")["data"]["captures"]]
            if capture["id"] != capture_id or capture["pinned"] != expected_pin:
                raise RuntimeError("fresh read has unexpected capture ID or pin state")
            if (capture_id in pinned) != expected_pin:
                raise RuntimeError("pinned-list membership disagrees with the fresh read")
            spaces = {space.get("id", space["name"]): space["name"] for space in call("spaces")["data"]["spaces"]}
            return {
                "id": capture["id"],
                "title": capture["title"],
                "type": capture["type"],
                "note": capture["content"]["note"],
                "tags": sorted(capture["tags"]),
                "spaces": sorted(spaces[key] for key in capture["spaceIds"]),
                "deleted": capture["deleted"],
                "pinned": capture["pinned"],
                "inPinnedList": capture_id in pinned,
            }

        states = [state(False)]
        if not states[0]["note"] or states[0]["deleted"]:
            raise RuntimeError("expected an active synthetic note with saved content")
        for alias, expected in [("pin", True), ("pin", True), ("unpin", False), ("unpin", False)]:
            result = call("capture", alias, capture_id)
            capture = result["data"]["capture"]
            if (result["command"] not in {"capture.update", f"capture.{alias}"}
                    or (capture["id"], capture["pinned"]) != (capture_id, expected)):
                raise RuntimeError(f"unexpected mutation response for {alias}")
            snapshot = state(expected)
            stable = {key: value for key, value in snapshot.items() if key not in {"pinned", "inPinnedList"}}
            if any(states[0][key] != value for key, value in stable.items()):
                raise RuntimeError(f"{alias} changed unrelated capture state")
            states.append(snapshot)
        return states


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("rust-anything", "reference", "candidate", "reference-vault", "candidate-vault", "scratch"):
        parser.add_argument("--" + name, type=lambda value: Path(value).resolve(strict=True), required=True)
    parser.add_argument("--capture-id", required=True)
    args = parser.parse_args()
    if not args.capture_id.strip() or args.capture_id.startswith("-"):
        parser.error("a nonempty capture ID cannot start with a flag")
    for vault in (args.reference_vault, args.candidate_vault):
        if not vault.is_dir() or args.scratch.is_relative_to(vault):
            parser.error("vaults must be directories outside scratch")
        if any(path.is_symlink() or not (path.is_file() or path.is_dir()) for path in vault.rglob("*")):
            parser.error("synthetic fixtures must contain only regular files and directories")

    with tempfile.TemporaryDirectory(prefix="organization-replay-", dir=args.scratch) as scratch:
        workspace = Path(scratch)
        command = [sys.executable, str(Path(__file__).resolve()), "invoke", scratch, args.capture_id]
        inputs = workspace / "inputs.jsonl"
        inputs.write_text(json.dumps({"name": "pin-lifecycle", "args": []}) + "\n")
        reference = [*command, str(args.reference), str(args.reference_vault)]
        candidate = [*command, str(args.candidate), str(args.candidate_vault)]
        expected = json.loads(run(*reference))
        actual = json.loads(run(*candidate))
        run(args.rust_anything, "app", "record", workspace, "--no-traps", "--inputs", inputs,
            "--json", "--", *reference)
        scores = {}
        for name, pair in [("reference", reference), ("candidate", candidate)]:
            result = subprocess.run(
                [args.rust_anything, "app", "replay", workspace, "--redact", "--json", "--build", shlex.join(pair)],
                capture_output=True, text=True, timeout=120,
            )
            if result.returncode not in (0, 1):
                raise RuntimeError(result.stderr)
            report = json.loads(result.stdout)
            scores[name] = [report["passed"], report["total"]]
        print(json.dumps({"replay": scores, "projection_equal": expected == actual,
                          "reference_states": expected, "candidate_states": actual}, indent=2))
        return 0 if expected == actual and all(score == [1, 1] for score in scores.values()) else 1


if __name__ == "__main__":
    if sys.argv[1:2] == ["invoke"]:
        root, capture_id, helper, vault = sys.argv[2:]
        print(json.dumps(lifecycle(helper, vault, capture_id, root), sort_keys=True))
    else:
        sys.exit(main())
