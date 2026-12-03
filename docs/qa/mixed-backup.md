# Mixed-media backup restore

Both apps restored the same three active captures. The IDs, primary PNG and PDF bytes, and note bytes matched the synthetic fixtures. Both restored PDFs reported 80 pages via `pdfinfo`.

| Capture | ID | Fixture and restored SHA-256 |
| --- | --- | --- |
| Amber.png | `cap_20AF35C894FF471BBC72` | `2251fbf65349aee23651b7d3d927867553d890c5650406cff70af1840113203e` |
| QA Anchor Book | `cap_1D1083DB10C34EF8A020` | `591c0c6d615a20b5ac9a348cfd5b8aa9e7e3d1bdcae8cb6bd41299020f8058b9` |
| QA Backup Text | `cap_13D99AF683A44CE595BD` | `4f8f6070853727dccdf9b68987ca6c132fbb76f6157345e59a59cdb1ec310fa8` |

The note reads “Mixed backup fixture — recover the stored note.” followed by a newline. Inputs were `book/Resurf Backup 2026-12-03.zip`, the `Amber.png` in `Resurf CSV Export 2026-12-03 17.43.03/assets/cap_20AF35C894FF471BBC72/`, and `book/synthetic.pdf` and `book/note.md`, all under pass5.

## Resurf build 144

Set `P` to the local fixture directory and `D` to an owned temporary child of `P`. Python's `zipfile.ZipFile("$P/book/Resurf Backup 2026-12-03.zip").extractall("$D/reference-restored")` denotes the extraction with those variables expanded. The actual check first rejected path traversal, symlinks, and unexpected archive roots.

```sh
H="$P/reference/Resurf.app/Contents/Helpers/resurf"
V="$D/reference-restored/Resurf Library"
"$H" find --non-interactive --json --vault "$V" --limit 200
"$H" get --non-interactive --json --include context --require-all --vault "$V" \
  cap_20AF35C894FF471BBC72 cap_1D1083DB10C34EF8A020 cap_13D99AF683A44CE595BD
"$H" read --non-interactive --json --vault "$V" resurf://open/cap_13D99AF683A44CE595BD
```

`find` returned exactly the three IDs as active. `get` returned each ID and its files in the extracted vault. For the two primary attachments, the public checksums agreed with hashes computed from the restored bytes and source files. The Markdown from `read` contained the note text, and the note file reported by the helper matched the fixture byte for byte.

## Scrollable

The independent import folder contained copies of the three fixture files and a `captures.csv` with `capture_id,type,title,note_path,asset_path,original_filename`. It reused the verified IDs and pointed to the copied local inputs. Each RPC below launched a fresh helper with an explicit vault. `backup` is the same operation that the native backup coordinator calls.

```sh
S="$P/build/cargo/debug/scrollable"
SOURCE="$D/scrollable-source-verified"
RESTORED="$D/scrollable-restored-verified"
jq -nc --arg p "$D/csv" '{op:"csv_import",args:{path:$p}}' | "$S" rpc --vault "$SOURCE"
printf '%s\n' '{"op":"list","args":{"scope":"all"}}' | "$S" rpc --vault "$SOURCE"
jq -nc --arg p "$RESTORED" '{op:"backup",args:{path:$p}}' | "$S" rpc --vault "$SOURCE"
printf '%s\n' '{"op":"count","args":{"scope":"all"}}' | "$S" rpc --vault "$RESTORED"
for id in cap_20AF35C894FF471BBC72 cap_1D1083DB10C34EF8A020 cap_13D99AF683A44CE595BD; do
  jq -nc --arg id "$id" '{op:"read",args:{id:$id}}' | "$S" rpc --vault "$RESTORED"
done
```

The import returned `{"imported":3,"invalid":0,"skipped":0}`. The backup returned two attachments and the requested destination. The restored active count was `3`. Each restored record matched its source record after accounting for attachment path rebasing. Every returned attachment path resolved inside the restored vault, and the bytes matched the source and fixture.

This checks each app's native backup format through its public helper, with a supported CSV import between the fixture formats. GUI restore controls and direct interchange of native backup formats were outside the check. The original archive, source fixtures and shared tooling were preserved. Temporary vaults and verification files were removed after the checks.
