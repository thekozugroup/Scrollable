# Unicode note highlight: build 144

The running Resurf reference began with an empty Inbox and 13 items in Trash. Through Create capture → Note, a synthetic note was written with multiple paragraphs, `café`, a separately entered combining-accent sequence, and a cat emoji. The editor displayed the combining sequence as `é` in its accessibility value; this check does not establish whether the original code-point sequence was retained.

After saving and opening the note, selecting `café é and 🐈` exposed a formatting toolbar with Highlight. Choosing it created an Info → Comments entry containing that passage. A new paragraph was inserted before the original content without editing the selected passage. After returning to Inbox and reopening the note, the same visible passage was still highlighted in yellow. This is a GUI observation; it does not establish the reference's internal anchor representation or behavior for duplicate quotes.

The task-created note was moved to recoverable Trash. Inbox returned to 0; Trash increased from 13 to 14. Existing Trash contents were not changed. Candidate production-reader fixture coverage is reported separately by the parent.
