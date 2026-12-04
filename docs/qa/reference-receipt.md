# Resurf build 144 post-save receipt

The reference began with an empty Library, 29 known synthetic Trash entries, and Sync set to **This Mac**, off. Saving a Note through the standalone global capture picker with Command-Return showed **Saved to Inbox**, the note type and word count, **Open** (Command-O), **Dismiss**, **Space, note or tag**, **Pin**, and **Remind…**. The receipt remained visible for a later check without input and through successive edits. The separate Library Note saved successfully, but a tool timeout obscured its immediate receipt and timing.

Typing `#qareceiptcedar` showed **New tag #qareceiptcedar**. Return added it to **Edit note and tags**. Entering **QA receipt annotation** as plain text added it alongside the tag. After dismissal, the inspector displayed the text in **Add a note** and the tag separately. The original capture body remained **QA standalone receipt.**

Clicking **Pin** changed the control to **Unpin**. After dismissal the sidebar showed **Starred, 1**. **Remind…** opened **Tomorrow**, **This weekend**, and **Next week**. Escape closed the list and left the receipt open. No reminder was scheduled. Space selection and Undo were not verified from the receipt.

The two test notes were moved to recoverable Trash. The empty test Space was removed via native confirmation. Final state was zero active items, no Spaces, and 31 Trash entries.

## Signed Preview 16 spot check

The final app passed deep, strict signature verification and reported build 16. A disposable copy used its own vault and preferences. Library Command-N → Note → Save opened a floating **Capture Saved** window showing **Saved to Inbox**, the synthetic title, **Pin**, and **Remind**. The window was still visible 4.8 seconds after the first observation. The vault held one saved note. The test ended before measuring expiration or the candidate's standalone receipt.
