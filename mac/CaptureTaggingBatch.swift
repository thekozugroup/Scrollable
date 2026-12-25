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

extension CaptureStyleSuggestions {
    func descriptionToFill(existing: String?) -> String? {
        guard existing?.allSatisfy(\.isWhitespace) != false,
              let description, !description.allSatisfy(\.isWhitespace) else { return nil }
        return description
    }
}

struct CaptureTaggingPlan {
    enum Mode: String, CaseIterable {
        case untagged = "New or untagged only"
        case all = "Retag all"
    }

    let vault: URL
    let mode: Mode
    let ids: [String]

    static func prepare(selection: [String]?, mode: Mode, vault: URL) async throws -> Self {
        let data = try await VaultRPC.call("list_ids", ["scope": "all", "untagged": mode == .untagged], vault: vault)
        let matches = try JSONDecoder().decode([String].self, from: data)
        guard let selection else { return Self(vault: vault, mode: mode, ids: matches) }
        var remaining = Set(matches)
        let ids = selection.filter { remaining.remove($0) != nil }
        return Self(vault: vault, mode: mode, ids: ids)
    }
}

@MainActor
final class CaptureTaggingBatch: ObservableObject {
    nonisolated static let saveDescriptionsPreference = "captureTagging.saveDescriptions"

    struct Progress {
        let automatic: Bool
        var total: Int
        var updated = 0
        var tagged = 0
        var described = 0
        var skipped = 0
        var failed = 0
        var completed: Int { updated + skipped + failed }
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

    func start(_ plan: CaptureTaggingPlan, in library: LibraryModel) {
        guard !running, plan.vault == library.vault, !plan.ids.isEmpty, let provider = Self.provider() else { return }
        run(plan, provider: provider, automatic: false, in: library)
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
        let plan = CaptureTaggingPlan(vault: library.vault, mode: .untagged, ids: ids)
        run(plan, provider: provider, automatic: true, in: library)
    }

    private func run(_ plan: CaptureTaggingPlan, provider: CaptureTaggingProvider, automatic: Bool, in library: LibraryModel) {
        let target = library.vault, identity = library.spaceDragLibrary
        let saveDescriptions = UserDefaults.standard.bool(forKey: Self.saveDescriptionsPreference)
        let operation = UUID()
        operationID = operation
        running = true
        progress = Progress(automatic: automatic, total: plan.ids.count)
        task = Task { [weak self, weak library] in
            guard let self, let library else { return }
            var terminalError = false
            defer {
                if self.operationID == operation {
                    self.running = false
                    self.task = nil
                    self.activeAutomaticIDs = []
                    if (self.progress?.updated ?? 0) > 0 { library.refresh() }
                    if terminalError || Task.isCancelled { self.nextAutomatic = [] }
                    else if let active = Self.provider() { self.startAutomatic(provider: active, in: library) }
                }
            }
            do {
                let key = try provider.key()
                if key == nil, provider.preset.needsKey {
                    throw AIError("Save an API key in Settings → Providers → AI Tagging.")
                }
                for id in plan.ids {
                    try check(library: library, identity: identity, provider: provider, automatic: automatic)
                    do {
                        let data = try await VaultRPC.call("agent_read", ["id": id], vault: target)
                        let item = try JSONDecoder().decode(Capture.self, from: data)
                        // Tags may have changed while this capture waited in the queue.
                        guard plan.mode == .all || item.tags.isEmpty,
                              let version = item.version, CaptureTaggingInput.supports(item) else {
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
                        let style = try await provider.styleSuggestions(image: preview, text: text, key: key,
                                                                        protocolClasses: providerProtocolClasses)
                        #else
                        let style = try await provider.styleSuggestions(image: preview, text: text, key: key)
                        #endif
                        try check(library: library, identity: identity, provider: provider, automatic: automatic)
                        let tags = CaptureTaggingProvider.reviewableTags(style.tags, existing: item.tags)
                        var fields: [String: Any] = [:]
                        if !tags.isEmpty { fields["add_tags"] = tags }
                        if saveDescriptions, UserDefaults.standard.bool(forKey: Self.saveDescriptionsPreference),
                           let description = style.descriptionToFill(existing: item.description) {
                            fields["fill_description"] = description
                        }
                        guard !fields.isEmpty else {
                            self.progress?.skipped += 1
                            continue
                        }
                        fields["id"] = id
                        fields["if_version"] = version
                        _ = try await VaultRPC.call("receipt_update", fields, vault: target)
                        guard self.operationID == operation else { return }
                        self.progress?.updated += 1
                        if !tags.isEmpty { self.progress?.tagged += 1 }
                        if fields["fill_description"] != nil { self.progress?.described += 1 }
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
                    if progress.described > 0 {
                        Text("\(progress.described) descriptions saved").foregroundStyle(.secondary).font(.caption)
                    }
                    if let failure = progress.failure {
                        Text(failure).foregroundStyle(.secondary).font(.caption).lineLimit(3)
                            .help(failure).textSelection(.enabled)
                    }
                }
                Button(batch.running ? "Cancel" : "Dismiss") {
                    if batch.running { batch.cancel() } else { batch.dismiss() }
                }
            }
            .padding(12)
            .background { FrostedSurface(RoundedRectangle(cornerRadius: 14)) }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
    }
}

struct CaptureTaggingConfirmation: View {
    let ids: [String]?
    let mode: CaptureTaggingPlan.Mode
    let library: LibraryModel
    @ObservedObject var batch: CaptureTaggingBatch
    @Environment(\.dismiss) private var dismiss
    @AppStorage(CaptureTaggingProvider.preference) private var configuration = Data()
    @AppStorage(CaptureTaggingBatch.saveDescriptionsPreference) private var saveDescriptions = false

    @State private var plan: CaptureTaggingPlan?
    @State private var loadFailed = false
    @State private var retry = 0

    var body: some View {
        let provider = CaptureTaggingProvider.decode(configuration)
        let current = plan?.mode == mode && plan?.vault == library.vault ? plan : nil
        VStack(alignment: .leading, spacing: 14) {
            Text(ids == nil ? "Tag Entire Library with AI" : "Tag Selection with AI").font(.headline)
            if let provider {
                Text(mode.rawValue)
                    .task(id: retry) {
                        loadFailed = false
                        plan = nil
                        do {
                            let result = try await CaptureTaggingPlan.prepare(selection: ids, mode: mode, vault: library.vault)
                            guard !Task.isCancelled else { return }
                            plan = result
                        } catch {
                            if !Task.isCancelled { loadFailed = true }
                        }
                    }
                if let current {
                    Text("\(current.ids.count) \(current.ids.count == 1 ? "capture" : "captures") · \(provider.model)")
                    if current.ids.isEmpty {
                        Text(mode == .untagged ? "No untagged captures found." : "No captures available.")
                    }
                } else if loadFailed {
                    HStack {
                        Text("Couldn’t load captures.")
                        Button("Try Again") { retry += 1 }
                    }
                } else {
                    ProgressView("Checking captures…").controlSize(.small)
                }
                Text(mode == .untagged
                    ? "Only captures with no tags will be sent."
                    : "Captures with existing tags will also be analyzed. New tags are added alongside existing tags.")
                if saveDescriptions { Text("Generated descriptions will fill blank capture descriptions.") }
                Text("Palette sends a thumbnail or short excerpt for each supported capture to \(provider.endpoint.host ?? provider.preset.rawValue). Your provider may charge per request.")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                Text("Choose a tagging provider in Settings → Providers → AI Tagging.")
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                if provider == nil {
                    Button("Open Settings") {
                        UserDefaults.standard.set("ai-tagging", forKey: "settingsPane")
                        dismiss()
                        library.openSettings?()
                    }
                } else {
                    Button("Start Tagging") {
                        guard let current else { return }
                        batch.start(current, in: library)
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                    .disabled(current?.ids.isEmpty != false || batch.running)
                }
            }
        }
        .padding(20)
        .frame(width: 440)
    }
}
