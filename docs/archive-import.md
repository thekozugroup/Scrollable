# Import a library archive

In **Settings → Data**, choose **Import from Library Archive** and select the extracted folder. A compatible archive contains `Library` and `System/shared` directories and a supported manifest at `System/shared/vault.json`.

Review the counts for captures and Spaces before importing. The app copies eligible records into the active vault and leaves the source folder untouched. Importing the same archive again skips records already imported. The preview lists unsupported or invalid records.

Supported records include notes, quotes, links, images, PDFs, audio, video, and other files with one original attachment per capture. The importer preserves supported Spaces, author links, notes, and source dates. Unknown file roles, multiple originals, and unsupported Smart Space rules appear in the preview as skipped or invalid. CSV import is also available in Settings.
