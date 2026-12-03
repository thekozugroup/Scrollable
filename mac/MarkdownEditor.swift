import AppKit
import SwiftUI

struct MarkdownEditor: View {
    @Binding var text: String
    @State private var editor: NSTextView?
    @State private var preview = false

    private let formats = [
        ("Heading", "textformat.size", "## ", ""), ("Bold", "bold", "**", "**"),
        ("Italic", "italic", "_", "_"), ("Bulleted List", "list.bullet", "- ", ""),
        ("Quote", "text.quote", "> ", ""), ("Code Block", "chevron.left.forwardslash.chevron.right", "```\n", "\n```")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                ForEach(formats, id: \.0) { item in
                    Button {
                        guard let editor else { return }
                        let range = editor.selectedRange()
                        let source = editor.string as NSString
                        guard NSMaxRange(range) <= source.length else { return }
                        let selection = source.substring(with: range)
                        let replacement = item.2 + selection + item.3
                        if editor.shouldChangeText(in: range, replacementString: replacement) {
                            editor.textStorage?.replaceCharacters(in: range, with: replacement)
                            editor.didChangeText()
                            editor.setSelectedRange(NSRange(location: range.location + item.2.utf16.count, length: range.length))
                            editor.window?.makeFirstResponder(editor)
                        }
                    } label: {
                        Image(systemName: item.1).frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain).help(item.0).accessibilityLabel(item.0)
                    .disabled(preview)
                }
                Spacer()
                Toggle(isOn: $preview) { Label("Preview", systemImage: "eye").labelStyle(.iconOnly) }
                    .toggleStyle(.button).help("Preview Markdown")
            }
            .padding(6)
            Divider()
            if preview {
                ScrollView {
                    CaptureMarkdownView(text: text).frame(maxWidth: .infinity, alignment: .leading).padding()
                }
            } else {
                MarkdownField(text: $text, editor: $editor)
            }
        }
        .frame(minHeight: 175)
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.quaternary))
    }
}

private struct MarkdownField: NSViewRepresentable {
    @Binding var text: String
    @Binding var editor: NSTextView?

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MarkdownField
        init(_ parent: MarkdownField) { self.parent = parent }
        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView else { return }
            parent.text = view.string
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollablePlainDocumentContentTextView()
        guard let view = scroll.documentView as? NSTextView else { return scroll }
        view.isRichText = false
        view.font = .systemFont(ofSize: 14)
        view.textContainerInset = NSSize(width: 9, height: 9)
        view.isAutomaticQuoteSubstitutionEnabled = false
        view.isAutomaticDashSubstitutionEnabled = false
        view.allowsUndo = true
        view.setAccessibilityLabel("Body")
        view.string = text
        view.delegate = context.coordinator
        DispatchQueue.main.async { editor = view }
        return scroll
    }
    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.parent = self
        if let view = scroll.documentView as? NSTextView, view.string != text { view.string = text }
    }
}
