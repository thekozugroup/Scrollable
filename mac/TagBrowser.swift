import SwiftUI

struct TagBrowser: View {
    static let width: CGFloat = 280
    let tags: [String]
    let activeTags: [String]
    let toggle: (String) -> Void
    let clear: () -> Void
    var close: (() -> Void)? = nil
    var create: ((String) -> Void)? = nil
    var dividerColor: Color = Color.primary.opacity(0.05)
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var highlightedTag: String?

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var matches: [String] {
        searchText.isEmpty ? tags : tags.filter { $0.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        let results = matches
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search tags…", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search tags")
                    .focused($searchFocused)
                    .onSubmit {
                        if let tag = highlightedTag.flatMap({ results.contains($0) ? $0 : nil }) ?? results.first {
                            toggle(tag)
                        } else if !searchText.isEmpty {
                            create?(searchText)
                        }
                    }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.downArrow) { move(1) }
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            if !activeTags.isEmpty {
                Button("Clear Tag Filter", systemImage: "xmark.circle", action: clear)
                    .buttonStyle(.borderless)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 5)
            }
            Rectangle()
                .fill(dividerColor)
                .frame(height: 0.5)
                .accessibilityHidden(true)
            if results.isEmpty, !searchText.isEmpty, let create {
                Button("Create tag “\(searchText)”", systemImage: "plus") { create(searchText) }
                    .buttonStyle(.bordered)
                    .lineLimit(1)
                    .padding(16)
                    .frame(maxWidth: .infinity, minHeight: 106, alignment: .topLeading)
            } else if results.isEmpty {
                Text(query.isEmpty ? "No tags" : "No matching tags")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
            } else {
                ScrollViewReader { scroll in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(results, id: \.self) { tag in
                                Button {
                                    toggle(tag)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "number")
                                            .font(.system(size: 16))
                                            .foregroundStyle(.secondary)
                                            .accessibilityHidden(true)
                                        Text(tag).lineLimit(1)
                                        Spacer(minLength: 0)
                                        if activeTags.contains(tag) { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                                    }
                                    .font(.system(size: 13))
                                    .padding(.horizontal, 9)
                                    .frame(height: 28)
                                    .background(
                                        activeTags.contains(tag) ? Color.accentColor.opacity(0.18)
                                            : (colorScheme == .light ? Color.primary.opacity(0.07) : Color(white: 65.0 / 255)),
                                        in: RoundedRectangle(cornerRadius: 6)
                                    )
                                    .overlay {
                                        if highlightedTag == tag {
                                            RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1.5)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(activeTags.contains(tag) ? .isSelected : [])
                                .id(tag)
                            }
                        }
                    }
                    .contentMargins(.horizontal, 16)
                    .contentMargins(.vertical, 6)
                    .frame(height: CGFloat(min(results.count, 4)) * 30 + 10)
                    .onChange(of: highlightedTag, initial: true) { _, tag in
                        if let tag { scroll.scrollTo(tag) }
                    }
                }
            }
        }
        .frame(width: Self.width)
        .onAppear {
            highlightedTag = activeTags.first
        }
        .task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            searchFocused = true
        }
        .onChange(of: query) { _, _ in highlightedTag = nil }
        .onExitCommand {
            if let close { close() } else { dismiss() }
        }
    }

    private func move(_ offset: Int) -> KeyPress.Result {
        let tags = matches
        guard !tags.isEmpty else { return .ignored }
        let current = highlightedTag.flatMap { tags.firstIndex(of: $0) } ?? (offset > 0 ? -1 : tags.count)
        highlightedTag = tags[min(tags.count - 1, max(0, current + offset))]
        return .handled
    }
}

struct TagChipLayout: Layout {
    var spacing: CGFloat = 6
    var rowSpacing: CGFloat = 8
    var chipHeight: CGFloat = 28

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 248
        return CGSize(width: width, height: frames(width: width, subviews: subviews).last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        return subviews.map { subview in
            let size = subview.sizeThatFits(.unspecified)
            let chipWidth = min(width, size.width)
            if x > 0 && x + chipWidth > width {
                x = 0
                y += chipHeight + rowSpacing
            }
            let frame = CGRect(x: x, y: y, width: chipWidth, height: chipHeight)
            x += chipWidth + spacing
            return frame
        }
    }
}
