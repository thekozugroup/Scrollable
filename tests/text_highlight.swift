import AppKit
import CryptoKit
import SwiftUI

@main
struct TextHighlightFixture {
    @MainActor static func main() async throws {
        precondition(CommandLine.arguments.count == 2)
        precondition(NSApplication.shared.setActivationPolicy(.prohibited))
        let vault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let model = LibraryModel()
        precondition(model.vault.standardizedFileURL == vault.standardizedFileURL)

        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 200,
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                     colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        memset(bitmap.bitmapData, 0xA4, bitmap.bytesPerRow * bitmap.pixelsHigh)
        let png = bitmap.representation(using: .png, properties: [:])!
        let board = NSPasteboard(name: .init("ScrollableNoteFixture-\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        board.setData(png, forType: .png)
        let editorWindow = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel], backing: .buffered, defer: false)
        editorWindow.isReleasedWhenClosed = false
        defer { editorWindow.close() }
        let noteEditor = InlineMarkdownTextView()
        noteEditor.allowsUndo = true
        editorWindow.contentView = noteEditor
        noteEditor.enableMarkdownPresentation()
        let input = "Café 🌊\n/heading 3"
        let caret = NSRange(location: input.utf16.count, length: 0)
        let commandQuery = NoteSlashQuery(source: input, selection: caret)!
        precondition(commandQuery.commands.map(\.title) == ["Heading 3"])
        precondition(NoteSlashQuery(source: "https://example.invalid", selection: NSRange(location: 7, length: 0)) == nil)
        precondition(NoteSlashQuery(source: "/no command", selection: NSRange(location: 11, length: 0))?.commands.isEmpty == true)
        noteEditor.string = input
        let command = commandQuery.commands[0]
        noteEditor.format(commandQuery.range, prefix: command.prefix, suffix: command.suffix, keepSelection: false)
        precondition(noteEditor.string == "Café 🌊\n### ")
        let ink = noteEditor.textStorage?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        precondition(ink == NSColor.textColor, "Markdown must retain dynamic text contrast")
        precondition(noteEditor.selectedRange().location == noteEditor.string.utf16.count)
        let headingContent = "Cafe\u{301} 🌊 with two spaces  "
        let beforeTyping = noteEditor.string
        let typingRange = noteEditor.selectedRange()
        let typingUndo = noteEditor.undoManager!
        typingUndo.removeAllActions()
        typingUndo.beginUndoGrouping()
        noteEditor.insertText(headingContent, replacementRange: typingRange)
        typingUndo.endUndoGrouping()
        let expectedHeading = beforeTyping + headingContent
        precondition(noteEditor.string.utf8.elementsEqual(expectedHeading.utf8))
        let headingFont = noteEditor.textStorage!.attribute(.font, at: typingRange.location, effectiveRange: nil) as! NSFont
        precondition(headingFont.pointSize > 14)
        let marker = (expectedHeading as NSString).range(of: "### ")
        let layoutManager = noteEditor.layoutManager!
        _ = layoutManager.numberOfGlyphs
        let markerGlyph = layoutManager.glyphIndexForCharacter(at: marker.location)
        precondition(layoutManager.propertyForGlyph(at: markerGlyph).contains(.null))
        noteEditor.setSelectedRange(NSRange(location: marker.location + 1, length: 0))
        noteEditor.updateMarkerVisibility(editing: true)
        _ = layoutManager.numberOfGlyphs
        precondition(!layoutManager.propertyForGlyph(at: markerGlyph).contains(.null))
        noteEditor.setSelectedRange(NSRange(location: noteEditor.string.utf16.count, length: 0))
        noteEditor.updateMarkerVisibility(editing: true)
        typingUndo.undo()
        precondition(noteEditor.string.utf8.elementsEqual(beforeTyping.utf8))
        typingUndo.redo()
        precondition(noteEditor.string.utf8.elementsEqual(expectedHeading.utf8))
        let codeExample = "````md\n```\n### literal\n````\n## Heading"
        noteEditor.string = codeExample
        noteEditor.updateMarkdownPresentation()
        let literal = (codeExample as NSString).range(of: "### literal")
        let literalFont = noteEditor.textStorage!.attribute(.font, at: literal.location, effectiveRange: nil) as! NSFont
        precondition(literalFont.pointSize == 14)
        precondition(noteEditor.string.utf8.elementsEqual(codeExample.utf8))
        let inlineSource = "👋 **Bold _cafe\u{301}_ text** and *italic*\n# ***Both***\n`*literal*` and \\*escaped*"
        noteEditor.string = inlineSource
        noteEditor.setSelectedRange(NSRange(location: inlineSource.utf16.count, length: 0))
        noteEditor.updateMarkdownPresentation()
        let inline = inlineSource as NSString
        for (text, expected) in [("Bold", NSFontTraitMask.boldFontMask),
                                 ("italic", .italicFontMask),
                                 ("cafe\u{301}", [.boldFontMask, .italicFontMask]),
                                 ("Both", [.boldFontMask, .italicFontMask]),
                                 ("literal", []), ("escaped", [])] {
            let range = inline.range(of: text)
            let font = noteEditor.textStorage!.attribute(.font, at: range.location, effectiveRange: nil) as! NSFont
            let traits = NSFontManager.shared.traits(of: font)
            precondition(traits.intersection([.boldFontMask, .italicFontMask]) == expected, text)
        }
        _ = layoutManager.numberOfGlyphs
        for (text, hidden) in [("**Bold", true), ("_cafe\u{301}", true), ("***Both", true), ("*literal", false)] {
            let range = inline.range(of: text)
            precondition(range.location != NSNotFound, text)
            let glyph = layoutManager.glyphIndexForCharacter(at: range.location)
            precondition(layoutManager.propertyForGlyph(at: glyph).contains(.null) == hidden, text)
        }
        precondition(noteEditor.string.utf8.elementsEqual(inlineSource.utf8))
        let richSource = "🌊 ~~**Strike** text~~ and ``code ` tick`` and \\~literal\\~"
        noteEditor.string = richSource
        noteEditor.setSelectedRange(NSRange(location: richSource.utf16.count, length: 0))
        noteEditor.updateMarkdownPresentation()
        let rich = richSource as NSString
        let strike = rich.range(of: "Strike").location
        let code = rich.range(of: "code ` tick").location
        precondition(noteEditor.textStorage!.attribute(.strikethroughStyle, at: strike, effectiveRange: nil) as? Int == NSUnderlineStyle.single.rawValue)
        precondition(noteEditor.textStorage!.attribute(.backgroundColor, at: code, effectiveRange: nil) != nil)
        _ = layoutManager.numberOfGlyphs
        for token in ["~~**", "text~~", "``code", "`` and"] {
            let range = rich.range(of: token)
            precondition(range.location != NSNotFound, token)
            let tail = token == "text~~" ? 4 : 0
            let glyph = layoutManager.glyphIndexForCharacter(at: range.location + tail)
            precondition(layoutManager.propertyForGlyph(at: glyph).contains(.null), token)
        }
        precondition(noteEditor.string.utf8.elementsEqual(richSource.utf8))
        let highlightSource = "a==👋 **bold**==z and == spaced ==\n`==code==` and \\==escaped==\n===triple=== and ==unclosed\n==imported=={#fixture}"
        noteEditor.string = highlightSource
        noteEditor.setSelectedRange(NSRange(location: highlightSource.utf16.count, length: 0))
        noteEditor.updateMarkdownPresentation()
        let highlight = highlightSource as NSString
        _ = layoutManager.numberOfGlyphs
        for (token, offset, hidden) in [("==👋", 0, true), ("**bold", 0, true), ("==z", 0, true),
                                         ("== spaced", 0, true), (" ==\n", 1, true), ("==code", 0, false),
                                         ("==escaped", 0, false), ("===triple", 0, false), ("===triple", 1, true),
                                         ("triple===", 8, false), ("==unclosed", 0, false), ("==imported", 0, false)] {
            let range = highlight.range(of: token)
            precondition(range.location != NSNotFound, token)
            let glyph = layoutManager.glyphIndexForCharacter(at: range.location + offset)
            precondition(layoutManager.propertyForGlyph(at: glyph).contains(.null) == hidden, token)
        }
        let delimiter = highlight.range(of: "==👋").location
        noteEditor.setSelectedRange(NSRange(location: delimiter + 1, length: 0))
        noteEditor.updateMarkerVisibility(editing: true)
        _ = layoutManager.numberOfGlyphs
        precondition(!layoutManager.propertyForGlyph(at: layoutManager.glyphIndexForCharacter(at: delimiter)).contains(.null))
        precondition(noteEditor.string.utf8.elementsEqual(highlightSource.utf8))
        noteEditor.string = "Café"
        noteEditor.setSelectedRange(NSRange(location: 0, length: 4))
        noteEditor.updateMarkdownPresentation()
        noteEditor.toggleEmphasis(delimiter: "**")
        precondition(noteEditor.string == "**Café**" && noteEditor.selectedRange() == NSRange(location: 2, length: 4))
        noteEditor.toggleEmphasis(delimiter: "**")
        precondition(noteEditor.string == "Café" && noteEditor.selectedRange() == NSRange(location: 0, length: 4))
        noteEditor.setSelectedRange(NSRange(location: 4, length: 0))
        noteEditor.toggleEmphasis(delimiter: "*")
        noteEditor.insertText("More", replacementRange: noteEditor.selectedRange())
        noteEditor.toggleEmphasis(delimiter: "*")
        noteEditor.insertText(" plain", replacementRange: noteEditor.selectedRange())
        precondition(noteEditor.string == "Café*More* plain")
        noteEditor.string = "One\n## Café 🌊"
        let styledLine = (noteEditor.string as NSString).range(of: "Café 🌊")
        noteEditor.setSelectedRange(styledLine)
        noteEditor.replaceBlockPrefix(with: "1. ")
        precondition(noteEditor.string == "One\n1. Café 🌊" && noteEditor.selectedRange() == styledLine)
        noteEditor.replaceBlockPrefix(with: "")
        precondition(noteEditor.string == "One\nCafé 🌊")
        noteEditor.wrapSelection(with: "`")
        precondition(noteEditor.string == "One\n`Café 🌊`" && noteEditor.selectedRange().length == styledLine.length)
        noteEditor.wrapSelection(with: "`")
        precondition(noteEditor.string == "One\nCafé 🌊")
        noteEditor.undoManager?.removeAllActions()
        noteEditor.string = "Café 🌊\nAfter image"
        var pasted: Data?
        noteEditor.imagePaste = { pasted = $0 }
        let selectionRange = NSRange(location: "Café 🌊".utf16.count, length: 0)
        precondition(noteEditor.insertImage(from: board, selection: selectionRange))
        precondition(InlineNoteImage.hasMarker(noteEditor.string) && pasted != nil)
        let beforeSecondPaste = noteEditor.string
        precondition(noteEditor.insertImage(from: board, selection: selectionRange))
        precondition(noteEditor.string == beforeSecondPaste)
        let undo = noteEditor.undoManager!
        let firstImage = pasted
        undo.undo()
        precondition(!InlineNoteImage.hasMarker(noteEditor.string) && pasted == nil)
        undo.redo()
        precondition(noteEditor.string == beforeSecondPaste && pasted == firstImage)
        board.clearContents()
        board.setString("text only", forType: .string)
        precondition(!noteEditor.insertImage(from: board, selection: selectionRange))

        let staged = FileManager.default.temporaryDirectory.appendingPathComponent("note-fixture-\(UUID().uuidString).png")
        try pasted!.write(to: staged)
        defer { try? FileManager.default.removeItem(at: staged) }

        let passage = "👩🏽‍💻 café e\u{301}"
        let quoteOnly = ReaderAnnotation(key: "imported", kind: "highlight", text: "", page: nil,
                                         start: nil, length: nil, quote: passage).anchor!
        precondition(quoteOnly.resolved(in: "Before \(passage)") == NSRange(location: 7, length: passage.utf16.count))
        precondition(quoteOnly.resolved(in: "\(passage) and \(passage)") == nil)
        let contextual = ReaderAnchor(page: nil, range: nil, quote: passage, prefix: "Choose ", suffix: " here")
        let repeated = "Skip \(passage). Choose \(passage) here."
        precondition(contextual.resolved(in: repeated) == (repeated as NSString).range(of: passage, options: .backwards))
        precondition(contextual.resolved(in: repeated + repeated) == nil)
        let original = "# Synthetic note\n\n\(InlineNoteImage.Width.medium.marker)\n\nBefore **\(passage)** and [a link](https://example.invalid)."
        let edited = "Inserted paragraph 🧪\n\n" + original
        try await model.persistDraft(["title": "Text highlight fixture", "kind": "note", "body": original,
                                      InlineNoteImage.kind: staged.path], id: nil)
        let data = try await VaultRPC.call("list", [:], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        precondition(captures.count == 1)
        let capture = captures[0]
        let managed = InlineNoteImage.path(in: capture)!
        let stored = InlineNoteImage.managedData(managed, vault: vault)!
        precondition(stored == pasted && InlineNoteImage.managedData(staged, vault: vault) == nil)
        let link = managed.deletingLastPathComponent().appendingPathComponent("fixture-link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: staged)
        defer { try? FileManager.default.removeItem(at: link) }
        precondition(InlineNoteImage.managedData(link, vault: vault) == nil)
        let raster = InlineNoteImage.raster(stored)!
        let full = ReaderNoteSurface.render(InlineNoteImage.Width.full.marker, image: raster, availableWidth: 300)
        let small = ReaderNoteSurface.render(InlineNoteImage.Width.small.marker, image: raster, availableWidth: 300)
        let absent = ReaderNoteSurface.render(InlineNoteImage.Width.full.marker)
        precondition(full.string == "\u{FFFC}" && small.string == full.string && absent.string == full.string)
        let attachment = full.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        let smallAttachment = small.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
        precondition(attachment?.attachmentCell?.cellSize().width == 300)
        precondition((smallAttachment?.attachmentCell?.cellSize().width ?? 300) < 110)
        let unsafe = ReaderNoteSurface.render("![remote](https://example.invalid/image.png)", image: raster)
        precondition(!unsafe.string.contains("\u{FFFC}"))

        let window = NSPanel(contentRect: NSRect(x: -3000, y: -3000, width: 720, height: 520),
            styleMask: [.titled, .nonactivatingPanel], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.contentView = nil; window.close() }

        func mount(_ item: Capture) async throws -> (NSHostingView<some View>, NSTextView) {
            let host = NSHostingView(rootView: CaptureReader(item: item, recordsOpen: false).environmentObject(model))
            window.contentView = host
            for _ in 0..<200 {
                host.layoutSubtreeIfNeeded()
                if let text = noteView(in: host), !text.string.isEmpty { return (host, text) }
                try await Task.sleep(for: .milliseconds(20))
            }
            throw LibraryFailure("Saved note surface did not mount")
        }

        let (_, view) = try await mount(capture)
        let rendered = view.string as NSString
        let inlineIndex = rendered.range(of: "\u{FFFC}").location
        precondition(inlineIndex != NSNotFound && view.textStorage?.attribute(.attachment, at: inlineIndex, effectiveRange: nil) is NSTextAttachment)
        let selection = rendered.range(of: passage, options: .literal)
        precondition(selection.location != NSNotFound && rendered.substring(with: selection) == passage)
        precondition(!view.string.contains("**") && !view.string.contains("example.invalid"))
        view.setSelectedRange(selection)
        let event = NSEvent.mouseEvent(with: .rightMouseDown, location: .zero, modifierFlags: [],
            timestamp: 0, windowNumber: window.windowNumber, context: nil,
            eventNumber: 0, clickCount: 1, pressure: 1)!

        // Dispatch the selection menu's production AppKit action without opening the menu.
        var dispatched = false
        for _ in 0..<200 {
            let menu = view.delegate?.textView?(view, menu: NSMenu(), for: event, at: selection.location)
            if let item = menu?.item(withTitle: "Highlight"), let action = item.action {
                dispatched = NSApp.sendAction(action, to: item.target, from: item)
                break
            }
            try await Task.sleep(for: .milliseconds(20))
        }
        precondition(dispatched)
        for _ in 0..<200 {
            if view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: selection.location,
                                                      effectiveRange: nil) != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        assertPainted(view, range: selection)

        let anchors = try await annotations(id: capture.id, vault: vault)
        precondition(anchors.count == 1)
        let anchor = anchors[0]
        precondition(anchor.kind == "highlight" && anchor.page == nil && anchor.start == selection.location
            && anchor.length == selection.length && anchor.quote == passage)
        precondition(ReaderAnchor(page: nil, range: NSRange(location: selection.location + 1, length: 1),
                                  source: view.string) == nil)

        window.contentView = nil
        try await model.persistDraft(["body": edited], id: capture.id)
        let reopenedData = try await VaultRPC.call("read", ["id": capture.id], vault: vault)
        let reopened = try JSONDecoder().decode(Capture.self, from: reopenedData)
        precondition(reopened.id == capture.id && reopened.body == edited)
        let (_, updatedView) = try await mount(reopened)
        let relocated = (updatedView.string as NSString).range(of: passage, options: .literal)
        precondition(relocated.location > selection.location && anchor.anchor?.resolved(in: updatedView.string) == relocated)
        precondition(anchor.anchor?.resolved(in: "x \(passage) and \(passage)") == nil)
        precondition(anchor.anchor?.resolved(in: "Removed completely") == nil)
        for _ in 0..<200 {
            if updatedView.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: relocated.location,
                                                             effectiveRange: nil) != nil { break }
            try await Task.sleep(for: .milliseconds(20))
        }
        assertPainted(updatedView, range: relocated)
        let after = try await annotations(id: capture.id, vault: vault)
        precondition(after == anchors)
        try await checkImportedHighlight(vault: vault, mount: mount)
        precondition(!window.isVisible && !window.isKeyWindow)
        print("Native menu highlight persisted rendered UTF-16 range \(selection), repainted at \(relocated) after editing and reopening.")
    }

    @MainActor private static func checkImportedHighlight<Host: NSView>(
        vault: URL, mount: (Capture) async throws -> (Host, NSTextView)
    ) async throws {
        let source = vault.deletingLastPathComponent().appendingPathComponent("reference-note", isDirectory: true)
        let shared = source.appendingPathComponent("System/shared", isDirectory: true)
        let id = "cap_NoteHighlight"
        let folder = source.appendingPathComponent("Library/2026/12/\(id)", isDirectory: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let key = "12345678-0123-4567-89AB-ABCDEF123456"
        let quote = "café é and 🐈"
        let body = "First \(quote). Second ==\(quote)=={#\(key)} here."
        let bodyBytes = Data(body.utf8)
        try bodyBytes.write(to: folder.appendingPathComponent("note.md"))
        let checksum = SHA256.hash(data: bodyBytes).map { String(format: "%02x", $0) }.joined()
        let time = "2026-12-03T20:50:37.585Z"
        let manifest: [String: Any] = ["schemaVersion": 1, "vaultId": "vault_AnchorFixture",
                                     "app": ["minimumSupportedVersion": "2.0.0"]]
        let record: [String: Any] = [
            "schemaVersion": 1, "id": id, "type": "note", "title": "Imported highlight", "createdAt": time,
            "organization": [:], "state": [:], "content": ["notePath": "note.md"],
            "files": [["id": "file_note", "kind": "note", "path": "note.md",
                       "sizeBytes": bodyBytes.count, "checksum": "sha256:\(checksum)"]],
            "comments": [["id": key, "text": "", "quote": quote, "createdAt": time,
                          "textPrefix": "Stale prefix ", "textSuffix": " stale suffix"]]
        ]
        try JSONSerialization.data(withJSONObject: manifest).write(to: shared.appendingPathComponent("vault.json"))
        try JSONSerialization.data(withJSONObject: record).write(to: folder.appendingPathComponent("capture.json"))
        let response = try await VaultRPC.call("archive_import", ["path": source.path], vault: vault)
        let imported = try JSONSerialization.jsonObject(with: response) as? [String: Any]
        precondition(imported?["imported"] as? Int == 1, String(decoding: response, as: UTF8.self))
        let data = try await VaultRPC.call("read", ["id": id], vault: vault)
        let capture = try JSONDecoder().decode(Capture.self, from: data)
        precondition(capture.body == body)
        let (host, view) = try await mount(capture)
        let visible = "First \(quote). Second \(quote) here."
        let first = (visible as NSString).range(of: quote)
        let second = (visible as NSString).range(of: quote, options: .backwards)
        for _ in 0..<100 {
            if view.string == visible, view.layoutManager?.temporaryAttribute(
                .backgroundColor, atCharacterIndex: second.location, effectiveRange: nil
            ) != nil { break }
            host.layoutSubtreeIfNeeded()
            try await Task.sleep(for: .milliseconds(20))
        }
        precondition(view.string == visible)
        precondition(view.layoutManager?.temporaryAttribute(
            .backgroundColor, atCharacterIndex: first.location, effectiveRange: nil
        ) == nil)
        assertPainted(view, range: second)
    }

    private static func annotations(id: String, vault: URL) async throws -> [ReaderAnnotation] {
        let data = try await VaultRPC.call("annotations", ["id": id], vault: vault)
        return try JSONDecoder().decode([ReaderAnnotation].self, from: data)
    }

    @MainActor private static func noteView(in view: NSView) -> NSTextView? {
        if let text = view as? NSTextView, text.accessibilityLabel() == "Saved note" { return text }
        return view.subviews.lazy.compactMap { noteView(in: $0) }.first
    }

    @MainActor private static func assertPainted(_ view: NSTextView, range: NSRange) {
        var effective = NSRange()
        let color = view.layoutManager?.temporaryAttribute(.backgroundColor, atCharacterIndex: range.location,
                                                            effectiveRange: &effective) as? NSColor
        precondition(color != nil && effective == range)
    }
}
