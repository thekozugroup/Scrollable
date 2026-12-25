import AppKit
import SwiftUI

struct ChatMarkdown: View, Equatable {
    let text: String

    var body: some View {
        let blocks = ChatMarkdownBlock.parse(text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { index in
                let block = blocks[index]
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if let marker = block.marker {
                        Text(verbatim: marker)
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 12, alignment: .trailing)
                    }
                    content(block)
                }
                .padding(.leading, block.indent)
                .padding(.leading, block.quoted ? 10 : 0)
                .overlay(alignment: .leading) {
                    if block.quoted {
                        Capsule().fill(.secondary.opacity(0.4)).frame(width: 3)
                    }
                }
                .padding(.top, index == 0 ? 0 : block.spacingBefore(blocks[index - 1]))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lineLimit(nil)
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { url in
            ContentExtraction.isWebURL(url) ? .systemAction : .discarded
        })
    }

    @ViewBuilder
    private func content(_ block: ChatMarkdownBlock) -> some View {
        switch block.kind {
        case .header(let level):
            Text(block.text)
                .font(level == 1 ? .title3 : level == 2 ? .headline : .body)
                .fontWeight(.semibold)
                .accessibilityAddTraits(.isHeader)
                .fixedSize(horizontal: false, vertical: true)
        case .codeBlock(let language):
            let code = String(block.text.characters)
            ChatCodeBlock(language: language, code: code.hasSuffix("\n") ? String(code.dropLast()) : code)
        case .table(let columns):
            let sizing = ChatTableSizing(rows: block.rows, count: columns.count)
            ViewThatFits(in: .horizontal) {
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(block.rows.indices, id: \.self) { index in
                            let row = block.rows[index]
                            HStack(alignment: .top, spacing: 0) {
                                ForEach(columns.indices, id: \.self) { column in
                                    let alignment = columns[column].alignment
                                    Text(row.cells[column] ?? AttributedString(""))
                                        .fontWeight(row.isHeader ? .semibold : nil)
                                        .lineSpacing(2)
                                        .multilineTextAlignment(alignment == .right ? .trailing : alignment == .center ? .center : .leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .padding(.horizontal, 9)
                                        .containerRelativeFrame(.horizontal, alignment:
                                            alignment == .right ? .trailing : alignment == .center ? .center : .leading) { width, _ in
                                            sizing.width(column, available: width)
                                        }
                                }
                            }
                            .padding(.vertical, 7)
                            .background(.primary.opacity(row.isHeader ? 0.05 : 0))
                            .overlay(alignment: .top) {
                                if index > 0 { Divider() }
                            }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .frame(minWidth: sizing.minimum, idealWidth: sizing.minimum, maxWidth: .infinity)
                compactTable(block.rows, count: columns.count)
            }
            .font(.callout)
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(.quaternary))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        case .thematicBreak:
            Divider()
        default:
            Text(block.text)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func compactTable(_ rows: [ChatMarkdownBlock.Row], count: Int) -> some View {
        let header = rows.first(where: \.isHeader)
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(rows.indices, id: \.self) { index in
                let row = rows[index]
                if !row.isHeader || rows.count == 1 {
                    if index > (header == nil ? 0 : 1) { Divider() }
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<count, id: \.self) { column in
                            if let cell = row.cells[column] {
                                VStack(alignment: .leading, spacing: 2) {
                                    if !row.isHeader, let label = header?.cells[column] {
                                        Text(label).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Text(cell).fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(9)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Give every row the same column widths before measuring wrapped text.
struct ChatTableSizing {
    private let minimums: [CGFloat]
    private let shares: [CGFloat]
    let minimum: CGFloat

    init(rows: [ChatMarkdownBlock.Row], count: Int) {
        let lengths = (0..<count).map { column in
            CGFloat(rows.reduce(1) { max($0, $1.cells[column]?.characters.prefix(36).count ?? 0) })
        }
        let total = lengths.reduce(0, +)
        shares = lengths.map { $0 / total }
        minimums = lengths.map { min(116, max(64, 18 + 6 * $0)) }
        minimum = minimums.reduce(0, +)
    }

    func width(_ column: Int, available: CGFloat) -> CGFloat {
        minimums[column] + max(0, available - minimum) * shares[column]
    }
}

private struct ChatCodeBlock: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(verbatim: language ?? "Code").lineLimit(1)
                Spacer(minLength: 6)
                Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(code, forType: .string)
                }
                .buttonStyle(.borderless)
                .help("Copy code")
                .fixedSize()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Divider()
            ScrollView(.horizontal) {
                Text(verbatim: code)
                    .font(.system(.callout, design: .monospaced))
                    .fixedSize()
            }
        }
        .padding(9)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        .onChange(of: code) { copied = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

struct ChatMarkdownBlock {
    struct Row {
        let id: Int
        let isHeader: Bool
        var cells: [Int: AttributedString] = [:]
    }

    var kind: PresentationIntent.Kind
    var text: AttributedString
    var marker: String?
    var indent: CGFloat = 0
    var quoted = false
    var rows: [Row] = []

    func spacingBefore(_ previous: Self) -> CGFloat {
        if case .header = kind { return 12 }
        if marker != nil && previous.marker != nil { return 3 }
        return 8
    }

    static func parse(_ source: String) -> [Self] {
        guard !source.isEmpty else { return [] }
        guard var parsed = try? AttributedString(markdown: source), !parsed.characters.isEmpty else {
            return [Self(kind: .paragraph, text: AttributedString(source))]
        }
        // Keep image descriptions as text. Strip unsafe links before selection or sharing.
        parsed.imageURL = nil
        for (url, range) in parsed.runs[\.link] {
            if let url, !ContentExtraction.isWebURL(url) { parsed[range].link = nil }
        }

        var blocks: [Self] = []
        var seenItems: Set<Int> = []
        var tableID: Int?
        for (intent, range) in parsed.runs[\.presentationIntent] {
            let components = intent?.components ?? []
            var value = AttributedString(parsed[range])
            value.presentationIntent = nil
            var block = Self(kind: components.first?.kind ?? .paragraph, text: value)
            var ordered = false
            var depth = 0
            var row: PresentationIntent.IntentType?
            var column: Int?
            var table: PresentationIntent.IntentType?
            // Walk from the outer container to the leaf, using the nearest list's numbering.
            for component in components.reversed() {
                switch component.kind {
                case .blockQuote:
                    block.quoted = true
                case .orderedList, .unorderedList:
                    ordered = component.kind == .orderedList
                    depth += 1
                case .listItem(let ordinal):
                    block.marker = seenItems.insert(component.identity).inserted ? (ordered ? "\(ordinal)." : "•") : nil
                case .table:
                    table = component
                case .tableHeaderRow, .tableRow:
                    row = component
                case .tableCell(let index):
                    column = index
                default:
                    break
                }
            }
            let inset = block.marker == nil ? depth : depth - 1
            block.indent = CGFloat(min(max(inset, 0), 4)) * 18
            if let table, let row, let column {
                if tableID != table.identity {
                    tableID = table.identity
                    block.kind = table.kind
                    block.text = AttributedString("")
                    blocks.append(block)
                }
                let index = blocks.count - 1
                if blocks[index].rows.last?.id != row.identity {
                    blocks[index].rows.append(Row(id: row.identity, isHeader: row.kind == .tableHeaderRow))
                }
                let lastRow = blocks[index].rows.count - 1
                blocks[index].rows[lastRow].cells[column] = value
            } else {
                blocks.append(block)
            }
        }
        return blocks
    }
}
