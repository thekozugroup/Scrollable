import AppKit
import SwiftUI

@main
struct ChatMarkdownFixture {
    @MainActor static func main() {
        let blocks = ChatMarkdownBlock.parse("""
        ## Overview

        A **bold** word and `code`.

        1. First
           - Nested
        2. Second

        > Quoted
        """)
        precondition(blocks.count == 6)
        precondition(blocks[0].kind == .header(level: 2))
        precondition(blocks[1].text.runs.contains { $0.inlinePresentationIntent?.contains(.stronglyEmphasized) == true })
        precondition(blocks[1].text.runs.contains { $0.inlinePresentationIntent?.contains(.code) == true })
        precondition(blocks.compactMap(\.marker) == ["1.", "•", "2."])
        precondition(blocks[3].indent > blocks[2].indent)
        precondition(blocks[5].quoted)

        let partial = "```swift\n  print(\"**literal**\")"
        for reply in [partial, partial + "\n```"] {
            let code = ChatMarkdownBlock.parse(reply)
            precondition(code.count == 1 && code[0].kind == .codeBlock(languageHint: "swift"))
            let payload = String(code[0].text.characters)
            precondition(payload == "  print(\"**literal**\")" || payload == "  print(\"**literal**\")\n")
        }

        let links = ChatMarkdownBlock.parse("""
        [web](https://example.org) [http](http://example.org) [file](file:///tmp/private)
        [app](custom://example.org) [credentials](https://user@example.org) ![alt](https://example.org/image.png)
        """)
        let runs = links.flatMap { $0.text.runs }
        precondition(runs.allSatisfy { $0.imageURL == nil })
        precondition(runs.compactMap { $0.link?.scheme } == ["https", "http"])

        let table = ChatMarkdownBlock.parse("""
        | Name | Value |
        | --- | ---: |
        | A | **42** |
        """)
        precondition(table.count == 1 && table[0].rows.count == 2)
        precondition(table[0].rows[0].isHeader)
        let value = table[0].rows[1].cells[1]
        precondition(value.map { String($0.characters) } == "42")

        NSApplication.shared.setActivationPolicy(.prohibited)
        let description = "A dense composition with fine diagonal strokes, subtle gradients, a deep blue accent, and a compact legend."
        func height(_ detail: String, width: CGFloat) -> CGFloat {
            let source = """
            | Example | Observation |
            | --- | --- |
            | First | \(detail) |
            | Second | Quiet |
            """
            let host = NSHostingView(rootView: ChatMarkdown(text: source).frame(width: width))
            return host.fittingSize.height
        }
        let short = height("Quiet", width: 360)
        let wrapped = height(description, width: 360)
        precondition(wrapped > short + 15, "Wrapped cells must increase row height")
        precondition(height(description, width: 152) > wrapped, "Narrow tables must reflow")
    }
}
