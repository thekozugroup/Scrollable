# Import an unzipped Resurf 2.x vault

In Scrollable, open Settings → Data → Resurf 2.x vault. Choose the extracted folder containing `Library` and `System/shared/vault.json`. Review the preview and confirm **Import Valid Captures**. The source is read-only. The importer does not require or launch Resurf.

The importer targets the schema-1 folder layout observed in Resurf 2.16.0 (144). The manifest must declare a 2.x minimum supported app version. [Resurf’s vault guide](https://resurf.so/guides/vault) describes where the capture files and shared metadata live.

The importer copies titles, Markdown note bodies, source URLs, tags, named space memberships, creation dates, archive and Later state, pins, and plain comment text and creation dates. It retains original capture IDs, full source timestamps and lifecycle dates in its import receipts. Scrollable uses whole seconds for display and scheduling. A supported file capture can have one original attachment, copied into managed storage after SHA-256 verification. Soft trash mapping was verified with a synthetic fixture.

Preview reports valid, skipped, and invalid counts. Import repeats validation and commits each capture, comments, and receipt together. An exact retry skips an already imported capture, even when that capture has since been edited locally. A changed source record, repeated source ID, or destination ID collision is reported as invalid. Source paths containing symlinks or traversal are rejected.

The importer processes notes, quotes with a Markdown body, plain links, and file, image, PDF, video, or audio records that fit the supported structure. Build 144 verification covered notes, a plain link, and a single text-file attachment. Records with unsupported content or state fields, author links, multiple primary files, or unlisted files are reported rather than partially imported. Empty spaces, derived or cloud data, AI metadata, and historical deletions are outside this import. ZIP extraction and Resurf 1.0 are outside this import.
