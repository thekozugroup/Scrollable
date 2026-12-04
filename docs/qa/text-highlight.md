# Unicode note highlight: build 144

The running Resurf reference began with an empty Inbox and 13 items in Trash. Through Create capture → Note, a synthetic note was written with multiple paragraphs, `café`, a separately entered combining-accent sequence, and a cat emoji. The editor displayed the combining sequence as `é` in its accessibility value; this check does not establish whether the original code-point sequence was retained.

After saving and opening the note, selecting `café é and 🐈` exposed a formatting toolbar with Highlight. Choosing it created an Info → Comments entry containing that passage. A new paragraph was inserted before the original content without editing the selected passage. After returning to Inbox and reopening the note, the same visible passage was still highlighted in yellow. This is a GUI observation; it does not establish the reference's internal anchor representation or behavior for duplicate quotes.

The task-created note was moved to recoverable Trash. Inbox returned to 0; Trash increased from 13 to 14. Existing Trash contents were not changed. Candidate production-reader fixture coverage is reported separately by the parent.

## Note slash commands

In Build 144, typing a slash at the start of an empty note opened Text, three headings, bullet, numbered and task lists, Quote, Code block and Divider. Choosing Heading 3 replaced the slash and typing the synthetic sentence created a level-three heading in the editor. The draft was discarded.

Scrollable's native editor filters the same ten block actions. The AppKit fixture checks a command after a UTF-16 emoji offset, filtering, the replacement and caret position, and ordinary slash text outside the command position. The same fixture rechecks inline image paste, undo, and saved highlight recovery. Scrollable edits Markdown source and renders it in Preview and the reader.

In packaged Preview 51, slash exposed all ten actions. Typing `heading` narrowed the list to three. Down and Return inserted `## `, and a pointer selection inserted `- [ ] ` for a second line. An unmatched `/literal` remained in the draft. Saving and reading from a fresh Rust helper returned the exact stored Markdown. With the title left blank, the capture card displayed the leading Markdown heading markers. Reference-style title derivation and rich editing remain open.

## Native note title

With no AI model selected, Build 144 saved a level-one starting heading as the card title. A level-three starting heading and a plain first paragraph each left the card titled **Untitled**. The reader preserved the three original bodies. The synthetic notes went to recoverable Trash.

Scrollable uses the first level-one heading for an otherwise untitled native note and preserves explicitly entered titles. The draft fixture covers the plain paragraph, level-three heading, inline Markdown in the title, Unicode, and unchanged body.
