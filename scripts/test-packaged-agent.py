#!/usr/bin/env python3
"""Smoke-test the helpers in a built Palette.app with a disposable vault."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import random
import struct
import subprocess
import tempfile
import zlib


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def fixture_png(width=320, height=160, pixels=None):
    def chunk(kind, data):
        return (struct.pack(">I", len(data)) + kind + data
                + struct.pack(">I", zlib.crc32(kind + data)))

    if pixels is None:
        pixels = b"".join(
            b"\0" + b"".join(bytes((x % 256, y, 120)) for x in range(width))
            for y in range(height)
        )
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(pixels))
        + chunk(b"IEND", b"")
    )


def jpeg_dimensions(payload):
    require(payload.startswith(b"\xff\xd8"), "Preview lacks a JPEG signature")
    offset = 2
    while offset + 4 <= len(payload) and payload[offset] == 255:
        while offset < len(payload) and payload[offset] == 255:
            offset += 1
        if offset + 3 > len(payload):
            break
        marker = payload[offset]
        length = int.from_bytes(payload[offset + 1:offset + 3], "big")
        if length < 2 or marker in (0xDA, 0xD9):
            break
        if marker in (0xC0, 0xC1, 0xC2) and length >= 8:
            height, width = struct.unpack(">HH", payload[offset + 4:offset + 8])
            return width, height
        offset += length + 1
    raise RuntimeError("Preview lacks a JPEG size marker")


def smoke(helper, scratch):
    vault = scratch / "vault"
    env = dict(os.environ, HOME=str(scratch), TMPDIR=str(scratch))

    def run(*args, input_text=""):
        result = subprocess.run(
            [str(helper), *args, "--vault", str(vault)],
            input=input_text, capture_output=True, text=True, encoding="utf-8",
            cwd=scratch, env=env, timeout=30,
        )
        require(result.returncode == 0,
                f"{args[0]} exited {result.returncode}: {result.stderr or result.stdout}")
        return result.stdout

    def rpc(op, **args):
        return json.loads(run("rpc", input_text=json.dumps({"op": op, "args": args}) + "\n"))

    def mcp(*calls, expected_tool_errors=()):
        messages = [
            {"id": 0, "method": "initialize", "params": {
                "protocolVersion": "2025-06-18", "capabilities": {},
                "clientInfo": {"name": "packaged-agent-smoke", "version": "1"},
            }},
            {"method": "notifications/initialized"},
        ]
        messages.extend(
            {"id": index, "method": method, "params": params}
            for index, (method, params) in enumerate(calls, 1)
        )
        wire = "".join(json.dumps(dict(message, jsonrpc="2.0")) + "\n" for message in messages)
        responses = {}
        for line in run("mcp", "serve", input_text=wire).splitlines():
            reply = json.loads(line)
            require(reply.get("jsonrpc") == "2.0" and "id" in reply, f"Invalid MCP reply: {reply}")
            require(reply["id"] not in responses, f"Duplicate MCP reply ID: {reply['id']}")
            responses[reply["id"]] = reply
        require(set(responses) == set(range(len(calls) + 1)), "Missing or unexpected MCP replies")
        for index, reply in responses.items():
            method = "initialize" if index == 0 else calls[index - 1][0]
            require("result" in reply, f"MCP {method} failed: {reply.get('error')}")
            require(bool(reply["result"].get("isError")) == (index in expected_tool_errors),
                    f"MCP {method} returned an unexpected outcome: {reply['result']}")
        require(bool(responses[0]["result"]["serverInfo"]["name"]), "Missing MCP server identity")
        return [responses[index]["result"] for index in range(1, len(calls) + 1)]

    def tool(name, **arguments):
        return "tools/call", {"name": f"scrollable_{name}", "arguments": arguments}

    def data(result):
        envelope = result["structuredContent"]
        require(envelope["ok"], f"MCP command failed: {envelope.get('error')}")
        return envelope["data"]

    def image(result, mime):
        blocks = [block for block in result["content"] if block["type"] == "image"]
        require(len(blocks) == 1, "Expected one MCP image block")
        require(blocks[0]["mimeType"] == mime, f"Expected {mime} image output")
        return base64.b64decode(blocks[0]["data"], validate=True)

    listing, = mcp(("tools/list", {}))
    discovered = {entry["name"] for entry in listing["tools"]}
    required = {"scrollable_find", "scrollable_get", "scrollable_read"}
    require(required <= discovered, f"Missing MCP tools: {sorted(required - discovered)}")
    print("PASS MCP initialization and tool discovery")

    path = scratch / "inspiration.png"
    original = fixture_png()
    path.write_bytes(original)
    space = "Smoke Test Studio"
    liked_note = "Keep the warm orange contrast."
    disliked_note = "Avoid the dense alignment."
    liked = rpc("save", title="Inspiration Warm Contrast", kind="image",
                body=liked_note, preference="like", space=space, file=str(path))
    disliked = rpc("save", title="Inspiration Dense Layout",
                   body=disliked_note, preference="dislike", space=space)
    selection = [disliked["id"], liked["id"]]

    positive, negative, excluded, details = mcp(
        tool("find", query="Inspiration", spaces=[space], preference="like"),
        tool("find", query="Inspiration", spaces=[space], preference="dislike"),
        tool("find", query="Inspiration", spaces=["Missing Smoke Space"], preference="like"),
        tool("get", ids=selection, include_images=True, size=128),
        expected_tool_errors=(3,),
    )
    for result, expected in ((positive, [liked["id"]]), (negative, [disliked["id"]])):
        require([item["id"] for item in data(result)["items"]] == expected,
                f"Unexpected MCP Find results, expected {expected}")
    require(excluded["isError"] and excluded["structuredContent"]["error"]["code"] == "not_found",
            "MCP Find did not identify the missing Space")
    items = data(details)["items"]
    require([item["id"] for item in items] == selection, "MCP Get changed selection order")
    for item, preference, note in zip(items, ["dislike", "like"], [disliked_note, liked_note]):
        capture = item["capture"]
        require(capture["preference"] == preference and capture["body"] == note
                and capture["spaces"] == [space], "MCP Get lost preference, note or Space")
    preview = image(details, "image/jpeg")
    require(jpeg_dimensions(preview) == (128, 64),
            "MCP Get preview did not resize 320×160 to 128×64")
    uri = items[1]["capture"]["attachments"][0]["uri"]
    require(uri.startswith("scrollable://file/"), "MCP Get did not return a managed file URI")
    resized, full = mcp(tool("read", uri=uri, size=128), tool("read", uri=uri, size=0))
    require(jpeg_dimensions(image(resized, "image/jpeg")) == (128, 64),
            "MCP Read did not resize the image from its file URI")
    require(image(full, "image/png") == original, "MCP Read did not return the original PNG bytes")
    print("PASS RPC fixtures, MCP filters, ordered Get, preview and original image")

    source = scratch / "reference"
    shared = source / "System/shared"
    shared.mkdir(parents=True)
    (shared / "vault.json").write_text(json.dumps({
        "schemaVersion": 1, "vaultId": "vault_MediaSmoke",
        "app": {"minimumSupportedVersion": "2.0.0"},
    }))
    capture_id = "cap_LargePreview"
    folder = source / "Library/2026/12" / capture_id
    (folder / "files").mkdir(parents=True)
    width = height = 1800
    noise = random.Random(72)
    pixels = b"".join(b"\0" + noise.randbytes(width * 3) for _ in range(height))
    large = fixture_png(width, height, pixels)
    require(len(large) > 8 * 1024 * 1024, "Large preview fixture must exceed the response budget")
    (folder / "files/original.png").write_bytes(large)
    (folder / "capture.json").write_text(json.dumps({
        "schemaVersion": 1, "id": capture_id, "type": "image", "title": "Large preview fixture",
        "createdAt": "2026-12-04T12:00:00Z", "state": {}, "organization": {}, "content": {},
        "files": [{"id": "file_original", "kind": "original", "path": "files/original.png",
                   "sizeBytes": len(large), "checksum": "sha256:" + hashlib.sha256(large).hexdigest()}],
    }))
    require(rpc("archive_import", path=str(source))["imported"] == 1, "Large preview import failed")
    source_uri = f"scrollable://archive/file/{capture_id}/file_original"
    resized, _ = mcp(tool("read", uri=source_uri, size=128), tool("read", uri=source_uri, size=0),
                     expected_tool_errors=(2,))
    require(jpeg_dimensions(image(resized, "image/jpeg")) == (128, 128),
            "MCP Read could not resize an imported source above 8 MiB")
    require(resized["content"][0] == {"type": "text", "text": f"Image preview (128 × 128): {source_uri}"},
            "MCP Read did not label the rendered dimensions before the image")
    managed = Path(rpc("read", id=capture_id)["attachments"][0]["path"])
    with managed.open("ab") as output:
        output.write(b"tampered")
    mcp(tool("read", uri=source_uri, size=128), expected_tool_errors=(1,))
    print("PASS large imported image preview, original budget and checksum")

    body = "Fixture note\n\n![Pasted image](scrollable-inline:note-image-medium)"
    inline_note = rpc("save", title="Inline image fixture", kind="note", body=body,
                      note_inline_image=str(path))
    inline, = mcp(tool("get", ids=[inline_note["id"]]))
    inline_capture = data(inline)["items"][0]["capture"]
    attachment, = inline_capture["attachments"]
    require(inline_capture["body"] == body and attachment["kind"] == "note_inline_image",
            "MCP Get lost the inline note image or body")
    inline_read, = mcp(tool("read", uri=attachment["uri"], size=0))
    require(image(inline_read, "image/png") == original,
            "MCP Read did not return the managed inline PNG")
    print("PASS MCP inline note image and original PNG")

    handoff = rpc("create_handoff", ids=selection)["uri"]
    resource, read = mcp(("resources/read", {"uri": handoff}), tool("read", uri=handoff))
    markdown = resource["contents"][0]["text"]
    require(markdown == read["content"][0]["text"] == run("read", handoff).rstrip("\n"),
            "CLI Read, MCP resource and MCP tool handoff disagree")
    sections = markdown.split("\n## ")[1:]
    for section, capture, preference, note in zip(
        sections, [disliked, liked], ["dislike", "like"], [disliked_note, liked_note]
    ):
        require(section.startswith(capture["title"] + "\n")
                and f"- Preference: {preference}\n" in section
                and f"- Spaces: {space}\n" in section and note in section,
                "Handoff lost selection order, preference, Space or personal note")
    require(len(sections) == 2, "Handoff did not contain exactly two captures")
    print("PASS CLI and MCP handoff parity, preferences, notes and selection order")

    space_id = items[0]["capture"]["primarySpaceId"]
    require(all(item["capture"]["spaceIds"] == [space_id] for item in items),
            "MCP Get exposed inconsistent Space identities")
    renamed = "Renamed Smoke Studio"
    rpc("rename_space", name=space, new_name=renamed)
    by_id, = mcp(tool("find", spaces=[space_id], preference="like", include="summary"))
    matches = [item["capture"] for item in data(by_id)["items"]]
    require([item["id"] for item in matches] == [liked["id"]]
            and matches[0]["spaces"] == [renamed]
            and matches[0]["spaceIds"] == [space_id],
            "MCP Find did not resolve the original Space identity after rename")
    print("PASS MCP Space identity survives rename across server processes")

    rpc("create_stack", ids=selection, name="Stack handoff")
    stack = rpc("list_stacks")[selection[0]]
    require(rpc("stack_selection", stack=stack) == selection,
            "Stack selection lost the original member order")
    rpc("update", id=liked["id"], trashed=True)
    require(rpc("stack_selection", stack=stack) == [disliked["id"]],
            "Stack handoff included a trashed capture")
    rpc("update", id=liked["id"], trashed=False)
    promoted = rpc("promote_stack", stack=stack, name="Promoted Space")
    require(promoted["ids"] == selection and not rpc("list_stacks"),
            "Promotion lost a member or retained the old stack")
    positive, negative = mcp(tool("find", spaces=[promoted["id"]], preference="like"),
                             tool("find", spaces=[promoted["id"]], preference="dislike"))
    for result, expected_id in ((positive, liked["id"]), (negative, disliked["id"])):
        require([item["id"] for item in data(result)["items"]] == [expected_id],
                "MCP preference filter missed a promoted stack member")
    print("PASS ordered stack selection, promoted Space and per-preference MCP retrieval")

    other = rpc("save", title="Inspiration Other", preference="like")
    # The disliked note belongs to both Spaces. Each Space has its own liked capture.
    duplicate_ids = []
    for pair in ([liked["id"], disliked["id"]], [other["id"], disliked["id"]]):
        rpc("create_stack", ids=pair)
        stack_id = rpc("list_stacks")[pair[0]]
        result = rpc("promote_stack", stack=stack_id)
        require(result["name"] == "New space", "Duplicate promotion changed the label")
        duplicate_ids.append(result["id"])
    require(duplicate_ids[0] != duplicate_ids[1], "Promotions reused the same Space")
    first, second = mcp(*(tool("find", spaces=[selector], preference="like")
                          for selector in duplicate_ids))
    for result, expected_id in ((first, liked["id"]), (second, other["id"])):
        require([entry["id"] for entry in data(result)["items"]] == [expected_id],
                "Duplicate Space labels mixed the two sets of preferences")
    shared, = mcp(tool("get", ids=[disliked["id"]]))
    membership = data(shared)["items"][0]["capture"]["spaceIds"]
    require(membership[-2:] == duplicate_ids, "Shared membership lost one Space identity")
    print("PASS duplicate Space labels retain separate agent context and ordered memberships")

    projects = ["Mobile project", "Desktop project"]
    rationale = "Keep the spacious composition and contrast around the bicycle."
    project_captures = [rpc("save", title=f"Project reference {index}", kind="image",
                            file=str(path), space=projects[0])["id"] for index in range(50)]
    reference_id = project_captures[0]
    rpc("update", id=reference_id, add_spaces=[projects[1]], preference="like", user_note=rationale)
    first_project_id, second_project_id = rpc("read", id=reference_id)["space_ids"]
    renamed_project = "Renamed desktop project"
    rpc("rename_space", name=second_project_id, new_name=renamed_project)
    first, second, detail, read = mcp(
        tool("find", spaces=[first_project_id], limit=50),
        tool("find", spaces=[second_project_id], preference="like"),
        tool("get", ids=[reference_id]),
        tool("read", uri=rpc("create_handoff", ids=[reference_id])["uri"]),
    )
    require({item["id"] for item in data(first)["items"]} == set(project_captures),
            "The 50-reference project lost a capture")
    require([item["id"] for item in data(second)["items"]] == [reference_id],
            "The second project did not share the same reference")
    reference = data(detail)["items"][0]["capture"]
    require(reference["spaces"] == [projects[0], renamed_project] and reference["user_note"] == rationale,
            "The shared reference lost its general note or project memberships")
    require(rationale in read["content"][0]["text"], "Agent handoff lost the shared reference note")
    cli_capture = json.loads(run("capture", "get", reference_id, "--json"))["data"]["items"][0]["capture"]
    require(cli_capture["userNote"] == rationale, "CLI Get lost the shared reference note")
    for project in (first_project_id, second_project_id):
        matches = json.loads(run("find", "bicycle", "--words-only", "--space", project, "--json"))["data"]["items"]
        require([item["capture"]["id"] for item in matches] == [reference_id],
                "CLI Find missed the shared reference note in a project Space")
    (vault / "agent-permissions.json").write_text('{"meaning":true}', encoding="utf-8")
    first_meaning, second_meaning, similar = mcp(
        tool("find_meaning", query="bike", space=first_project_id, preference="like"),
        tool("find_meaning", query="bike", space=second_project_id, preference="like"),
        tool("find_similar_images", id=project_captures[1], space=second_project_id,
             preference="like", mode="composition", limit=1),
    )
    for result in (first_meaning, second_meaning):
        require(data(result)["mode"] == "semantic" and data(result)["items"][0]["id"] == reference_id,
                "Local meaning search missed the general note in a project Space")
    require([item["id"] for item in data(similar)["items"]] == [reference_id],
            "Visual retrieval missed the liked image in the renamed Space")
    cli_similar = json.loads(run("capture", "similar", project_captures[1], "--space", renamed_project,
                                 "--preference", "like", "--mode", "composition", "--limit", "1", "--json"))
    require(cli_similar["data"] == data(similar), "CLI and MCP disagreed on Space-scoped image ranking")

    # An exact match outside the Space must not take the only result slot.
    outside_file = scratch / "outside.png"
    outside_file.write_bytes(fixture_png(254, 120))
    outside = rpc("save", title="Out-of-project like", kind="image", file=str(outside_file), preference="like")
    exact = rpc("save", title="Out-of-project exact match", kind="image", file=str(outside_file), preference="like")
    unscoped_rank, outside_rank = mcp(
        tool("find_similar_images", id=outside["id"], preference="like", limit=1),
        tool("find_similar_images", id=outside["id"], space=second_project_id, preference="like", limit=1),
    )
    require([item["id"] for item in data(unscoped_rank)["items"]] == [exact["id"]],
            "The library-wide control did not return the out-of-project exact match")
    require([item["id"] for item in data(outside_rank)["items"]] == [reference_id],
            "A Space filter rejected an anchor outside the project or lost the in-project match")
    # The earlier liked capture has identical pixels to both references. Verify that
    # joining the renamed Space removes it before limiting and fills the vacant slot.
    control, = mcp(tool("find_similar_images", id=project_captures[1], reference_ids=[reference_id],
                        exclude_space=second_project_id, preference="like", limit=2))
    before = [item["id"] for item in data(control)["items"]]
    require(len(before) == 2 and before[0] == liked["id"] and before[1] in {outside["id"], exact["id"]},
            "The multi-reference control did not include the earlier exact match")
    rpc("update", id=liked["id"], add_spaces=[second_project_id])
    joint, = mcp(tool("find_similar_images", id=project_captures[1], reference_ids=[reference_id],
                      exclude_space=second_project_id, preference="like", limit=2))
    hits = data(joint)["items"]
    require({hit["id"] for hit in hits} == {outside["id"], exact["id"]},
            "Expected both outside images after excluding members of the renamed Space")
    require(all({"palette", "composition", "texture"}.issubset(hit["signals"]) for hit in hits),
            "Missing visual comparison details")
    cli_joint = json.loads(run("capture", "similar", project_captures[1], "--reference", reference_id,
                               "--exclude-space", renamed_project, "--preference", "like", "--limit", "2", "--json"))
    require(cli_joint["data"] == data(joint), "Multi-reference MCP and CLI searches differ")
    print("PASS 50-reference project, saved note and multi-reference Space exclusions after rename")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path, help="path to the built Palette.app")
    args = parser.parse_args()
    app = args.app.resolve()
    helper = app / "Contents" / "Helpers" / "scrollable"
    preview = helper.with_name("scrollable-preview")
    if app.suffix != ".app" or not all(
        binary.is_file() and os.access(binary, os.X_OK) for binary in (helper, preview)
    ):
        parser.error("expected a built .app with executable scrollable and scrollable-preview helpers")
    try:
        with tempfile.TemporaryDirectory(prefix="scrollable-agent-smoke-") as directory:
            smoke(helper, Path(directory))
    except (RuntimeError, OSError, ValueError, KeyError, IndexError, TypeError,
            subprocess.TimeoutExpired, struct.error) as error:
        parser.exit(1, f"FAIL packaged agent smoke: {error}\n")
    print("PASS packaged agent smoke")


if __name__ == "__main__":
    main()
