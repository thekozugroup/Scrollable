#!/usr/bin/env python3
"""Disposable helper for the native Library search cancellation fixture."""
import json
import os
import pathlib
import sys
import time

request = json.loads(sys.stdin.readline())
documents = [json.loads(line) for line in sys.stdin]
if request["query"] == "ocean":
    (pathlib.Path(request["vault"]) / "ocean-started").write_text(str(os.getpid()))
    parent = int(os.environ["SCROLLABLE_MEANING_PARENT"])
    deadline = time.monotonic() + 4
    while os.getppid() == parent and time.monotonic() < deadline:
        time.sleep(0.025)
    ids = []
elif request.get("threshold", 0.75) > 0.75:
    ids = []
elif request["query"] == "fixture design mood":
    ids = [row["id"] for row in documents if row["title"] == "Distant style fixture"]
else:
    ids = [row["id"] for row in documents]
print(json.dumps({"ids": ids, "total": len(ids), "available": True}))
