import SwiftUI

struct CaptureAuthor: Decodable, Identifiable {
    let name: String
    let aliases: [String]
    var id: String { name }
}

private struct CaptureAuthorDetails: Decodable {
    let authors: [CaptureAuthor]
    let attribution: String?
}

/// Embed in the inspector and key the view by the selected vault and capture.
struct CaptureAuthorsView: View {
    let captureID: String
    let vault: URL
    var onChange: () -> Void = {}

    @State private var details: CaptureAuthorDetails?
    @State private var showingPicker = false
    @State private var query = ""
    @State private var matches: [CaptureAuthor] = []
    @State private var error: String?
    @State private var working = false

    private var name: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Authors").font(.caption.weight(.medium)).textCase(.uppercase)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Add", systemImage: "plus") { showingPicker.toggle() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Add author")
                    .disabled(working || details == nil)
                    .popover(isPresented: $showingPicker) { picker }
            }
            .frame(minHeight: 24)
            ForEach(details?.authors ?? []) { author in
                HStack {
                    Text(author.name)
                    Spacer()
                    Button("Remove \(author.name)", systemImage: "xmark") {
                        change("unlink_author", author.name)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(working)
                }
            }
            if let attribution = details?.attribution, !attribution.contains("://"),
               !(details?.authors ?? []).contains(where: {
                   ([$0.name] + $0.aliases).contains { $0.caseInsensitiveCompare(attribution) == .orderedSame }
               }) {
                Button("Make \(attribution) an author") { change("link_author", attribution) }
                    .disabled(working)
            }
            if let error {
                Text(error).font(.caption).foregroundStyle(.secondary)
                if details == nil {
                    Button("Retry") { Task { await load() } }
                }
            }
        }
        .task(id: "\(vault.path):\(captureID)") { await load() }
    }

    private var picker: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Find or create an author", text: $query)
                .onSubmit { if !name.isEmpty && !working { change("link_author", name) } }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(matches) { author in
                        Button(author.name) { change("link_author", author.name) }
                            .disabled(working)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 200)
            if !name.isEmpty && !matches.contains(where: { author in
                ([author.name] + author.aliases).contains { $0.caseInsensitiveCompare(name) == .orderedSame }
            }) {
                Button("Create author “\(name)”") { change("link_author", name) }
                    .disabled(working)
            }
            if let error { Text(error).font(.caption).foregroundStyle(.secondary) }
        }
        .padding()
        .frame(width: 290)
        .task(id: query) {
            do {
                let data = try await VaultRPC.call("authors", ["query": name], vault: vault)
                try Task.checkCancellation()
                matches = try JSONDecoder().decode([CaptureAuthor].self, from: data)
            } catch is CancellationError {
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    @MainActor private func load() async {
        details = nil
        error = nil
        do {
            let data = try await VaultRPC.call("capture_authors", ["id": captureID], vault: vault)
            try Task.checkCancellation()
            details = try JSONDecoder().decode(CaptureAuthorDetails.self, from: data)
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    @MainActor private func change(_ op: String, _ name: String) {
        working = true
        error = nil
        Task {
            defer { working = false }
            do {
                let data = try await VaultRPC.call(op, ["id": captureID, "name": name], vault: vault)
                details = try JSONDecoder().decode(CaptureAuthorDetails.self, from: data)
                showingPicker = false
                query = ""
                onChange()
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

struct AuthorFilterControl: View {
    @Binding var author: String?
    let vault: URL
    @State private var choosing = false

    var body: some View {
        LabeledContent("Author") {
            Button(author ?? "Any Author") { choosing = true }
                .popover(isPresented: $choosing) {
                    AuthorFilterPicker(vault: vault, selected: author) { author = $0 }
                }
        }
    }
}

struct AuthorFilterPicker: View {
    let vault: URL
    let selected: String?
    var close: (() -> Void)? = nil
    let choose: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var matches: [CaptureAuthor]?
    @State private var failure: String?
    @State private var highlighted: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if close == nil { Text("Author").font(.headline) }
            HStack(spacing: 10) {
                if close != nil { Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true) }
                TextField("Search authors…", text: $query)
                    .accessibilityLabel("Search authors")
                    .focused($searchFocused)
                    .onSubmit {
                        if let highlighted { apply(highlighted) }
                    }
                    .onKeyPress(.upArrow) { move(-1) }
                    .onKeyPress(.downArrow) { move(1) }
            }
            if close != nil { Divider() }
            if let failure {
                Text(failure).foregroundStyle(.secondary)
            } else if let matches {
                if matches.isEmpty {
                    Text(query.isEmpty ? "No authors" : "No matching authors").foregroundStyle(.secondary)
                } else {
                    ScrollViewReader { scroll in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(matches) { author in
                                    Button { apply(author.name) } label: {
                                        Text(author.name).lineLimit(1)
                                            .padding(.horizontal, 8)
                                            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                                            .background(highlighted == author.name ? Color.primary.opacity(0.08) : .clear,
                                                        in: Capsule())
                                            .contentShape(Capsule())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(author.name == selected ? .isSelected : [])
                                    .id(author.id)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 200)
                        .onChange(of: highlighted, initial: true) { _, name in
                            if let name { scroll.scrollTo(name) }
                        }
                    }
                }
            } else {
                ProgressView().controlSize(.small)
            }
            if close == nil {
                HStack {
                    if selected != nil { Button("Clear Filter") { apply(nil) } }
                    Spacer()
                    Button("Cancel", role: .cancel) { dismiss() }
                }
            }
        }
        .padding(16)
        .frame(width: close == nil ? 280 : LibraryFilterPicker.width)
        .task {
            await Task.yield()
            if !Task.isCancelled { searchFocused = true }
        }
        .onExitCommand(perform: dismissPicker)
        .task(id: query) {
            matches = nil
            failure = nil
            highlighted = nil
            do {
                let data = try await VaultRPC.call("authors", ["query": query], vault: vault)
                try Task.checkCancellation()
                matches = try JSONDecoder().decode([CaptureAuthor].self, from: data)
                highlighted = matches?.first?.name
            } catch {
                if !Task.isCancelled { failure = error.localizedDescription }
            }
        }
    }

    private func move(_ step: Int) -> KeyPress.Result {
        guard let matches, !matches.isEmpty else { return .ignored }
        let index = matches.firstIndex { $0.name == highlighted } ?? 0
        highlighted = matches[min(matches.count - 1, max(0, index + step))].name
        return .handled
    }

    private func apply(_ name: String?) {
        choose(name)
        dismissPicker()
    }

    private func dismissPicker() {
        if let close { close() } else { dismiss() }
    }
}
