# Resurf build 144 post-save receipt

The reference began with an empty Library, 29 known synthetic Trash entries, and Sync set to **This Mac**, off. Saving a Note through the standalone global capture picker with Command-Return showed **Saved to Inbox**, the note type and word count, **Open** (Command-O), **Dismiss**, **Space, note or tag**, **Pin**, and **Remind…**. The receipt remained visible for a later check without input and through successive edits. The separate Library Note saved successfully, but a tool timeout obscured its immediate receipt and timing.

Typing `#qareceiptcedar` showed **New tag #qareceiptcedar**. Return added it to **Edit note and tags**. Entering **QA receipt annotation** as plain text added it alongside the tag. After dismissal, the inspector displayed the text in **Add a note** and the tag separately. The original capture body remained **QA standalone receipt.**

Clicking **Pin** changed the control to **Unpin**. After dismissal the sidebar showed **Starred, 1**. **Remind…** opened **Tomorrow**, **This weekend**, and **Next week**. Escape closed the list and left the receipt open. No reminder was scheduled. Space selection and Undo were not verified from the receipt.

The two test notes were moved to recoverable Trash. The empty test Space was removed via native confirmation. Final state was zero active items, no Spaces, and 31 Trash entries.

## Signed Preview 16 spot check

The final app passed deep, strict signature verification and reported build 16. A disposable copy used its own vault and preferences. Library Command-N → Note → Save opened a floating **Capture Saved** window showing **Saved to Inbox**, the synthetic title, **Pin**, and **Remind**. The window was still visible 4.8 seconds after the first observation. The vault held one saved note. The test ended before measuring expiration or the candidate's standalone receipt.

## Build 144 export field mapping

A native backup with Library at 0 and Trash at 31 contained the exact synthetic body **QA standalone receipt.** under capture `cap_D93436040D264673BCF2`. In the exported `capture.json`, the separate plain-text receipt note is the top-level string `"userNote": "QA receipt annotation"`. The original body is in `note.md`, referenced by `content.notePath`. The tag lives in `organization.tags` as `qareceiptcedar` without the typed hash. Pin and Trash are timestamps at `state.pinnedAt` and `state.deletedAt`. The record has no comments or Space memberships.

Public `capture get` exposed the same top-level `userNote`, plus `tags`, `pinned: true`, and `deleted: true`. With `--include content`, it separately returned `content.note` as **QA standalone receipt.** The receipt text was absent from the comments array.

Both `find annotation --words-only --deleted` and the `--all-states` variant exited 2 with `invalid_usage` and “Text search currently supports live captures only.” The body-term control `standalone` gave the same error for both flags. These results establish the Trash text-search restriction. Whether active search indexes `userNote` remains unverified. The live note stayed in Trash throughout.

## Preview 21

The candidate note receipt includes the note type and a word count. The controls expose **Open**, **Dismiss**, **Space, note or tag**, **Pin**, and **Remind…**. The native fixture confirms the summary for a saved two-word note and exercises tags, a distinct capture note, Space filing, pinning and undo, reminders and Trash against the Rust store. Exact geometry and inline suggestion behavior remain open.

The downloaded build, launched with a disposable vault, showed **Saved to Inbox** and **Note · 3 words** after saving the same synthetic body as the build 144 standalone receipt. Accessibility exposed the expected controls. The Library receipt dismissed before the tag interaction. The bundled helper found one Inbox note containing the original body and no tag.

A second run opened standalone Quick Capture from onboarding's **Try it** button. The persistent receipt accepted `#qareceiptcedar` and **QA receipt annotation**, and Pin changed to Unpin. Its reminder menu included **Tomorrow**, **This weekend**, **Next week**, and the time-dependent **Later today** entry. The menu closed without setting a reminder. After Dismiss, the packaged helper confirmed the unchanged original body, the separate capture note and tag, and the pinned Inbox state. The synthetic vault and isolated preferences were removed. Build 144's inline suggestions and the exact panel geometry remain open.

## Title editing

The Resurf 2.16.0 release notes describe editing a capture title from its saved receipt with Up. A Library note save in build 144 showed no receipt. A second check could not open the standalone capture picker through the available global shortcut or menu controls. Reference rename and cancellation therefore remain unverified. [Resurf release history](https://resurf.so/changelogs)

The next Build 144 run used **New Capture → Media** with a synthetic movie. The saved receipt showed its filename. Up opened the title field. Return saved `Scrollable video QA` and changed the receipt status to **Renamed Video**. After opening the field again and entering a different title, Escape restored the committed title. The Library displayed the committed title before the synthetic capture moved to recoverable Trash.

Scrollable has a title control on single-capture receipts. In separate foreground runs, clicking the title and pressing Up from the receipt input both opened the editor. Return saved the title. Escape canceled a second edit and kept the receipt open. A new Rust helper process read back both changed titles and the intact original note body. The fixture also verifies undo and a stale title edit. Group receipts keep their group title.

In a follow-up on build 144, saving a synthetic quote from the Library picker opened the standalone receipt. The panel showed **Saved to Inbox**, **Quote, 5 words**, and the filing controls. Clicking the filing field and pressing Up left that field focused. No title or title editor was visible in the accessibility tree or screenshot. Escape closed the receipt. The quote returned to recoverable Trash and the active Library returned to zero. This check applies to the quote path. A build-144 receipt that displays a title still needs a paired rename and cancellation test.
