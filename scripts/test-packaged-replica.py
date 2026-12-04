#!/usr/bin/env python3
"""Smoke-test a verified release: python3 scripts/test-packaged-replica.py /path/to/Scrollable.app.

A direct path to the scrollable helper also works for development. Uses only
disposable local vaults and a local shared directory. Requires Python 3.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def smoke(helper, scratch):
    peers = [scratch / "vault-a", scratch / "vault-b"]
    shared = scratch / "shared"
    shared.mkdir()
    env = dict(os.environ, HOME=str(scratch), TMPDIR=str(scratch))

    def rpc(peer, op, **args):
        result = subprocess.run(
            [str(helper), "rpc", "--vault", str(peer)],
            input=json.dumps({"op": op, "args": args}) + "\n",
            capture_output=True, text=True, encoding="utf-8",
            cwd=scratch, env=env, timeout=30,
        )
        require(result.returncode == 0,
                f"{peer.name} {op}: {result.stderr.strip() or result.stdout.strip()}")
        return json.loads(result.stdout)

    def settle():
        for _ in range(4):
            for peer in peers:
                result = rpc(peer, "sync", path=str(shared))
                require(result["invalid"] == result["deferred"] == result["conflicts"] == 0,
                        f"{peer.name} sync reported an error or conflict: {result}")

    def unchanged_replay(peer):
        result = rpc(peer, "sync", path=str(shared))
        counters = ("published", "applied", "conflicts", "invalid", "deferred")
        require(all(result[key] == 0 for key in counters),
                f"{peer.name}: settled replay changed the replica: {result}")

    def areas(peer):
        return {row["name"]: row["spaces"] for row in rpc(peer, "areas")}

    def spaces(peer):
        return {
            row["name"]: (row["color"], row["icon"])
            for row in rpc(peer, "space_details")
        }

    def read(peer, capture_id):
        return rpc(peer, "read", id=capture_id)

    def only_captures(peer, *ids):
        records = rpc(peer, "list", scope="all")
        require(sorted(row["id"] for row in records) == sorted(ids),
                f"{peer.name}: capture missing or duplicated")

    a, b = peers
    rpc(a, "add_space", name="Empty", color="green", icon="heart")
    rpc(a, "add_space", name="Studio", color="blue", icon="star")
    old = rpc(a, "save", title="Original", body="Before offline edit", spaces=["Studio"])["id"]
    settle()
    for peer in peers:
        require(spaces(peer) == {"Empty": ("green", "heart"), "Studio": ("blue", "star")},
                f"{peer.name}: initial Spaces or appearance differ")
        only_captures(peer, old)
        require(read(peer, old)["spaces"] == ["Studio"], f"{peer.name}: missing membership")
    print("PASS empty Space and initial membership replicated")

    # Separate offline edits from the same baseline.
    rpc(a, "rename_space", name="Studio", new_name="Workshop")
    rpc(b, "update", id=old, body="Offline edit from peer B")
    settle()
    for peer in peers:
        only_captures(peer, old)
        row = read(peer, old)
        require(row["body"] == "Offline edit from peer B" and row["spaces"] == ["Workshop"],
                f"{peer.name}: rename or offline note edit was lost")
        require(spaces(peer) == {"Empty": ("green", "heart"), "Workshop": ("blue", "star")},
                f"{peer.name}: renamed Space did not preserve its appearance")
    print("PASS independent Space rename and offline capture edit converged without a fork")

    rpc(a, "delete_space", name="Workshop")
    rpc(a, "add_space", name="Workshop", color="red", icon="circle")
    new = rpc(a, "save", title="New member", spaces=["Workshop"])["id"]
    settle()
    for peer in peers:
        only_captures(peer, old, new)
        require(read(peer, old)["spaces"] == [] and read(peer, new)["spaces"] == ["Workshop"],
                f"{peer.name}: recreated Space did not keep memberships separate")
        require(spaces(peer) == {"Empty": ("green", "heart"), "Workshop": ("red", "circle")},
                f"{peer.name}: recreated Space did not preserve its new appearance")
        unchanged_replay(peer)
    print("PASS delete/recreate Space identity and unchanged replay")

    rpc(a, "add_area", name="Empty Area")
    rpc(a, "add_area", name="Projects")
    rpc(a, "add_space", name="Fieldwork", area="Projects", color="blue", icon="star")
    area_capture = rpc(a, "save", title="Field Notes", body="Preserve this note", spaces=["Fieldwork"])
    settle()
    for peer in peers:
        require(areas(peer) == {"Empty Area": [], "Projects": ["Fieldwork"]},
                f"{peer.name}: empty Area or assigned Space failed to replicate")
        require(read(peer, area_capture["id"]) == area_capture,
                f"{peer.name}: capture differs after Area replication")
        unchanged_replay(peer)
    print("PASS empty and populated Areas replicated")

    rpc(a, "delete_area", name="Projects")
    settle()
    for peer in peers:
        require(areas(peer) == {"Empty Area": []},
                f"{peer.name}: deleted Area is still present")
        require("Fieldwork" in spaces(peer),
                f"{peer.name}: Area deletion lost its Space")
        require(read(peer, area_capture["id"]) == area_capture,
                f"{peer.name}: Area deletion changed its capture")

    rpc(b, "add_area", name="Projects")
    settle()
    for peer in peers:
        require(areas(peer) == {"Empty Area": [], "Projects": []},
                f"{peer.name}: replacement Area inherited the old Space")
        require(spaces(peer).get("Fieldwork") == ("blue", "star"),
                f"{peer.name}: Area replacement changed the surviving Space")
        only_captures(peer, old, new, area_capture["id"])
        require(read(peer, area_capture["id"]) == area_capture,
                f"{peer.name}: Area replacement changed its capture")
        unchanged_replay(peer)
    print("PASS delete/recreate Area identity, retained Space and capture, and unchanged replay")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("release", type=Path, help="verified Scrollable.app or a development helper")
    args = parser.parse_args()
    helper = args.release.resolve()
    if helper.suffix == ".app":
        helper = helper / "Contents" / "Helpers" / "scrollable"
    if not helper.is_file() or not os.access(helper, os.X_OK):
        parser.error(f"executable Scrollable helper not found: {helper}")
    try:
        with tempfile.TemporaryDirectory(prefix="scrollable-replica-smoke-") as directory:
            smoke(helper, Path(directory))
    except (RuntimeError, OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as error:
        parser.exit(1, f"FAIL packaged replica smoke: {error}\n")
    print("PASS packaged replica smoke")


if __name__ == "__main__":
    main()
