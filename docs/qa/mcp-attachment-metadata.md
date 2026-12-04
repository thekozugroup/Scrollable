# MCP attachment metadata

`scrollable_get` retains its existing attachment fields and adds `sizeBytes`, a content-signature `mimeType`, and `checksum` in `sha256:` form for managed regular files. Recognized image signatures and PDF are identified from bytes; unknown formats use `application/octet-stream`. Preview resource links refer to the original attachment URI and original MIME type; preview image blocks retain their own MIME type. Existing attachment paths remain for compatibility. No new path is added.

Checksum reads share an 8 MiB budget per Get. Attachments too large for the remaining budget omit `checksum`; size and MIME remain available. Unavailable, replaced or unsafe files omit metadata rather than exposing another path. Size and checksum describe the file read, not a historical import checksum; concurrent same-size writes can change bytes during the read. Existing per-Get capture and preview limits remain in effect. This does not add reference-derived sidecars, image dimensions, or the reference's full `files` schema.

The `mcp_attachment_metadata_is_bounded_and_matches_original_bytes` fixture checks PNG and PDF MIME, byte counts and SHA-256, ordered attachments, managed URIs and omission for an over-budget file. The MCP integration suite covers managed-file boundaries and existing Get behavior. [Reference comparison](reference-image-context.md)
