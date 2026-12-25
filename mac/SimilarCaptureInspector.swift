import SwiftUI

struct SimilarCaptureInspector: View {
    @EnvironmentObject private var model: LibraryModel
    @ObservedObject private var similarityModel = SimilarityModel.shared
    let item: Capture
    let vault: URL
    let threshold: Double
    let dateRevision: Int
    let libraryRevision: Int
    let space: String?
    let spaceName: String?
    let openCapture: (String) -> Void
    let showInLibrary: (ImageSimilarityMode, [ImageCuration.Image]) -> Void
    let selectionActions: ([String]) -> AnyView
    let expanded: Bool
    let expand: () -> Void
    @Binding var curation: ImageCuration
    @State private var matches: [SimilarCaptureSearch.Match]?
    @State private var notice: String?
    @State private var error: String?
    @State private var cancelled = false
    @State private var retry = 0
    @State private var selection: Set<String>?
    @State private var hidingCurrentSpace = false
    @State private var useBuiltIn = false
    @Environment(\.calendar) private var calendar

    private struct Request: Equatable {
        let item: Capture
        let vault: URL
        let threshold: Double
        let dateRevision: Int
        let libraryRevision: Int
        let space: String?
        let expanded: Bool
        let cancelled: Bool
        let retry: Int
        let modelReady: Bool
        let references: [ImageCuration.Image]
    }

    private var needsModel: Bool { item.kind == "image" && item.file != nil && !useBuiltIn }
    private var canCompare: Bool { !needsModel || similarityModel.state == .ready }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if item.kind == "image", let path = item.file {
                ImageCurationTray(anchor: .init(id: item.id, title: item.displayTitle, file: URL(fileURLWithPath: path)),
                                  curation: $curation, model: model, showSingleReference: true)
                    .frame(maxWidth: .infinity)
            }
            if !expanded {
                HStack {
                    Text("Similar captures").font(.callout.weight(.semibold)).lineLimit(2)
                    Spacer(minLength: 4)
                    Button("Expand Results", systemImage: "arrow.up.left.and.arrow.down.right", action: expand)
                        .labelStyle(.iconOnly).buttonStyle(FrostedIconButtonStyle())
                        .help("Expand results")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { results }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let matches {
                    let visible = SimilarCaptureSearch.visible(matches, hidingSpace: hidingCurrentSpace ? space : nil)
                    if !visible.isEmpty || selection != nil {
                        footer(visible)
                            .font(.callout.weight(.medium)).lineLimit(1)
                            .buttonStyle(LibraryPressStyle())
                            .padding(.horizontal, 12).padding(.vertical, 3)
                            .background { FrostedSurface(Capsule()) }
                            .padding(.top, 10).padding(.bottom, 2)
                    }
                }
            }
        }
        .padding(14)
        .onChange(of: space) { _, _ in
            hidingCurrentSpace = false
            selection = nil
        }
        .onKeyPress(.escape) {
            guard selection != nil else { return .ignored }
            selection = nil
            return .handled
        }
        .onAppear {
            if needsModel && similarityModel.state == .idle { similarityModel.start() }
        }
        .task(id: Request(item: item, vault: vault, threshold: threshold, dateRevision: dateRevision,
                          libraryRevision: libraryRevision, space: space,
                          expanded: expanded,
                          cancelled: cancelled, retry: retry, modelReady: canCompare,
                          references: curation.references)) {
            guard canCompare, !cancelled else { return }
            await compare()
        }
    }

    @ViewBuilder
    private var results: some View {
        if !canCompare {
            SimilarityModelStatus(state: similarityModel.state, cancel: similarityModel.cancel,
                                  retry: similarityModel.start, useBuiltIn: { useBuiltIn = true })
        } else if cancelled {
            Button("Compare captures") { cancelled = false }
        } else if let error {
            Text(error).foregroundStyle(.secondary)
            Button("Retry") { retry += 1 }
        } else if let matches {
            let inSpace = matches.filter { $0.isInSpace(space) }.count
            let visible = SimilarCaptureSearch.visible(matches, hidingSpace: hidingCurrentSpace ? space : nil)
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
            if matches.isEmpty && notice == nil {
                Text("No similar captures found.").foregroundStyle(.secondary)
            }
            if item.kind == "image" {
                LazyVGrid(columns: expanded ? [GridItem(.adaptive(minimum: 160), spacing: 12)] :
                            [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)],
                          alignment: .leading, spacing: 10) {
                    ForEach(visible) { match in matchCard(match) }
                }
            } else {
                ForEach(visible) { match in matchCard(match) }
            }
        } else {
            ProgressView("Comparing captures…").controlSize(.small)
            Button("Cancel") { cancelled = true }
        }
    }

    private func footer(_ visible: [SimilarCaptureSearch.Match]) -> some View {
        let selected = visible.map(\.id).filter { selection?.contains($0) == true }
        return HStack(spacing: 8) {
            if selection != nil {
                Menu {
                    if selected.count < visible.count {
                        Button("Select all") { selection = Set(visible.map(\.id)) }
                    }
                    if !selected.isEmpty {
                        Button("Clear Selection") { selection = [] }
                        Divider()
                        if item.kind == "image" {
                            ImageSpaceMenu(title: "Add Selected to Space", ids: selected, model: model)
                        }
                        selectionActions(selected)
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("\(selected.count) selected")
                        Image(systemName: "chevron.down").font(.caption2)
                    }.frame(height: 30).contentShape(Rectangle())
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden)
                .accessibilityLabel("Selection actions").accessibilityValue("\(selected.count) selected")
            } else {
                Button { showInLibrary(.visual, curation.references) } label: {
                    ViewThatFits(in: .horizontal) {
                        Text("Show all in library").fixedSize()
                        Text("Show all").fixedSize()
                        Image(systemName: "square.grid.2x2")
                    }.frame(height: 30).contentShape(Rectangle())
                }
                .accessibilityLabel("Show all in library").help("Show all in library")
            }
            Spacer(minLength: 0)
            Button { selection = selection == nil ? [] : nil } label: {
                Text(selection == nil ? "Select" : "Done").fixedSize()
                    .frame(height: 30).contentShape(Rectangle())
            }
        }
    }

    private func matchCard(_ match: SimilarCaptureSearch.Match) -> some View {
        let picked = selection?.contains(match.id) == true
        let button = Button {
            if var ids = selection {
                if ids.remove(match.id) == nil { ids.insert(match.id) }
                selection = ids
            } else {
                openCapture(match.id)
            }
        } label: {
            SimilarCaptureRow(title: match.title, file: match.image,
                              sameDay: match.wasSavedSameDay(as: item.created_at, calendar: calendar),
                              expanded: match.image != nil)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
        return VStack(alignment: .leading, spacing: 5) {
            if let image = match.image {
                button.contextMenu {
                    Button("Copy Image", systemImage: "doc.on.doc") { ImageClipboard.copy(image, model: model) }
                }
            }
            HStack(spacing: 5) {
                if selection != nil {
                    Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(picked ? Color.accentColor : .secondary)
                        .accessibilityHidden(true)
                }
                if match.image != nil { Spacer(minLength: 0) } else { button }
                if let image = match.image {
                    ImageCurationMenu(image: .init(id: match.id, title: match.title, file: image),
                                      curation: $curation, model: model)
                }
            }
        }
    }

    private func compare() async {
        matches = nil
        notice = nil
        error = nil
        do {
            let result = try await SimilarCaptureSearch.matches(for: item, vault: vault, threshold: threshold,
                mode: .visual, includeSpaceMembership: space != nil, references: curation.references,
                imageLimit: expanded ? 30 : 5)
            try Task.checkCancellation()
            guard !cancelled else { return }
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
        guard let hidingSpace else { return matches }
        return matches.filter { !$0.isInSpace(hidingSpace) }
    }

    static func matches(for item: Capture, vault: URL, threshold: Double,
                        mode: ImageSimilarityMode = .visual, imageFilters: [String: Any] = [:],
                        includeSpaceMembership: Bool = false,
                        references: [ImageCuration.Image] = [], imageLimit: Int = 5) async throws -> (items: [Match], notice: String?) {
        guard !item.trashed else { return ([], nil) }
        if item.kind == "image", let path = item.file {
            let anchor = VaultImageSearch.Anchor(id: item.id, file: URL(fileURLWithPath: path))
            let images = try await VaultImageSearch.shared.search(anchors: [anchor] + references.map(\.anchor),
                vault: vault, mode: mode, limit: imageLimit, filters: imageFilters)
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
    var expanded = false
    @State private var thumbnail: CGImage?
    @State private var hovered = false

    var body: some View {
        if expanded {
            GeometryReader { geometry in
                ZStack(alignment: .bottomLeading) {
                    Group {
                        if let thumbnail {
                            Image(decorative: thumbnail, scale: 1).resizable().scaledToFill()
                        } else {
                            Image(systemName: "photo").foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    .accessibilityHidden(true)
                    if hovered {
                        Text(title.isEmpty ? "Untitled" : title)
                            .font(.caption).lineLimit(2).foregroundStyle(.white)
                            .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                            .background(.black.opacity(0.7))
                    }
                }
                .background(Color.primary.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .aspectRatio(1, contentMode: .fit)
            .onHover { hovered = $0 }
            .accessibilityLabel(title.isEmpty ? "Untitled" : title)
            .help(title.isEmpty ? "Untitled" : title)
            .task(id: file) { await loadThumbnail() }
        } else {
        HStack(spacing: 8) {
            Group {
                if let thumbnail {
                    Image(decorative: thumbnail, scale: 1)
                        .resizable().aspectRatio(contentMode: .fill)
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
        .task(id: file) { await loadThumbnail() }
        }
    }

    private func loadThumbnail() async {
        thumbnail = nil
        guard let file else { return }
        let image = await LibraryImages.shared.thumbnail(for: file.path)
        if !Task.isCancelled { thumbnail = image }
    }
}
