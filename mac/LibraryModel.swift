import AppKit
import SwiftUI
import SystemConfiguration

struct PostAttachment: Codable, Equatable {
    let path: String
    let kind: String
    var original_filename: String?

    var isOriginal: Bool {
        !kind.hasPrefix("link_cover_") && !kind.hasPrefix("\u{72}esurf_reader_") && !["link_favicon", "pdf_thumbnail", "image_colors", "image_ocr", "pdf_extracted_text",
          "video_thumbnail", "video_preview_strip", "video_preview_metadata"].contains(kind)
    }

    var fileURL: URL? {
        guard path.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: path)
    }

}

struct Capture: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let kind: String
    let body: String
    struct ReaderArticle: Codable, Equatable {
        let text: String
    }
    var reader_article: ReaderArticle?
    var link_cover: String?
    var annotations: [ReaderAnnotation]?
    var version: Int?
    var user_note: String?
    var description: String?
    var source_app: String?
    var device_name: String?
    var attribution: String?
    let url: String?
    let space: String?
    let spaces: [String]
    var space_ids: [String]?
    let triage: String
    let due_at: Int?
    let tags: [String]
    let preference: String
    let favorite: Bool
    let inbox: Bool
    let trashed: Bool
    var trash_expires_at: Int?
    let created_at: Int
    var updated_at: Int?
    let file: String?
    var attachments: [PostAttachment]?

    var displayTitle: String { title.isEmpty ? "Untitled" : title }
    var displayFileType: String? {
        guard let file else { return nil }
        let ext = URL(fileURLWithPath: file).pathExtension
        return ext.isEmpty ? nil : ext.uppercased()
    }
    var swatch: CaptureSwatch? { kind == "color" ? CaptureSwatch(hex: body) : nil }

    func trashCountdown(now: Date = .now) -> String? {
        guard trashed, let trash_expires_at else { return nil }
        let interval = Double(trash_expires_at) - now.timeIntervalSince1970
        let days = Int(ceil(max(0, interval) / 86_400))
        return days == 1 ? "1 day left" : "\(days) days left"
    }
}

struct CaptureSwatch {
    let hex: String
    let color: Color

    static func hex(for color: NSColor) -> String? {
        guard let rgb = color.usingColorSpace(.sRGB) else { return nil }
        let channels = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
            .map { Int((min(1, max(0, $0)) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channels[0], channels[1], channels[2])
    }

    init?(hex: String) {
        guard hex.hasPrefix("#"), hex.utf8.count == 7 else { return nil }
        let digits = hex.dropFirst()
        guard digits.utf8.allSatisfy({ (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }),
              let value = UInt32(digits, radix: 16) else { return nil }
        self.hex = hex.uppercased()
        color = Color(.sRGB, red: Double(value >> 16) / 255, green: Double((value >> 8) & 255) / 255,
                      blue: Double(value & 255) / 255)
    }
}

struct LibraryColorOption: Decodable, Identifiable {
    let name: String
    let hex: String
    let is_prefix: Bool

    var id: String { name }
    var title: String { name.hasPrefix("#") ? name : name.capitalized }
}

struct LibraryFailure: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum MCPConnectionStatus {
    case checking, connected, disconnected, unavailable

    var label: String {
        switch self {
        case .checking: "Checking connection…"
        case .connected: "Connected"
        case .disconnected: "Not connected"
        case .unavailable: "Connection status unavailable"
        }
    }

    static func read(vault: URL) async -> Self {
        struct Status: Decodable { let active: UInt }
        do {
            let data = try await VaultRPC.call("mcp_connection_status", [:], vault: vault)
            let status = try JSONDecoder().decode(Status.self, from: data)
            return status.active > 0 ? .connected : .disconnected
        } catch {
            return .unavailable
        }
    }
}

enum VaultRPC {
    static var helper: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/scrollable")
    }

    static var captureEnvironment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment["SCROLLABLE_CAPTURE_DEVICE"] = SCDynamicStoreCopyComputerName(nil, nil) as String?
        return environment
    }

    // A cancelled UI task may terminate read-only commands. Active writes must finish.
    final class ProcessCancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var process: Process?
        private var cancelled = false

        func launch(_ child: Process) throws {
            lock.lock()
            defer { lock.unlock() }
            if cancelled { throw CancellationError() }
            try child.run()
            process = child
        }

        func cancel() {
            lock.lock()
            defer { lock.unlock() }
            cancelled = true
            if let process, process.isRunning { process.terminate() }
        }
    }

    static func call(_ operation: String, _ args: [String: Any], vault: URL) async throws -> Data {
        let input = try JSONSerialization.data(withJSONObject: ["op": operation, "args": args])
        let cancellation = ["library_meaning_ids", "image_candidates", "image_similarity_inputs", "graph_inputs", "mcp_connection_status", "library_color_options"].contains(operation) ? ProcessCancellation() : nil
        let task = Task.detached(priority: .userInitiated) {
            let process = Process()
            let stdin = Pipe(), stdout = Pipe()
            // RPC writes a result to stdout on success and a diagnostic to stderr on failure.
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = stdout
            process.executableURL = helper
            process.arguments = ["rpc", "--vault", vault.path]
            if ["save", "save_or_organize_link"].contains(operation) {
                process.environment = captureEnvironment
            }
            if let cancellation { try cancellation.launch(process) } else { try process.run() }
            let writer = Task.detached {
                defer { try? stdin.fileHandleForWriting.close() }
                try stdin.fileHandleForWriting.write(contentsOf: input)
            }
            let output = try stdout.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let message = String(decoding: output.prefix(4096), as: UTF8.self)
                throw LibraryFailure(message.isEmpty ? "Library command failed." : message)
            }
            try await writer.value
            return output
        }
        return try await withTaskCancellationHandler {
            let result = try await task.value
            if cancellation != nil { try Task.checkCancellation() }
            return result
        } onCancel: {
            cancellation?.cancel()
        }
    }
}

enum LibrarySort: String {
    case relevance, newest, oldest, updated, oldestUpdated = "updated_asc"
    case opened, oldestOpened = "opened_asc", title, titleDescending = "title_desc", shuffle

    static let primary: [Self] = [.newest, .oldest, .updated, .title, .titleDescending, .shuffle]
    static let history: [Self] = [.oldestUpdated, .opened, .oldestOpened]

    var label: String {
        switch self {
        case .relevance: "Best Match"
        case .newest: "Newest first"
        case .oldest: "Oldest first"
        case .updated: "Recently updated"
        case .oldestUpdated: "Least Recently Updated"
        case .opened: "Recently Opened"
        case .oldestOpened: "Least Recently Opened"
        case .title: "Title A–Z"
        case .titleDescending: "Title Z–A"
        case .shuffle: "Random"
        }
    }
}

@MainActor
final class LibraryModel: ObservableObject {
    @Published var items: [Capture] = []
    @Published var spaces: [String] = []
    @Published var spaceRows: [SpaceAppearance] = []
    @Published private(set) var smartSpaces: [SmartSpace] = []
    var spaceAppearance: [String: SpaceAppearance] {
        Dictionary(spaceRows.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
    }
    private(set) var spaceDragLibrary = UUID()
    @Published var tags: [String] = []
    @Published var areas: [String] = []

    @Published var useMeaningInLibrary = UserDefaults.standard.object(forKey: "search.libraryMeaning") as? Bool ?? true {
        didSet {
            guard oldValue != useMeaningInLibrary else { return }
            UserDefaults.standard.set(useMeaningInLibrary, forKey: "search.libraryMeaning")
            if resultSource == .all { scheduleRefresh() }
            else { resultSource = .all }
        }
    }

    @Published private(set) var meaningThreshold = MeaningThreshold.normalized(
        UserDefaults.standard.object(forKey: MeaningThreshold.preference) as? Double ?? MeaningThreshold.standard
    )

    func setMeaningThreshold(_ threshold: Double) {
        let threshold = MeaningThreshold.normalized(threshold)
        guard threshold != meaningThreshold else { return }
        meaningThreshold = threshold
        UserDefaults.standard.set(threshold, forKey: MeaningThreshold.preference)
        if relatedCaptureFilter != nil || meaningFilter != nil || (useMeaningInLibrary && Self.hasTextQuery(query)) { scheduleRefresh() }
    }

    @Published var query = "" {
        didSet {
            guard oldValue != query else { return }
            searchCounts = nil
            if color == nil, namedColor == nil, Self.hasTextQuery(oldValue) != Self.hasTextQuery(query) { resetSearchSort() }
            if resultSource == .all { scheduleRefresh() }
            else { resultSource = .all }
        }
    }
    @Published var meaningFilter: String? {
        didSet {
            guard oldValue != meaningFilter else { return }
            if (oldValue == nil) != (meaningFilter == nil), relatedCaptureFilter == nil,
               color == nil, namedColor == nil, !Self.hasTextQuery(query) { resetSearchSort() }
            scheduleRefresh()
        }
    }
    private var meaningFilterIDs: [String] = []

    struct RelatedCaptureFilter: Equatable {
        let id: String
        let mode: ImageSimilarityMode
        var referenceIDs: [String] = []
        var excludedSpace: String? = nil
        var imageLimit = 5

        func removing(_ ids: Set<String>) -> Self? {
            let remaining = ([id] + referenceIDs).filter { !ids.contains($0) }
            guard let first = remaining.first else { return nil }
            return Self(id: first, mode: mode, referenceIDs: Array(remaining.dropFirst()),
                        excludedSpace: excludedSpace, imageLimit: imageLimit)
        }
    }

    @Published var relatedCaptureFilter: RelatedCaptureFilter? {
        didSet {
            guard oldValue != relatedCaptureFilter else { return }
            rankedRelatedIDs = []
            relatedAnchorTitle = nil
            unavailableReferences = []
            if (oldValue == nil) != (relatedCaptureFilter == nil), !Self.hasTextQuery(query), color == nil, namedColor == nil {
                resetSearchSort()
            }
            scheduleRefresh()
        }
    }
    @Published private(set) var relatedAnchorTitle: String?
    @Published private(set) var unavailableReferences: Set<String> = []
    private var rankedRelatedIDs: [String] = []
    @Published var color: String? {
        didSet {
            guard oldValue != color else { return }
            resetSearchSort()
            scheduleRefresh()
        }
    }
    @Published var namedColor: String? {
        didSet {
            guard oldValue != namedColor else { return }
            resetSearchSort()
            scheduleRefresh()
        }
    }
    @Published var scope = "all" { didSet { if oldValue != scope { scheduleRefresh() } } }
    @Published var space: String? { didSet { if oldValue != space { scheduleRefresh() } } }
    @Published var spaceFilters: [String] = [] { didSet { if oldValue != spaceFilters { scheduleRefresh() } } }
    @Published var area: String? { didSet { if oldValue != area { scheduleRefresh() } } }
    @Published var activeTags: [String] = [] { didSet { if oldValue != activeTags { scheduleRefresh() } } }
    @Published var author: String? { didSet { if oldValue != author { scheduleRefresh() } } }
    @Published var source: String? { didSet { if oldValue != source { scheduleRefresh() } } }
    @Published var statusFilters: Set<CaptureStatusFilter> = [] { didSet { if oldValue != statusFilters { scheduleRefresh() } } }
    var pinnedOnly: Bool {
        get { statusFilters.contains(.pinned) }
        set { if newValue { statusFilters.insert(.pinned) } else { statusFilters.remove(.pinned) } }
    }
    @Published var kinds: [String] = [] { didSet { if oldValue != kinds { scheduleRefresh() } } }
    var kind: String? {
        get { kinds.count == 1 ? kinds.first : nil }
        set { kinds = newValue.map { [$0] } ?? [] }
    }
    @Published var preference: String? { didSet { if oldValue != preference { scheduleRefresh() } } }
    @Published var createdDays: Int? { didSet { if oldValue != createdDays { scheduleRefresh() } } }
    @Published var createdToday = false { didSet { if oldValue != createdToday { scheduleRefresh() } } }
    @Published var absoluteDateRange: CaptureDateRange? { didSet { if oldValue != absoluteDateRange { scheduleRefresh() } } }
    @Published private var browseSort: LibrarySort = .newest
    @Published private var searchSort: LibrarySort?
    @Published private var browseShuffleSeed = 0
    @Published private var searchShuffleSeed: Int?
    var shuffleSeed: Int { isSearching ? searchShuffleSeed ?? browseShuffleSeed : browseShuffleSeed }
    private var browseSortBeforeShuffle: LibrarySort?
    private var searchSortBeforeShuffle: LibrarySort?

    private var isSearching: Bool { relatedCaptureFilter != nil || meaningFilter != nil || color != nil || namedColor != nil || Self.hasTextQuery(query) }

    private func resetSearchSort() {
        searchSort = nil
        searchSortBeforeShuffle = nil
        searchShuffleSeed = nil
    }

    private static func hasTextQuery(_ query: String) -> Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var sort: LibrarySort {
        get { isSearching ? searchSort ?? .relevance : browseSort }
        set {
            guard newValue != sort else { return }
            if isSearching {
                searchSort = newValue
            } else {
                browseSort = newValue
            }
            scheduleRefresh()
        }
    }

    var availableSorts: [LibrarySort] {
        (isSearching ? [.relevance] : []) + LibrarySort.primary
    }

    func shuffleCaptures() {
        let previousSort = sort
        if previousSort != .shuffle {
            if isSearching {
                searchSortBeforeShuffle = previousSort
            } else {
                browseSortBeforeShuffle = previousSort
            }
        }
        let seed = Int.random(in: 1...Int(Int32.max))
        let nextSeed = seed == shuffleSeed ? seed % Int(Int32.max) + 1 : seed
        if isSearching {
            searchShuffleSeed = nextSeed
        } else {
            browseShuffleSeed = nextSeed
        }
        if previousSort == .shuffle { scheduleRefresh() } else { sort = .shuffle }
    }

    func applySavedShuffle(seed: Int) {
        if isSearching {
            searchShuffleSeed = seed
        } else {
            browseShuffleSeed = seed
        }
        if sort == .shuffle { scheduleRefresh() } else { sort = .shuffle }
    }

    func undoShuffle() {
        guard sort == .shuffle else { return }
        if isSearching {
            sort = searchSortBeforeShuffle ?? .relevance
            searchSortBeforeShuffle = nil
        } else {
            sort = browseSortBeforeShuffle ?? .newest
            browseSortBeforeShuffle = nil
        }
    }
    func resetSortForNavigation() {
        browseSort = .newest
        searchSort = color == nil && isSearching ? .newest : nil
        browseSortBeforeShuffle = nil
        searchSortBeforeShuffle = nil
        scheduleRefresh()
    }

    @Published private(set) var scopeCounts: [String: Int] = [:]
    @Published private(set) var searchKinds: [String] = []
    @Published private(set) var totalCount = 0
    @Published private(set) var overviewRevision = 0
    enum ResultSource { case all, words, meaning }
    @Published var resultSource = ResultSource.all {
        didSet { if oldValue != resultSource { scheduleRefresh() } }
    }
    struct SearchCounts: Decodable { let words: Int; let meaning: Int }
    @Published private(set) var searchCounts: SearchCounts?
    @Published var incomingInbox = false
    @Published var incomingID: String?
    @Published var incomingReceipt: ReceiptSelection?
    @Published private(set) var stackChanges = 0
    @Published var incomingDraft: [String: String]?
    struct FileImportProgress: Equatable {
        let completed: Int
        let total: Int
    }
    @Published private(set) var fileImportProgress: FileImportProgress?
    @Published private(set) var fileImportCompletion: FileImportCompletion?
    private var fileImportTask: Task<Void, Never>?
    private var queuedImports = 0
    @Published var pendingFileDrops = 0
    let aiTagging = CaptureTaggingBatch()
    let chat = ACPClient()

    var libraryChangeBlocker: String? {
        if aiTagging.running { return "Wait for AI tagging to finish." }
        if pendingFileDrops > 0 || queuedImports > 0 { return "Wait for file imports to finish." }
        if let blocker = chat.interruptionBlocker { return blocker }
        if !chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Send or clear your unsent chat message first."
        }
        return nil
    }

    private static let automaticAIKey = "captureTagging.automaticByLibrary"
    var automaticAITaggingEnabled: Bool {
        get {
            let saved = UserDefaults.standard.dictionary(forKey: Self.automaticAIKey)
            return automaticAIProviderIdentity.map { saved?[vault.resolvingSymlinksInPath().path] as? String == $0 } ?? false
        }
        set {
            objectWillChange.send()
            var saved = UserDefaults.standard.dictionary(forKey: Self.automaticAIKey) ?? [:]
            saved[vault.resolvingSymlinksInPath().path] = newValue ? automaticAIProviderIdentity : nil
            UserDefaults.standard.set(saved, forKey: Self.automaticAIKey)
            if !newValue { aiTagging.disableAutomatic() }
        }
    }
    private var automaticAIProviderIdentity: String? {
        guard let provider = CaptureTaggingBatch.provider() else { return nil }
        return "\(provider.preset.rawValue)\n\(provider.endpoint.absoluteString)\n\(provider.model)"
    }
    var presentCaptureReceipt: ((CaptureReceipt?) -> Void)?
    var openSettings: (() -> Void)?
    @Published var error: String?
    @Published private(set) var loading = false
    @Published private(set) var hasMore = false
    @Published private(set) var vault: URL
    private let pageSize = 60
    private var reload: Task<Void, Never>?
    private var nextOffset = 0
    private var orderedPageIDs: [Capture.ID]?
    private var pageDateRange = CaptureDateRange()
    private(set) var generation = 0
    @Published private(set) var captureDateRevision = 0
    private var meaningIDs: [String] = []
    private var reminderTimer: Timer?

    init(vault selectedVault: URL? = nil) {
        let fallback = URL.applicationSupportDirectory.appendingPathComponent("Scrollable/Library")
        let path = ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"]
            ?? UserDefaults.standard.string(forKey: "libraryPath")
        vault = selectedVault ?? path.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? fallback
        if selectedVault == nil {
            reminderTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    func chooseVault() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Open Library"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try switchVault(url) }
        catch { self.error = error.localizedDescription }
    }

    func switchVault(_ url: URL) throws {
        if let blocker = libraryChangeBlocker { throw LibraryFailure(blocker) }
        if vault != url {
            do { try WidgetBridge.shared.clear() }
            catch { throw LibraryFailure("Could not clear widget data: \(error.localizedDescription)") }
            incomingID = nil
            chat.reset()
            resetSortForNavigation()
        }
        presentCaptureReceipt?(nil)
        incomingReceipt = nil
        fileImportProgress = nil
        fileImportCompletion = nil
        aiTagging.reset()
        spaceDragLibrary = UUID()
        vault = url
        UserDefaults.standard.set(url.path, forKey: "libraryPath")
        relatedCaptureFilter = nil
        meaningFilter = nil
        scope = "all"; query = ""; space = nil; spaceFilters = []; area = nil; activeTags = []; author = nil; kind = nil; preference = nil; createdDays = nil; source = nil
        statusFilters = []; absoluteDateRange = nil; createdToday = false; color = nil
        items = []; spaces = []; spaceRows = []; smartSpaces = []; tags = []; areas = []
        scopeCounts = [:]; searchKinds = []; totalCount = 0
        refresh()
    }

    func recordOpen(_ id: String, refreshOrder: Bool = true) async {
        let target = vault
        do {
            _ = try await VaultRPC.call("record_open", ["id": id], vault: target)
            if refreshOrder && vault == target && [.opened, .oldestOpened].contains(sort) { refresh() }
        } catch {
            if vault == target && !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    func refresh() {
        guard reminderTimer != nil else { return }
        scheduleRefresh(delay: false)
        WidgetBridge.shared.refresh(model: self)
    }

    private func scheduleRefresh(delay: Bool = true) {
        generation += 1
        meaningIDs = []
        meaningFilterIDs = []
        reload?.cancel()
        loading = true
        let number = generation
        reload = Task {
            if delay { try? await Task.sleep(nanoseconds: 140_000_000) }
            guard !Task.isCancelled else { return }
            _ = await fetchPage(number: number, append: false)
        }
    }

    @discardableResult
    func loadMore() async -> Bool {
        guard !loading, hasMore, !Task.isCancelled else { return false }
        loading = true
        return await fetchPage(number: generation, append: true)
    }

    var captureFilter: [String: String] {
        var filter = ["scope": scope, "sort": sort.rawValue, "seed": String(shuffleSeed)]
        filter["query"] = query.isEmpty ? nil : query
        filter["meaning"] = meaningFilter
        filter["library_meaning"] = useMeaningInLibrary ? "true" : nil
        filter["like_this"] = relatedCaptureFilter?.id
        filter["like_this_mode"] = relatedCaptureFilter?.mode == .composition ? "composition" : nil
        filter["like_this_references"] = relatedCaptureFilter?.referenceIDs.joined(separator: "\n")
        filter["like_this_exclude_space"] = relatedCaptureFilter?.excludedSpace
        filter["like_this_limit"] = relatedCaptureFilter.map { String($0.imageLimit) }
        filter["color"] = color
        filter["named_color"] = namedColor
        filter["space"] = space
        filter["area"] = area
        filter["author"] = author
        filter["kind"] = kind
        filter["source"] = source
        for flag in statusFilters { filter[flag.rawValue] = "true" }
        filter["preference"] = preference
        filter["created_days"] = createdDays.map(String.init)
        filter["created_today"] = createdToday ? "true" : nil
        filter["created_since"] = absoluteDateRange?.start.map(String.init)
        filter["created_before"] = absoluteDateRange?.end.map(String.init)
        return filter
    }

    var captureArguments: [String: Any] {
        var args: [String: Any] = captureFilter
        if kinds.count > 1 { args["kinds"] = kinds }
        if !spaceFilters.isEmpty { args["spaces"] = spaceFilters }
        if !activeTags.isEmpty { args["tags"] = activeTags }
        args.removeValue(forKey: "meaning")
        if meaningFilter != nil { args["meaning_filter_ids"] = meaningFilterIDs }
        args.removeValue(forKey: "library_meaning")
        for key in args.keys where key.hasPrefix("like_this") { args.removeValue(forKey: key) }
        if relatedCaptureFilter != nil { args["related_ids"] = rankedRelatedIDs }
        args.removeValue(forKey: "created_days")
        args.removeValue(forKey: "created_today")
        if useMeaningInLibrary && Self.hasTextQuery(query) {
            if resultSource != .words && !meaningIDs.isEmpty { args["meaning_ids"] = meaningIDs }
            if resultSource == .meaning { args["meaning_only"] = true }
        }
        args["seed"] = shuffleSeed
        for flag in statusFilters { args[flag.rawValue] = true }
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let rollingStart = createdDays.flatMap { calendar.date(byAdding: .day, value: -$0, to: now) }
        args["created_since"] = absoluteDateRange?.start ?? (createdToday ? today : rollingStart).map { Int($0.timeIntervalSince1970) }
        args["created_before"] = absoluteDateRange?.end ?? (createdToday ? calendar.date(byAdding: .day, value: 1, to: today) : nil).map { Int($0.timeIntervalSince1970) }
        return args
    }

    func overviewFileBytes() async throws -> Int64 {
        var args = captureArguments
        args["created_since"] = pageDateRange.start
        args["created_before"] = pageDateRange.end
        return try JSONDecoder().decode(Int64.self, from: await VaultRPC.call("library_file_bytes", args, vault: vault))
    }

    private func fetchPage(number: Int, append: Bool) async -> Bool {
        let target = vault
        defer { if generation == number { loading = false } }
        var args = captureArguments
        let pageIDs = append ? orderedPageIDs.map { Array($0.dropFirst(nextOffset).prefix(pageSize)) } : nil
        if append {
            args["created_since"] = pageDateRange.start
            args["created_before"] = pageDateRange.end
            args["page_ids"] = pageIDs
        }
        args["limit"] = pageSize
        args["offset"] = append && pageIDs == nil ? nextOffset : 0
        do {
            let decoder = JSONDecoder()
            let rankMeaning = !append && useMeaningInLibrary && Self.hasTextQuery(query)
            if !append, let meaningFilter {
                var search = args
                for key in ["related_ids", "meaning_filter_ids", "meaning_ids", "meaning_only"] {
                    search.removeValue(forKey: key)
                }
                search["query"] = meaningFilter
                let ids = try await libraryMeaningIDs(search, vault: target)
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                args["meaning_filter_ids"] = ids
            }
            if !append, let relatedCaptureFilter {
                let item = try await relatedCapture(relatedCaptureFilter.id, vault: target)
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                let matches: [String]
                var unavailable = Set<String>()
                if let item {
                    do {
                        var imageFilters = args
                        imageFilters["exclude_space"] = relatedCaptureFilter.excludedSpace
                        for key in ["related_ids", "meaning_ids", "meaning_only"] {
                            imageFilters.removeValue(forKey: key)
                        }
                        if rankMeaning, item.kind == "image", item.file != nil {
                            var search = imageFilters
                            search["image_search_anchor"] = item.id
                            let ids = try await libraryMeaningIDs(search, vault: target)
                            guard generation == number, !Task.isCancelled, vault == target else { return false }
                            args["search_ranked_ids"] = ids
                            if resultSource != .words {
                                args["meaning_ids"] = ids
                                imageFilters["meaning_ids"] = ids
                                if resultSource == .meaning { imageFilters["meaning_only"] = true }
                            }
                            args["image_search_anchor"] = item.id
                        }
                        matches = try await SimilarCaptureSearch.matches(for: item, vault: target,
                            threshold: meaningThreshold, mode: relatedCaptureFilter.mode,
                            imageFilters: imageFilters, savedReferences: relatedCaptureFilter.referenceIDs,
                            imageLimit: relatedCaptureFilter.imageLimit).items.map(\.id)
                    } catch is CancellationError {
                        return false
                    } catch let missing as VaultImageSearch.UnavailableReferences {
                        unavailable = missing.ids
                        matches = []
                    } catch {
                        guard generation == number, !Task.isCancelled, vault == target else { return false }
                        self.error = "Could not compare related captures. \(error.localizedDescription)"
                        matches = []
                    }
                } else {
                    unavailable.insert(relatedCaptureFilter.id)
                    matches = []
                }
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                unavailableReferences = unavailable
                relatedAnchorTitle = item?.displayTitle
                args["related_ids"] = matches
            }
            if rankMeaning, args["search_ranked_ids"] == nil {
                let ids = try await libraryMeaningIDs(args, vault: target)
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                args["search_ranked_ids"] = ids
                if resultSource != .words { args["meaning_ids"] = ids }
            }
            if append {
                let page = try decoder.decode([Capture].self, from: await VaultRPC.call("list", args, vault: target))
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                let known = Set(items.map(\.id))
                items.append(contentsOf: page.filter { !known.contains($0.id) })
                nextOffset += pageIDs?.count ?? page.count
                hasMore = nextOffset < totalCount && (pageIDs != nil || page.count == pageSize)
            } else {
                // Keep type chips ready so toggling the search field never reloads the library.
                args["include_search_kinds"] = true
                // Opening a capture writes its history and can move it across an offset boundary.
                args["include_ordered_ids"] = [.opened, .oldestOpened].contains(sort)
                let page = try decoder.decode(LibraryPage.self, from: await VaultRPC.call("library_page", args, vault: target))
                guard generation == number, !Task.isCancelled, vault == target else { return false }
                if relatedCaptureFilter != nil {
                    rankedRelatedIDs = args["related_ids"] as? [String] ?? []
                }
                meaningFilterIDs = args["meaning_filter_ids"] as? [String] ?? []
                meaningIDs = args["search_ranked_ids"] as? [String] ?? []
                pageDateRange = CaptureDateRange(start: args["created_since"] as? Int, end: args["created_before"] as? Int)
                items = page.items
                orderedPageIDs = page.ordered_ids
                nextOffset = items.count
                hasMore = nextOffset < page.total
                totalCount = page.total
                searchCounts = page.search_counts
                scopeCounts = page.counts
                searchKinds = page.search_kinds ?? []
                tags = page.tags
                areas = page.areas
                spaceRows = page.spaces
                smartSpaces = page.smart_views ?? []
                spaces = page.spaces.map(\.name)
                overviewRevision += 1
            }
        } catch {
            guard generation == number, !Task.isCancelled, vault == target else { return false }
            self.error = error.localizedDescription
            return false
        }
        return true
    }

    private func libraryMeaningIDs(_ filters: [String: Any], vault: URL) async throws -> [String] {
        var search = filters
        search["meaning_threshold"] = meaningThreshold
        let ranked = try? await VaultRPC.call("library_meaning_ids", search, vault: vault)
        try Task.checkCancellation()
        return ranked.flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? []
    }

    func quickSearchFilters(_ saved: SmartSpace.Filters, vault: URL) async throws -> [String: Any] {
        let data = try JSONEncoder().encode(saved)
        var filters = try (JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let calendar = Calendar.current
        let now = Date()
        if saved.created_since == nil {
            let start = saved.created_today == true ? calendar.startOfDay(for: now)
                : saved.created_days.flatMap { calendar.date(byAdding: .day, value: -$0, to: now) }
            filters["created_since"] = start.map { Int($0.timeIntervalSince1970) }
        }
        if saved.created_before == nil, saved.created_today == true {
            filters["created_before"] = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))
                .map { Int($0.timeIntervalSince1970) }
        }
        if let meaning = saved.meaning {
            var search = filters
            search["query"] = meaning
            filters["meaning_filter_ids"] = try await libraryMeaningIDs(search, vault: vault)
        }
        return filters
    }

    func rankQuickSearchImages(_ filters: [[String: Any]], query: String, vault: URL) async throws -> [[String: Any]] {
        var ranked = filters
        for (index, filter) in filters.enumerated() {
            guard let id = filter["like_this"] as? String else { continue }
            guard let anchor = try await relatedCapture(id, vault: vault) else {
                throw VaultImageSearch.UnavailableReferences(ids: [id])
            }
            let mode = filter["like_this_mode"] as? String == "composition" ? ImageSimilarityMode.composition : .visual
            var context: [String: Any] = ["quick_search_filters": filters, "quick_search_rank_query": query]
            context["exclude_space"] = filter["like_this_exclude_space"]
            ranked[index]["related_ids"] = try await SimilarCaptureSearch.matches(for: anchor, vault: vault,
                threshold: meaningThreshold, mode: mode, imageFilters: context,
                savedReferences: filter["like_this_references"] as? [String] ?? [],
                imageLimit: filter["like_this_limit"] as? Int ?? 5).items.map(\.id)
        }
        return ranked
    }

    private func relatedCapture(_ id: String, vault: URL) async throws -> Capture? {
        let data = try await VaultRPC.call("list", ["scope": "all", "related_ids": [id], "limit": 1], vault: vault)
        return try JSONDecoder().decode([Capture].self, from: data).first
    }

    func save(_ fields: [String: Any], detectSocial _: Bool = true) {
        Task {
            do {
                try await persistDraft(fields, id: nil)
            }
            catch { self.error = error.localizedDescription }
        }
    }

    func saveFromLink(_ fields: [String: Any]) {
        let target = vault, library = spaceDragLibrary
        Task {
            do {
                if fields["url"] != nil {
                    struct Result: Decodable { let outcome: String; let capture: Capture }
                    let data = try await VaultRPC.call("save_or_organize_link", fields, vault: target)
                    let result = try JSONDecoder().decode(Result.self, from: data)
                    didCapture(result.capture, in: target, library: library, persistent: false,
                               reused: result.outcome == "reused")
                } else {
                    let data = try await VaultRPC.call("save", fields, vault: target)
                    didCapture(data, in: target, library: library)
                }
            } catch {
                if target == vault, library == spaceDragLibrary { self.error = error.localizedDescription }
            }
        }
    }

    func saveNewCapture(_ fields: [String: Any], keepReceipt: Bool = false) async throws -> Bool {
        try await persistDraft(fields, id: nil, keepReceipt: keepReceipt)
        return true
    }

    func persistDraft(_ fields: [String: Any], id: String?, keepReceipt: Bool = false) async throws {
        let target = vault, library = spaceDragLibrary
        var values = fields
        if id == nil, let raw = fields["url"] as? String, let url = URL(string: raw),
           ContentExtraction.isWebURL(url) {
            let kind = (fields["kind"] as? String ?? "link").lowercased()
            if kind == "link", values["file"] == nil, values["attachments"] == nil {
                struct LinkResult: Decodable { let outcome: String; let capture: Capture }
                values.removeValue(forKey: "kind")
                let data = try await VaultRPC.call("save_or_organize_link", values, vault: target)
                let link = try JSONDecoder().decode(LinkResult.self, from: data)
                didCapture(link.capture, in: target, library: library, persistent: keepReceipt, reused: link.outcome == "reused")
                return
            }
        }
        values["id"] = id
        let data = try await VaultRPC.call(id == nil ? "save" : "update", values, vault: target)
        if id == nil { didCapture(data, in: target, library: library, persistent: keepReceipt) }
        else if target == vault { refresh() }
    }

    func didCapture(_ data: Data, in target: URL, library: UUID, persistent: Bool = false, reused: Bool = false, batchIDs: [String] = []) {
        guard let capture = try? JSONDecoder().decode(Capture.self, from: data) else {
            if target == vault, library == spaceDragLibrary { refresh() }
            return
        }
        didCapture(capture, in: target, library: library, persistent: persistent, reused: reused, batchIDs: batchIDs)
    }

    private func didCapture(_ capture: Capture, in target: URL, library: UUID, persistent: Bool, reused: Bool,
                            batchIDs: [String] = [], newIDs: [String]? = nil, importCompletion: FileImportCompletion? = nil) {
        guard target == vault, library == spaceDragLibrary else { return }
        refresh()
        guard !capture.trashed else { return }
        aiTagging.enqueue(newIDs ?? (reused ? [] : [capture.id]), in: self)
        var receipt = CaptureReceipt(
            captureID: capture.id, title: capture.title, detail: CaptureReceipt.detail(for: capture),
            destination: capture.space,
            destinationSpace: capture.space_ids?.first,
            vault: target, library: library, persistent: persistent, reused: reused,
            pinned: capture.favorite, batchIDs: batchIDs.count > 1 ? batchIDs : []
        )
        receipt.importCompletion = importCompletion
        presentCaptureReceipt?(receipt)
    }

    func update(_ id: String, _ fields: [String: Any]) {
        var args = fields; args["id"] = id
        let target = vault
        Task { await perform("update", args, at: target) }
    }

    func changeCaptureMembership(_ id: String, _ value: String, field: String) async -> Bool {
        let target = vault, library = spaceDragLibrary
        do {
            let data = try await VaultRPC.call("update", ["id": id, field: [value]], vault: target)
            let capture = try JSONDecoder().decode(Capture.self, from: data)
            guard spaceDragLibrary == library else { return false }
            if let index = items.firstIndex(where: { $0.id == id }) { items[index] = capture }
            refresh()
            return true
        } catch {
            if spaceDragLibrary == library { self.error = error.localizedDescription }
            return false
        }
    }

    func saveCaptureSource(_ url: URL?, for item: Capture, in target: URL) async throws {
        let current = try JSONDecoder().decode(Capture.self, from: await VaultRPC.call(
            "agent_read", ["id": item.id], vault: target))
        guard !current.trashed, current.url == item.url, let version = current.version else {
            throw LibraryFailure("The capture changed. Close the URL editor and try again.")
        }
        _ = try await VaultRPC.call("agent_update", ["id": item.id, "if_version": version,
            "url": url?.absoluteString as Any? ?? NSNull()], vault: target)
        if target == vault { refresh() }
    }

    func setCaptureDate(_ item: Capture, to date: Date) {
        change("set_capture_date", ["id": item.id, "created_at": Int(date.timeIntervalSince1970),
                                    "if_created_at": item.created_at]) {
            self.captureDateRevision += 1
        }
    }

    func changeLinkCover(_ item: Capture, selection: LinkCoverSource? = nil, useDefault: Bool = false,
                         image: LinkCoverSource? = nil, clearCustom: Bool = false,
                         load: (() async throws -> Data)? = nil) {
        let target = vault, library = spaceDragLibrary
        Task {
            do {
                var images: [LinkCoverSource: Data?] = [:]
                if clearCustom { images.updateValue(nil, forKey: .custom) }
                if let image { images.updateValue(try await load?(), forKey: image) }
                let mode: Any? = useDefault ? NSNull() : selection?.rawValue
                try await saveLinkCover(item, mode: mode, images: images, in: target, library: library)
            } catch {
                if !Task.isCancelled, target == vault, library == spaceDragLibrary {
                    self.error = "Could not change the link cover. " + error.localizedDescription
                }
            }
        }
    }

    private func saveLinkCover(_ item: Capture, mode: Any? = nil, images: [LinkCoverSource: Data?],
                               in target: URL, library: UUID) async throws {
        guard target == vault, library == spaceDragLibrary, let source = item.url else { return }
        try Task.checkCancellation()
        var args: [String: Any] = ["id": item.id, "source_url": source]
        args["mode"] = mode
        let scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("scrollable-link-cover-\(UUID())", isDirectory: true)
        let hasImage = images.values.contains { $0 != nil }
        if hasImage {
            try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
        }
        defer { if hasImage { try? FileManager.default.removeItem(at: scratch) } }
        var inputs: [String: Any] = [:]
        for (role, data) in images {
            if let data {
                let file = scratch.appendingPathComponent(role.rawValue + ".png")
                try data.write(to: file)
                inputs[role.rawValue] = file.path
            } else {
                inputs[role.rawValue] = NSNull()
            }
        }
        if !inputs.isEmpty { args["images"] = inputs }
        _ = try await VaultRPC.call("set_link_cover", args, vault: target)
        if target == vault, library == spaceDragLibrary { refresh() }
    }

    struct SpaceAppearance: Decodable {
        let id: String?
        let name: String
        let color: String?
        let icon: String?
        let area: String?
        let count: Int
        var selector: String { id ?? name }
    }

    func spaceLabel(_ selector: String) -> String { spaceRows.first { $0.selector == selector }?.name ?? selector }

    func spaceMenuLabel(_ row: SpaceAppearance) -> String {
        guard spaceRows.filter({ $0.name.caseInsensitiveCompare(row.name) == .orderedSame }).count > 1 else { return row.name }
        return "\(row.name) — \(row.area.map { $0 + " · " } ?? "")\(row.selector)"
    }

    func addSpace(_ name: String, color: String? = nil, icon: String? = nil) {
        let target = vault
        var args: [String: Any] = ["name": name]
        args["color"] = color
        args["icon"] = icon
        Task { await perform("add_space", args, at: target) }
    }

    func updateSpaceAppearance(_ name: String, color: String?, icon: String?) {
        change("update_space", ["name":name, "color":color as Any? ?? NSNull(), "icon":icon as Any? ?? NSNull()])
    }

    private struct LibraryPage: Decodable {
        let items: [Capture]
        let ordered_ids: [Capture.ID]?
        let spaces: [SpaceAppearance]
        let smart_views: [SmartSpace]?
        let search_kinds: [String]?
        let tags: [String]
        let areas: [String]
        let counts: [String: Int]
        let total: Int
        let search_counts: LibraryModel.SearchCounts?
    }

    func saveSmartSpace(_ id: String?, name: String, filters: SmartSpace.Filters,
                        sidebarColor: String? = nil, saveColor: Bool = false) async throws -> SmartSpace? {
        let target = vault, library = spaceDragLibrary
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(filters))
        var fields: [String: Any] = ["name": name, "filters": encoded]
        fields["id"] = id
        if saveColor { fields["sidebar_color"] = sidebarColor as Any? ?? NSNull() }
        let data = try await VaultRPC.call(id == nil ? "add_smart_view" : "update_smart_view", fields, vault: target)
        guard library == spaceDragLibrary else { return nil }
        let row = try JSONDecoder().decode(SmartSpace.self, from: data)
        if let index = smartSpaces.firstIndex(where: { $0.id == row.id }) { smartSpaces[index] = row }
        else { smartSpaces.append(row) }
        refresh()
        return row
    }

    func deleteSmartSpace(_ id: String) async throws {
        let target = vault, library = spaceDragLibrary
        _ = try await VaultRPC.call("delete_smart_view", ["id": id], vault: target)
        if library == spaceDragLibrary {
            smartSpaces.removeAll { $0.id == id }
            refresh()
        }
    }

    func addArea(_ name: String) { change("add_area", ["name": name]) }
    func deleteArea(_ name: String) { change("delete_area", ["name": name]) }
    func moveSpace(id: String, to area: String?) {
        let target = vault
        let library = spaceDragLibrary
        Task {
            do {
                _ = try await VaultRPC.call("move_space", ["id": id, "area": area as Any? ?? NSNull()], vault: target)
                if library == spaceDragLibrary { refresh() }
            } catch {
                if library == spaceDragLibrary {
                    self.error = error.localizedDescription
                    refresh()
                }
            }
        }
    }
    func renameSpace(_ old: String, _ new: String) {
        change("rename_space", ["name": old, "new_name": new])
    }
    func createTag(_ tag: String) {
        change("create_tag", ["name": tag])
    }
    func deleteSpace(_ name: String) {
        change("delete_space", ["name": name]) {
            if self.space == name { self.space = nil }
        }
    }
    private func change(_ op: String, _ args: [String: Any], completion: (() -> Void)? = nil) {
        let target = vault
        Task {
            do {
                _ = try await VaultRPC.call(op, args, vault: target)
                if target == vault { completion?(); refresh() }
            } catch { self.error = error.localizedDescription }
        }
    }

    private func perform(_ op: String, _ args: [String: Any], at target: URL) async {
        do {
            _ = try await VaultRPC.call(op, args, vault: target)
            if target == vault { refresh() }
        } catch { self.error = error.localizedDescription }
    }

    func importFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.prompt = "Import"
        if panel.runModal() == .OK { importFiles(panel.urls, filePickerSource: true) }
    }

    func dismissFileImportCompletion() {
        fileImportCompletion = nil
    }

    @discardableResult
    func importFiles(_ urls: [URL], inInbox: Bool = false, filePickerSource: Bool = false,
                     providerFailures: Int = 0) -> Task<Void, Never> {
        let target = vault, destination = inInbox ? nil : space, library = spaceDragLibrary
        let format = ImageImportFormat.current
        let previous = fileImportTask
        let total = urls.count + providerFailures
        queuedImports += 1
        let task = Task {
            defer { queuedImports -= 1 }
            await previous?.value
            guard total > 0 else { return }
            let batch = total > 1 || providerFailures > 0
            if batch, library == spaceDragLibrary {
                fileImportCompletion = nil
                fileImportProgress = FileImportProgress(completed: providerFailures, total: total)
            }
            var added = 0
            var reused = 0
            var firstCapture: Capture?
            var batchIDs: [String] = []
            var newIDs: [String] = []
            var seen: Set<String> = []
            var failures: [String] = []
            for (index, url) in urls.enumerated() {
                do {
                    let result = try await Self.importFile(url, at: target, space: destination, inInbox: inInbox,
                                                           filePickerSource: filePickerSource, format: format)
                    if result.reused { reused += 1 } else { added += 1 }
                    if batch {
                        if !result.reused, !result.capture.trashed { newIDs.append(result.capture.id) }
                        if !result.capture.trashed, seen.insert(result.capture.id).inserted {
                            if firstCapture == nil { firstCapture = result.capture }
                            batchIDs.append(result.capture.id)
                        }
                    } else {
                        didCapture(result.capture, in: target, library: library, persistent: false, reused: result.reused)
                    }
                } catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
                if batch, library == spaceDragLibrary {
                    fileImportProgress = FileImportProgress(completed: index + 1 + providerFailures, total: total)
                }
            }
            guard library == spaceDragLibrary else { return }
            if batch {
                let completion = FileImportCompletion(added: added, reused: reused, failed: failures.count + providerFailures)
                fileImportProgress = nil
                fileImportCompletion = completion
                if let firstCapture {
                    didCapture(firstCapture, in: target, library: library, persistent: false, reused: added == 0,
                               batchIDs: batchIDs, newIDs: newIDs, importCompletion: completion)
                } else {
                    refresh()
                }
            }
            if providerFailures == 1 {
                failures.append("Could not read one dropped file.")
            } else if providerFailures > 1 {
                failures.append("Could not read \(providerFailures) dropped files.")
            }
            if !failures.isEmpty { error = failures.joined(separator: "\n") }
        }
        fileImportTask = task
        return task
    }

    private nonisolated static func importFile(_ url: URL, at target: URL, space destination: String?,
                                               inInbox: Bool, filePickerSource: Bool, format: ImageImportFormat)
        async throws -> (capture: Capture, reused: Bool) {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let prepared = await ImageImportFormat.prepare(url, format: format, vault: target)
        defer {
            if let cleanup = prepared.cleanup { try? FileManager.default.removeItem(at: cleanup) }
        }
        var fields = try await ContentExtraction.fields(for: prepared.file, preserveUnsupportedImage: format != .original)
        fields["space"] = destination
        if inInbox { fields["triage"] = "inbox" }
        if prepared.cleanup == nil {
            if filePickerSource { fields["file_picker_source"] = true }
        } else {
            fields["file"] = prepared.file.path
            fields["title"] = url.deletingPathExtension().lastPathComponent
            if let name = ImageImportFormat.validFilename(url.lastPathComponent) {
                fields["original_filename"] = name
                if filePickerSource { fields["source_file_name"] = name }
            }
        }

        guard fields["kind"] as? String == "image" else {
            let data = try await VaultRPC.call("save", fields, vault: target)
            return (try JSONDecoder().decode(Capture.self, from: data), false)
        }
        struct ImageImport: Decodable { let capture: Capture; let outcome: String }
        let data = try await VaultRPC.call("import_image", fields, vault: target)
        let result = try JSONDecoder().decode(ImageImport.self, from: data)
        return (result.capture, result.outcome == "existing")
    }
}

extension LibraryModel {
    func importTemporary(_ url: URL) async {
        // Existing quick captures own disposable files and report failures through the model.
        defer { try? FileManager.default.removeItem(at: url) }
        do { try await importTemporary(url, at: vault, space: space) }
        catch { self.error = error.localizedDescription }
    }

    // The caller owns the file and may retry this fixed destination after a failure.
    func importTemporary(_ url: URL, at target: URL, space destination: String?, persistent: Bool = true,
                         library identity: UUID? = nil) async throws {
        let library = identity ?? spaceDragLibrary
        var fields = try await ContentExtraction.fields(for: url)
        fields["space"] = destination
        let data = try await VaultRPC.call("save", fields, vault: target)
        didCapture(data, in: target, library: library, persistent: persistent)
    }
}
