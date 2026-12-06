import SwiftUI

struct CaptureMembershipSection: View {
    enum Kind {
        case space, tag

        var title: String { self == .space ? "Space" : "Tags" }
        var action: String { self == .space ? "Add to Space" : "Add Tags" }
        var plural: String { self == .space ? "spaces" : "tags" }
        var singular: String { self == .space ? "space" : "tag" }
        var icon: String { self == .space ? "folder.fill" : "number" }
    }

    struct Entry: Identifiable {
        let id: String
        let label: String
        var searchLabel: String? = nil
        let icon: String
    }

    let kind: Kind
    let entries: [Entry]
    let selected: [Entry]
    let readOnly: Bool
    let open: (String) -> Void
    let change: (String, Bool) async -> Bool

    @State private var showing = false
    @State private var query = ""
    @State private var recent: [String] = []
    @State private var highlighted: String?
    @State private var saving = false
    @FocusState private var searchFocused: Bool

    private var search: String {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return kind == .tag && text.hasPrefix("#") ? String(text.dropFirst()) : text
    }

    private var selectedIDs: Set<String> { Set(selected.map(\.id)) }
    private var recentIDs: [String] { recent.isEmpty ? selected.map(\.id) : recent }

    private var matches: [Entry] {
        let recent = recentIDs
        let byID = Dictionary(entries.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ordered = recent.compactMap { byID[$0] } + entries.filter { !recent.contains($0.id) }
        return search.isEmpty ? ordered : ordered.filter { ($0.searchLabel ?? $0.label).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(kind.title).font(.caption.weight(.medium)).textCase(.uppercase)
                    .foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                Spacer()
                if !readOnly {
                    Button(kind.action, systemImage: "plus") {
                        query = ""
                        highlighted = nil
                        recent = selected.map(\.id)
                        showing.toggle()
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                }
            }
            .frame(minHeight: 24)
            Divider().opacity(0.55)
            if !selected.isEmpty {
                TagChipLayout(spacing: 5, rowSpacing: 5, chipHeight: 24) {
                    ForEach(selected) { entry in attached(entry) }
                }
            }
        }
        .popover(isPresented: $showing,
                 attachmentAnchor: .point(UnitPoint(x: 0.38, y: kind == .space ? 1 : 0.38)),
                 arrowEdge: kind == .space ? .bottom : .top) { picker }
    }

    private func attached(_ entry: Entry) -> some View {
        HStack(spacing: 6) {
            Button { open(entry.id) } label: {
                HStack(spacing: 5) {
                    if kind == .space {
                        Image(systemName: entry.icon).foregroundStyle(.secondary).accessibilityHidden(true)
                    }
                    Text(kind == .tag ? "#\(entry.label)" : entry.label).lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            if !readOnly {
                Button("Remove \(kind.singular) \(entry.label)", systemImage: "xmark") { revise(entry.id, add: false) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .disabled(saving)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private var picker: some View {
        let matches = matches
        let recent = recentIDs
        let recentMatches = matches.filter { recent.contains($0.id) }
        let others = matches.filter { !recent.contains($0.id) }
        let creation = !search.isEmpty && !matches.contains { $0.label.caseInsensitiveCompare(search) == .orderedSame }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Search \(kind.plural)…", text: $query)
                    .textFieldStyle(.plain)
                    .accessibilityLabel("Search \(kind.plural)")
                    .focused($searchFocused)
                    .onSubmit {
                        if let entry = matches.first(where: { $0.id == highlighted }) ?? matches.first {
                            revise(entry.id, add: !selectedIDs.contains(entry.id))
                        } else if creation { revise(search, add: true) }
                    }
                    .onKeyPress(.upArrow) { move(-1, in: matches) }
                    .onKeyPress(.downArrow) { move(1, in: matches) }
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            Divider().opacity(0.5)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if search.isEmpty, !recentMatches.isEmpty { group("Recently used", entries: recentMatches) }
                        if search.isEmpty {
                            if !others.isEmpty { group("All \(kind.plural)", entries: others) }
                        } else if !matches.isEmpty { group(nil, entries: matches) }
                        if creation {
                            Button("Create \(kind.singular) “\(search)”", systemImage: "plus") { revise(search, add: true) }
                                .buttonStyle(.plain)
                                .lineLimit(1)
                                .disabled(saving)
                        } else if matches.isEmpty {
                            Text("No \(kind.plural)").foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: 254)
                .fixedSize(horizontal: false, vertical: true)
                .onChange(of: highlighted) { _, id in if let id { scroll.scrollTo(id) } }
            }
        }
        .frame(width: TagBrowser.width)
        .font(.system(size: 13))
        .background(Color(nsColor: .controlBackgroundColor))
        .task {
            await Task.yield()
            if !Task.isCancelled { searchFocused = true }
        }
        .onChange(of: query) { highlighted = nil }
        .onExitCommand { showing = false }
    }

    private func group(_ title: String?, entries: [Entry]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
            TagChipLayout {
                ForEach(entries) { entry in
                    let active = selectedIDs.contains(entry.id)
                    Button { revise(entry.id, add: !active) } label: {
                        Label(entry.searchLabel ?? entry.label, systemImage: entry.icon)
                            .lineLimit(1)
                            .padding(.horizontal, 9)
                            .frame(height: 28)
                            .foregroundStyle(active ? Color.white : Color.primary)
                            .background(active ? Color.accentColor : Color.primary.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                if highlighted == entry.id {
                                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1.5)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .disabled(saving)
                    .id(entry.id)
                }
            }
        }
    }

    private func move(_ offset: Int, in matches: [Entry]) -> KeyPress.Result {
        guard !matches.isEmpty else { return .ignored }
        let index = matches.firstIndex { $0.id == highlighted } ?? (offset > 0 ? -1 : matches.count)
        highlighted = matches[min(matches.count - 1, max(0, index + offset))].id
        return .handled
    }

    private func revise(_ id: String, add: Bool) {
        guard !saving, !readOnly else { return }
        saving = true
        Task {
            defer { saving = false }
            if await change(id, add), add, !recent.contains(id) { recent.insert(id, at: 0) }
        }
    }
}
