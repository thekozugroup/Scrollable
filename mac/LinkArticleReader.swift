import SwiftUI

struct LinkArticleReader: View {
    static let controlsPreference = "reader.link.alwaysShowControls"

    let item: Capture
    let source: URL
    let vault: URL

    private struct SavedArticle: Decodable {
        let text: String
    }

    @State private var storedText: String?
    @State private var showingReader = false
    @State private var isLoading = true
    @State private var request = 0
    @State private var failure: String?
    @State private var controlsFollowScroll = true
    @State private var pointerNearEdge = false
    @AppStorage(Self.controlsPreference) private var alwaysShowControls = false
    @AppStorage("reader.link.serif") private var serif = false
    @AppStorage("reader.link.size") private var pointSize = 16

    private var savedBody: String? {
        let text = item.body.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : item.body
    }

    private var showControls: Bool {
        !showingReader || alwaysShowControls || controlsFollowScroll || pointerNearEdge
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button(showingReader ? "Show Original" : (storedText == nil ? "Extract Reader" : "Show Reader"),
                       systemImage: showingReader ? "globe" : "book") {
                    if showingReader || storedText != nil {
                        showingReader.toggle()
                    } else {
                        isLoading = true
                        request += 1
                    }
                }
                .disabled(isLoading)
                if isLoading { ProgressView().controlSize(.small) }
                if let failure {
                    Text(failure).font(.callout).foregroundStyle(.secondary)
                    if !showingReader, savedBody != nil {
                        Button("Show Saved Text") { showingReader = true }
                    }
                }
            }
            .opacity(showControls ? 1 : 0)
            .allowsHitTesting(showControls)
            .accessibilityHidden(!showControls)

            if showingReader, let text = storedText ?? savedBody {
                AnnotatedReader(itemID: item.id, vault: vault) { annotations, jump, selectionChanged in
                    CaptureArticleView(text: text, annotations: annotations, jump: jump,
                                       selectionChanged: selectionChanged, serif: serif, pointSize: pointSize,
                                       scrollChanged: { controlsFollowScroll = $0 },
                                       edgeHoverChanged: { pointerNearEdge = $0 })
                }
                HStack {
                    Picker("Typeface", selection: $serif) {
                        Text("Sans").tag(false)
                        Text("Serif").tag(true)
                    }
                    .pickerStyle(.segmented).frame(width: 120)
                    Button("Smaller text", systemImage: "minus") { pointSize -= 1 }.disabled(pointSize <= 11)
                    Button("Larger text", systemImage: "plus") { pointSize += 1 }.disabled(pointSize >= 32)
                }
                .labelStyle(.iconOnly)
                .opacity(showControls ? 1 : 0)
                .allowsHitTesting(showControls)
                .accessibilityHidden(!showControls)
            } else {
                ReaderLiveWeb(source: source)
            }
        }
        .onChange(of: showingReader) { _, _ in
            controlsFollowScroll = true
            pointerNearEdge = false
        }
        .task(id: request) {
            do {
                defer { if !Task.isCancelled { isLoading = false } }
                failure = nil
                if request == 0 {
                    let data = try await VaultRPC.call("reader_article", ["id": item.id], vault: vault)
                    try Task.checkCancellation()
                    storedText = try JSONDecoder().decode(SavedArticle?.self, from: data)?.text
                } else {
                    let article = try await ContentExtraction.webArticle(from: source)
                    try Task.checkCancellation()
                    guard !article.body.isEmpty else { throw URLError(.cannotDecodeContentData) }
                    var fields = article.readerFields(source: item.url ?? source.absoluteString)
                    fields["id"] = item.id
                    _ = try await VaultRPC.call("save_reader_article", fields, vault: vault)
                    try Task.checkCancellation()
                    storedText = article.body
                    showingReader = true
                }
            } catch {
                if !Task.isCancelled { failure = "Reader unavailable. " + error.localizedDescription }
            }
        }
    }
}
