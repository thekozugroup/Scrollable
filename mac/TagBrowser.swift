import SwiftUI

struct TagBrowser: View {
    let tags: [String]
    let activeTags: [String]
    let toggle: (String) -> Void
    let clear: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var highlightedTag: String?

    private var matches: [String] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? tags : tags.filter { $0.localizedCaseInsensitiveContains(text) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search tags…", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onSubmit {
                        let results = matches
                        if let tag = highlightedTag.flatMap({ results.contains($0) ? $0 : nil }) ?? results.first {
                            toggle(tag)
                        }
                    }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.downArrow) { move(1) }
            }
            .padding(6)
            if !activeTags.isEmpty {
                Button("Clear Tag Filter", systemImage: "xmark.circle", action: clear)
                    .buttonStyle(.borderless)
            }
            Divider()
            if matches.isEmpty {
                Text(query.isEmpty ? "No tags" : "No matching tags")
                    .foregroundStyle(.secondary)
                    .padding(6)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(matches, id: \.self) { tag in
                                Button {
                                    toggle(tag)
                                } label: {
                                    HStack {
                                        Label(tag, systemImage: "tag")
                                        Spacer()
                                        if activeTags.contains(tag) {
                                            Image(systemName: "checkmark").accessibilityHidden(true)
                                        }
                                    }
                                    .padding(6)
                                    .background(
                                        highlightedTag == tag ? Color.accentColor.opacity(0.16) : .clear,
                                        in: RoundedRectangle(cornerRadius: 5)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(activeTags.contains(tag) ? .isSelected : [])
                                .id(tag)
                            }
                        }
                    }
                    .frame(height: min(240, CGFloat(matches.count) * 30))
                    .onChange(of: highlightedTag, initial: true) { _, tag in
                        if let tag { scroll.scrollTo(tag) }
                    }
                }
            }
        }
        .padding(10)
        .frame(width: 240)
        .onAppear {
            highlightedTag = activeTags.first
            searchFocused = true
        }
        .onChange(of: query) { _, _ in highlightedTag = nil }
        .onExitCommand { dismiss() }
    }

    private func move(_ offset: Int) -> KeyPress.Result {
        let tags = matches
        guard !tags.isEmpty else { return .ignored }
        let current = highlightedTag.flatMap { tags.firstIndex(of: $0) } ?? (offset > 0 ? -1 : tags.count)
        highlightedTag = tags[min(tags.count - 1, max(0, current + offset))]
        return .handled
    }
}
