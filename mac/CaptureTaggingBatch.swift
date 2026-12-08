import SwiftUI

enum CaptureTaggingInput {
    static func imagePath(for item: Capture) -> String? {
        if item.kind == "image", let image = item.file { return image }
        if let inline = InlineNoteImage.path(in: item) { return inline.path }
        if LinkCoverSource.supported(item) {
            let preference = UserDefaults.standard.string(forKey: LinkCoverSource.preference)
            if let cover = LinkCoverSource.image(in: item, preferred: preference.flatMap(LinkCoverSource.init(rawValue:)) ?? .page) {
                return cover
            }
        }
        return item.attachments?.first { ["image", "pdf_thumbnail", "video_thumbnail"].contains($0.kind) }?.fileURL?.path
    }

    static func text(for item: Capture) -> String? {
        guard ["link", "post", "note", "quote", "text", "pdf", "color"].contains(item.kind) else { return nil }
        let excerpt = [item.title, item.description, item.reader_article?.text, item.body]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
        return excerpt.isEmpty ? nil : AISource.bound(excerpt, bytes: 3_000)
    }

    static func supports(_ item: Capture) -> Bool {
        !item.trashed && (imagePath(for: item) != nil || text(for: item) != nil)
    }

    static func image(from path: String?, in vault: URL) async -> Data? {
        guard let path, path.hasPrefix("/") else { return nil }
        let preparation = Task.detached(priority: .utility) {
            InlineNoteImage.managedData(URL(fileURLWithPath: path), vault: vault, limit: 64 * 1024 * 1024)
                .flatMap(CaptureTaggingImage.jpeg)
        }
        return await withTaskCancellationHandler { await preparation.value } onCancel: { preparation.cancel() }
    }
}

@MainActor
final class CaptureTaggingBatch: ObservableObject {
    struct Progress {
        let automatic: Bool
        var total: Int
        var tagged = 0
        var skipped = 0
        var failed = 0
        var completed: Int { tagged + skipped + failed }
        var failure: String?
        var stopped = false
    }

    @Published private(set) var progress: Progress?
    @Published private(set) var running = false
    private var task: Task<Void, Never>?
    private var nextAutomatic: [String] = []
    private var activeAutomaticIDs: Set<String> = []
    private var operationID = UUID()
    #if SCROLLABLE_FIXTURE
    var providerProtocolClasses: [AnyClass]?
    #endif

    var isManual: Bool { running && progress?.automatic == false }

    static func provider() -> CaptureTaggingProvider? {
        CaptureTaggingProvider.decode(UserDefaults.standard.data(forKey: CaptureTaggingProvider.preference) ?? Data())
    }

    func start(ids: [String]?, in library: LibraryModel) {
        guard !running, let provider = Self.provider() else { return }
        run(ids: ids, provider: provider, automatic: false, in: library)
    }

    func enqueue(_ ids: [String], in library: LibraryModel) {
        guard library.automaticAITaggingEnabled, !ids.isEmpty, let provider = Self.provider() else { return }
        var seen = activeAutomaticIDs.union(nextAutomatic)
        nextAutomatic.append(contentsOf: ids.filter { seen.insert($0).inserted })
        if !running { startAutomatic(provider: provider, in: library) }
    }

    func cancel() {
        nextAutomatic = []
        task?.cancel()
    }

    func disableAutomatic() {
        nextAutomatic = []
        if running, progress?.automatic == true { task?.cancel() }
    }

    func reset() {
        cancel()
        operationID = UUID()
        running = false
        progress = nil
        activeAutomaticIDs = []
    }

    func dismiss() {
        if !running { progress = nil }
    }

    private func startAutomatic(provider: CaptureTaggingProvider, in library: LibraryModel) {
        guard !nextAutomatic.isEmpty, library.automaticAITaggingEnabled else { return }
        let ids = nextAutomatic
        activeAutomaticIDs = Set(ids)
        nextAutomatic = []
        run(ids: ids, provider: provider, automatic: true, in: library)
    }

    private func run(ids: [String]?, provider: CaptureTaggingProvider, automatic: Bool, in library: LibraryModel) {
        let target = library.vault, identity = library.spaceDragLibrary
        let operation = UUID()
        operationID = operation
        running = true
        progress = Progress(automatic: automatic, total: ids?.count ?? 0)
        task = Task { [weak self, weak library] in
            guard let self, let library else { return }
            var terminalError = false
            defer {
                if self.operationID == operation {
                    self.running = false
                    self.task = nil
                    self.activeAutomaticIDs = []
                    if (self.progress?.tagged ?? 0) > 0 { library.refresh() }
                    if terminalError || Task.isCancelled { self.nextAutomatic = [] }
                    else if let active = Self.provider() { self.startAutomatic(provider: active, in: library) }
                }
            }
            do {
                let key = try provider.key()
                if key == nil, provider.preset != .custom {
                    throw AIError("Save an API key in Settings → Capture → AI tagging.")
                }
                let captures: [String]
                if let ids { captures = ids }
                else {
                    let data = try await VaultRPC.call("list_ids", ["scope": "all"], vault: target)
                    captures = try JSONDecoder().decode([String].self, from: data)
                }
                try check(library: library, identity: identity, provider: provider, automatic: automatic)
                self.progress?.total = captures.count
                for id in captures {
                    try check(library: library, identity: identity, provider: provider, automatic: automatic)
                    do {
                        let data = try await VaultRPC.call("agent_read", ["id": id], vault: target)
                        let item = try JSONDecoder().decode(Capture.self, from: data)
                        guard let version = item.version, CaptureTaggingInput.supports(item) else {
                            self.progress?.skipped += 1
                            continue
                        }
                        let preview = await CaptureTaggingInput.image(from: CaptureTaggingInput.imagePath(for: item), in: target)
                        let text = preview == nil ? CaptureTaggingInput.text(for: item) : nil
                        try check(library: library, identity: identity, provider: provider, automatic: automatic)
                        guard preview != nil || text != nil else {
                            self.progress?.skipped += 1
                            continue
                        }
                        #if SCROLLABLE_FIXTURE
                        let style = try await provider.suggest(image: preview, text: text, key: key,
                                                               protocolClasses: providerProtocolClasses)
                        #else
                        let style = try await provider.suggest(image: preview, text: text, key: key)
                        #endif
                        try check(library: library, identity: identity, provider: provider, automatic: automatic)
                        let tags = CaptureTaggingProvider.reviewableTags(style.tags, existing: item.tags)
                        guard !tags.isEmpty else {
                            self.progress?.skipped += 1
                            continue
                        }
                        _ = try await VaultRPC.call("receipt_update", ["id": id, "if_version": version, "add_tags": tags], vault: target)
                        guard self.operationID == operation else { return }
                        self.progress?.tagged += 1
                    } catch is CancellationError {
                        throw CancellationError()
                    } catch {
                        try check(library: library, identity: identity, provider: provider, automatic: automatic)
                        self.progress?.failed += 1
                        self.progress?.failure = error.localizedDescription
                        if (error as? CaptureTaggingFailure)?.shouldStopBatch == true {
                            terminalError = true
                            break
                        }
                    }
                }
            } catch is CancellationError {
                if self.operationID == operation { self.progress?.stopped = true }
            } catch {
                if self.operationID == operation {
                    self.progress?.failure = error.localizedDescription
                    self.progress?.stopped = true
                }
                terminalError = true
            }
        }
    }

    private func check(library: LibraryModel, identity: UUID, provider: CaptureTaggingProvider, automatic: Bool) throws {
        try Task.checkCancellation()
        guard library.spaceDragLibrary == identity, Self.provider() == provider,
              !automatic || library.automaticAITaggingEnabled else { throw CancellationError() }
    }
}

struct CaptureTaggingBatchStatus: View {
    @ObservedObject var batch: CaptureTaggingBatch

    var body: some View {
        if let progress = batch.progress {
            HStack(spacing: 12) {
                if batch.running { ProgressView().controlSize(.small) }
                VStack(alignment: .leading, spacing: 3) {
                    if batch.running {
                        Text(progress.total == 0 ? "Preparing AI tagging…" : "AI tagging \(progress.completed) of \(progress.total)")
                    } else {
                        Text(progress.stopped || progress.completed < progress.total ? "AI tagging stopped" : "AI tagging finished")
                    }
                    if progress.completed > 0 || !batch.running {
                        Text("\(progress.tagged) tagged · \(progress.skipped) skipped · \(progress.failed) failed")
                            .foregroundStyle(.secondary).font(.caption)
                    }
                    if let failure = progress.failure {
                        Text(failure).foregroundStyle(.secondary).font(.caption).textSelection(.enabled)
                    }
                }
                Button(batch.running ? "Cancel" : "Dismiss") {
                    if batch.running { batch.cancel() } else { batch.dismiss() }
                }
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 12)
        }
    }
}

struct CaptureTaggingConfirmation: View {
    let ids: [String]?
    let library: LibraryModel
    @ObservedObject var batch: CaptureTaggingBatch
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CaptureTaggingProvider.preference) private var configuration = Data()

    var body: some View {
        let provider = CaptureTaggingProvider.decode(configuration)
        let count = ids?.count ?? library.scopeCounts["all", default: 0]
        VStack(alignment: .leading, spacing: 14) {
            Text(ids == nil ? "Tag Entire Library with AI" : "Tag Selection with AI").font(.headline)
            if let provider {
                Text("Scrollable will send a thumbnail or short excerpt for each supported capture to \(provider.endpoint.host ?? provider.preset.rawValue). New tags are added automatically. Your provider may charge for each request.")
                Text("\(count) captures · \(provider.model)").font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Choose a tagging provider in Settings → Capture → AI tagging.")
            }
            buttons(provider: provider, count: count)
        }
        .padding(20)
        .frame(width: 440)
    }

    private func buttons(provider: CaptureTaggingProvider?, count: Int) -> some View {
        HStack {
            Spacer()
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            if provider == nil {
                Button("Open Settings") {
                    UserDefaults.standard.set("capture", forKey: "settingsPane")
                    dismiss()
                    library.openSettings?()
                }
            } else {
                Button("Start Tagging") {
                    batch.start(ids: ids, in: library)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(count == 0 || batch.running)
            }
        }
    }
}
