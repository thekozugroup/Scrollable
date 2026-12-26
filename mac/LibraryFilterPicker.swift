import SwiftUI

struct LibraryFilterPicker: View {
    static let width: CGFloat = 240

    struct Entry: Identifiable {
        let id: String
        let title: String
        let icon: String
        var tint: Color? = nil
        var count: Int? = nil
    }

    let entries: [Entry]
    var prompt = "Search…"
    var accessibilityTitle = "Search capture types"
    var emptyTitle = "No matches"
    var inLibraryWindow = false
    let selected: Set<String>
    let choose: (String) -> Void
    let dismiss: () -> Void
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var highlighted: String?

    private var matches: [Entry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? entries : entries.filter { $0.title.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        let matches = matches
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.system(size: 16))
                    .foregroundStyle(.secondary).accessibilityHidden(true)
                TextField(prompt, text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel(accessibilityTitle)
                    .focused($searchFocused)
                    .onSubmit {
                        if let choice = highlighted ?? matches.first?.id { choose(choice) }
                    }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.downArrow) { move(1) }
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            Divider()
            if matches.isEmpty {
                Text(query.isEmpty ? emptyTitle : "No matches")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 16)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(matches) { entry in
                                row(entry)
                            }
                        }
                        .padding(6)
                    }
                    .scrollIndicators(.hidden)
                    .frame(height: min(352, CGFloat(matches.count) * 32 + 12))
                    .onChange(of: highlighted, initial: true) { _, value in
                        if let value { scroll.scrollTo(value) }
                    }
                }
            }
        }
        .frame(width: Self.width)
        .font(.system(size: 13))
        .onAppear {
            highlighted = entries.first { selected.contains($0.id) }?.id ?? entries.first?.id
            if !inLibraryWindow { searchFocused = true }
        }
        .task {
            if inLibraryWindow {
                await Task.yield()
                if !Task.isCancelled { searchFocused = true }
            }
        }
        .onChange(of: query) { _, _ in highlighted = self.matches.first?.id }
        .onChange(of: entries.map(\.id)) { _, _ in
            if !matches.contains(where: { $0.id == highlighted }) { highlighted = matches.first?.id }
        }
        .onExitCommand(perform: dismiss)
    }

    private func row(_ entry: Entry) -> some View {
        Button { choose(entry.id) } label: {
            HStack(spacing: 10) {
                Image(systemName: entry.icon)
                    .font(.system(size: 15))
                    .frame(width: 17)
                    .foregroundStyle(entry.tint ?? .secondary)
                    .accessibilityHidden(true)
                Text(entry.title).lineLimit(1)
                Spacer(minLength: 0)
                if let count = entry.count { Text(count, format: .number).foregroundStyle(.secondary) }
                if selected.contains(entry.id) {
                    Image(systemName: "checkmark").accessibilityHidden(true)
                }
            }
            .foregroundStyle(highlighted == entry.id ? Color.primary : Color.secondary)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(highlighted == entry.id ? Color.primary.opacity(0.08) : .clear,
                        in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected.contains(entry.id) ? .isSelected : [])
        .id(entry.id)
    }

    private func move(_ step: Int) -> KeyPress.Result {
        let matches = matches
        guard !matches.isEmpty else { return .ignored }
        let current = matches.firstIndex { $0.id == highlighted } ?? (step > 0 ? -1 : matches.count)
        highlighted = matches[min(matches.count - 1, max(0, current + step))].id
        return .handled
    }
}

struct LibraryCaptureSources: View {
    let vault: URL
    let filters: [String: Any]
    var inLibraryWindow = false
    let choose: (String) -> Void
    let dismiss: () -> Void
    @State private var sources: [Source]?
    @State private var loadFailed = false

    private struct Source: Decodable {
        let host: String
        let count: Int
    }

    static func title(_ source: String) -> String { source == "youtube" ? "YouTube" : source }

    var body: some View {
        LibraryFilterPicker(entries: (sources ?? []).map {
            .init(id: $0.host, title: $0.host, icon: "globe", count: $0.count)
        }, prompt: "Search sources…", accessibilityTitle: "Search sources",
        emptyTitle: loadFailed ? "Could not load sources" : (sources == nil ? "Loading sources…" : "No sources"),
        inLibraryWindow: inLibraryWindow, selected: [], choose: choose, dismiss: dismiss)
        .task(id: vault) {
            do {
                let data = try await VaultRPC.call("library_sources", filters, vault: vault)
                try Task.checkCancellation()
                sources = try JSONDecoder().decode([Source].self, from: data)
            } catch {
                if !Task.isCancelled { loadFailed = true }
            }
        }
    }
}

enum LibraryCaptureTypes {
    static func entries(additional: [String]) -> [LibraryFilterPicker.Entry] {
        let standard = ["note", "quote", "color", "link", "product", "article", "pdf", "image", "video",
                        "audio", "voiceNote", "file", "social"]
        let extra = Set(["markdown", "code", "text"] + additional).subtracting(standard).sorted()
        return (standard + extra).map { LibraryFilterPicker.Entry(id: $0, title: title(for: $0), icon: icon(for: $0)) }
    }

    static func title(for kind: String) -> String {
        switch kind {
        case "pdf": "PDF"
        case "voiceNote": "Voice note"
        default: kind.capitalized
        }
    }

    static func icon(for kind: String) -> String {
        switch kind {
        case "note", "article", "markdown", "text": "doc.text"
        case "quote": "quote.opening"
        case "color": "drop.halffull"
        case "link", "url", "web": "link"
        case "product": "bag"
        case "pdf": "doc.richtext"
        case "image": "photo"
        case "video": "video"
        case "audio": "waveform"
        case "voiceNote", "voicenote": "waveform.circle"
        case "social": "bubble.left"
        case "code": "chevron.left.forwardslash.chevron.right"
        default: "doc"
        }
    }

}
