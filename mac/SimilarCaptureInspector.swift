import SwiftUI

struct SimilarCaptureInspector: View {
    static let visibilityPreference = "inspector.showSimilar"
    @AppStorage("inspector.localSimilarity") private var enabled = false
    let item: Capture
    let vault: URL
    let threshold: Double
    let dateRevision: Int
    let openCapture: (String) -> Void
    let showInLibrary: (ImageSimilarityMode, Bool) -> Void
    @State private var mode: ImageSimilarityMode = .visual
    @State private var matches: [SimilarCaptureSearch.Match]?
    @State private var notice: String?
    @State private var error: String?
    @State private var cancelled = false
    @State private var retry = 0
    @Environment(\.calendar) private var calendar

    private struct Request: Equatable {
        let item: Capture
        let vault: URL
        let threshold: Double
        let dateRevision: Int
        let mode: ImageSimilarityMode
        let enabled: Bool
        let cancelled: Bool
        let retry: Int
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !enabled {
                    Label("Find related captures", systemImage: "square.stack")
                        .font(.headline)
                    Text("Compare images and saved text with captures in this library.")
                        .foregroundStyle(.secondary)
                    Button("Turn on") { enabled = true }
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
        }
        .task(id: Request(item: item, vault: vault, threshold: threshold, dateRevision: dateRevision,
                          mode: mode, enabled: enabled,
                          cancelled: cancelled, retry: retry)) {
            guard enabled, !cancelled else { return }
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
            if let notice { Text(notice).foregroundStyle(.secondary) }
            if matches.isEmpty && notice == nil {
                Text("No similar captures found.").foregroundStyle(.secondary)
            }
            ForEach(matches) { match in
                Button { openCapture(match.id) } label: {
                    SimilarCaptureRow(title: match.title, file: match.image,
                                      sameDay: match.wasSavedSameDay(as: item.created_at, calendar: calendar))
                }
                .buttonStyle(.plain)
            }
            if !matches.isEmpty {
                HStack {
                    Button("Show all in library") { showInLibrary(mode, false) }
                    Spacer()
                    Button("Select") { showInLibrary(mode, true) }
                }
            }
        } else {
            ProgressView("Comparing captures…").controlSize(.small)
            Button("Cancel") { cancelled = true }
        }
    }

    private func compare(mode: ImageSimilarityMode) async {
        matches = nil
        notice = nil
        error = nil
        do {
            let result = try await SimilarCaptureSearch.matches(for: item, vault: vault, threshold: threshold, mode: mode)
            try Task.checkCancellation()
            matches = result.items
            notice = result.notice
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

        func wasSavedSameDay(as anchor: Int, calendar: Calendar) -> Bool {
            guard let createdAt else { return false }
            return calendar.isDate(Date(timeIntervalSince1970: Double(createdAt)),
                                   inSameDayAs: Date(timeIntervalSince1970: Double(anchor)))
        }
    }

    static func matches(for item: Capture, vault: URL, threshold: Double,
                        mode: ImageSimilarityMode = .visual, imagePreference: String? = nil) async throws -> (items: [Match], notice: String?) {
        guard !item.trashed else { return ([], nil) }
        if item.kind == "image", let path = item.file {
            let images = try await VaultImageSearch.shared.search(itemID: item.id,
                file: URL(fileURLWithPath: path), vault: vault, mode: mode, limit: 5, preference: imagePreference)
            return (images.map { Match(id: $0.id, title: $0.title, image: $0.file, createdAt: $0.createdAt) }, nil)
        }
        let query = [String(item.title.prefix(100)), item.user_note, item.body, item.reader_article?.text]
            .compactMap { $0 }.map { $0.prefix(512) }.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return ([], nil) }
        let result = try await SemanticTextSearch.shared.search(
            query: String(query.prefix(512)), vault: vault, threshold: threshold, excluding: item.id)
        guard result.notice == nil else { return ([], "A local text comparison is unavailable for this capture.") }
        return (result.results.map { Match(id: $0.id, title: $0.title, image: nil, createdAt: $0.createdAt) }, nil)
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
