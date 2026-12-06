# Unicode note highlight: build 144

The running Resurf reference began with an empty Inbox and 13 items in Trash. Through Create capture → Note, a synthetic note was written with multiple paragraphs, `café`, a separately entered combining-accent sequence, and a cat emoji. The editor displayed the combining sequence as `é` in its accessibility value; this check does not establish whether the original code-point sequence was retained.

After saving and opening the note, selecting `café é and 🐈` exposed a formatting toolbar with Highlight. Choosing it created an Info → Comments entry containing that passage. A new paragraph was inserted before the original content without editing the selected passage. After returning to Inbox and reopening the note, the same visible passage was still highlighted in yellow. This is a GUI observation; it does not establish the reference's internal anchor representation or behavior for duplicate quotes.

The task-created note was moved to recoverable Trash. Inbox returned to 0; Trash increased from 13 to 14. Existing Trash contents were not changed. Candidate production-reader fixture coverage is reported separately by the parent.

## Imported highlights in Preview 133

The retained synthetic Build 144 backup contains an inline Markdown marker with the same UUID as the highlight returned by the public Get command. Its stored prefix and suffix span paragraph boundaries. Scrollable's native reader hides the marker and uses its UUID to match the saved annotation. Without a usable marker, a repeated quote can be selected by one exact prefix and suffix match. An unresolved duplicate stays visible in the annotation list.

The native fixture imports a note containing two identical Unicode quotes, with a marker only on the second. It verifies that only the second quote is painted, the marker is hidden, and the saved Markdown is unchanged. It also exercises ambiguous context and the existing local highlight flow after a note edit. Build 144's own live duplicate-quote behavior remains unverified.

## Note slash commands

In Build 144, typing a slash at the start of an empty note opened Text, three headings, bullet, numbered and task lists, Quote, Code block and Divider. Choosing Heading 3 replaced the slash and typing the synthetic sentence created a level-three heading in the editor. The draft was discarded.

Scrollable's native editor filters the same ten block actions. The AppKit fixture checks a command after a UTF-16 emoji offset, filtering, the replacement and caret position, and ordinary slash text outside the command position. The same fixture rechecks inline image paste, undo, and saved highlight recovery. Scrollable edits Markdown source and renders it in Preview and the reader.

In packaged Preview 51, slash exposed all ten actions. Typing `heading` narrowed the list to three. Down and Return inserted `## `, and a pointer selection inserted `- [ ] ` for a second line. An unmatched `/literal` remained in the draft. Saving and reading from a fresh Rust helper returned the exact stored Markdown. With the title left blank, the capture card displayed the leading Markdown heading markers. Reference-style title derivation and rich editing remain open.

### Live heading presentation in Preview 277

The note capture editor presents ATX headings in a larger bold font and hides the opening markers. Positioning the text cursor inside a marker reveals it for direct editing. Fenced examples retain literal heading syntax. The editor retains the Markdown string and its existing selection offsets, so saving and sharing use the original text.

Foreground tests followed the same Heading 3 slash action in Preview 276 and 277. The older editor visibly showed `### Synthetic heading`. Vision read `Synthetic heading` from the new editor, and a fresh Rust process returned the exact stored `### Synthetic heading`. The AppKit fixture also verified marker glyphs, revealing a marker, typing and undo with a decomposed accent and emoji, and existing image paste, undo and highlight persistence. The private before-and-after crop has SHA-256 `52a8de50dac5af1dac9123be52836d550c4f578548528d35084fce7655a81073`.

This matches the recorded Build 144 Heading 3 behavior. Exact heading geometry, inline formatting during editing, and other rich blocks remain open.

### Inline emphasis in Preview 278

In Build 144, Command-B and Command-I turned each style on before typing and off afterward. Both styles appeared without their Markdown delimiters. The synthetic reference draft was cleared without saving. Scrollable repeats the shortcut sequence and also applies or removes emphasis on selected text. A fresh Rust Get returned the exact saved Markdown, `**Bold sample** *Italic sample*`.

The paired light appearance captures showed bold and italic with no opening or closing delimiter glyphs. The native fixture exercised nested emphasis, emoji, decomposed Unicode, literal code and escapes, selection, and the existing heading undo and annotation checks. The private comparison has SHA-256 `60e9426710e1abc28bbe93102b7d23a5052c12c41f8eb57ede7c76c9098b7ac3`. The note editor's overall layout, multiline emphasis, and other rich blocks remain open.

### Library note composer in Preview 279

The Library's new standalone note uses a document surface with an Inbox destination control, Save, and a centered heading. Formatting is available through the keyboard icon. The details popover retains title and tag editing. Notes opened through Quick Capture and existing capture edits use their prior forms.

At 1280 × 800 points in light appearance, the writing prompt began at x=426, y=82 in both Build 144 and the signed Scrollable package. The heading began at x=722 in both crops, with a one-point vertical difference. Save was disabled on the empty Scrollable draft. The native replay verified initial body focus, tag entry, text entry, Save, formatting toolbar visibility, and Escape cancellation. A fresh Rust helper found one capture with the exact body and tag. The private comparison has SHA-256 `d048c8a3335e1be7b3a5be0c986afa2f4e5d178f9f811ae118b64fce59b1c6a4`.

The right-side toolbar, formatting control position, and dark appearance still require comparison. This replay covered the Library composer.

### Markdown shortcuts panel in Preview 280

Build 144 opens a centered, scrollable Markdown shortcuts panel from the lower-right control in a new Library note. The panel groups text style, headings, blocks, lists, and editing. Scrollable presents the same groups, examples, and key equivalents. The composer keeps its optional formatting tools in Note details. The private light appearance comparison has SHA-256 `f51b702fe54bd3ef3e61e44b168e4dff4cdbe80ea2886b0322f8fb77fa68f73f`.

The 1280 × 800-point comparison showed the same 420 × 546-point panel. Some section spacing and glyph widths differ. Escape dismissed the candidate panel and returned focus to the draft. The native replay applied Heading 2, Paragraph, and Numbered list, saved the note, and verified its exact Markdown with the Rust helper. The AppKit fixture also checked Unicode selection through a block change and inline code wrapping and removal. The reference's rich text rendering, exact shortcut behavior for other blocks, composer AI controls, and dark appearance remain open.

### Library note toolbar in Preview 281

Build 144 exposed AI actions, Assistant, and Info while a new note remained open. In the observed disconnected state, AI actions opened a 400 × 560-point setup window. Assistant opened its panel, and Info showed the vault overview. The reference draft was empty when it was closed.

Scrollable adds the equivalent toolbar controls. The AI button opens setup, and Assistant and Info open alongside the draft. Title, tags, and the optional formatting toolbar remain accessible from **Inbox → Note details…**. A native source build verified all three toolbar controls, editing a tag, and saving the draft. A fresh Rust helper recovered the exact body and tag. The complete paired toolbar styling and connected AI state remain follow-up.

### Markdown shortcuts spacing in Preview 282

With both apps at 1280 × 800 points in light appearance, the retained Build 144 crop and the current Scrollable crop show the same positions for the panel title, Text style, Headings, and Heading 3. Paragraph differs by half a point and Blocks by one point. The prior Headings and Blocks positions differed by six and eighteen points respectively. The update also adjusts the divider contrast, Markdown examples, and shortcut badge text. The private comparison has SHA-256 `4036ad249253d6195f0d20a97617b7926d709d013af4f0ad5ef0a5ae9aa4f83c`.

The foreground replay opened the panel, dismissed it with Escape, entered a Heading 2, saved the draft, and read its exact Markdown through the packaged Rust helper. Individual glyphs and the scrolled dark state remain open.

### Inline code and strikethrough in Preview 283

Typing backticks around `iiiwww` and tildes around `strike` in Build 144 produced a muted monospaced code span and struck text. The delimiters disappeared while editing. Preview 282 showed the delimiters literally. Preview 283 styles the same runs and hides their delimiters while keeping the full Markdown available to editing, undo, and the vault. The reference draft was cleared without saving.

The AppKit fixture verified nested bold and strikethrough, double-backtick code containing a literal backtick, Unicode offsets, marker visibility, and byte-for-byte source preservation. The existing heading, emphasis, image, and annotation checks passed. Code background corner treatment and the reference's separate equals-delimited highlight remain open.

### Paired equals in the Library editor in Preview 284

Build 144's `==text==` shortcut example removed the paired equals from the live editor. In the paired light draft, the enclosed word looked like adjacent plain text. The same reference helper preserved the equals in a separate disposable vault created through the CLI. Preview 283 showed the characters literally in its editor. Preview 284 hides the paired glyphs in the editor while preserving the exact stored Markdown.

The native fixture covers Unicode, adjacent text, nested bold, whitespace, triple equals, unmatched and escaped markers, code spans, the imported annotation suffix, and revealing a marker for editing. The editor change leaves reader text and saved annotation offsets as they were. A paired Build 144 saved-reader comparison for plain equals delimiters remains open.

### Saved reader follow-up

Build 144's public CLI created a synthetic note in the installed QA library and returned the exact Markdown with equals delimiters. The app exited on both the direct capture link and the CLI open route. Opening the Library without the link did not expose the identified synthetic card to Accessibility. The test moved only that new note to recoverable Trash. The active count returned to nine, and Trash increased from 122 to 123.

The published Preview 284 opened an equivalent note in a disposable library. Accessibility returned the text with literal equals. The reference exit leaves the saved-reader comparison open. The test made no reader or annotation offset change.

### Library note save shortcut in Preview 286

In Build 144, Command–Return saved a new Library note and closed the draft. The public helper returned the exact typed sentence, including the paired equals, followed by a newline. Preview 285 hid the paired equals in its editor but left the draft open on Command–Return. The paired draft crop has SHA-256 `c945a29d02b19e9f5a69c8a7028c2ceb306eea25c7cfa3199f9cddb5ba6e3d17`.

The Preview 286 native replay confirmed that Command–Return left an empty draft unsaved, Return inserted a paragraph without saving, and Command–Return saved one note. A fresh Rust helper returned the two typed lines with the paired equals intact. Scrollable preserved the typed ending. Build 144 again exited after the public Open command returned success. The synthetic note moved to recoverable Trash. The reference returned to nine active items and reached 124 Trash items. The saved-reader comparison remains open.

## Native note title

With no AI model selected, Build 144 saved a level-one starting heading as the card title. A level-three starting heading and a plain first paragraph each left the card titled **Untitled**. The reader preserved the three original bodies. The synthetic notes went to recoverable Trash.

Scrollable uses the first level-one heading for an otherwise untitled native note and preserves explicitly entered titles. The draft fixture covers the plain paragraph, level-three heading, inline Markdown in the title, Unicode, and unchanged body.
