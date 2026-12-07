import SwiftUI

struct LibraryCommandBar: View {
    let scopeTitle: String
    let run: (LibraryCommand) -> Void
    let cancel: () -> Void
    @FocusState private var queryFocused: Bool
    @State private var query = ""
    @State private var highlighted = 0

    var body: some View {
        let entries = LibraryCommand.matches(query)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("Search or run a command", text: $query)
                    .textFieldStyle(.plain)
                    .focused($queryFocused)
                    .onSubmit {
                        if entries.indices.contains(highlighted) { run(entries[highlighted].action) }
                    }
                    .onKeyPress(.upArrow) { move(-1, count: entries.count) }
                    .onKeyPress(.downArrow) { move(1, count: entries.count) }
                    .onChange(of: query) { _, _ in highlighted = 0 }
            }
            .padding(14)
            Divider()
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                            Button { run(entry.action) } label: {
                                Label(entry.title, systemImage: entry.icon)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        index == highlighted ? Color.accentColor.opacity(0.16) : .clear,
                                        in: RoundedRectangle(cornerRadius: 6)
                                    )
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(index == highlighted ? .isSelected : [])
                            .accessibilityLabel(entry.title)
                            .id(entry.id)
                        }
                    }
                    .padding(8)
                }
                .frame(height: min(420, CGFloat(entries.count) * 32 + 16))
                .onChange(of: highlighted) { _, index in
                    if entries.indices.contains(index) { scroll.scrollTo(entries[index].id) }
                }
            }
            Divider()
            Text("Search in \(scopeTitle)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
        }
        .frame(width: 460)
        .onAppear { queryFocused = true }
        .onExitCommand(perform: cancel)
    }

    private func move(_ step: Int, count: Int) -> KeyPress.Result {
        guard let index = LibraryCommand.move(from: highlighted, by: step, count: count) else { return .ignored }
        highlighted = index
        return .handled
    }
}
