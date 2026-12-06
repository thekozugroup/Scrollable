import SwiftUI

struct SimilarCaptureInspector: View {
    static let visibilityPreference = "inspector.showSimilar"
    @AppStorage("inspector.localSimilarity") private var enabled = false
    let item: Capture
    let vault: URL
    let threshold: Double
    let dateRevision: Int
    let libraryRevision: Int
    let space: String?
    let spaceName: String?
    let openCapture: (String) -> Void
    let showInLibrary: (ImageSimilarityMode) -> Void
    let selectionActions: ([String]) -> AnyView
    @State private var mode: ImageSimilarityMode = .visual
    @State private var matches: [SimilarCaptureSearch.Match]?
    @State private var notice: String?
    @State private var error: String?
    @State private var startingComparison = false
    @State private var cancelled = false
    @State private var retry = 0
    @State private var selection: Set<String>?
    @State private var hidingCurrentSpace = false
    @Environment(\.calendar) private var calendar

    private var comparisonEnabled: Bool { enabled || startingComparison }

    private struct Request: Equatable {
        let item: Capture
        let vault: URL
        let threshold: Double
        let dateRevision: Int
        let libraryRevision: Int
        let space: String?
        let mode: ImageSimilarityMode
        let enabled: Bool
        let cancelled: Bool
        let retry: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !comparisonEnabled {
                    Label("Find related captures", systemImage: "square.stack")
                        .font(.headline)
                    Text("Compare images and saved text with captures in this library.")
                        .foregroundStyle(.secondary)
                    Button("Turn on") {
                        startingComparison = true
                        cancelled = false
                    }
                        .buttonStyle(.borderedProminent)
                    Text("Comparison runs on this Mac.")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    if item.kind == "image" {
                        Picker("Compare images by", selection: $mode) {
                            Text("Visual").tag(ImageSimilarityMode.visual)
                            Text("Composition").tag(ImageSimilarityMode.composition)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }
                    results
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
        }
        .onChange(of: mode) { _, _ in
            cancelled = false
            matches = nil
            notice = nil
            error = nil
            selection = nil
        }
        .onChange(of: space) { _, _ in
            hidingCurrentSpace = false
            selection = nil
        }
        .onKeyPress(.escape) {
            guard selection != nil else { return .ignored }
            selection = nil
            return .handled
        }
        .task(id: Request(item: item, vault: vault, threshold: threshold, dateRevision: dateRevision,
                          libraryRevision: libraryRevision, space: space,
                          mode: mode, enabled: comparisonEnabled,
                          cancelled: cancelled, retry: retry)) {
            guard comparisonEnabled, !cancelled else { return }
            await compare(mode: mode)
        }
    }

    @ViewBuilder
    private var results: some View {
        if cancelled {
            Button("Compare captures") { cancelled = false }
        } else if let error {
            Text(error).foregroundStyle(.secondary)
            Button("Retry") { retry += 1 }
        } else if let matches {
            let inSpace = matches.filter { $0.isInSpace(space) }.count
            let visible = SimilarCaptureSearch.visible(matches, hidingSpace: hidingCurrentSpace ? space : nil)
            let selected = visible.map(\.id).filter { selection?.contains($0) == true }
            if let notice { Text(notice).foregroundStyle(.secondary) }
            if let spaceName, inSpace > 0 {
                HStack {
                    Text(hidingCurrentSpace ? "Hiding \(inSpace) already in \(spaceName)" : "\(inSpace) already in \(spaceName)")
                        .font(.caption).foregroundStyle(.secondary)
                    Spacer(minLength: 4)
                    Button(hidingCurrentSpace ? "Show" : "Hide") {
                        hidingCurrentSpace.toggle()
                        selection = selection?.intersection(SimilarCaptureSearch.visible(matches,
                            hidingSpace: hidingCurrentSpace ? space : nil).map(\.id))
                    }
                }
            }
            if visible.isEmpty && notice == nil {
                Text("No similar captures found.").foregroundStyle(.secondary)
            }
            ForEach(visible) { match in
                let picked = selection?.contains(match.id) == true
                Button {
                    if var ids = selection {
                        if ids.remove(match.id) == nil { ids.insert(match.id) }
                        selection = ids
                    } else {
                        openCapture(match.id)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if selection != nil {
                            Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(picked ? Color.accentColor : .secondary)
                                .accessibilityHidden(true)
                        }
                        SimilarCaptureRow(title: match.title, file: match.image,
                                          sameDay: match.wasSavedSameDay(as: item.created_at, calendar: calendar))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(picked ? .isSelected : [])
            }
            if selection != nil {
                HStack {
                    Text(selected.isEmpty ? "Select captures" : "\(selected.count) selected")
                    Spacer(minLength: 4)
                    if !visible.isEmpty && selected.count < visible.count {
                        Button("Select all") { selection = Set(visible.map(\.id)) }
                    } else if !selected.isEmpty {
                        Button("Clear") { selection = [] }
                    }
                    if !selected.isEmpty {
                        Menu("Actions") { selectionActions(selected) }
                    }
                    Button("Done") { selection = nil }
                }
                .font(.caption)
            } else if !visible.isEmpty {
                HStack {
                    Button("Show all in library") { showInLibrary(mode) }
                    Spacer()
                    Button("Select") { selection = [] }
                }
            }
        } else {
            ProgressView("Comparing captures…").controlSize(.small)
            Button("Cancel") {
                if startingComparison { startingComparison = false }
                else { cancelled = true }
            }
        }
    }

    private func compare(mode: ImageSimilarityMode) async {
        matches = nil
        notice = nil
        error = nil
        do {
            let result = try await SimilarCaptureSearch.matches(for: item, vault: vault, threshold: threshold,
                mode: mode, includeSpaceMembership: space != nil)
            try Task.checkCancellation()
            guard comparisonEnabled, !cancelled else { return }
            if startingComparison && result.notice == nil {
                enabled = true
                startingComparison = false
            }
            matches = result.items
            notice = result.notice
            let visible = SimilarCaptureSearch.visible(result.items, hidingSpace: hidingCurrentSpace ? space : nil)
            selection = selection?.intersection(visible.map(\.id))
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            self.error = "Could not compare related captures. \(error.localizedDescription)"
        }
    }
}

enum SimilarCaptureSearch {
    struct Match: Identifiable {
        let id: String
        let title: String
        let image: URL?
        let createdAt: Int?
        var spaceSelectors: [String] = []

        func isInSpace(_ selector: String?) -> Bool {
            selector.map(spaceSelectors.contains) ?? false
        }

        func wasSavedSameDay(as anchor: Int, calendar: Calendar) -> Bool {
            guard let createdAt else { return false }
            return calendar.isDate(Date(timeIntervalSince1970: Double(createdAt)),
                                   inSameDayAs: Date(timeIntervalSince1970: Double(anchor)))
        }
    }

    static func visible(_ matches: [Match], hidingSpace: String?) -> [Match] {
        matches.filter { !$0.isInSpace(hidingSpace) }
    }

    static func matches(for item: Capture, vault: URL, threshold: Double,
                        mode: ImageSimilarityMode = .visual, imageFilters: [String: Any] = [:],
                        includeSpaceMembership: Bool = false) async throws -> (items: [Match], notice: String?) {
        guard !item.trashed else { return ([], nil) }
        if item.kind == "image", let path = item.file {
            let images = try await VaultImageSearch.shared.search(itemID: item.id,
                file: URL(fileURLWithPath: path), vault: vault, mode: mode, limit: 5, filters: imageFilters)
            return (images.map { Match(id: $0.id, title: $0.title, image: $0.file,
                                       createdAt: $0.createdAt, spaceSelectors: $0.spaceSelectors) }, nil)
        }
        let query = [String(item.title.prefix(100)), item.user_note, item.body, item.reader_article?.text]
            .compactMap { $0 }.map { $0.prefix(512) }.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return ([], nil) }
        let result = try await SemanticTextSearch.shared.search(
            query: String(query.prefix(512)), vault: vault, threshold: threshold, excluding: item.id)
        guard result.notice == nil else { return ([], "A local text comparison is unavailable for this capture.") }
        let matches = result.results.map { Match(id: $0.id, title: $0.title, image: nil, createdAt: $0.createdAt) }
        guard includeSpaceMembership, !matches.isEmpty else { return (matches, nil) }
        let data = try await VaultRPC.call("list", ["related_ids": matches.map(\.id), "limit": matches.count], vault: vault)
        let captures = try JSONDecoder().decode([Capture].self, from: data)
        let byID = Dictionary(uniqueKeysWithValues: captures.map { ($0.id, $0) })
        return (matches.compactMap { match in
            guard let capture = byID[match.id] else { return nil }
            var result = match
            result.spaceSelectors = capture.space_ids ?? capture.spaces
            return result
        }, nil)
    }
}

private struct SimilarCaptureRow: View {
    let title: String
    let file: URL?
    let sameDay: Bool
    @State private var thumbnail: CGImage?

    var body: some View {
        HStack(spacing: 8) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable().scaledToFill()
                } else {
                    Image(systemName: file == nil ? "doc" : "photo").foregroundStyle(.secondary)
                }
            }
            .frame(width: 34, height: 30)
            .clipped()
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title.isEmpty ? "Untitled" : title).lineLimit(2)
                if sameDay {
                    Text("Saved the same day").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
        .task(id: file) {
            guard let file else { return }
            let image = await LibraryImages.shared.thumbnail(for: file.path)
            if !Task.isCancelled { thumbnail = image }
        }
    }
}
