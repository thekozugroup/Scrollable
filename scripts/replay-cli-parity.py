#!/usr/bin/env python3
"""Record/replay four read-only CLI cases against explicitly supplied synthetic vaults."""
import argparse
import hashlib
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile


def encode(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode()


def projection(payload):
    command = payload["command"]
    data = payload["data"]
    items = data["items"] if command != "capture.list" else [
        {"capture": capture} for capture in data["captures"]
    ]
    output = {
        "command": command,
        "ok": payload["ok"],
        "page": {**payload["page"], "nextCursor": bool(payload["page"]["nextCursor"])}
        if payload["page"] and "nextCursor" in payload["page"]
        else payload["page"],
        "captures": [
            [item["capture"][field] for field in
             ("id", "title", "type", "tags", "pinned", "deleted", "commentCount", "createdAt")]
            for item in items
        ],
    }
    if command == "capture.find":
        interpretation = data["interpretation"]
        output["interpretation"] = {
            field: interpretation[field]
            for field in ("text", "terms", "sort", "order", "contextIncluded")
        }
        output["meaning"] = {field: interpretation["meaning"][field] for field in ("status", "found")}
        output["matches"] = [
            {field: item[field] for field in ("matchedBy", "matchedField", "rank", "snippet", "confidence")
             if field in item}
            for item in items
        ]
        output["refinements"] = {
            "tags": data["refinements"]["tags"],
            "types": data["refinements"]["types"],
            "spaces": [[space["name"], space["count"], space["available"]]
                       for space in data["refinements"]["spaces"]],
        }
        output["alternatives"] = data["alternatives"]
    return output


def invoke(args):
    return subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.PIPE, timeout=120, check=False)


def run_case(binary, vault, arguments):
    return invoke([binary, *arguments, "--vault", vault, "--json", "--non-interactive"])


def wrapper():
    mode, binary, vault, *arguments = sys.argv[2:]
    result = run_case(binary, vault, arguments)
    if result.returncode or mode == "raw":
        sys.stdout.buffer.write(result.stdout)
    else:
        sys.stdout.buffer.write(encode(projection(json.loads(result.stdout))) + b"\n")
    sys.stderr.buffer.write(result.stderr)
    return result.returncode


def replay_counts(output):
    report = json.loads(output)
    return report["passed"], report["total"]


def harness(tool, work, cases, commands, mode):
    workspace = work / mode
    workspace.mkdir()
    inputs = workspace / "inputs.jsonl"
    inputs.write_bytes(b"\n".join(encode(case) for case in cases) + b"\n")
    script = str(Path(__file__).resolve())
    command = [sys.executable, script, "invoke", mode]
    record = invoke([tool, "app", "record", workspace, "--no-traps", "--inputs", inputs,
                     "--json", "--", *command, *commands[0]])
    if record.returncode:
        raise RuntimeError(f"{mode} record failed with exit {record.returncode}")
    counts = []
    for binary, vault in commands:
        build = shlex.join([*command, binary, vault])
        run = invoke([tool, "app", "replay", workspace, "--redact", "--json", "--build", build])
        if run.returncode not in (0, 1):
            raise RuntimeError(f"{mode} replay failed with exit {run.returncode}")
        counts.append(replay_counts(run.stdout))
    if any(total != len(cases) for _, total in counts):
        raise RuntimeError(f"{mode} replay case count changed: {counts}")
    if mode != "raw" and counts[0][0] != len(cases):
        raise RuntimeError(f"{mode} reference behavior changed between record and replay: {counts}")
    return {"reference_passed": counts[0][0], "candidate_passed": counts[1][0], "total": 4}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ("rust-anything", "reference", "candidate", "reference-vault", "candidate-vault", "scratch"):
        parser.add_argument(f"--{name}", type=lambda value: Path(value).resolve(strict=True), required=True)
    parser.add_argument("--query", required=True)
    parser.add_argument("--empty-query", required=True)
    parser.add_argument("--capture-id", required=True)
    args = parser.parse_args()
    if not all(value.strip() and not value.startswith("-")
               for value in (args.query, args.empty_query, args.capture_id)):
        parser.error("queries and capture ID must be nonempty and cannot begin with a flag")
    cases = [
        {"name": "find-match", "args": ["find", args.query]},
        {"name": "find-empty", "args": ["find", args.empty_query]},
        {"name": "list-one", "args": ["capture", "list", "--limit", "1"]},
        {"name": "get-one", "args": ["capture", "get", args.capture_id]},
    ]
    for vault in (args.reference_vault, args.candidate_vault):
        if not vault.is_dir() or args.scratch.is_relative_to(vault):
            parser.error("vaults must be directories outside the scratch output")
        if any(path.is_symlink() for path in vault.rglob("*")):
            parser.error("synthetic fixture trees cannot contain symlinks")
    with tempfile.TemporaryDirectory(prefix="scrollable-cli-replay-", dir=args.scratch) as scratch:
        work = Path(scratch)
        commands = []
        for name, binary, vault in [("reference", args.reference, args.reference_vault),
                                    ("candidate", args.candidate, args.candidate_vault)]:
            copy = work / name
            shutil.copytree(vault, copy)
            commands.append((str(binary), str(copy)))
        results = {}
        for case in cases:
            pair = [run_case(binary, vault, case["args"]) for binary, vault in commands]
            if any(result.returncode for result in pair):
                raise RuntimeError(f"{case['name']} direct check failed")
            reference, candidate = [json.loads(result.stdout) for result in pair]
            if not reference["ok"] or not candidate["ok"]:
                raise RuntimeError(f"{case['name']} did not produce successful JSON")
            expected = 0 if case["name"] == "find-empty" else 1
            if any(len(projection(payload)["captures"]) != expected for payload in (reference, candidate)):
                raise RuntimeError(f"{case['name']} fixture did not produce exactly {expected} captures")
            results[case["name"]] = {
                "raw_json_equal": reference == candidate,
                "projection_equal": projection(reference) == projection(candidate),
                "reference_projection_sha256": hashlib.sha256(encode(projection(reference))).hexdigest(),
                "candidate_projection_sha256": hashlib.sha256(encode(projection(candidate))).hexdigest(),
            }
        report = {mode: harness(args.rust_anything, work, cases, commands, mode)
                  for mode in ("raw", "expanded")}
        print(json.dumps({**report, "cases": results}, indent=2))
        return 0 if report["expanded"]["candidate_passed"] == 4 and all(
            case["projection_equal"] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(wrapper() if sys.argv[1:2] == ["invoke"] else main())
