import AppKit
import SwiftUI

enum SpaceIconStyle: String {
    static let preference = "appearance.spaceIcons"
    case folders, symbols

    func symbol(for saved: String?) -> String {
        guard let saved, !saved.isEmpty,
              NSImage(systemSymbolName: saved, accessibilityDescription: nil) != nil else { return "folder.fill" }
        return saved == "folder" ? "folder.fill" : saved
    }
}

enum StackKeyboardNavigation {
    static func next(in members: [String], current: String, step: Int) -> String? {
        guard let index = members.firstIndex(of: current), !members.isEmpty else { return members.first }
        return members[min(max(index + step, 0), members.count - 1)]
    }
}
import UniformTypeIdentifiers

enum LibraryCardOpening {
    static func opens(on count: Int, modifiers: NSEvent.ModifierFlags) -> Bool {
        let selectionModifiers: NSEvent.ModifierFlags = [.command, .shift, .control, .option]
        return count == 2 && modifiers.intersection(selectionModifiers).isEmpty
    }

    static func opensBeside(modifiers: NSEvent.ModifierFlags) -> Bool {
        modifiers.intersection([.command, .shift, .control, .option]) == .option
    }

    static func fitsBeside(contentWidth: CGFloat) -> Bool { contentWidth >= 750 }
}

enum LibraryLinkOpening: String {
    static let preference = "library.linkOpening"
    case reader, browser

    func browserURL(kind: String, source: String?) -> URL? {
        guard self == .browser, kind == "link", let source, let url = URL(string: source),
              ContentExtraction.isWebURL(url) else { return nil }
        return url
    }
}

@MainActor
struct LibraryView: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    @AppStorage("libraryLayouts") private var savedLayouts = Data()
    @AppStorage("libraryDefaultLayout") private var defaultLayout = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(LinkCoverSource.preference) private var preferredLinkCover = LinkCoverSource.page
    @AppStorage(LinkTitleVisibility.preference) private var linkTitleVisibility = LinkTitleVisibility.automatic
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @Environment(\.displayScale) private var displayScale
    @State private var imageMetadata: [String: LibraryImages.Metadata] = [:]
    @State private var imageMetadataRevision = -1
    private struct WallMetadataRequest: Equatable {
        let paths: [String]
        let revision: Int
    }
    @AppStorage("libraryTileSize") private var tileSize = 155.0
    @AppStorage("libraryTileGap") private var tileGap = 32.0
    @AppStorage("libraryShowNames") private var showNames = true
    @AppStorage("libraryShowJustifiedNames") private var showJustifiedNames = false
    @AppStorage("libraryCompactList") private var compactList = false
    @AppStorage(SpaceIconStyle.preference) private var spaceIcons = SpaceIconStyle.folders
    @AppStorage("libraryShowFileType") private var showFileType = true
    @State private var displaySettings = false
    @State private var sortSettings = false
    @GestureState private var tileMagnification = 1.0
    @State private var showingSearch = false
    @State private var showingReleaseNotes = false
    @State private var searchDraft = ""
    @State private var searchSubmitTask: Task<Void, Never>?
    @State private var textCriteria: [String] = []
    @State private var colorOptionsDraft: String?
    @State private var draftColorOptions: [LibraryColorOption] = []
    @State private var showingCommandBar = false
    @State private var pendingCommand: LibraryCommand?
    @State private var backStack: [HistoryEntry] = []
    @State private var forwardStack: [HistoryEntry] = []
    @FocusState private var searchFocused: Bool
    @FocusState private var resultsFocused: Bool
    @FocusState private var stackMemberFocus: String?
    private enum Directory { case spaces, graph }
    @State private var directory: Directory?
    @State private var showingTagBrowser = false
    @State private var filterBarOverride: Bool?
    @State private var showingFilterType = false
    @State private var showingFilterSpace = false
    @State private var showingFilterTags = false
    @State private var showingAddFilters = false
    @FocusState private var dateCascadeFocused: Bool
    @State private var showingStatusChoices = false
    @State private var showingHasChoices = false
    @State private var showingMeaningFilter = false
    @State private var meaningFilterDraft = ""
    @FocusState private var meaningFilterFocused: Bool
    @State private var collapsedAreas: Set<String> = []
    @State private var targetedSpaceArea: String?
    @State private var peekID: Capture.ID?
    @State private var peekHover = CaptureHover()
    @State private var openAfterPeek: Capture.ID?
    @State private var organization: OrganizationAction?
    @State private var spaceToDelete: String?
    @State private var smartSpaceToDelete: SmartSpace?
    @State private var smartSpaceEditor: SmartSpaceEditor.Draft?
    @State private var smartSpaceID: String?
    @State private var editingDates = false
    @State private var dateCascade: DateCascade?
    @State private var showingFilterColor = false
    @State private var showingAuthorChoices = false
    @State private var showingSourceChoices = false
    @State private var choosingLinkCover = false
    @State private var linkCoverTarget: (capture: Capture, library: UUID)?
    private struct ExternalLinkCover {
        let item: Capture
        let image: URL
        let library: UUID
    }
    @State private var pendingExternalLinkCover: ExternalLinkCover?
    @State private var areaToDelete: String?
    @State private var selection: String?
    @State private var selectedIDs: Set<String> = []
    private struct TaggingTarget: Identifiable {
        let id = UUID()
        let ids: [String]?
        let mode: CaptureTaggingPlan.Mode
    }
    @State private var taggingTarget: TaggingTarget?
    @State private var trashDeletion: TrashDeletion?
    @State private var loadingTrashDeletion = false
    @State private var anchor: String?
    @State private var selectAllTask: Task<Void, Never>?
    @State private var stacks: [String: String] = [:]
    @State private var stackDetails: [StackDetail] = []
    @State private var openStack: StackDetail?
    @State private var stackSelectionOrder: [String] = []
    @State private var stackToTrash: StackDetail?
    @State private var stackToRename: StackDetail?
    @State private var stackName = ""
    @State private var stackRevision = 0
    @State private var bulkBusy = false
    @State private var newSpaceIDs: [String] = []
    @State private var newTagIDs: [String] = []
    @State private var newTag = ""
    @State private var captureToRename: Capture?
    @State private var captureTitle = ""
    @State private var selectingCaptures = false
    @State private var opensBesideLibrary = false
    @State private var libraryContentWidth: CGFloat = 0
    @State private var inspectorVisible: Bool
    private enum InspectorTab: String, CaseIterable {
        case info = "Info"
        case similar = "Similar"
        case chat = "Chat"
    }
    // Only ChatInspector observes streaming messages. Keep the wall independent of token updates.
    @State private var copiedImage: UUID?
    @State private var inspectorTab: InspectorTab = .info
    @State private var detailsCapture: Capture?
    @State private var graphSession = GraphSession()
    @State private var similarityWorkspace: SimilarityWorkspace?
    @State private var similarityCuration = ImageCuration()
    @State private var seededSimilarity: SeededSimilarity?
    @State private var captureDetailsExpanded = true
    @State private var sidebarCollapsed = false
    @AppStorage("librarySidebarWidth") private var sidebarWidth = 220.0
    @AppStorage("libraryInspectorWidth") private var inspectorWidth = 250.0
    @State private var dragStart: Double?
    @State private var inspectorDragStart: Double?
    @State private var createPicker = false
    @State private var editor: CaptureDraft?
    @State private var showingNoteShortcuts = false
    @State private var reader: Capture?
    @State private var readerPageRequest: UUID?
    @State private var nameAction: NameAction?
    @State private var spaceName = ""
    @State private var spaceColor = ""
    @State private var spaceIcon: String?
    @State private var showingSpaceIconPicker = false
    @State private var spaceIconTarget: String?
    @State private var showingLibraryIconPicker = false
    @AppStorage("library.icons") private var libraryIcons = Data()

    init(model: LibraryModel, inspectorVisible: Bool = false) {
        self.model = model
        _inspectorVisible = State(initialValue: inspectorVisible)
    }

    private struct Destination: Equatable {
        var scope = "all"
        var space: String?
        var tags: [String] = []
        var directory: Directory?
        var smartSpaceID: String?
    }

    private struct HistoryEntry {
        let destination: Destination
        let filters: SmartSpace.Filters?
    }

    private var destination: Destination {
        if let smartSpaceID { return Destination(smartSpaceID: smartSpaceID) }
        return Destination(scope: model.scope, space: model.space, tags: model.activeTags, directory: directory)
    }

    private var historyEntry: HistoryEntry {
        HistoryEntry(destination: destination, filters: smartSpaceID == nil ? smartFilters : nil)
    }

    private var selected: Capture? {
        guard selectedIDs.count == 1 else { return nil }
        return model.items.first { $0.id == selection }
    }

    private struct SimilarityWorkspace: Identifiable {
        let id: UUID
        let item: Capture
        var graphSpace: String? = nil
    }

    private struct SimilaritySelection: Equatable {
        let vault: URL
        let ids: [String]
    }

    private struct SeededSimilarity {
        let selection: SimilaritySelection
        let anchor: Capture?
        var error: String? = nil
    }

    private var similaritySelection: SimilaritySelection? {
        guard showsInspectorPane, inspectorTab == .similar, selectedIDs.count > 1 else { return nil }
        return SimilaritySelection(vault: model.vault, ids: orderedStackSelection)
    }

    private var libraryNoteComposer: Bool {
        guard let editor else { return false }
        return editor.kind == "note" && editor.captureID == nil && editor.attachment == nil
    }

    private var selectingTrash: Bool { selectingCaptures && model.scope == "trash" }

    private struct TrashDeletion: Equatable {
        let all: Bool
        let library: UUID
        let generation: Int
        let ids: Set<String>
    }

    private var showStacks: Bool {
        model.scope == "all" && model.activeTags.isEmpty && model.query.isEmpty
            && !hasCaptureFilters
    }

    private struct StackDetail: Decodable, Identifiable {
        let id: String
        let name: String?
        let members: [String]

        var title: String { name ?? "Untitled stack" }
    }

    private var stackCounts: [String: Int] {
        Dictionary(uniqueKeysWithValues: stackDetails.map { ($0.id, $0.members.count) })
    }

    private func visibleIDs(_ ids: [String]) -> [String] {
        guard showStacks else { return ids }
        var seen: Set<String> = []
        return ids.filter { id in
            guard let stack = stacks[id] else { return true }
            return seen.insert(stack).inserted
        }
    }

    private var visibleCaptures: [Capture] {
        guard showStacks, !stacks.isEmpty else { return model.items }
        var seen: Set<String> = []
        return model.items.filter { item in
            guard let stack = stacks[item.id] else { return true }
            return seen.insert(stack).inserted
        }
    }

    private var readerCaptures: [Capture] {
        guard let reader, let openStack, openStack.members.contains(reader.id) else { return visibleCaptures }
        let loaded = Dictionary(model.items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return openStack.members.compactMap { loaded[$0] ?? ($0 == reader.id ? reader : nil) }
    }

    private enum NameAction: Equatable {
        case space, area, rename(String)

        var title: String {
            switch self {
            case .space: return "New Space"
            case .area: return "New Area"
            case .rename: return "Rename Space"
            }
        }
    }

    private struct OrganizationAction: Identifiable {
        let item: Capture
        var batchIDs: [String] = []
        var id: String { item.id }
    }


    private var layout: Binding<LibraryLayout> {
        let viewKey: String
        if let smartSpaceID { viewKey = "smart-space:" + smartSpaceID }
        else if let space = model.space { viewKey = "space:" + space }
        else if model.activeTags.count == 1, let tag = model.activeTags.first { viewKey = "tag:" + tag }
        else { viewKey = "scope:" + model.scope }
        return Binding {
            let values = try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts)
            let selectedLayout = values?[viewKey] ?? LibraryLayout(rawValue: defaultLayout)
            return selectedLayout ?? .masonry
        } set: { layout in
            var values = (try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts)) ?? [:]
            values[viewKey] = layout
            if let encoded = try? JSONEncoder().encode(values) { savedLayouts = encoded }
        }
    }

    private var title: String {
        if directory == .spaces { return "Spaces" }
        if directory == .graph { return "Similarity Graph" }
        if let smartSpaceID, let view = model.smartSpaces.first(where: { $0.id == smartSpaceID }) { return view.name }
        if !model.activeTags.isEmpty { return model.activeTags.map { "#\($0)" }.joined(separator: " ") }
        if let space = model.space { return model.spaceLabel(space) }
        switch model.scope {
        case "favorites": return "Starred"
        case "trash": return "Trash"
        default: return "Library"
        }
    }

    private var librarySurface: Color {
        colorScheme == .dark ? Color(nsColor: .windowBackgroundColor) : Color(white: 0.985)
    }

    private static let workspaceIcon = "square.stack.3d.up.fill"

    private var displayedSidebarWidth: Double {
        // The previous width cap saved 320 points. Bring that legacy width back to the default.
        sidebarWidth == 320 ? 220 : min(280, max(LibraryTitleBar.compactControlsWidth, sidebarWidth))
    }

    private var sidebarRailWidth: CGFloat { sidebarCollapsed ? 56 : displayedSidebarWidth }
    private var sidebarSeparatorWidth: CGFloat { sidebarCollapsed ? 1 / displayScale : 4 }
    private var leadingToolbarClearance: CGFloat { sidebarCollapsed ? LibraryTitleBar.compactControlsWidth - sidebarRailWidth : 0 }
    private var canShowInspectorPane: Bool {
        openStack == nil && !opensBesideLibrary && directory == nil && model.scope != "trash"
    }

    private var showsInspectorPane: Bool { inspectorVisible && canShowInspectorPane }

    private func displayedInspectorWidth(in availableWidth: CGFloat) -> Double {
        min(max(180, availableWidth - 335 - leadingToolbarClearance), min(440, max(180, inspectorWidth)))
    }

    var body: some View {
        libraryContent
            .onReceive(NotificationCenter.default.publisher(for: ACPConfiguration.didChangeNotification)) { _ in model.chat.reset(keepingDraft: true) }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in model.chat.shutdown() }
            .onAppear { model.chat.libraryWindowOpen = true }
            .onDisappear { model.chat.libraryWindowOpen = false }
            .onReceive(NotificationCenter.default.publisher(for: ImageClipboard.copied)) { note in
                if note.object as? LibraryModel === model { copiedImage = UUID() }
            }
            .overlay(alignment: .bottom) {
                if let event = copiedImage {
                    Label("Image copied", systemImage: "checkmark.circle.fill")
                        .font(.callout.weight(.medium)).padding(.horizontal, 14).padding(.vertical, 9)
                        .background { FrostedSurface(Capsule()) }
                        .padding(.bottom, 62).allowsHitTesting(false)
                        .transition(panelTransition)
                        .task(id: event) {
                            try? await Task.sleep(for: .seconds(1.3))
                            if copiedImage == event { copiedImage = nil }
                        }
                }
            }
            .animation(panelAnimation, value: copiedImage)
            .sheet(item: $detailsCapture) { original in captureDetails(original) }
            .sheet(item: $taggingTarget) { target in
                CaptureTaggingConfirmation(ids: target.ids, mode: target.mode, library: model, batch: model.aiTagging)
            }

            .sheet(item: $similarityWorkspace) { workspace in
                if workspace.id == model.spaceDragLibrary {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text("Similar to \(workspace.item.displayTitle)").font(.headline).lineLimit(1)
                            Spacer()
                            Button("Done") { similarityWorkspace = nil }.keyboardShortcut(.cancelAction)
                        }
                        .padding(14)
                        Divider()
                        similarityResults(workspace.item, expanded: true)
                    }
                    .frame(minWidth: 660, idealWidth: 920, minHeight: 440, idealHeight: 650)
                }
            }
            .task(id: similaritySelection) {
                if let request = similaritySelection { await seedSimilarity(request) }
            }
            .sheet(isPresented: $showingReleaseNotes) { ReleaseNotesView() }
            .overlayPreferenceValue(SidebarTagsAnchor.self, sidebarTagsOverlay)
            .disabled(showingNoteShortcuts)
            .accessibilityHidden(showingNoteShortcuts)
            .overlay {
                if showingNoteShortcuts {
                    ZStack {
                        Color.black.opacity(0.18).ignoresSafeArea()
                            .onTapGesture { showingNoteShortcuts = false }
                            .accessibilityHidden(true)
                        NoteShortcutHelp { showingNoteShortcuts = false }
                    }
                }
            }
            .alert("Load External Page Image?", isPresented: externalCoverPresented,
                   presenting: pendingExternalLinkCover, actions: externalCoverActions,
                   message: externalCoverMessage)
    }

    private var libraryLayout: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Color.clear.frame(height: LibraryTitleBar.height).accessibilityHidden(true)
                sidebar
            }
            .frame(width: sidebarRailWidth)
            .padding(.trailing, sidebarSeparatorWidth)
            .background { SidebarSurface() }
            .overlay(alignment: .trailing) {
                if sidebarCollapsed {
                    Color(nsColor: .separatorColor).frame(width: sidebarSeparatorWidth)
                        .padding(.top, LibraryTitleBar.height)
                } else {
                    Color.clear.frame(width: sidebarSeparatorWidth)
                        .overlay(alignment: .trailing) { Color(nsColor: .separatorColor).frame(width: 1 / displayScale) }
                        .overlay {
                            Color.clear.frame(width: 10).contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("Library Scene"))
                                    .onChanged { value in
                                        if dragStart == nil { dragStart = displayedSidebarWidth }
                                        sidebarWidth = min(280, max(LibraryTitleBar.compactControlsWidth, (dragStart ?? 220) + value.translation.width))
                                    }.onEnded { _ in dragStart = nil })
                                .onTapGesture(count: 2) { sidebarWidth = 220 }
                        }
                        .accessibilityLabel("Resize sidebar")
                        .accessibilityValue("\(Int(displayedSidebarWidth)) points")
                        .accessibilityAction(named: Text("Reset sidebar width")) { sidebarWidth = 220 }
                        .accessibilityAdjustableAction { direction in
                            sidebarWidth = min(280, max(LibraryTitleBar.compactControlsWidth, displayedSidebarWidth + (direction == .increment ? 10 : -10)))
                        }
                }
            }
            if let draft = editor {
                VStack(spacing: 0) {
                    CaptureEditor(draft: draft, spaces: model.spaceRows,
                                  libraryComposer: libraryNoteComposer,
                                  leadingToolbarClearance: leadingToolbarClearance,
                                  showNoteShortcuts: { showingNoteShortcuts = true },
                                  close: {
                        if let attachment = draft.attachment {
                            do { try attachment.discard() }
                            catch let error as CocoaError where error.code == .fileNoSuchFile {}
                            catch { model.error = "Could not remove the staged attachment. \(error.localizedDescription)"; return }
                        }
                        editor = nil
                    }) { fields in
                        guard draft.library == nil || model.spaceDragLibrary == draft.library else {
                            throw LibraryFailure("The active library changed. Reopen the draft before saving.")
                        }
                        var fields = fields
                        if let attachment = draft.attachment {
                            fields["file"] = try SharedAttachment.resolve(attachment.id).file.path
                        }
                        if draft.captureID == nil {
                            return try await model.saveNewCapture(fields)
                        }
                        try await model.persistDraft(fields, id: draft.captureID)
                        return true
                    }
                    .id(draft.id)
                    .padding(.top, libraryNoteComposer ? 0 : LibraryTitleBar.height)
                    taskStatus
                }
                .background(librarySurface)
            } else if let reader {
                let captures = readerCaptures
                VStack(spacing: 0) {
                    CaptureReader(item: reader, onNavigate: stepReader, navigationItems: captures,
                                  mainPane: .init(back: closeReader, clearance: leadingToolbarClearance,
                                                  loading: readerPageRequest != nil,
                                                  graphOrder: directory == .graph ? graphSession.readerOrder : nil),
                                  nextPage: canLoadReaderPage(reader.id, in: captures)
                                      ? { loadReaderPage(after: reader.id) } : nil)
                    taskStatus
                }
                .background(librarySurface)
            } else if directory == .graph {
                VStack(spacing: 0) {
                    CaptureGraph(model: model, session: graphSession, leadingClearance: leadingToolbarClearance,
                                 openCapture: { model.incomingID = $0 }, similar: showGraphSimilar)
                        .id(model.spaceDragLibrary)
                    taskStatus
                }
                .background(librarySurface)
            } else {
            GeometryReader { geometry in
            HStack(spacing: 0) {
            HSplitView {
                GeometryReader { pane in
                    Group {
                        if directory == .spaces {
                            spacesDirectory
                        } else {
                            ScrollViewReader { scroll in
                                results(width: pane.size.width)
                                    .onChange(of: selection, initial: true) { _, id in
                                        if let id, layout.wrappedValue == .grid || layout.wrappedValue == .list {
                                            scroll.scrollTo(id)
                                        }
                                    }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .safeAreaInset(edge: .top, spacing: 0) { header }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        VStack(spacing: 0) {
                            taskStatus
                            if directory != .spaces {
                                resultsToolbar
                                    .frame(maxWidth: .infinity)
                                    .background { ScrollEdgeFade(color: librarySurface, edge: .bottom) }
                            }
                        }
                    }
                }
                .frame(minWidth: showsInspectorPane ? 280 : 330)
                .background(librarySurface)
                // AppKit split panes inherit the titlebar inset separately from the library root.
                .ignoresSafeArea(.container, edges: .top)
                if let openStack {
                    stackPane(openStack)
                        .frame(minWidth: 280, idealWidth: 400)
                        .ignoresSafeArea(.container, edges: .top)
                } else if opensBesideLibrary,
                          LibraryCardOpening.fitsBeside(contentWidth: geometry.size.width),
                          let selected {
                    VStack(spacing: 0) {
                        HStack {
                            Button("Close Beside", systemImage: "xmark") {
                                closeBeside()
                            }
                            .keyboardShortcut(.cancelAction)
                            Button("Open Capture", systemImage: "arrow.up.left.and.arrow.down.right") { reader = selected }
                            Spacer()
                            Menu { itemActions(selected) } label: { Label("Capture Actions", systemImage: "ellipsis.circle") }
                                .menuStyle(.borderlessButton).fixedSize()
                        }
                        .labelStyle(.iconOnly).buttonStyle(FrostedIconButtonStyle())
                        .padding(.horizontal, 14).frame(height: LibraryTitleBar.height)
                        Divider()
                        CaptureReader(item: selected, onNavigate: { selectOnly($0) }).id(selected.id)
                    }
                    .frame(minWidth: 320, idealWidth: min(640, geometry.size.width - 330))
                    .ignoresSafeArea(.container, edges: .top)
                }
            }
            if showsInspectorPane {
                HStack(spacing: 0) {
                    inspectorPane(width: displayedInspectorWidth(in: geometry.size.width))
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(reduceMotion ? .identity : .move(edge: .trailing).combined(with: .opacity))
            }
            }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
                libraryContentWidth = width
                if opensBesideLibrary && !LibraryCardOpening.fitsBeside(contentWidth: width) {
                    opensBesideLibrary = false
                    reader = selected
                }
            }
            }
        }
    }

    private var libraryChrome: some View {
        libraryLayout
        .focusedSceneValue(\.libraryGo, editor == nil && reader == nil && organization == nil ? goActions : nil)
        .overlayPreferenceValue(AddFilterAnchor.self, filterOverlay)
        .overlay(alignment: .topLeading) {
            sidebarControls
                .padding(.leading, LibraryTitleBar.sidebarControlsLeading)
                .padding(.trailing, 6)
                .frame(width: sidebarCollapsed ? LibraryTitleBar.compactControlsWidth : sidebarRailWidth,
                       height: LibraryTitleBar.height)
                .background(alignment: .leading) {
                    if sidebarCollapsed { librarySurface.frame(width: LibraryTitleBar.sidebarControlsLeading) }
                }
        }
        .coordinateSpace(name: "Library Scene")
        .ignoresSafeArea(.container, edges: .top)
    }

    private var libraryContent: some View {
        libraryChrome
        .sheet(isPresented: $showingCommandBar, onDismiss: runPendingCommand) {
            LibraryCommandBar(scopeTitle: title, run: deferCommand, cancel: { showingCommandBar = false })
        }
        .sheet(isPresented: peekPresented, onDismiss: finishPeek) { peekSheet }
        .alert("Rename Stack", isPresented: Binding(
            get: { stackToRename != nil }, set: { if !$0 { stackToRename = nil } }
        ), presenting: stackToRename) { stack in
            TextField("Optional name", text: $stackName)
            Button("Save") { mutate("rename_stack", ["stack": stack.id, "name": stackName]) }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete Stack and Trash Its Captures?", isPresented: Binding(
            get: { stackToTrash != nil }, set: { if !$0 { stackToTrash = nil } }
        ), titleVisibility: .visible, presenting: stackToTrash) { stack in
            Button("Delete Stack and Trash Captures", role: .destructive) {
                mutate("delete_stack", ["stack": stack.id, "trash_items": true])
            }
        } message: { stack in
            Text("All \(stack.members.count) captures in this stack will move to Trash.")
        }
        .modifier(NewSpaceForCaptures(ids: $newSpaceIDs) { ids, name in
            organize("add_space", ids: ids, name: name)
        })
        .alert("Add Tag", isPresented: Binding(
            get: { !newTagIDs.isEmpty }, set: { if !$0 { newTagIDs = [] } }
        )) {
            TextField("Tag", text: $newTag)
            Button("Cancel", role: .cancel) {}
            Button("Add") { organize("add_tag", ids: newTagIDs, name: newTag) }
                .disabled(newTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .alert("Rename Capture", isPresented: Binding(
            get: { captureToRename != nil }, set: { if !$0 { captureToRename = nil } }
        ), presenting: captureToRename) { item in
            TextField("Title", text: $captureTitle)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.update(item.id, ["title": captureTitle]) }
                .disabled(captureTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(item: $organization) { action in
            if !action.batchIDs.isEmpty {
                SpaceAssignment(spaces: model.spaceRows, selected: [], additive: true) { spaces in
                    mutate("bulk_organize", ["action": "add_spaces", "ids": action.batchIDs, "spaces": spaces])
                }
            } else {
                SpaceAssignment(spaces: model.spaceRows, selected: action.item.space_ids ?? action.item.spaces) { spaces in
                    if action.item.triage == "inbox", !spaces.isEmpty {
                        triage(action.item, ["spaces": spaces, "triage": "archive", "due_at": NSNull()])
                    } else {
                        model.update(action.item.id, ["spaces": spaces])
                    }
                }
            }
        }
        .alert(nameAction?.title ?? "Name", isPresented: Binding(
            get: { nameAction != nil && nameAction != .space }, set: { if !$0 { nameAction = nil } }
        )) {
            TextField("Name", text: $spaceName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = spaceName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                switch nameAction {
                case .space: break
                case .area: model.addArea(name)
                case let .rename(old): if name != old { model.renameSpace(old, name) }
                case nil: break
                }
            }
        }
        .confirmationDialog("Delete Area?", isPresented: Binding(
            get: { areaToDelete != nil }, set: { if !$0 { areaToDelete = nil } }
        ), titleVisibility: .visible, presenting: areaToDelete) { area in
            Button("Delete Area", role: .destructive) {
                model.deleteArea(area)
                collapsedAreas.remove(area)
            }
        } message: { area in
            Text("Spaces in “\(area)” will move to the top level. Their captures stay in the library.")
        }
        .confirmationDialog("Delete Space?", isPresented: Binding(
            get: { spaceToDelete != nil }, set: { if !$0 { spaceToDelete = nil } }
        ), titleVisibility: .visible, presenting: spaceToDelete) { space in
            Button("Delete Space", role: .destructive) {
                if model.space == space { navigate("all") }
                model.deleteSpace(space)
            }
        } message: { space in
            Text("Delete “\(model.spaceLabel(space))” and remove it from its captures?")
        }
        .sheet(item: $smartSpaceEditor) { draft in
            SmartSpaceEditor(draft: draft, model: model, onSave: showSavedSmartSpace)
        }
        .fileImporter(isPresented: $choosingLinkCover, allowedContentTypes: [.png, .jpeg, .tiff, .heic]) { result in
            guard let target = linkCoverTarget else { return }
            linkCoverTarget = nil
            guard target.library == model.spaceDragLibrary else { return }
            switch result {
            case .success(let file):
                model.changeLinkCover(target.capture, image: .custom) { try await LinkCoverSource.upload(file) }
            case .failure(let error):
                model.error = error.localizedDescription
            }
        }
        .confirmationDialog("Delete Smart Space?", isPresented: Binding(
            get: { smartSpaceToDelete != nil }, set: { if !$0 { smartSpaceToDelete = nil } }
        ), titleVisibility: .visible, presenting: smartSpaceToDelete) { view in
            Button("Delete Smart Space", role: .destructive) {
                let library = model.spaceDragLibrary
                Task {
                    do {
                        try await model.deleteSmartSpace(view.id)
                        guard model.spaceDragLibrary == library else { return }
                        backStack.removeAll { $0.destination.smartSpaceID == view.id }
                        forwardStack.removeAll { $0.destination.smartSpaceID == view.id }
                        if smartSpaceID == view.id { show(Destination()) }
                    } catch {
                        if model.spaceDragLibrary == library { model.error = error.localizedDescription }
                    }
                }
            }
        } message: { view in
            Text("Delete the saved view “\(view.name)”? Its captures stay in the library.")
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScrollableNewCapture"))) { notification in
            if let fields = notification.object as? [String: String] {
                newCapture(prefill: fields)
            } else if editor == nil { createPicker = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScrollableSearch"))) { _ in
            showingSearch = true
            searchFocused = true
        }
        .onChange(of: model.incomingDraft, initial: true) { _, _ in reviewIncomingCapture() }
        .onChange(of: editor?.id) { _, _ in
            reviewIncomingCapture()
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("ScrollableReviewShare"))) { _ in
            reviewIncomingCapture()
        }
        .onAppear { reviewIncomingCapture() }
        .onChange(of: model.incomingInbox, initial: true) { _, requested in
            guard requested else { return }
            model.incomingInbox = false
            openDestination("Library")
        }
        .onChange(of: model.incomingID, initial: true) { _, id in
            guard let id else { return }
            let vault = model.vault
            Task {
                do {
                    let data = try await VaultRPC.call("read", ["id": id], vault: vault)
                    guard model.vault == vault, model.incomingID == id else { return }
                    reader = try JSONDecoder().decode(Capture.self, from: data)
                } catch {
                    guard model.vault == vault, model.incomingID == id else { return }
                    model.error = error.localizedDescription
                }
                if model.incomingID == id { model.incomingID = nil }
            }
        }
        .onChange(of: model.incomingReceipt, initial: true) { _, receipt in
            guard let receipt, model.spaceDragLibrary == receipt.library else { return }
            if let space = receipt.space {
                navigate("all", space: space)
            } else {
                navigate("all")
            }
            model.query = ""
            model.meaningFilter = nil
            textCriteria = []
            closeSearch()
            model.color = nil
            model.namedColor = nil
            model.kind = nil
            model.area = nil
            model.preference = nil
            model.createdDays = nil
            model.createdToday = false
            model.absoluteDateRange = nil
            model.source = nil
            model.statusFilters = []
            Task { @MainActor in
                await Task.yield()
                guard model.incomingReceipt == receipt, model.spaceDragLibrary == receipt.library else { return }
                selectAllTask?.cancel()
                selectedIDs = Set(receipt.ids)
                stackSelectionOrder = receipt.ids
                selection = receipt.ids.last
                anchor = selection
                resultsFocused = true
                model.incomingReceipt = nil
            }
        }
        .task(id: model.vault) { await loadStacks() }
        .task(id: model.stackChanges) {
            if model.stackChanges > 0 { await loadStacks() }
        }
        .onChange(of: model.captureFilter) { _, _ in
            resetCaptureSelection()
        }
        .onChange(of: model.kinds) { _, _ in resetCaptureSelection() }
        .onChange(of: model.spaceFilters) { _, _ in resetCaptureSelection() }
        .onChange(of: model.activeTags) { _, _ in resetCaptureSelection() }
        .onChange(of: selected?.id) { _, id in
            if id == nil { opensBesideLibrary = false }
            similarityCuration = ImageCuration()
        }
        .onChange(of: selectedIDs) { _, ids in
            if let seededSimilarity, Set(seededSimilarity.selection.ids) != ids {
                self.seededSimilarity = nil
            }
            if ids.count > 1, showsInspectorPane, inspectorTab != .chat { inspectorTab = .similar }
        }
        .onChange(of: model.vault) { _, _ in
            graphSession = GraphSession()
            peekHover.id = nil
            clearTextCriteria()
            closeSearch()
            clearRelatedResults()
            areaToDelete = nil
            spaceToDelete = nil
            stacks = [:]
            stackDetails = []
            openStack = nil
            opensBesideLibrary = false
            detailsCapture = nil
            taggingTarget = nil
            stackSelectionOrder = []
            showingLibraryIconPicker = false
            showingSpaceIconPicker = false
            spaceIconTarget = nil
            seededSimilarity = nil
            similarityWorkspace = nil
            similarityCuration = ImageCuration()
            stackToTrash = nil
            stackToRename = nil
            imageMetadata = [:]
            pendingExternalLinkCover = nil
            reader = nil
            newTagIDs = []
            newSpaceIDs = []
            captureToRename = nil
            selectingCaptures = false
            showingTagBrowser = false
            filterBarOverride = nil
            showingFilterType = false
            showingFilterSpace = false
            showingFilterTags = false
            closeAddFilters()
            showingMeaningFilter = false
            smartSpaceID = nil
            smartSpaceEditor = nil
            smartSpaceToDelete = nil
            editingDates = false
            showingFilterColor = false
            selectOnly(nil)
            directory = nil
            backStack.removeAll()
            forwardStack.removeAll()
        }
    }

    private var peekPresented: Binding<Bool> {
        Binding(get: { peekID != nil }, set: { if !$0 { selectPeek(nil) } })
    }

    private var peekSheet: some View {
        let captures = visibleCaptures
        let nextPage: (() -> Void)?
        if let id = peekID, canLoadReaderPage(id, in: captures, peeking: true) {
            nextPage = { loadReaderPage(after: id, peeking: true) }
        } else {
            nextPage = nil
        }
        return LibraryPeek(items: captures, selection: Binding(get: { peekID }, set: { selectPeek($0) }),
                           nextPage: nextPage) { id in
            openAfterPeek = id
            selectPeek(nil)
        }
    }

    private func filterOverlay(_ anchor: Anchor<CGRect>?) -> some View {
            GeometryReader { geometry in
                if showingAddFilters, let anchor {
                    let button = geometry[anchor]
                    let width: CGFloat = showingAuthorChoices || showingSourceChoices ? 220 + LibraryFilterPicker.width + 6 : 220
                    Color.clear.contentShape(Rectangle()).onTapGesture(perform: closeAddFilters)
                        .accessibilityHidden(true)
                    let x = max(6, min(button.minX, geometry.size.width - width - 6))
                    let y = button.maxY + 4
                    addFilterPanels.transition(panelTransition).offset(x: x, y: y)
                    if let dateCascade {
                        let layout = DateCascade.Layout(menuX: x, menuY: y, hasSource: model.source == nil,
                                                        size: geometry.size)
                        dateCascadeChoices
                            .offset(x: layout.periods.x, y: layout.periods.y)
                            .focusable()
                            .focused($dateCascadeFocused)
                            .focusEffectDisabled()
                            .onAppear { dateCascadeFocused = true }
                            .onKeyPress(.escape) {
                                if self.dateCascade == .calendar { self.dateCascade = .periods }
                                else { closeAddFilters() }
                                return .handled
                            }
                        if dateCascade == .calendar {
                            LibraryDatePicker(cancel: { self.dateCascade = .periods }) { range in
                                applyDateFilter(range)
                                closeAddFilters()
                            }
                            .modifier(AddFilterPanelStyle())
                            .offset(x: layout.calendar.x, y: layout.calendar.y)
                        }
                    }
                }
            }
            .animation(panelAnimation, value: showingAddFilters)
            .animation(panelAnimation, value: dateCascade)
    }

    private var sidebarControls: some View {
        HStack(spacing: 0) {
            Button {
                closeTagBrowser()
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    sidebarCollapsed.toggle()
                }
            } label: {
                libraryToolbarLabel(sidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar", systemImage: "sidebar.left")
            }
            .keyboardShortcut(shortcuts.keyboardShortcut(for: .toggleSidebar))
            .help(sidebarCollapsed ? "Expand Sidebar" : "Collapse Sidebar")
            .modifier(LibraryToolbarCapsule(height: 30))

            Spacer(minLength: 0)
            if reader == nil && editor == nil {
                historyControls.disabled(organization != nil)
                    .modifier(LibraryToolbarCapsule(height: 30))
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(LibraryPressStyle())
        .foregroundStyle(.secondary)
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            destination("Create", icon: "plus", active: createPicker) { createPicker = true }
                .padding(.leading, 8).padding(.trailing, 4)
                .popover(isPresented: $createPicker, arrowEdge: .trailing) { capturePicker }
            sidebarDestinations
            Divider().padding(.trailing, sidebarCollapsed ? 0 : -4)
            workspaceControls
        }
    }

    private var sidebarDestinations: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                destination("Library", icon: "tray.full", active: smartSpaceID == nil && directory == nil && model.scope == "all" && model.space == nil && model.activeTags.isEmpty, count: model.scopeCounts["all"]) { navigate("all") }
                destination("Starred", icon: "bookmark.fill", active: smartSpaceID == nil && model.scope == "favorites", count: model.scopeCounts["favorites"]) { navigate("favorites") }
                destination("Tags", icon: "tag.fill", active: !model.activeTags.isEmpty, count: model.tags.count) {
                    toggleTagBrowser()
                }
                .anchorPreference(key: SidebarTagsAnchor.self, value: .bounds) { $0 }
                destination("Similarity Graph", icon: "point.3.connected.trianglepath.dotted",
                            active: directory == .graph) { openDestination("Similarity Graph") }
                destination("Trash", icon: "trash", active: smartSpaceID == nil && model.scope == "trash", count: model.scopeCounts["trash"]) { navigate("trash") }

                HStack {
                    if !sidebarCollapsed {
                        Text("Spaces")
                        Spacer()
                    }
                    Menu {
                        Button("New Space") { editName(.space) }
                    } label: {
                        Label("Add Space", systemImage: sidebarCollapsed ? "folder.badge.plus" : "plus")
                    }
                    .labelStyle(.iconOnly)
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                    .help("Add Space")
                }
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .padding(.top, 9)
                .padding(.bottom, 4)
                if !sidebarCollapsed && model.spaces.isEmpty && model.smartSpaces.isEmpty && model.areas.isEmpty {
                    VStack(spacing: 10) {
                        Text("No spaces yet").foregroundStyle(.secondary)
                        Button { editName(.space) } label: { Label("New space", systemImage: "plus") }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 32)
                }
                ForEach(model.spaceRows.filter { sidebarCollapsed || $0.area == nil }, id: \.selector) { space in
                    spaceRow(space, sidebar: true)
                }
                ForEach(model.smartSpaces) { view in
                    smartSpaceRow(view)
                }
                ForEach(sidebarCollapsed ? [] : model.areas, id: \.self) { area in
                    DisclosureGroup(isExpanded: Binding(
                        get: { !collapsedAreas.contains(area) },
                        set: { expanded in
                            if expanded { collapsedAreas.remove(area) }
                            else { collapsedAreas.insert(area) }
                        }
                    )) {
                        ForEach(model.spaceRows.filter { $0.area == area }, id: \.selector) { space in
                            spaceRow(space, sidebar: true)
                        }
                    } label: {
                        Text(area)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                            .contextMenu {
                                Button("Delete Area…", role: .destructive) { areaToDelete = area }
                            }
                            .background(targetedSpaceArea == area ? Color.accentColor.opacity(0.15) : .clear,
                                        in: RoundedRectangle(cornerRadius: 5))
                            .onDrop(of: [LibrarySpaceDrag.type], isTargeted: Binding(
                                get: { targetedSpaceArea == area },
                                set: { targeted in
                                    if targeted { targetedSpaceArea = area }
                                    else if targetedSpaceArea == area { targetedSpaceArea = nil }
                                }
                            )) { providers in
                                guard providers.count == 1, let provider = providers.first else { return false }
                                provider.loadDataRepresentation(forTypeIdentifier: LibrarySpaceDrag.type.identifier) { data, _ in
                                    guard let data else { return }
                                    Task { @MainActor in _ = LibrarySpaceDrag.move(data, area: area, model: model) }
                                }
                                return true
                            }
                    }
                    .padding(.horizontal, 8)
                }

            }
            .padding(.top, 4)
            .padding(.bottom, 8)
            .padding(.leading, 8)
            .padding(.trailing, 4)
        }
    }

    private var workspaceControls: some View {
        let layout = sidebarCollapsed ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 2))
        return layout {
            Menu {
                Button("Show Library Folder") {
                    NSWorkspace.shared.activateFileViewerSelecting([model.vault])
                }
                Button("Open Library Folder…", action: model.chooseVault)
                Button("Choose Library Icon…", systemImage: "square.grid.2x2") { showingLibraryIconPicker = true }
                Divider()
                Button("Import Files…", action: model.importFiles)
                Divider()
                Button("What's new") { showingReleaseNotes = true }
            } label: {
                let name = model.vault.lastPathComponent
                destinationLabel(name == "Library" ? "Palette" : name,
                                 icon: libraryIcon.wrappedValue ?? Self.workspaceIcon, active: false,
                                 trailingInset: 0) { EmptyView() }
            }
            .menuStyle(.button)
            .buttonStyle(LibraryPressStyle())
            .menuIndicator(.hidden)
            .help("Workspace · \(model.vault.lastPathComponent)")
            .accessibilityLabel("Workspace · \(model.vault.lastPathComponent)")
            Button { model.openSettings?() } label: {
                Label("Settings", systemImage: "gearshape").labelStyle(.iconOnly)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Settings")
            .modifier(LibraryToolbarCapsule(height: 30))
        }
        .sheet(isPresented: Binding(get: { nameAction == .space }, set: { if !$0 { nameAction = nil } })) {
            NewLibrarySpaceSheet(name: $spaceName, color: $spaceColor, icon: $spaceIcon) { name, color, icon in
                model.addSpace(name, color: color, icon: icon)
                nameAction = nil
            }
        }
        .sheet(isPresented: $showingLibraryIconPicker) {
            LibraryIconSheet(title: "Library Icon", defaultIcon: Self.workspaceIcon, selection: libraryIcon)
        }
        .sheet(isPresented: $showingSpaceIconPicker) {
            LibraryIconSheet(title: "Space Icon", defaultIcon: "folder.fill", selection: Binding(
                get: { model.spaceRows.first { $0.selector == spaceIconTarget }?.icon },
                set: { icon in
                    guard let current = model.spaceRows.first(where: { $0.selector == spaceIconTarget }) else { return }
                    model.updateSpaceAppearance(current.selector, color: current.color, icon: icon)
                }
            ))
        }
        .padding(.leading, 8)
        .padding(.trailing, 4)
        .frame(maxWidth: .infinity)
        .frame(height: sidebarCollapsed ? 68 : 52)
    }

    private func destination(_ name: String, icon: String, active: Bool, count: Int? = nil, iconColor: Color? = nil, action: @escaping () -> Void) -> some View {
        let selectedFill = colorScheme == .dark ? Color.primary.opacity(0.14) : Color.primary.opacity(0.075)
        return Button(action: action) {
            destinationLabel(name, icon: icon, active: active, iconColor: iconColor) {
                if let count, count > 0 {
                    Text(count.formatted()).font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .background(active ? selectedFill : .clear, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(LibraryPressStyle())
        .accessibilityLabel(name)
        .help(name)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func destinationLabel<Trailing: View>(_ name: String, icon: String, active: Bool, iconColor: Color? = nil,
                                                  trailingInset: CGFloat = 13, @ViewBuilder trailing: () -> Trailing) -> some View {
        let mutedIcon = colorScheme == .dark ? Color.secondary : Color(white: 119.0 / 255)
        let idleLabel = colorScheme == .dark ? Color.secondary : Color(white: 99.0 / 255)
        return HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 16))
                .foregroundStyle(iconColor ?? (active ? Color.primary : mutedIcon))
                .frame(width: 19)
                .accessibilityHidden(true)
            if !sidebarCollapsed {
                Text(name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(active ? Color.primary : idleLabel)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 2)
                trailing()
            }
        }
        .padding(.leading, sidebarCollapsed ? 0 : 9)
        .padding(.trailing, sidebarCollapsed ? 0 : trailingInset)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .contentShape(Rectangle())
    }

    private func spaceRow(_ appearance: LibraryModel.SpaceAppearance, sidebar: Bool = false) -> some View {
        let id = appearance.id
        let space = appearance.selector
        let library = model.spaceDragLibrary
        let row = destination(model.spaceMenuLabel(appearance), icon: spaceIcons.symbol(for: appearance.icon),
                              active: model.space == space, count: appearance.count,
                              iconColor: spaceIcons == .folders ? spaceTint(appearance.color) : nil) { navigate("all", space: space) }
            .contextMenu {
                if let id {
                    Button("Copy Space ID", systemImage: "doc.on.doc") {
                        guard model.spaceDragLibrary == library else { return }
                        let clipboard = NSPasteboard.general
                        clipboard.clearContents()
                        if !clipboard.setString(id, forType: .string) {
                            model.error = "Could not copy the Space ID."
                        }
                    }
                    Divider()
                }
                Button("Rename…") { editName(.rename(space), initial: appearance.name) }
                Menu("Color") {
                    Button("Default") { model.updateSpaceAppearance(space, color: nil, icon: appearance.icon) }
                    ForEach(["red", "orange", "yellow", "green", "blue", "purple"], id: \.self) { color in
                        Button(color.capitalized) { model.updateSpaceAppearance(space, color: color, icon: appearance.icon) }
                    }
                }
                Button("Choose Space Icon…", systemImage: "square.grid.2x2") {
                    spaceIconTarget = space
                    showingSpaceIconPicker = true
                }
                Menu("Move to Area") {
                    ForEach(model.areas, id: \.self) { area in
                        Button(area) {
                            if let id, model.spaceDragLibrary == library { model.moveSpace(id: id, to: area) }
                        }
                    }
                    if appearance.area != nil {
                        Button("Remove from Area") {
                            if let id, model.spaceDragLibrary == library { model.moveSpace(id: id, to: nil) }
                        }
                    }
                }
                .disabled(id == nil || (model.areas.isEmpty && appearance.area == nil))
                Button("Delete Space…", role: .destructive) { spaceToDelete = space }
            }
        return Group {
            if let id {
                let target = row.onDrop(of: [LibraryStackTransfer.type], isTargeted: nil) {
                    dropCapturesOnSpace($0, id: id, library: library)
                }
                if sidebar {
                    target.onDrag { LibrarySpaceDrag.provider(spaceID: id, library: library) }
                } else {
                    target
                }
            } else {
                row
            }
        }
    }

    private func dropCapturesOnSpace(_ providers: [NSItemProvider], id: String, library: UUID) -> Bool {
        let type = LibraryStackTransfer.type.identifier
        guard !bulkBusy, model.spaceDragLibrary == library,
              let provider = providers.first,
              providers.allSatisfy({ $0.hasItemConformingToTypeIdentifier(type) }),
              !provider.hasItemConformingToTypeIdentifier(LibrarySpaceDrag.type.identifier) else { return false }
        let vault = model.vault
        let additive = NSEvent.modifierFlags.contains(.shift)
        provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
            guard let data else { return }
            Task { @MainActor in
                guard !bulkBusy, model.spaceDragLibrary == library, model.vault == vault,
                      let ids = LibraryStackTransfer.captureIDs(from: data, library: library) else { return }
                bulkBusy = true
                defer { bulkBusy = false }
                do {
                    _ = try await VaultRPC.call("assign_space", ["id": id, "ids": ids, "additive": additive], vault: vault)
                    if model.spaceDragLibrary == library { model.refresh() }
                } catch {
                    if model.spaceDragLibrary == library { model.error = error.localizedDescription }
                }
            }
        }
        return true
    }

    private func spaceTint(_ color: String?) -> Color {
        switch color?.lowercased() {
        case "red": return .red
        case "orange": return .orange
        case "yellow": return .yellow
        case "green": return .green
        case "blue": return .blue
        case "purple": return .purple
        default: return .blue
        }
    }

    private func editName(_ action: NameAction, initial: String = "") {
        spaceName = initial
        spaceColor = ""
        spaceIcon = nil
        nameAction = action
    }

    private var libraryIcon: Binding<String?> {
        let key = model.vault.resolvingSymlinksInPath().standardizedFileURL.path
        return Binding {
            (try? JSONDecoder().decode([String: String].self, from: libraryIcons))?[key]
        } set: { icon in
            var icons = (try? JSONDecoder().decode([String: String].self, from: libraryIcons)) ?? [:]
            icons[key] = icon
            if let encoded = try? JSONEncoder().encode(icons) { libraryIcons = encoded }
        }
    }


    private var spacesDirectory: some View {
        Group {
            if model.spaces.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "folder.fill").font(.largeTitle).foregroundStyle(.secondary)
                    Text("No spaces yet").font(.headline)
                    Button("New Space") { editName(.space) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(model.spaceRows.filter { searchDraft.isEmpty || $0.name.localizedCaseInsensitiveContains(searchDraft) }, id: \.selector) { space in
                            spaceRow(space)
                        }
                    }.padding(14)
                }
            }
        }
    }

    private func tagBrowser(dividerColor: Color = Color.primary.opacity(0.05)) -> some View {
        TagBrowser(tags: model.tags, activeTags: model.activeTags, toggle: { toggleTag($0) }, clear: { applyTags([]) },
                   close: closeTagBrowser, create: { model.createTag($0) }, dividerColor: dividerColor)
    }

    private func toggleTagBrowser() {
        if showingTagBrowser {
            closeTagBrowser()
        } else {
            resultsFocused = false
            showingTagBrowser = true
        }
    }

    private func closeTagBrowser() {
        guard showingTagBrowser else { return }
        showingTagBrowser = false
        if reader == nil && !showingSearch { resultsFocused = true }
    }

    private func sidebarTagsOverlay(_ anchor: Anchor<CGRect>?) -> some View {
        GeometryReader { geometry in
            if showingTagBrowser, let anchor {
                let button = geometry[anchor]
                Color.clear.contentShape(Rectangle()).onTapGesture(perform: closeTagBrowser)
                    .accessibilityHidden(true)
                tagBrowser(dividerColor: colorScheme == .dark ? Color(white: 60.0 / 255) : Color.primary.opacity(0.05))
                    .padding(.bottom, 2)
                    .background(Color(white: (colorScheme == .light ? 254.0 : 50.0) / 255),
                                in: RoundedRectangle(cornerRadius: 18))
                    .overlay {
                        let outline = RoundedRectangle(cornerRadius: 18)
                        if colorScheme == .light {
                            outline.strokeBorder(Color.primary.opacity(0.16), lineWidth: 0.5)
                        } else {
                            outline.strokeBorder(LinearGradient(stops: [
                                .init(color: .white.opacity(0.28), location: 0),
                                .init(color: .white.opacity(0.035), location: 0.24),
                                .init(color: .white.opacity(0.035), location: 0.76),
                                .init(color: .white.opacity(0.30), location: 1),
                            ], startPoint: .top, endPoint: .bottom), lineWidth: 0.5)
                        }
                    }
                    .compositingGroup()
                    .shadow(color: .black.opacity(0.20), radius: 16, y: 9)
                    .fixedSize()
                    .transition(panelTransition)
                    .offset(x: min(button.maxX + 16, geometry.size.width - TagBrowser.width - 8),
                            y: max(6, min(button.minY, geometry.size.height - 194)))
            }
        }
        .animation(panelAnimation, value: showingTagBrowser)
    }

    private func toggleTag(_ tag: String, keepPickerOpen: Bool = true) {
        var tags = model.activeTags
        if let index = tags.firstIndex(of: tag) { tags.remove(at: index) }
        else { tags.append(tag) }
        applyTags(tags.sorted(), keepPickerOpen: keepPickerOpen)
    }

    private func applyTags(_ tags: [String], keepPickerOpen: Bool = false) {
        showingTagBrowser = keepPickerOpen
        if smartSpaceID != nil {
            model.activeTags = tags
        } else if directory != nil || (!tags.isEmpty && model.scope == "trash") {
            navigate("all", tags: tags, keepTagBrowserOpen: keepPickerOpen)
        } else {
            navigate(model.scope, space: model.space, tags: tags, keepTagBrowserOpen: keepPickerOpen)
        }
    }

    private func navigate(_ scope: String, space: String? = nil, tags: [String] = [], directory: Directory? = nil,
                          smartSpaceID: String? = nil, saved: SmartSpace? = nil, keepTagBrowserOpen: Bool = false) {
        let next = Destination(scope: scope, space: space, tags: tags, directory: directory, smartSpaceID: smartSpaceID)
        guard next != destination else { return }
        backStack.append(historyEntry)
        forwardStack.removeAll()
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.14)) {
            show(next, saved: saved, keepTagBrowserOpen: keepTagBrowserOpen)
        }
    }

    private func show(_ next: Destination, saved: SmartSpace? = nil, filters: SmartSpace.Filters? = nil,
                      keepTagBrowserOpen: Bool = false) {
        let previous = destination
        let nextSmartSpace = next.smartSpaceID.flatMap { id in
            saved ?? model.smartSpaces.first { $0.id == id }
        }
        closeReader()
        clearRelatedResults()
        if next != previous {
            if next.directory != .graph { graphSession.cached = [] }
            showingFilterType = false
            showingFilterSpace = false
            showingFilterColor = false
            editingDates = false
            closeAddFilters()
            showingMeaningFilter = false
            model.meaningFilter = nil
            closeSearch()
            openStack = nil
            selectingCaptures = false
            model.resetSortForNavigation()
        }
        selectOnly(nil)
        peekID = nil
        opensBesideLibrary = false
        showingTagBrowser = keepTagBrowserOpen
        directory = next.directory
        if let view = nextSmartSpace {
            smartSpaceID = view.id
            applySmartFilters(view.filters)
            return
        }
        smartSpaceID = nil
        if let filters {
            applySmartFilters(filters)
        } else if previous.smartSpaceID != nil {
            clearCaptureFilters()
        } else if next != previous {
            clearTextCriteria()
        }
        if filters == nil && (next.scope != previous.scope || next.space != previous.space || next.directory != previous.directory) {
            model.spaceFilters = []
        }
        model.scope = next.scope
        model.space = next.space
        model.activeTags = next.tags
        if !searchFocused && !keepTagBrowserOpen { resultsFocused = next.directory == nil }
    }

    private var smartFilters: SmartSpace.Filters {
        let savesShuffle = model.sort == .shuffle
        var filters = SmartSpace.Filters(scope: model.scope, query: model.query.isEmpty ? nil : model.query,
                           meaning: model.meaningFilter,
                           text_criteria: textCriteria.count > 1 ? textCriteria : nil,
                           like_this: model.relatedCaptureFilter?.id,
                           like_this_mode: model.relatedCaptureFilter?.mode == .composition ? "composition" : nil,
                           like_this_references: model.relatedCaptureFilter?.referenceIDs,
                           like_this_exclude_space: model.relatedCaptureFilter?.excludedSpace,
                           like_this_limit: model.relatedCaptureFilter?.imageLimit,
                           color: model.color, named_color: model.namedColor,
                           space: model.space, spaces: model.spaceFilters.isEmpty ? nil : model.spaceFilters,
                           author: model.author, area: model.area,
                           preference: model.preference, source: model.source,
                           pinned: model.pinnedOnly ? true : nil,
                           untagged: savedFlag(.untagged), unenriched: savedFlag(.unenriched), unopened: savedFlag(.unopened),
                           has_note: savedFlag(.note), has_comments: savedFlag(.comments), has_reminder: savedFlag(.reminder),
                           created_days: model.createdDays, created_today: model.createdToday ? true : nil,
                           created_since: model.absoluteDateRange?.start, created_before: model.absoluteDateRange?.end,
                           created_period: model.absoluteDateRange?.period,
                           sort: savesShuffle ? "shuffle" : nil, seed: savesShuffle ? model.shuffleSeed : nil)
        filters.activeKinds = model.kinds
        filters.activeTags = model.activeTags
        return filters
    }

    private func savedFlag(_ filter: CaptureStatusFilter) -> Bool? { model.statusFilters.contains(filter) ? true : nil }

    private func applySmartFilters(_ filters: SmartSpace.Filters) {
        model.scope = filters.scope ?? "all"
        model.space = filters.space
        model.spaceFilters = filters.spaces ?? []
        model.activeTags = filters.activeTags.sorted()
        model.author = filters.author
        model.meaningFilter = filters.meaning
        setTextCriteria(filters.text_criteria ?? filters.query.map { [$0] } ?? [])
        model.relatedCaptureFilter = filters.relatedCaptureFilter
        model.color = filters.color.flatMap { CaptureSwatch(hex: $0)?.hex }
        model.namedColor = filters.named_color
        model.kinds = filters.activeKinds
        model.area = filters.area
        model.preference = filters.preference
        model.source = filters.source
        model.statusFilters = Set([
            (.pinned, filters.pinned), (.untagged, filters.untagged),
            (.unenriched, filters.unenriched), (.unopened, filters.unopened),
            (.note, filters.has_note), (.comments, filters.has_comments), (.reminder, filters.has_reminder)
        ].compactMap { flag, value in value == true ? flag : nil })
        model.createdDays = filters.created_days
        model.createdToday = filters.created_today == true
        model.absoluteDateRange = filters.created_since == nil && filters.created_before == nil ? nil :
            CaptureDateRange(start: filters.created_since, end: filters.created_before, period: filters.created_period)
        if filters.sort == "shuffle" { model.applySavedShuffle(seed: filters.seed ?? 0) }
        else if model.sort == .shuffle { model.undoShuffle() }
        closeSearch()
    }

    private func editSmartSpace(_ view: SmartSpace? = nil) {
        smartSpaceEditor = SmartSpaceEditor.Draft(viewID: view?.id, name: view?.name ?? "",
            filters: view?.filters ?? smartFilters, sidebarColor: view?.sidebar_color)
    }

    private func showSavedSmartSpace(_ view: SmartSpace) {
        if smartSpaceID != view.id { navigate("all", smartSpaceID: view.id, saved: view) }
        else { applySmartFilters(view.filters) }
    }

    private func smartSpaceRow(_ view: SmartSpace) -> some View {
        destination(view.name, icon: "line.3.horizontal.decrease.circle.fill", active: smartSpaceID == view.id,
                    iconColor: view.sidebar_color.flatMap { CaptureSwatch(hex: $0)?.color }) {
            navigate("all", smartSpaceID: view.id, saved: view)
        }
        .contextMenu {
            Button("Edit Smart Space…") { editSmartSpace(view) }
            Button("Delete Smart Space…", role: .destructive) { smartSpaceToDelete = view }
        }
    }

    private var goActions: LibraryGoActions {
        var back: (() -> Void)?
        var forward: (() -> Void)?
        var toggleSelection: (() -> Void)?
        if !backStack.isEmpty { back = { goBack() } }
        if !forwardStack.isEmpty { forward = { goForward() } }
        if directory == nil && !showingSearch && !searchFocused { toggleSelection = { toggleCaptureSelection() } }
        let canShowSimilar = directory == nil && openStack == nil && model.scope != "trash"
        let canSelectCapture = handlesLibraryKeys && directory == nil && openStack == nil
        return LibraryGoActions(
            open: openDestination, commandBar: { showingCommandBar = true }, back: back, forward: forward,
            firstCapture: canSelectCapture ? { _ = handleLibraryKey(.home, extending: false) } : nil,
            lastCapture: canSelectCapture ? { _ = handleLibraryKey(.end, extending: false) } : nil,
            selecting: selectingCaptures, toggleSelection: toggleSelection,
            toggleInspector: selected.map { capture in { showCaptureInfo(capture, toggle: true) } },
            toggleSimilar: canShowSimilar ? { toggleSimilarPane() } : nil
        )
    }

    private func deferCommand(_ action: LibraryCommand) {
        pendingCommand = action
        showingCommandBar = false
    }

    private func runPendingCommand() {
        guard let action = pendingCommand else { return }
        pendingCommand = nil
        switch action {
        case let .search(query):
            if directory != nil { navigate("all") }
            applyTextSearch(query)
        case let .kind(kind):
            if directory != nil { navigate("all") }
            model.kind = kind
        case .youtube:
            if directory != nil { navigate("all") }
            model.source = "youtube"
        case .pinned:
            if directory != nil { navigate("all") }
            model.pinnedOnly = true
        case .note: newCapture(prefill: ["kind": "note"])
        case .link: newCapture(prefill: ["kind": "link"])
        case .media: model.reviewMediaCapture()
        case .screenshot: QuickCaptureMenu.screenshot(model: model)
        case let .go(name): openDestination(name)
        case let .settings(pane):
            UserDefaults.standard.set(pane, forKey: "settingsPane")
            model.openSettings?()
        case .space: editName(.space)
        }
    }

    private func openDestination(_ name: String) {
        switch name {
        case "Starred": navigate("favorites")
        case "Trash": navigate("trash")
        case "Tags": toggleTagBrowser()
        case "Similarity Graph": navigate("all", directory: .graph)
        case "Spaces": navigate("all", directory: .spaces)
        default: navigate("all")
        }
    }

    private func stepReader(_ id: Capture.ID) {
        if directory == .graph {
            model.incomingID = id
            return
        }
        guard let capture = readerCaptures.first(where: { $0.id == id }) else { return }
        readerPageRequest = nil
        if openStack?.members.contains(id) != true { selectOnly(id) }
        reader = capture
    }

    private func canLoadReaderPage(_ id: Capture.ID, in captures: [Capture], peeking: Bool = false) -> Bool {
        directory != .graph && readerPageRequest == nil && model.hasMore && !model.loading
            && (peeking || openStack?.members.contains(id) != true) && captures.last?.id == id
    }

    private func loadReaderPage(after id: Capture.ID, peeking: Bool = false) {
        guard canLoadReaderPage(id, in: peeking ? visibleCaptures : readerCaptures, peeking: peeking) else { return }
        let request = UUID()
        let generation = model.generation
        readerPageRequest = request
        Task {
            defer { if readerPageRequest == request { readerPageRequest = nil } }
            while readerPageRequest == request && model.generation == generation
                && (peeking ? peekID : reader?.id) == id {
                let captures = peeking ? visibleCaptures : readerCaptures
                if let next = ReaderNeighbors(id: id, in: captures).next {
                    if peeking { selectPeek(next) } else { stepReader(next) }
                    return
                }
                guard captures.last?.id == id, peeking || openStack?.members.contains(id) != true,
                      await model.loadMore() else { return }
            }
        }
    }

    private func closeReader() {
        guard reader != nil else { return }
        if directory == .graph {
            if let pending = model.incomingID, graphSession.readerOrder.contains(pending) { model.incomingID = nil }
            graphSession.readerOrder = []
        }
        readerPageRequest = nil
        reader = nil
        if !showingTagBrowser { resultsFocused = true }
        if [.opened, .oldestOpened].contains(model.sort) { model.refresh() }
    }

    private func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(historyEntry)
        show(previous.destination, filters: previous.filters)
    }

    private func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(historyEntry)
        show(next.destination, filters: next.filters)
    }

    private var panelAnimation: Animation? {
        reduceMotion ? nil : .smooth(duration: 0.16)
    }

    private var panelTransition: AnyTransition {
        reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.98, anchor: .top))
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                heading
                    .padding(.horizontal, 11)
                    .modifier(LibraryToolbarCapsule())
                Spacer(minLength: 0)
                toolbarControls.fixedSize()
            }
            .padding(.leading, leadingToolbarClearance)
            .frame(height: LibraryTitleBar.height)
            if directory == nil && filterBarVisible {
                captureFilterBar.transition(panelTransition)
            }
            if showingSearch {
                VStack(spacing: 4) {
                    searchField
                    if directory == nil { searchKindChips }
                }
                .transition(panelTransition)
            }
            if directory == nil {
                if let first = textCriteria.first {
                    textFilterChip(first)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if model.useMeaningInLibrary, !model.query.isEmpty,
                   let counts = model.searchCounts, counts.meaning > 0 || model.resultSource != .all {
                    searchSourceFilters(counts)
                }
                if let filter = model.relatedCaptureFilter {
                    HStack {
                        let label = filter.mode == .composition ? "Similar composition to" : "Like this"
                        let target = filter.referenceIDs.isEmpty
                            ? model.relatedAnchorTitle ?? "a capture" : "\(filter.referenceIDs.count + 1) references"
                        Text("\(label): \(target)").lineLimit(1)
                        if let excluded = filter.excludedSpace {
                            Divider().frame(height: 12)
                            Button {
                                model.relatedCaptureFilter?.excludedSpace = nil
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Outside \(model.spaceLabel(excluded))").lineLimit(1)
                                    Image(systemName: "xmark").imageScale(.small)
                                }
                            }
                            .buttonStyle(.borderless).help("Include images already in this Space")
                        }
                        Button("Clear Like This Filter", systemImage: "xmark.circle.fill") { clearRelatedResults() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.quaternary, in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                smartSpaceActions
            }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, showingSearch || !textCriteria.isEmpty ? 8 : 0)
        .background {
            if showingSearch || filterBarVisible || !textCriteria.isEmpty || model.relatedCaptureFilter != nil {
                librarySurface
                    .overlay(alignment: .bottom) {
                        ScrollEdgeFade(color: librarySurface, edge: .top).frame(height: 12).offset(y: 12)
                    }
                    .allowsHitTesting(false)
            } else {
                ScrollEdgeFade(color: librarySurface, edge: .top).padding(.bottom, -12)
            }
        }
        .animation(panelAnimation, value: showingSearch)
        .animation(panelAnimation, value: filterBarVisible)
        .task(id: searchDraft) {
            let draft = searchDraft, vault = model.vault
            colorOptionsDraft = nil
            draftColorOptions = []
            let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
            guard showingSearch, directory == nil, !trimmed.isEmpty, CaptureSwatch(hex: trimmed) == nil else { return }
            do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
            guard !Task.isCancelled,
                  let data = try? await VaultRPC.call("library_color_options", ["query":draft], vault: vault),
                  !Task.isCancelled, showingSearch, model.vault == vault, searchDraft == draft else { return }
            guard let options = try? JSONDecoder().decode([LibraryColorOption].self, from: data) else { return }
            colorOptionsDraft = draft
            draftColorOptions = options
        }
    }

    private func searchSourceFilters(_ counts: LibraryModel.SearchCounts) -> some View {
        HStack(spacing: 10) {
            Text("\(counts.words) by words, \(counts.meaning) by meaning")
                .font(.caption).foregroundStyle(.secondary)
            Spacer()
            Toggle("Words", isOn: Binding(
                get: { model.resultSource != .meaning },
                set: { model.resultSource = $0 ? .all : .meaning }
            ))
            .disabled(model.resultSource == .words)
            Toggle("Meaning", isOn: Binding(
                get: { model.resultSource != .words },
                set: { model.resultSource = $0 ? .all : .words }
            ))
            .disabled(model.resultSource == .meaning)
        }
        .toggleStyle(.button)
        .controlSize(.small)
        .padding(.vertical, 3)
    }

    @ViewBuilder private var smartSpaceActions: some View {
        if let smartSpaceID, let view = model.smartSpaces.first(where: { $0.id == smartSpaceID }) {
            if view.filters.normalized != smartFilters.normalized {
                HStack {
                    Spacer()
                    Button("Revert") { applySmartFilters(view.filters) }
                    Button("Save") {
                        let filters = smartFilters.normalized, library = model.spaceDragLibrary
                        Task {
                            do { _ = try await model.saveSmartSpace(view.id, name: view.name, filters: filters) }
                            catch { if library == model.spaceDragLibrary { model.error = error.localizedDescription } }
                        }
                    }
                }
                .padding(.bottom, 6)
            }
        }
    }

    private var heading: some View {
        let count = directory == .spaces ? model.spaceRows.count : model.totalCount
        return HStack(spacing: 7) {
            Text(title).font(.headline).lineLimit(1)
            if !model.activeTags.isEmpty {
                Button("Clear Tag Filter", systemImage: "xmark.circle.fill") { applyTags([]) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
                    .help("Clear Tag Filter")
            }
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .foregroundStyle(.secondary)
                .background(.quaternary, in: Capsule())
                .accessibilityLabel(directory == .spaces ? (count == 1 ? "1 space" : "\(count) spaces") : (count == 1 ? "1 capture" : "\(count) captures"))
        }
    }

    private var historyControls: some View {
        HStack(spacing: 0) {
            Button(action: goBack) {
                libraryToolbarLabel("Back", systemImage: "chevron.left")
            }
            .disabled(backStack.isEmpty)
            .help("Back")
            Button(action: goForward) {
                libraryToolbarLabel("Forward", systemImage: "chevron.right")
            }
            .disabled(forwardStack.isEmpty)
            .help("Forward")
        }
    }

    private func libraryToolbarLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.system(size: 15, weight: .medium))
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
    }
    private var toolbarDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.05))
            .frame(width: 1 / displayScale, height: 16)
            .frame(width: 1)
            .accessibilityHidden(true)
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(searchPrompt, text: $searchDraft)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onAppear { searchFocused = true }
                    .onExitCommand(perform: escapeSearch)
                    .onSubmit(submitSearch)
                Button(action: closeSearch) {
                    Label("Close Search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
                }
                .buttonStyle(.plain)
            }
            ForEach(searchColorOptions.filter(\.is_prefix), content: searchColorAction)
            if directory == nil, !searchDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button { applyTextSearch(searchDraft) } label: {
                    Label("Search for “\(searchDraft.trimmingCharacters(in: .whitespacesAndNewlines))”", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            ForEach(searchColorOptions.filter { !$0.is_prefix }, content: searchColorAction)
        }
        .padding(7)
        .background { FrostedSurface(RoundedRectangle(cornerRadius: 12), highlighted: searchFocused) }
    }

    private var searchPrompt: String {
        if directory == .spaces { return "Search spaces" }
        return model.color != nil || model.namedColor != nil || !textCriteria.isEmpty ? "Add another filter…" : "Search captures"
    }

    private func searchColorAction(_ option: LibraryColorOption) -> some View {
        Button { applySearchColor(option) } label: {
            HStack(spacing: 8) {
                if let swatch = CaptureSwatch(hex: option.hex) { colorIndicator(swatch) }
                Text(option.title)
                Spacer()
                Text("Color").foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .font(.caption)
        .accessibilityLabel("Filter by color \(option.title)")
    }

    private var searchColorOptions: [LibraryColorOption] {
        guard directory == nil else { return [] }
        if let swatch = CaptureSwatch(hex: searchDraft.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return [LibraryColorOption(name: swatch.hex, hex: swatch.hex, is_prefix: true)]
        }
        return colorOptionsDraft == searchDraft ? draftColorOptions : []
    }

    private func submitSearch() {
        let draft = searchDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard directory == nil, !draft.isEmpty else { return }
        searchSubmitTask?.cancel()
        if let option = searchColorOptions.first, option.is_prefix {
            applySearchColor(option)
        } else if colorOptionsDraft == searchDraft || !draft.utf8.allSatisfy({ (65...90).contains($0) || (97...122).contains($0) }) {
            applyTextSearch(draft)
        } else {
            let vault = model.vault
            searchSubmitTask = Task {
                let data = try? await VaultRPC.call("library_color_options", ["query":draft], vault: vault)
                guard !Task.isCancelled, searchDraft.trimmingCharacters(in: .whitespacesAndNewlines) == draft,
                      model.vault == vault, showingSearch, searchFocused else { return }
                let options = data.flatMap { try? JSONDecoder().decode([LibraryColorOption].self, from: $0) }
                if let option = options?.first, option.is_prefix {
                    applySearchColor(option)
                } else {
                    applyTextSearch(draft)
                }
            }
        }
    }

    private func applyTextSearch(_ value: String) {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        if !textCriteria.contains(value) {
            setTextCriteria(textCriteria + [value])
        }
        closeSearch()
    }

    private func setTextCriteria(_ criteria: [String]) {
        textCriteria = criteria
        model.query = criteria.joined(separator: " ")
    }

    private func clearTextCriteria() {
        setTextCriteria([])
    }

    private func textFilterChip(_ first: String) -> some View {
        let title = textCriteria.count > 1 ? "\(first) +\(textCriteria.count - 1)" : first
        return Button(action: clearTextCriteria) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                Text(title).lineLimit(1)
                Image(systemName: "xmark")
            }
        }
        .font(.caption)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel("Remove text filter \(title)")
    }

    private func applySearchColor(_ option: LibraryColorOption) {
        model.color = option.name.hasPrefix("#") ? option.hex : nil
        model.namedColor = option.name.hasPrefix("#") ? nil : option.name
        searchDraft = ""
        colorOptionsDraft = nil
        draftColorOptions = []
        searchFocused = true
    }

    private func colorIndicator(_ swatch: CaptureSwatch) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(swatch.color)
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.primary.opacity(0.2)))
            .frame(width: 11, height: 11)
            .accessibilityHidden(true)
    }

    private func escapeSearch() {
        if searchDraft.isEmpty { closeSearch() }
        else {
            searchSubmitTask?.cancel()
            searchDraft = ""
            colorOptionsDraft = nil
            draftColorOptions = []
        }
    }

    private func closeSearch() {
        searchSubmitTask?.cancel()
        searchSubmitTask = nil
        searchDraft = ""
        colorOptionsDraft = nil
        draftColorOptions = []
        showingSearch = false
        searchFocused = false
    }

    private var searchKindChips: some View {
        let defaults = ["note", "quote", "color", "link"]
        let types = model.searchKinds + defaults.filter { !model.searchKinds.contains($0) }
        return ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(types, id: \.self, content: searchKindChip)
            }
            .padding(.vertical, 3)
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel("Capture types")
    }

    private func searchKindChip(_ kind: String) -> some View {
        let selected = model.kinds.contains(kind)
        return Button(LibraryCaptureTypes.title(for: kind)) { toggleFilterKind(kind) }
            .font(.caption)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(selected ? .accentColor : nil)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var toolbarControls: some View {
        HStack(spacing: 7) {
            HStack(spacing: 0) {
                if directory == nil {
                    Button { filterBarOverride = !filterBarVisible } label: {
                        libraryToolbarLabel("Filter", systemImage: "line.3.horizontal.decrease")
                            .foregroundStyle(filterBarVisible ? Color.accentColor : Color.secondary)
                    }
                    .keyboardShortcut(shortcuts.keyboardShortcut(for: .filters))
                    .accessibilityAddTraits(filterBarVisible ? .isSelected : [])
                    .help("Filter Captures")
                    toolbarDivider
                }
                if directory == nil && (selectingCaptures || model.scope == "trash") {
                    Button(action: toggleCaptureSelection) {
                        libraryToolbarLabel(selectingCaptures ? "Done Selecting" : "Select Items",
                                            systemImage: selectingCaptures ? "checkmark.circle.fill" : "checkmark.circle")
                    }
                    toolbarDivider
                }
                Button {
                    if showingSearch {
                        closeSearch()
                    } else {
                        showingSearch = true
                        searchFocused = true
                    }
                } label: {
                    libraryToolbarLabel("Search", systemImage: "magnifyingglass")
                        .foregroundStyle(showingSearch ? Color.accentColor : Color.secondary)
                }
                .accessibilityAddTraits(showingSearch ? .isSelected : [])
                .help(showingSearch ? "Close Search" : "Search")
            }
            .modifier(LibraryToolbarCapsule(horizontalPadding: 3.5))
            if directory == nil, model.scope != "trash" || selected != nil {
                captureActionsMenu(selected)
            }
            if canShowInspectorPane {
                Button(action: toggleInspectorPane) {
                    libraryToolbarLabel("Inspector", systemImage: "sidebar.right")
                        .foregroundStyle(inspectorVisible ? Color.primary : Color.secondary)
                }
                .help(inspectorVisible ? "Hide Inspector" : "Show Inspector")
                .accessibilityAddTraits(inspectorVisible ? .isSelected : [])
                .modifier(LibraryToolbarCapsule(horizontalPadding: 3.5))
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(LibraryPressStyle())
        .foregroundStyle(.secondary)
    }

    private var filterBarVisible: Bool {
        filterBarOverride ?? (hasCaptureFilters || !model.activeTags.isEmpty || (smartSpaceID != nil && model.space != nil))
    }

    private var captureFilterBar: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                typeFilterChip
                let tags = model.activeTags
                HStack(spacing: 0) {
                    Button { showingFilterTags.toggle() } label: {
                        Label(tags.isEmpty ? "Tags" : tags.joined(separator: ", "), systemImage: "number")
                    }
                    .help("Filter by tags")
                    .popover(isPresented: $showingFilterTags, arrowEdge: .bottom) {
                        TagBrowser(tags: model.tags, activeTags: tags, toggle: { toggleTag($0, keepPickerOpen: false) },
                                   clear: { applyTags([]) }, create: { model.createTag($0) })
                    }
                    if !tags.isEmpty { removeFilter("Tags") { applyTags([]) } }
                }
                .modifier(LibraryFilterChip(active: !tags.isEmpty))
                colorFilterChip
                spaceFilterChip
                extraFilterChips
                if let meaning = model.meaningFilter {
                    HStack(spacing: 0) {
                        Button { editMeaningFilter() } label: {
                            Label(meaning, systemImage: "sparkle.magnifyingglass")
                        }
                        .accessibilityLabel("Meaning, \(meaning)")
                        .accessibilityAction(named: Text("Remove")) { model.meaningFilter = nil }
                        removeFilter("Meaning") { model.meaningFilter = nil }
                    }
                    .modifier(LibraryFilterChip(active: true))
                }
                addFilterMenu
                    .popover(isPresented: $showingMeaningFilter, arrowEdge: .bottom) { meaningFilterEditor }
                    .popover(isPresented: $editingDates, arrowEdge: .bottom) {
                        LibraryDatePicker { range in
                            applyDateFilter(range)
                            editingDates = false
                        }
                    }
                if hasCaptureFilters || !tags.isEmpty || (smartSpaceID != nil && model.space != nil) {
                    Button("Clear filters", systemImage: "xmark.circle", action: clearVisibleFilters)
                        .modifier(LibraryFilterChip(active: false))
                }
            }
            .buttonStyle(.plain)
            .lineLimit(1)
            .padding(.horizontal, 2)
            .frame(height: 48)
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel("Capture filters")
    }

    private var typeFilterChip: some View {
        let selected = model.kinds.sorted { LibraryCaptureTypes.title(for: $0).localizedStandardCompare(LibraryCaptureTypes.title(for: $1)) == .orderedAscending }
        let first = selected.first
        let title = first.map(LibraryCaptureTypes.title(for:)) ?? ""
        let summary = selected.count > 1 ? "\(title) +\(selected.count - 1)" : title
        let clear = { model.kinds = [] }
        return HStack(spacing: 0) {
            Button { showingFilterType.toggle() } label: {
                HStack(spacing: 6) {
                    Label("Type", systemImage: first.map(LibraryCaptureTypes.icon(for:)) ?? "square.stack.3d.up")
                    if first != nil { Text(summary).foregroundStyle(.secondary) }
                }
                .fixedSize()
            }
            .accessibilityLabel(first == nil ? "Type" : "Type, \(summary)")
            .accessibilityActions { if first != nil { Button("Remove", action: clear) } }
            if first != nil { removeFilter("Type", action: clear) }
        }
        .modifier(LibraryFilterChip(active: first != nil || showingFilterType))
        .popover(isPresented: $showingFilterType,
                 attachmentAnchor: .rect(.rect(CGRect(x: LibraryFilterPicker.width / 2, y: 33, width: 1, height: 1))),
                 arrowEdge: .bottom) {
            LibraryFilterPicker(entries: LibraryCaptureTypes.entries(additional: model.items.map(\.kind) + selected),
                              selected: Set(selected), choose: toggleFilterKind) {
                showingFilterType = false
            }
        }
    }

    private var colorFilterChip: some View {
        let title = model.color.map(LibraryColorPicker.title) ?? model.namedColor?.capitalized
        let swatch = model.color.flatMap(CaptureSwatch.init(hex:))
        let library = model.spaceDragLibrary
        return HStack(spacing: 0) {
            Button { showingFilterColor.toggle() } label: {
                HStack(spacing: 6) {
                    if let swatch { colorIndicator(swatch) }
                    else { Image(systemName: "swatchpalette") }
                    Text("Color")
                    if let title { Text(title).foregroundStyle(.secondary) }
                }
                .fixedSize()
            }
            .accessibilityLabel(title.map { "Color, \($0)" } ?? "Color")
            .accessibilityActions { if title != nil { Button("Remove", action: clearFilterColor) } }
            if title != nil { removeFilter("Color", action: clearFilterColor) }
        }
        .modifier(LibraryFilterChip(active: title != nil || showingFilterColor))
        .popover(isPresented: $showingFilterColor,
                 attachmentAnchor: .rect(.rect(CGRect(x: LibraryColorPicker.width / 2, y: 33, width: 1, height: 1))),
                 arrowEdge: .bottom) {
            LibraryColorPicker(currentHex: model.color, namedColor: model.namedColor,
                               resultCount: model.totalCount, vault: model.vault) { hex in
                guard model.spaceDragLibrary == library else { return }
                model.namedColor = nil
                model.color = hex
            }
        }
    }

    private var spaceFilterChip: some View {
        let selected = Set(model.spaceFilters)
        let required = smartSpaceID != nil ? model.space : nil
        let names = selected.sorted { model.spaceLabel($0).localizedStandardCompare(model.spaceLabel($1)) == .orderedAscending }
        let summary = (names.first ?? required).map(model.spaceLabel)
        let additional = max(0, names.count + (required == nil ? 0 : 1) - 1)
        let title = summary.map { additional == 0 ? $0 : "\($0) +\(additional)" }
        let clear = {
            model.spaceFilters = []
            if smartSpaceID != nil { model.space = nil }
        }
        return HStack(spacing: 0) {
            Button { showingFilterSpace.toggle() } label: {
                HStack(spacing: 6) {
                    Label("Space", systemImage: "folder.fill")
                    if let title { Text(title).lineLimit(1).foregroundStyle(.secondary) }
                }
                .fixedSize()
            }
            .accessibilityLabel(title.map { "Space, \($0)" } ?? "Space")
            .accessibilityActions { if title != nil { Button("Remove", action: clear) } }
            if title != nil { removeFilter("Space", action: clear) }
        }
        .modifier(LibraryFilterChip(active: title != nil || showingFilterSpace))
        .popover(isPresented: $showingFilterSpace,
                 attachmentAnchor: .rect(.rect(CGRect(x: LibraryFilterPicker.width / 2, y: 33, width: 1, height: 1))),
                 arrowEdge: .bottom) {
            LibraryFilterPicker(entries: model.spaceRows.map { row in
                .init(id: row.selector, title: model.spaceMenuLabel(row), icon: spaceIcons.symbol(for: row.icon),
                      tint: spaceIcons == .folders ? spaceTint(row.color) : nil)
            }, prompt: "Search spaces…", accessibilityTitle: "Search spaces", emptyTitle: "No spaces",
            selected: selected, choose: { id in
                if selected.contains(id) { model.spaceFilters.removeAll { $0 == id } }
                else { model.spaceFilters.append(id) }
            }) {
                showingFilterSpace = false
            }
        }
    }

    private func toggleFilterKind(_ kind: String) {
        if model.kinds.contains(kind) { model.kinds.removeAll { $0 == kind } }
        else { model.kinds.append(kind) }
    }

    private func filterChip<Content: View>(_ title: String, value: String?, icon: String, clear: @escaping () -> Void,
                                           @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 0) {
            Menu(content: content) { Label(value ?? title, systemImage: icon) }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .accessibilityLabel(value.map { "\(title), \($0)" } ?? title)
            if value != nil { removeFilter(title, action: clear) }
        }
        .modifier(LibraryFilterChip(active: value != nil))
    }

    private func removeFilter(_ title: String, action: @escaping () -> Void) -> some View {
        Button("Remove \(title) filter", systemImage: "xmark", action: action)
            .labelStyle(.iconOnly)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .padding(.leading, 5)
    }

    @ViewBuilder
    private var extraFilterChips: some View {
        if let author = model.author {
            HStack(spacing: 0) {
                Button {
                    model.author = nil
                } label: {
                    HStack(spacing: 6) {
                        Label("Author", systemImage: "person")
                        Text(author).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("Author, \(author)")
                .accessibilityAction(named: Text("Remove")) { model.author = nil }
                removeFilter("Author") { model.author = nil }
            }
            .modifier(LibraryFilterChip(active: true))
        }
        if let source = model.source {
            HStack(spacing: 0) {
                Button {
                    model.source = nil
                } label: {
                    HStack(spacing: 6) {
                        Label("Source", systemImage: "link")
                        Text(LibraryCaptureSources.title(source)).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("Source, \(LibraryCaptureSources.title(source))")
                .accessibilityAction(named: Text("Remove")) { model.source = nil }
                removeFilter("Source") { model.source = nil }
            }
            .modifier(LibraryFilterChip(active: true))
        }
        if model.createdToday || model.createdDays != nil || model.absoluteDateRange != nil {
            filterChip("Date", value: model.createdToday ? "Today" : model.createdDays.map { "Last \($0) days" } ?? model.absoluteDateRange?.title ?? "Date range",
                       icon: "calendar", clear: { applyDateFilter(nil) }) { dateFilters }
        }
        if let preference = model.preference {
            Button(preference.capitalized, systemImage: "xmark") { model.preference = nil }
                .help("Remove Preference filter").modifier(LibraryFilterChip(active: true))
        }
        if let area = model.area {
            Button(area, systemImage: "xmark") { model.area = nil }
                .help("Remove Area filter").modifier(LibraryFilterChip(active: true))
        }
        predicateChip("Status", icon: "flag", choices: CaptureStatusFilter.statusChoices)
        predicateChip("Has", icon: "checkmark.circle.fill", choices: CaptureStatusFilter.hasChoices)
    }

    @ViewBuilder
    private func predicateChip(_ title: String, icon: String, choices: [CaptureStatusFilter]) -> some View {
        let selected = choices.filter { model.statusFilters.contains($0) }
        if let first = selected.first {
            let summary = selected.count > 1 ? "\(first.chipTitle) +\(selected.count - 1)" : first.chipTitle
            let clear = { model.statusFilters.subtract(choices) }
            HStack(spacing: 0) {
                Button(action: clear) {
                    HStack(spacing: 6) {
                        Label(title, systemImage: icon)
                        Text(summary).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("\(title), \(summary)")
                .accessibilityAction(named: Text("Remove"), clear)
                removeFilter(title, action: clear)
            }
            .fixedSize()
            .modifier(LibraryFilterChip(active: true))
        }
    }

    private var addFilterMenu: some View {
        Button {
            if showingAddFilters { closeAddFilters() } else { showingAddFilters = true }
        } label: { Label("Add filter", systemImage: "plus") }
            .fixedSize()
            .modifier(LibraryFilterChip(active: showingAddFilters))
            .anchorPreference(key: AddFilterAnchor.self, value: .bounds) { $0 }
    }

    private var addFilterPanels: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(spacing: 0) {
                filterMenuButton("Author", icon: "person", submenu: true) {
                    dateCascade = nil
                    showingSourceChoices = false
                    showingStatusChoices = false
                    showingHasChoices = false
                    showingAuthorChoices.toggle()
                }
                if model.source == nil {
                    filterMenuButton("Source", icon: "link", submenu: true) {
                        dateCascade = nil
                        showingAuthorChoices = false
                        showingStatusChoices = false
                        showingHasChoices = false
                        showingSourceChoices.toggle()
                    }
                }
                filterMenuButton("Meaning", icon: "sparkles") { closeAddFilters(); editMeaningFilter() }
                dateCascadeButton("Date", active: dateCascade != nil, action: showDateCascade)
                if model.statusFilters.isDisjoint(with: CaptureStatusFilter.statusChoices) {
                    filterMenuButton("Status", icon: "flag", submenu: true) {
                        dateCascade = nil
                        showingSourceChoices = false
                        showingAuthorChoices = false
                        showingHasChoices = false
                        showingStatusChoices.toggle()
                    }
                    .popover(isPresented: $showingStatusChoices, arrowEdge: .trailing) {
                        predicateChoices(CaptureStatusFilter.statusChoices)
                    }
                }
                if model.statusFilters.isDisjoint(with: CaptureStatusFilter.hasChoices) {
                    filterMenuButton("Has", icon: "checkmark.circle.fill", submenu: true) {
                        dateCascade = nil
                        showingSourceChoices = false
                        showingAuthorChoices = false
                        showingStatusChoices = false
                        showingHasChoices.toggle()
                    }
                    .popover(isPresented: $showingHasChoices, arrowEdge: .trailing) {
                        predicateChoices(CaptureStatusFilter.hasChoices)
                    }
                }
                Menu {
                    Picker("Preference", selection: $model.preference) {
                        Text("Any Preference").tag(nil as String?)
                        ForEach(["neutral", "like", "dislike"], id: \.self) { Text($0.capitalized).tag(Optional($0)) }
                    }
                    Picker("Area", selection: $model.area) {
                        Text("Any Area").tag(nil as String?)
                        ForEach(model.areas, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                    if let smartSpaceID, let view = model.smartSpaces.first(where: { $0.id == smartSpaceID }) {
                        Button("Edit Smart Space…") { closeAddFilters(); editSmartSpace(view) }
                    }
                } label: { filterMenuRow("More filters", icon: "ellipsis", submenu: true) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .onHover { if $0 { dateCascade = nil } }
            }
            .buttonStyle(.plain)
            .padding(6)
            .frame(width: 220)
            .modifier(AddFilterPanelStyle())
            if showingAuthorChoices {
                AuthorFilterPicker(vault: model.vault, selected: model.author, close: closeAddFilters) { model.author = $0 }
                    .id(model.vault)
                    .textFieldStyle(.plain)
                    .modifier(AddFilterPanelStyle())
            }
            if showingSourceChoices {
                LibraryCaptureSources(vault: model.vault, filters: model.captureArguments, inLibraryWindow: true,
                                      choose: { model.source = $0; closeAddFilters() }, dismiss: closeAddFilters)
                    .modifier(AddFilterPanelStyle())
            }
        }
        .fixedSize(horizontal: true, vertical: true)
        .onExitCommand(perform: closeAddFilters)
        .onKeyPress(.escape) {
            closeAddFilters()
            return .handled
        }
    }

    private func filterMenuRow(_ title: String, icon: String, submenu: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 15)).frame(width: 18)
            Text(title)
            Spacer(minLength: 0)
            if submenu { Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) }
        }
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .frame(height: 32)
        .contentShape(Rectangle())
    }

    private func filterMenuButton(_ title: String, icon: String, submenu: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) { filterMenuRow(title, icon: icon, submenu: submenu) }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
    }

    private func predicateChoices(_ choices: [CaptureStatusFilter]) -> some View {
        VStack(spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                filterMenuButton(choice.title, icon: choice.icon) {
                    model.statusFilters.insert(choice)
                    showingStatusChoices = false
                    showingHasChoices = false
                }
            }
        }
        .padding(6)
        .frame(width: 220)
    }

    private func closeAddFilters() {
        dateCascade = nil
        dateCascadeFocused = false
        showingAuthorChoices = false
        showingSourceChoices = false
        showingStatusChoices = false
        showingHasChoices = false
        showingAddFilters = false
    }

    private struct AddFilterAnchor: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }

        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    private struct SidebarTagsAnchor: PreferenceKey {
        static var defaultValue: Anchor<CGRect>?

        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    private struct AddFilterPanelStyle: ViewModifier {
        func body(content: Content) -> some View {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.quaternary))
                .shadow(color: .black.opacity(0.12), radius: 14, y: 6)
        }
    }

    private func editMeaningFilter() {
        meaningFilterDraft = model.meaningFilter ?? ""
        showingMeaningFilter = true
    }

    private var meaningFilterValue: String {
        meaningFilterDraft.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func saveMeaningFilter() {
        let value = meaningFilterValue
        guard !value.isEmpty, value.unicodeScalars.count <= 512, !value.contains("\0") else { return }
        model.meaningFilter = value
        showingMeaningFilter = false
    }

    private var meaningFilterEditor: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Meaning").fontWeight(.medium)
                Spacer()
                Text("Hit enter to save").foregroundStyle(.secondary)
            }
            .padding(14)
            Divider()
            ZStack(alignment: .topLeading) {
                TextEditor(text: $meaningFilterDraft)
                    .scrollContentBackground(.hidden)
                    .background(.clear)
                    .accessibilityLabel("Meaning query")
                    .focused($meaningFilterFocused)
                    .onKeyPress(phases: .down) { press in
                        guard press.key == .return, !press.modifiers.contains(.shift) else { return .ignored }
                        saveMeaningFilter()
                        return .handled
                    }
                if meaningFilterDraft.isEmpty {
                    Text("Words, or describe what you're looking for")
                        .foregroundStyle(.secondary)
                        .padding(.top, 3)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 5)
            HStack(spacing: 6) {
                Button("Cancel") { showingMeaningFilter = false }
                    .keyboardShortcut(.cancelAction)
                    .frame(maxWidth: .infinity)
                Button("Save", action: saveMeaningFilter)
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
                    .tint(.primary.opacity(0.8))
                    .disabled(meaningFilterValue.isEmpty || meaningFilterValue.unicodeScalars.count > 512 || meaningFilterValue.contains("\0"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .padding(14)
        }
        .frame(width: 280, height: 196)
        .onAppear { meaningFilterFocused = true }
    }

    @ViewBuilder
    private var dateFilters: some View {
        ForEach(LibraryDatePeriod.allCases, id: \.self) { period in
            Button(period.title, systemImage: "calendar") {
                if let range = period.range() { closeAddFilters(); applyDateFilter(range) }
            }
        }
        Button("Custom range…", systemImage: "calendar") { closeAddFilters(); editingDates = true }
    }

    private func showDateCascade() {
        showingAuthorChoices = false
        showingSourceChoices = false
        showingStatusChoices = false
        showingHasChoices = false
        dateCascade = .periods
    }

    private func dateCascadeButton(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            filterMenuRow(title, icon: "calendar", submenu: true)
                .background(active ? Color.primary.opacity(0.075) : .clear, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .onHover { if $0 { action() } }
        .onKeyPress(.rightArrow) { action(); return .handled }
    }

    private var dateCascadeChoices: some View {
        VStack(spacing: 0) {
            ForEach(LibraryDatePeriod.allCases, id: \.self) { period in
                filterMenuButton(period.title, icon: "calendar") {
                    if let range = period.range() { applyDateFilter(range); closeAddFilters() }
                }
            }
            Divider().padding(.vertical, 5)
            dateCascadeButton("Custom range…", active: dateCascade == .calendar) { dateCascade = .calendar }
        }
        .padding(6)
        .frame(width: DateCascade.Layout.menuWidth)
        .modifier(AddFilterPanelStyle())
    }

    private func clearFilterColor() {
        model.color = nil
        model.namedColor = nil
    }

    private func clearVisibleFilters() {
        clearCaptureFilters()
        if smartSpaceID != nil { model.space = nil }
        if !model.activeTags.isEmpty { applyTags([]) }
    }

    private var hasCaptureFilters: Bool {
        !model.kinds.isEmpty || !model.spaceFilters.isEmpty || model.area != nil || model.author != nil || model.preference != nil || model.createdDays != nil || model.createdToday
            || model.absoluteDateRange != nil || model.source != nil || model.color != nil || !model.statusFilters.isEmpty
            || model.relatedCaptureFilter != nil || model.namedColor != nil || model.meaningFilter != nil || !textCriteria.isEmpty
    }

    private func clearCaptureFilters() {
        clearTextCriteria()
        model.meaningFilter = nil
        clearRelatedResults()
        model.kind = nil
        model.spaceFilters = []
        model.color = nil
        model.namedColor = nil
        model.area = nil
        model.author = nil
        model.preference = nil
        model.createdDays = nil
        model.createdToday = false
        model.absoluteDateRange = nil
        model.source = nil
        model.statusFilters = []
    }

    private func clearRelatedResults() {
        model.relatedCaptureFilter = nil
    }

    private func resetCaptureSelection() {
        peekHover.id = nil
        opensBesideLibrary = false
        if model.incomingReceipt == nil { selectOnly(nil) }
    }

    private func showRelatedResults(from item: Capture, mode: ImageSimilarityMode, references: [ImageCuration.Image], excludedSpace: String?) {
        backStack.append(historyEntry)
        forwardStack.removeAll()
        show(Destination())
        closeSearch()
        clearCaptureFilters()
        model.relatedCaptureFilter = .init(id: item.id, mode: mode, referenceIDs: references.map(\.id),
                                           excludedSpace: excludedSpace, imageLimit: 200)
        model.sort = .relevance
    }

    private func applyDateFilter(_ range: CaptureDateRange?) {
        model.createdDays = nil
        model.createdToday = false
        model.absoluteDateRange = range
    }

    @ViewBuilder private var resultsToolbar: some View {
        if selectingTrash {
            trashSelectionBar
        } else if model.scope == "trash" {
            trashToolbar
        } else if selectedIDs.count > 1 {
            selectionBar
        } else {
            displayBar
        }
    }

    private var displayBar: some View {
        ZStack {
            HStack(spacing: 0) {
                Button {
                    sortSettings.toggle()
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Sort")
                .accessibilityValue(model.sort.label)
                .help("Sort. \(model.sort.label)")
                .frame(width: 34, height: 34)
                .popover(isPresented: $sortSettings, attachmentAnchor: .rect(.bounds), arrowEdge: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.availableSorts, id: \.self) { choice in
                            Button {
                                selectSort(choice)
                            } label: {
                                HStack {
                                    Text(choice.label)
                                    Spacer()
                                    if model.sort == choice {
                                        Image(systemName: "checkmark").accessibilityHidden(true)
                                    }
                                }
                                .padding(.vertical, 3)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(model.sort == choice ? .isSelected : [])
                        }
                        Divider()
                        Menu("More sort options") {
                            ForEach(LibrarySort.history, id: \.self) { choice in
                                Button(choice.label) { selectSort(choice) }
                            }
                        }
                    }
                    .padding(10)
                    .frame(width: 200)
                }

                Divider().frame(height: 16)

                Button {
                    displaySettings.toggle()
                } label: {
                    Label("Display", systemImage: layout.wrappedValue.icon)
                }
                .buttonStyle(.borderless)
                .keyboardShortcut(shortcuts.keyboardShortcut(for: .layoutAndSorting))
                .accessibilityLabel("Display")
                .help("Display")
                .frame(width: 34, height: 34)
                .popover(isPresented: $displaySettings, attachmentAnchor: .rect(.bounds), arrowEdge: .top) { displayOptions }
            }
            .labelStyle(.iconOnly)
            .foregroundStyle(.secondary)
            .modifier(LibraryToolbarCapsule())
            HStack {
                Button {
                    model.shuffleCaptures()
                    selectOnly(nil)
                } label: {
                    Label("Shuffle Captures", systemImage: "shuffle").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .frame(width: 34, height: 34)
                .foregroundStyle(.secondary)
                .modifier(LibraryToolbarCapsule())
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(model.totalCount < 2)
                if model.sort == .shuffle {
                    Button {
                        model.undoShuffle()
                    } label: {
                        Label("Undo Shuffle", systemImage: "arrow.uturn.backward").labelStyle(.iconOnly)
                    }
                    .buttonStyle(.borderless)
                    .modifier(LibraryToolbarCapsule())
                    .help("Undo Shuffle")
                }
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private func selectSort(_ choice: LibrarySort) {
        if choice == .shuffle && model.sort != .shuffle {
            model.shuffleCaptures()
        } else {
            model.sort = choice
        }
        sortSettings = false
    }

    private var tileScale: Binding<Double> {
        Binding {
            LibraryWallGeometry.tilePercent(for: tileSize)
        } set: { value in
            tileSize = LibraryWallGeometry.tileSize(for: value)
        }
    }

    private var displayOptions: some View {
        let currentLayout = layout.wrappedValue
        return VStack(spacing: 0) {
            HStack {
                Text("Layout").foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    defaultLayout = currentLayout.rawValue
                    savedLayouts = Data()
                } label: {
                    Text("Use everywhere")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(height: 24)
                        .background(.primary.opacity(0.08), in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .frame(height: 46)
            Divider()
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 12) {
                ForEach(LibraryLayout.allCases, id: \.self) { choice in
                    Button {
                        layout.wrappedValue = choice
                    } label: {
                        LibraryLayoutTile(layout: choice, selected: currentLayout == choice)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(currentLayout == choice ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 15)
            Divider()
            VStack(spacing: 14) {
                if currentLayout == .list {
                    Picker("List density", selection: $compactList) {
                        Text("Compact").tag(true)
                        Text("Comfortable").tag(false)
                    }.pickerStyle(.segmented)
                } else {
                    displaySlider("Size", value: tileScale, range: LibraryWallGeometry.tilePercentRange,
                                  roundsPointerValue: false, unit: "%", accessibilityLabel: "Tile size", accessibilityUnit: "percent")
                    displaySwitch("Show names", isOn: currentLayout == .justified ? $showJustifiedNames : $showNames)
                    displaySwitch("Show file type", isOn: $showFileType)
                }
                if currentLayout.usesAdjustableGap {
                    displaySlider("Gap", value: Binding(get: { LibraryWallGeometry.tileSpacing(tileGap) },
                                                        set: { tileGap = $0 }),
                                  range: LibraryWallGeometry.tileGapRange, roundsPointerValue: true, unit: " pt",
                                  accessibilityLabel: "Tile spacing", accessibilityUnit: "points")
                }
            }
            .toggleStyle(.switch)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .font(.system(size: 13))
        .frame(width: 278)
    }

    private func displaySlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>,
                               roundsPointerValue: Bool, unit: String, accessibilityLabel: String, accessibilityUnit: String) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).accessibilityHidden(true)
            Spacer(minLength: 10)
            LibraryDisplaySlider(value: value, range: range, roundsPointerValue: roundsPointerValue, unit: unit,
                                 label: accessibilityLabel, accessibilityUnit: accessibilityUnit)
        }
    }

    private func displaySwitch(_ label: String, isOn: Binding<Bool>) -> some View {
        HStack {
            Text(label).foregroundStyle(.secondary).accessibilityHidden(true)
            Spacer()
            Toggle(label, isOn: isOn).labelsHidden()
        }
        .frame(minHeight: 22)
    }

    private func results(width paneWidth: CGFloat) -> some View {
        let mode = layout.wrappedValue
        let items = visibleCaptures
        let tilePercent = LibraryWallGeometry.pinchZoomPercent(from: tileScale.wrappedValue, magnification: tileMagnification)
        let wallGap = LibraryWallGeometry.tileSpacing(tileGap)
        let counts = showStacks ? stackCounts : [:]
        let metadataPaths = mode == .masonry || mode == .justified
            ? items.compactMap { $0.kind == "image" ? $0.file : nil } : []
        return Group {
            if items.isEmpty && !model.loading && !model.hasMore {
                emptyResults
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        switch mode {
                        case .list:
                            LazyVStack(spacing: 0) {
                                ForEach(items) { captureCell($0, mode: mode, stackCount: stacks[$0.id].flatMap { counts[$0] } ?? 0) }
                            }
                        case .grid:
                            let grid = LibraryWallGeometry.gridColumns(
                                containerWidth: paneWidth, scale: tilePercent, gap: wallGap
                            )
                            let columns = Array(repeating: GridItem(.fixed(grid.width), spacing: wallGap), count: grid.count)
                            LazyVGrid(columns: columns, spacing: wallGap) {
                                ForEach(items) { captureCell($0, mode: mode, stackCount: stacks[$0.id].flatMap { counts[$0] } ?? 0) }
                            }
                        case .masonry, .justified:
                            let width = max(1, paneWidth - 2 * wallGap)
                            let aspects = items.map(aspect)
                            let size = LibraryWallGeometry.tileSize(for: tilePercent)
                            let frames = LibraryWallGeometry.frames(width: width, tileSize: size, gap: wallGap,
                                justified: mode == .justified, aspects: aspects) { index, cellWidth in
                                cellWidth / aspects[index] + (showsCardTitle(items[index], mode: mode) ? LibraryWallGeometry.wallCaptionHeight : 0)
                            }
                            CaptureWall(items: items, layout: .init(frames), width: width,
                                        selectedIndex: selection.flatMap { id in items.firstIndex { $0.id == id } }) { item, frame in
                                let caption = showsCardTitle(item, mode: mode) ? LibraryWallGeometry.wallCaptionHeight : 0
                                return captureCell(item, mode: mode, stackCount: stacks[item.id].flatMap { counts[$0] } ?? 0,
                                                   wallArtworkHeight: frame.height - caption)
                            }
                        }
                        paginationFooter
                    }
                    .padding(.horizontal, mode == .list ? 14 : wallGap)
                    .padding(.vertical, mode == .list ? 0 : wallGap)
                }
                .simultaneousGesture(MagnifyGesture()
                    .updating($tileMagnification) { value, magnification, _ in magnification = value.magnification }
                    .onEnded { value in
                        guard mode != .list else { return }
                        tileScale.wrappedValue = LibraryWallGeometry.pinchZoomPercent(
                            from: tileScale.wrappedValue, magnification: value.magnification)
                    }, including: mode == .list ? .none : .all)
            }
        }
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture {
                selectOnly(nil)
                resultsFocused = true
            }
        }
        .task(id: WallMetadataRequest(paths: metadataPaths, revision: model.overviewRevision)) {
            guard !metadataPaths.isEmpty else { return }
            let revision = model.overviewRevision
            var values = imageMetadataRevision == revision ? imageMetadata : [:]
            for path in Set(metadataPaths) where values[path] == nil {
                guard !Task.isCancelled else { return }
                values[path] = await LibraryImages.shared.metadata(for: path)
            }
            if !Task.isCancelled {
                if imageMetadataRevision != revision { imageMetadataRevision = revision }
                if values != imageMetadata { imageMetadata = values }
            }
        }
        .onDrop(of: [.fileURL, .url, .plainText], isTargeted: nil, perform: dropCaptures)
        .focusable()
        .focusEffectDisabled()
        .focused($resultsFocused)
        .onAppear {
            if !showingSearch && !showingTagBrowser { resultsFocused = true }
        }
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            if handlesLibraryKeys { selectAllVisible() }
        }
        .onPasteCommand(of: [.fileURL, .url, .plainText]) { providers in
            if handlesLibraryKeys {
                if let openStack, LibraryStackTransfer.read(from: .general) != nil {
                    _ = pasteStackCaptures(into: openStack.id)
                } else {
                    _ = dropCaptures(providers)
                }
            }
        }
        .onKeyPress(phases: [.down, .repeat]) { press in
            guard handlesLibraryKeys else { return .ignored }
            if (press.key == .return && press.modifiers == .command)
                || (press.key == "o" && press.modifiers.isEmpty) {
                guard let selected,
                      let url = LibraryLinkOpening.browser.browserURL(kind: selected.kind, source: selected.url)
                else { return .ignored }
                if press.phase == .down { openLinkInBrowser(url, captureID: selected.id) }
                return .handled
            }
            if press.modifiers == .option, press.key == .return, selectedIDs.count == 1, let selected {
                if press.phase != .repeat { openBeside(selected) }
                return .handled
            }
            if press.modifiers == .command {
                switch press.key {
                case "a":
                    selectAllVisible()
                    return .handled
                case "v":
                    if let openStack, LibraryStackTransfer.read(from: .general) != nil {
                        _ = pasteStackCaptures(into: openStack.id)
                        return .handled
                    }
                    return pasteCaptures() ? .handled : .ignored
                case "c" where !selectedIDs.isEmpty:
                    copyCaptures(selectionIDsForCopy)
                    return .handled
                default: return .ignored
                }
            }
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
            if layout.wrappedValue != .list, ["+", "=", "-"].contains(press.characters) {
                let percent = tileScale.wrappedValue
                let next = LibraryWallGeometry.keyboardZoomPercent(from: percent, increasing: press.characters != "-")
                if next != percent { tileScale.wrappedValue = next }
                return .handled
            }
            return handleLibraryKey(press.key, extending: press.modifiers.contains(.shift),
                                    repeating: press.phase == .repeat)
        }
    }

    private var paginationFooter: some View {
        HStack {
            if model.loading {
                ProgressView().controlSize(.small).accessibilityLabel("Loading Captures")
            } else if model.hasMore {
                Button("Load More") { Task { await model.loadMore() } }
            }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: Bool.self) { geometry in
            let space = NamedCoordinateSpace.scrollView(axis: .vertical)
            guard let viewport = geometry.bounds(of: space) else { return false }
            let frame = geometry.frame(in: space)
            return frame.minY <= viewport.height + 500 && frame.maxY >= -200
        } action: { nearEnd in
            if nearEnd { Task { await model.loadMore() } }
        }
    }

    private var emptyResults: some View {
        let filtered = hasCaptureFilters || !model.activeTags.isEmpty || (smartSpaceID != nil && model.space != nil)
        let unfilteredLibrary = smartSpaceID == nil && model.scope == "all" && model.space == nil && model.activeTags.isEmpty
            && model.query.isEmpty && !filtered
        let starred = model.scope == "favorites" && model.query.isEmpty
            && !filtered
        return VStack(spacing: 8) {
            if let filter = model.relatedCaptureFilter, !model.unavailableReferences.isEmpty {
                let missing = model.unavailableReferences
                let remaining = filter.removing(missing)
                Image(systemName: "photo.badge.exclamationmark").font(.title).foregroundStyle(.secondary)
                Text(missing.count == 1 ? "A reference is unavailable" : "\(missing.count) references are unavailable")
                    .font(.system(size: 16, weight: .semibold))
                Text("Check Trash or the library’s files. Your saved search is unchanged.")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button(remaining == nil ? "Clear Similar Filter" : "Use Remaining References") {
                    model.relatedCaptureFilter = remaining
                }
                .buttonStyle(.bordered).buttonBorderShape(.capsule)
            } else if let meaning = model.meaningFilter {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text("No results for “\(meaning)”").font(.system(size: 16, weight: .semibold))
                Text("Search by meaning looks for what you mean, not just the words you typed.")
                    .foregroundStyle(.secondary)
            } else if model.space != nil && smartSpaceID == nil && model.query.isEmpty && !filtered {
                emptySpace
            } else {
                Image(systemName: filtered ? "line.3.horizontal.decrease" : starred || unfilteredLibrary ? "tray.full" : model.scope == "trash" ? "trash" : "tray")
                    .font(.system(size: unfilteredLibrary || starred ? 38 : 30, weight: .medium))
                    .padding(.bottom, 8)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(filtered ? "No matches for these filters" : unfilteredLibrary ? "Library is empty" : !model.query.isEmpty ? "No matching captures" : model.scope == "favorites" ? "No starred captures" : "No captures")
                    .font(.system(size: 16, weight: .semibold))
                if filtered {
                    Text("Remove a filter to widen the results.").foregroundStyle(.secondary)
                    Button("Clear filters", action: clearVisibleFilters)
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .padding(.top, 6)
                }
                if starred {
                    Text("Star a capture to keep it one click away.").foregroundStyle(.secondary)
                }
                if unfilteredLibrary {
                    Button(action: { createPicker = true }) {
                        Label("Add capture", systemImage: "plus")
                            .font(.callout.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                            .background(Color.primary, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    if let shortcut = shortcuts.binding(for: .quickCapture), shortcuts.failures[.quickCapture] == nil {
                        HStack(spacing: 4) {
                            Text("Or press")
                            ForEach(Array(shortcut.keycaps.enumerated()), id: \.offset) { _, key in
                                Text(key)
                                    .frame(minWidth: 20)
                                    .padding(.vertical, 2)
                                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                            }
                            Text("in any app")
                        }
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Or press \(shortcut.label) in any app")
                    }
                }
            }
        }
    }

    private var emptySpace: some View {
        VStack(spacing: 8) {
            Path { path in
                path.move(to: CGPoint(x: 10, y: 3))
                path.addLine(to: CGPoint(x: 28, y: 3))
                path.move(to: CGPoint(x: 6, y: 9))
                path.addLine(to: CGPoint(x: 32, y: 9))
                path.move(to: CGPoint(x: 3, y: 15))
                path.addLine(to: CGPoint(x: 35, y: 15))
                path.addQuadCurve(to: CGPoint(x: 37, y: 18), control: CGPoint(x: 38, y: 15))
                path.addLine(to: CGPoint(x: 34, y: 30))
                path.addQuadCurve(to: CGPoint(x: 29, y: 34), control: CGPoint(x: 33, y: 34))
                path.addLine(to: CGPoint(x: 9, y: 34))
                path.addQuadCurve(to: CGPoint(x: 4, y: 30), control: CGPoint(x: 5, y: 34))
                path.addLine(to: CGPoint(x: 1, y: 18))
                path.addQuadCurve(to: CGPoint(x: 3, y: 15), control: CGPoint(x: 0, y: 15))
                path.closeSubpath()
            }
                .stroke(style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                .foregroundStyle(.secondary)
                .frame(width: 38, height: 36)
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text("This space is empty").font(.system(size: 16, weight: .semibold)).foregroundStyle(.primary)
            Text("Drag captures onto this space, or pick it from a capture’s space menu.")
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            HStack(spacing: 4) {
                Text("Or drop files here, or press")
                ForEach(["⌘", "V"], id: \.self) { key in
                    Text(key)
                        .frame(minWidth: 22)
                        .padding(.vertical, 2)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                }
                Text("to paste")
            }
            .font(.callout)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Or drop files here, or press Command V to paste")
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.bottom, 30)
    }

    private var handlesLibraryKeys: Bool {
        resultsFocused && !searchFocused && !showingFilterType && !showingFilterSpace && !showingFilterColor && !editingDates && !showingAddFilters && editor == nil && reader == nil && organization == nil
            && captureToRename == nil && newTagIDs.isEmpty && newSpaceIDs.isEmpty
            && !(NSApp.keyWindow?.firstResponder is NSTextView)
    }

    private func toggleCaptureSelection() {
        trashDeletion = nil
        selectingCaptures.toggle()
        if model.scope == "trash" || !selectingCaptures { selectOnly(nil) }
        resultsFocused = true
    }

    private func selectAllVisible() {
        guard !model.loading, !bulkBusy else { return }
        trashDeletion = nil
        selectAllTask?.cancel()
        let vault = model.vault
        let generation = model.generation
        let args = model.captureArguments
        selectAllTask = Task {
            do {
                let data = try await VaultRPC.call("list_ids", args, vault: vault)
                guard !Task.isCancelled, model.vault == vault, model.generation == generation else { return }
                let ids = visibleIDs(try JSONDecoder().decode([String].self, from: data))
                selectedIDs = Set(ids)
                stackSelectionOrder = ids
                selection = ids.first
                anchor = ids.first
                peekID = nil
            } catch {
                if !Task.isCancelled, model.vault == vault, model.generation == generation { model.error = error.localizedDescription }
            }
        }
    }

    private func selectOnly(_ id: String?) {
        trashDeletion = nil
        selectAllTask?.cancel()
        selection = id
        anchor = id
        selectedIDs = id.map { [$0] } ?? []
        stackSelectionOrder = id.map { [$0] } ?? []
        peekID = nil
    }

    private func pick(_ id: String, extending: Bool, toggling: Bool = false) {
        trashDeletion = nil
        selectAllTask?.cancel()
        peekID = nil
        if extending, let anchor {
            let ids = visibleCaptures.map(\.id)
            if let a = ids.firstIndex(of: anchor), let b = ids.firstIndex(of: id) {
                stackSelectionOrder = Array(ids[min(a, b)...max(a, b)])
                selectedIDs = Set(stackSelectionOrder)
                selection = id
                return
            }
        }
        if toggling {
            if selectedIDs.remove(id) == nil {
                selectedIDs.insert(id)
                stackSelectionOrder.append(id)
                selection = id
            } else {
                stackSelectionOrder.removeAll { $0 == id }
                selection = visibleCaptures.first { selectedIDs.contains($0.id) }?.id
            }
            anchor = selection
        } else { selectOnly(id) }
    }

    private var selectionBar: some View {
        HStack {
            Menu("\(selectedIDs.count) selected") {
                bulkActions(selectionIDsForCopy)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            if model.scope == "trash" {
                Button("Restore Selection", systemImage: "arrow.uturn.backward") {
                    organize("restore", ids: selectedIDs.sorted())
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(bulkBusy)
            } else {
                Button("Star Selection", systemImage: "star") { organize("star", ids: selectedIDs.sorted()) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(bulkBusy)
            }
            Button("Clear Selection", systemImage: "xmark") { selectOnly(nil) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background { FrostedSurface(Capsule()) }
        .padding(.vertical, 8)
    }

    private var trashSelectionBar: some View {
        HStack(spacing: 12) {
            Text(selectedIDs.isEmpty ? "Select items" : "\(selectedIDs.count) selected")
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Button("Select All", systemImage: "checkmark.circle") { selectAllVisible() }
                .disabled(model.loading || model.totalCount == 0 || selectedIDs.count == model.totalCount)
            Button("Restore Selection", systemImage: "arrow.uturn.backward") {
                organize("restore", ids: selectedIDs.sorted())
            }
            .disabled(selectedIDs.isEmpty)
            let pending = armedTrashDeletion(all: false)
            Button(pending.map { "Delete \($0.ids.count) Forever" } ?? "Delete Selection Forever",
                   systemImage: "trash", role: .destructive) {
                if let pending {
                    permanentlyDelete(pending.ids)
                } else {
                    trashDeletion = TrashDeletion(all: false, library: model.spaceDragLibrary,
                                                  generation: model.generation, ids: selectedIDs)
                }
            }
            .disabled(selectedIDs.isEmpty || model.loading || loadingTrashDeletion)
        }
        .disabled(bulkBusy)
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background { FrostedSurface(Capsule()) }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func bulkActions(_ ids: [String]) -> some View {
        if model.scope == "trash" {
            Button("Restore from Trash") { organize("restore", ids: ids) }
                .disabled(bulkBusy)
        } else {
            Group {
                Button("Star") { organize("star", ids: ids) }
                Button("Unstar") { organize("unstar", ids: ids) }
                Menu("Add to Space") {
                    SpaceDestinations(model: model, choose: { space in
                        mutate("bulk_organize", ["action": "add_spaces", "ids": ids, "spaces": [space]])
                    }, create: { newSpaceIDs = ids })
                }
                let spaces = model.spaceRows
                Menu("Remove from Space") {
                    ForEach(spaces, id: \.selector) { space in
                        Button(model.spaceMenuLabel(space)) { organize("remove_space", ids: ids, name: space.selector) }
                    }
                }
                .disabled(spaces.isEmpty)
                Menu("Add Tag") {
                    Button("New Tag…") {
                        newTag = ""
                        newTagIDs = ids
                    }
                    ForEach(model.tags, id: \.self) { tag in
                        Button(tag) { organize("add_tag", ids: ids, name: tag) }
                    }
                }
                let tags = model.tags
                Menu("Remove Tag") {
                    ForEach(tags, id: \.self) { tag in
                        Button(tag) { organize("remove_tag", ids: ids, name: tag) }
                    }
                }
                .disabled(tags.isEmpty)
                Button("Tag New or Untagged in Selection…") {
                    taggingTarget = TaggingTarget(ids: ids, mode: .untagged)
                }
                .disabled(ids.isEmpty)
                Button("Retag Entire Selection…") {
                    taggingTarget = TaggingTarget(ids: ids, mode: .all)
                }
                .disabled(ids.isEmpty)
                Divider()
                Button("Move to Trash", role: .destructive) { organize("trash", ids: ids) }
            }
            .disabled(bulkBusy)
        }
    }

    @ViewBuilder
    private func stackManagementActions(_ stack: StackDetail) -> some View {
        Button("Rename Stack…") {
            stackName = stack.name ?? ""
            stackToRename = stack
        }
        Button("Promote to Space") {
            mutate("promote_stack", ["stack": stack.id])
        }
        .disabled(bulkBusy)
        Button("Delete Stack (Keep Captures)") {
            mutate("delete_stack", ["stack": stack.id, "trash_items": false])
        }
        Button("Delete Stack and Trash Captures…", role: .destructive) { stackToTrash = stack }
    }

    private func stackPane(_ stack: StackDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(stack.title).font(.headline)
                Text("\(stack.members.count) captures").foregroundStyle(.secondary)
                Spacer()
                Button("Paste Captures") { _ = pasteStackCaptures(into: stack.id) }
                Button("Done") { openStack = nil; resultsFocused = true }.keyboardShortcut(.cancelAction)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(stack.members, id: \.self) { id in
                        StackMemberRow(id: id, vault: model.vault,
                                       initial: model.items.first { $0.id == id }, focus: $stackMemberFocus,
                                       members: stack.members) { capture in
                            reader = capture
                        } remove: {
                            mutate("remove_stack_members", ["ids": [id]])
                        }
                        .disabled(bulkBusy)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(librarySurface)
        .onAppear { stackMemberFocus = stack.members.first }
        .onPasteCommand(of: [LibraryStackTransfer.type]) { _ in
            _ = pasteStackCaptures(into: stack.id)
        }
        .onDrop(of: [LibraryStackTransfer.type], isTargeted: nil) {
            dropStackCaptures($0, into: .stack(stack.id))
        }
    }

    private var orderedStackSelection: [String] {
        stackSelectionOrder.filter(selectedIDs.contains)
    }

    private func pasteStackCaptures(into id: String) -> Bool {
        guard let data = LibraryStackTransfer.read(from: .general) else { return false }
        return applyStackTransfer(data, into: .stack(id))
    }

    private func applyStackTransfer(_ data: Data, into target: LibraryStackTransfer.Target) -> Bool {
        if case let .stack(id) = target, openStack?.id != id { return false }
        guard !bulkBusy, let route = LibraryStackTransfer.route(
            data, library: model.spaceDragLibrary, target: target, membership: stacks
        ) else { return false }
        mutate(route.operation, route.arguments)
        return true
    }

    private func dropStackCaptures(_ providers: [NSItemProvider], into target: LibraryStackTransfer.Target) -> Bool {
        let type = LibraryStackTransfer.type.identifier
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(type) }) else { return false }
        let sourceDestination = destination
        let sourceFilter = model.captureFilter
        let sourceKinds = model.kinds
        let sourceSpaceFilters = model.spaceFilters
        let sourceTags = model.activeTags
        _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in
            guard let data else { return }
            Task { @MainActor in
                guard destination == sourceDestination, model.captureFilter == sourceFilter, model.kinds == sourceKinds,
                      model.spaceFilters == sourceSpaceFilters, model.activeTags == sourceTags else { return }
                _ = applyStackTransfer(data, into: target)
            }
        }
        return true
    }

    private struct StackMemberRow: View {
        let id: String
        let vault: URL
        let initial: Capture?
        let focus: FocusState<String?>.Binding
        let members: [String]
        let open: (Capture) -> Void
        let remove: () -> Void
        @State private var loaded: Capture?
        @State private var failed = false

        var body: some View {
            HStack {
                if let capture = initial ?? loaded {
                    Button(capture.displayTitle) { focus.wrappedValue = id }
                        .focused(focus, equals: id)
                        .simultaneousGesture(TapGesture(count: 2).onEnded { open(capture) })
                        .accessibilityAction(named: Text("Open in Reader")) { open(capture) }
                        .onKeyPress(phases: [.down, .repeat]) { press in
                            guard press.modifiers.isEmpty else { return .ignored }
                            let step: Int
                            switch press.key {
                            case .upArrow: step = -1
                            case .downArrow: step = 1
                            case .return: open(capture); return .handled
                            default: return .ignored
                            }
                            focus.wrappedValue = StackKeyboardNavigation.next(in: members, current: id, step: step)
                            return .handled
                        }
                } else {
                    Text(failed ? "Capture unavailable" : "Loading capture…").foregroundStyle(.secondary)
                }
                Spacer()
                Button("Remove from Stack", systemImage: "minus.circle", action: remove)
                    .labelStyle(.iconOnly)
                    .help("Remove from Stack")
            }
            .task(id: id) {
                guard initial == nil, loaded == nil else { return }
                do {
                    let data = try await VaultRPC.call("read", ["id": id], vault: vault)
                    try Task.checkCancellation()
                    loaded = try JSONDecoder().decode(Capture.self, from: data)
                } catch {
                    if !Task.isCancelled { failed = true }
                }
            }
        }
    }

    private func organize(_ action: String, ids: [String], name: String? = nil) {
        var fields: [String: Any] = ["action": action, "ids": ids]
        fields["name"] = name
        mutate("bulk_organize", fields)
    }

    private var trashToolbar: some View {
        let actions = trashOverviewActions
        return HStack(spacing: 12) {
            Button("Restore All", action: actions.restore)
            toolbarDivider
            Button(actions.deleteLabel, role: .destructive, action: actions.delete)
        }
        .buttonStyle(.borderless)
        .disabled(actions.busy || model.loading || model.scopeCounts["trash", default: 0] == 0)
        .modifier(LibraryToolbarCapsule(horizontalPadding: 14))
        .padding(.vertical, 8)
    }

    private var trashOverviewActions: LibraryOverview.TrashActions {
        let pending = armedTrashDeletion(all: true)
        return .init(
            restore: { mutate("bulk_organize", ["action": "restore_all_trash"]) },
            deleteLabel: pending.map { "Delete All \($0.ids.count) Forever?" } ?? "Empty Trash",
            delete: {
                if let pending { permanentlyDelete(pending.ids) }
                else { prepareEmptyTrash() }
            },
            busy: bulkBusy || loadingTrashDeletion
        )
    }

    private func armedTrashDeletion(all: Bool) -> TrashDeletion? {
        guard let pending = trashDeletion, pending.all == all,
              pending.library == model.spaceDragLibrary, pending.generation == model.generation,
              all || pending.ids == selectedIDs else { return nil }
        return pending
    }

    private func prepareEmptyTrash() {
        guard !loadingTrashDeletion, !bulkBusy, !model.loading else { return }
        trashDeletion = nil
        let vault = model.vault
        let library = model.spaceDragLibrary
        let generation = model.generation
        loadingTrashDeletion = true
        Task {
            defer { loadingTrashDeletion = false }
            do {
                let data = try await VaultRPC.call("list_ids", ["scope": "trash"], vault: vault)
                guard model.spaceDragLibrary == library, model.generation == generation,
                      model.scope == "trash", selectedIDs.isEmpty, !bulkBusy else { return }
                let ids = try JSONDecoder().decode([String].self, from: data)
                guard !ids.isEmpty else { return }
                trashDeletion = TrashDeletion(all: true, library: library, generation: generation, ids: Set(ids))
            } catch {
                if model.spaceDragLibrary == library { model.error = error.localizedDescription }
            }
        }
    }

    private func permanentlyDelete(_ ids: Set<String>) {
        guard !ids.isEmpty, !bulkBusy, model.scope == "trash" else { return }
        mutate("delete_trashed", ["ids": ids.sorted()])
    }

    private func mutate(_ operation: String, _ fields: [String: Any]) {
        guard !bulkBusy else { return }
        trashDeletion = nil
        let vault = model.vault
        let library = model.spaceDragLibrary
        let trashedStackMembers: Set<String>
        if fields["trash_items"] as? Bool == true, let id = fields["stack"] as? String {
            trashedStackMembers = Set(stackDetails.first { $0.id == id }?.members ?? [])
        } else {
            trashedStackMembers = []
        }
        bulkBusy = true
        Task {
            defer { bulkBusy = false }
            do {
                let data = try await VaultRPC.call(operation, fields, vault: vault)
                guard model.vault == vault, model.spaceDragLibrary == library else { return }
                if operation == "promote_stack" {
                    struct PromotedSpace: Decodable { let id: String }
                    let space = try JSONDecoder().decode(PromotedSpace.self, from: data)
                    openStack = nil
                    navigate("all", space: space.id)
                    model.refresh()
                    await loadStacks()
                } else if operation == "delete_trashed" {
                    struct Deletion: Decodable { let cleanup_pending: Bool }
                    selectOnly(nil)
                    model.refresh()
                    await loadStacks()
                    if try JSONDecoder().decode(Deletion.self, from: data).cleanup_pending {
                        model.error = "The captures were deleted. Palette will retry removing their files."
                    }
                } else if operation == "bulk_organize" {
                    if let action = fields["action"] as? String {
                        let affected = Set(fields["ids"] as? [String] ?? [])
                        if action == "trash" { similarityCuration.discard(affected) }
                        if action == "restore_all_trash" || (!selectedIDs.isDisjoint(with: affected) &&
                            ["trash", "restore", "inbox", "archive", "remove_space", "remove_tag", "unstar", "schedule"].contains(action)) {
                            selectOnly(nil)
                        }
                    }
                    model.refresh()
                } else {
                    if fields["trash_items"] as? Bool == true {
                        selectAllTask?.cancel()
                        selectedIDs.subtract(trashedStackMembers)
                        if let selection, !selectedIDs.contains(selection) {
                            self.selection = visibleCaptures.first { selectedIDs.contains($0.id) }?.id
                        }
                        if let anchor, !selectedIDs.contains(anchor) { self.anchor = selection }
                        model.refresh()
                    }
                    await loadStacks()
                }
            } catch {
                if model.vault == vault, model.spaceDragLibrary == library { model.error = error.localizedDescription }
            }
        }
    }

    private func loadStacks() async {
        let vault = model.vault
        stackRevision += 1
        let revision = stackRevision
        do {
            let data = try await VaultRPC.call("list_stack_details", [:], vault: vault)
            guard revision == stackRevision, model.vault == vault, !Task.isCancelled else { return }
            let details = try JSONDecoder().decode([StackDetail].self, from: data)
            stackDetails = details
            stacks = details.reduce(into: [:]) { map, stack in
                for id in stack.members { map[id] = stack.id }
            }
            if let openStack {
                self.openStack = details.first { $0.id == openStack.id }
            }
        } catch {
            if revision == stackRevision, model.vault == vault, !Task.isCancelled {
                model.error = error.localizedDescription
            }
        }
    }

    private func showStack(_ item: Capture) {
        opensBesideLibrary = false
        openStack = stackDetails.first { $0.id == stacks[item.id] }
    }

    private func openBeside(_ item: Capture) {
        selectOnly(item.id)
        if showStacks, let stack = stacks[item.id], (stackCounts[stack] ?? 0) > 1 {
            showStack(item)
            return
        }
        openStack = nil
        opensBesideLibrary = LibraryCardOpening.fitsBeside(contentWidth: libraryContentWidth)
        if !opensBesideLibrary { reader = item }
        resultsFocused = true
    }

    private func closeBeside() {
        opensBesideLibrary = false
        resultsFocused = true
    }

    private func openLibraryCapture(_ item: Capture, stackCount: Int) {
        if stackCount > 1 {
            showStack(item)
        } else if let url = LibraryLinkOpening.browser.browserURL(kind: item.kind, source: item.url) {
            openLinkInBrowser(url, captureID: item.id)
        } else {
            reader = item
        }
    }

    private func openLinkInBrowser(_ url: URL, captureID: Capture.ID) {
        let vault = model.vault
        openURL(url) { opened in
            guard opened, model.vault == vault else { return }
            Task { await model.recordOpen(captureID) }
        }
    }

    private func finishPeek() {
        let id = openAfterPeek
        openAfterPeek = nil
        resultsFocused = true
        guard let id, let item = visibleCaptures.first(where: { $0.id == id }) else { return }
        selectOnly(id)
        reader = item
    }

    private func showPeek(_ id: Capture.ID) {
        if visibleCaptures.contains(where: { $0.id == id }) { selectPeek(id) }
    }

    private func selectPeek(_ id: Capture.ID?) {
        guard peekID != id else { return }
        readerPageRequest = nil
        peekID = id
    }

    private var selectionIDsForCopy: [String] {
        let loaded = visibleCaptures.map(\.id).filter(selectedIDs.contains)
        return loaded + selectedIDs.subtracting(loaded).sorted()
    }

    private func copyCaptures(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let markdown = CaptureMarkdown(vault: model.vault)
        let clipboard = NSPasteboard.general
        let changeCount = clipboard.changeCount
        let library = model.spaceDragLibrary
        let order = orderedStackSelection
        let captureIDs = Set(order) == Set(ids) ? order : ids
        Task {
            do {
                let text = try await markdown.render(ids)
                guard model.spaceDragLibrary == library, clipboard.changeCount == changeCount else { return }
                if !LibraryStackTransfer.write(ids: captureIDs, library: library, markdown: text, to: clipboard) {
                    throw LibraryFailure("Could not copy captures to the clipboard.")
                }
            } catch {
                if model.vault == markdown.vault { model.error = error.localizedDescription }
            }
        }
    }

    private func dropCaptures(_ providers: [NSItemProvider]) -> Bool {
        // A drag onto empty library space must never import another copy of the selection.
        guard !providers.contains(where: { $0.hasItemConformingToTypeIdentifier(LibraryStackTransfer.type.identifier) }) else { return false }
        let vault = model.vault
        let space = model.space
        let singleItem = providers.count == 1
        var accepted = false
        let fileProviders = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        if !fileProviders.isEmpty {
            accepted = true
            model.pendingFileDrops += 1
            var remaining = fileProviders.count
            var urls = [URL?](repeating: nil, count: remaining)
            for (index, provider) in fileProviders.enumerated() {
                _ = provider.loadObject(ofClass: NSURL.self) { url, _ in
                    let loaded = (url as? NSURL).map { $0 as URL }
                    DispatchQueue.main.async {
                        urls[index] = loaded?.isFileURL == true ? loaded : nil
                        remaining -= 1
                        guard remaining == 0 else { return }
                        model.pendingFileDrops -= 1
                        guard model.vault == vault, model.space == space else { return }
                        let files = urls.compactMap { $0 }
                        model.importFiles(files, filePickerSource: true, providerFailures: urls.count - files.count)
                    }
                }
            }
        }
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) { continue }
            if provider.canLoadObject(ofClass: NSURL.self) {
                accepted = true
                _ = provider.loadObject(ofClass: NSURL.self) { url, _ in
                    if let url = url as? NSURL {
                        Task { @MainActor in
                            guard model.vault == vault, model.space == space else { return }
                            _ = captureURLs([url as URL], detectSocial: singleItem)
                        }
                    }
                }
            } else if provider.canLoadObject(ofClass: NSString.self) {
                accepted = true
                _ = provider.loadObject(ofClass: NSString.self) { text, _ in
                    if let text = text as? NSString {
                        Task { @MainActor in
                            guard model.vault == vault, model.space == space else { return }
                            _ = captureText(text as String, detectSocial: singleItem)
                        }
                    }
                }
            }
        }
        return accepted
    }

    private func pasteCaptures() -> Bool {
        let clipboard = NSPasteboard.general
        if let urls = clipboard.readObjects(forClasses: [NSURL.self]) as? [URL], captureURLs(urls) {
            return true
        }
        return clipboard.string(forType: .string).map { captureText($0) } ?? false
    }

    private func captureURLs(_ urls: [URL], detectSocial: Bool = true) -> Bool {
        let files = urls.filter(\.isFileURL)
        let links = urls.filter(ContentExtraction.isWebURL)
        if !files.isEmpty { model.importFiles(files, filePickerSource: true) }
        let singleLink = detectSocial && urls.count == 1
        for url in links { savePastedCapture(url.absoluteString, url: url, detectSocial: singleLink) }
        return !files.isEmpty || !links.isEmpty
    }

    private var showsImportStatus: Bool {
        model.pendingFileDrops > 0 || model.fileImportProgress != nil || model.fileImportCompletion != nil
    }

    private var taskStatus: some View {
        VStack(spacing: 0) {
            if showsImportStatus { fileImportStatus.padding(.bottom, 8) }
            CaptureTaggingBatchStatus(batch: model.aiTagging)
        }
        .frame(maxWidth: 420)
    }

    private var fileImportStatus: some View {
        HStack(spacing: 10) {
            if let progress = model.fileImportProgress {
                ProgressView(value: Double(progress.completed), total: Double(progress.total)) {
                    Text("Importing files · \(progress.completed) of \(progress.total)")
                }
                .frame(width: 240)
            } else if model.pendingFileDrops > 0 {
                ProgressView("Reading dropped files…").controlSize(.small)
            } else if let completion = model.fileImportCompletion {
                Label(completion.message, systemImage: completion.failed == 0 ? "checkmark.circle" : "exclamationmark.circle")
                Button("Dismiss", systemImage: "xmark", action: model.dismissFileImportCompletion)
                    .labelStyle(.iconOnly)
            }
        }
        .font(.callout)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background { FrostedSurface(RoundedRectangle(cornerRadius: 14)) }
    }

    private func captureText(_ value: String, detectSocial: Bool = true) -> Bool {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        savePastedCapture(value, url: LibraryClipboard.webURL(value), detectSocial: detectSocial)
        return true
    }

    private func savePastedCapture(_ value: String, url: URL?, detectSocial: Bool = true) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = url?.absoluteString ?? String(text.prefix(100).prefix { !$0.isNewline })
        var fields: [String: Any] = ["title": title, "kind": url == nil ? "note" : "link",
                                     "body": url == nil ? value : ""]
        fields["url"] = url?.absoluteString
        fields["space"] = model.space
        model.save(fields, detectSocial: detectSocial)
    }

    private func handleLibraryKey(_ key: KeyEquivalent, extending: Bool, repeating: Bool = false) -> KeyPress.Result {
        let items = visibleCaptures
        if key == .space, !extending, selectedIDs.count < 2,
           let id = selectedIDs.isEmpty ? peekHover.id : selection,
           items.contains(where: { $0.id == id }) {
            if !repeating { showPeek(id) }
            return .handled
        }
        if [.upArrow, .downArrow, .leftArrow, .rightArrow].contains(key) {
            let step = key == .upArrow || key == .leftArrow ? -1 : 1
            if let index = items.firstIndex(where: { $0.id == selection }),
               items.indices.contains(index + step) {
                pick(items[index + step].id, extending: extending)
            } else if selection == nil {
                selectOnly(items.first?.id)
            }
            return .handled
        }
        if key == .home || key == .end {
            if let id = (key == .home ? items.first : items.last)?.id { pick(id, extending: extending) }
            return .handled
        }
        if key == .escape, opensBesideLibrary {
            closeBeside()
            return .handled
        }
        if key == .escape, trashDeletion != nil {
            trashDeletion = nil
            return .handled
        }
        if key == .escape, selectingTrash { return .handled }
        if key == .escape, selectingCaptures || !selectedIDs.isEmpty {
            selectingCaptures = false
            selectOnly(nil)
            return .handled
        }
        if key == .delete, !selectedIDs.isEmpty, model.scope != "trash" {
            organize("trash", ids: selectedIDs.sorted())
            return .handled
        }
        if !extending, !repeating, !bulkBusy, model.scope != "trash",
           ["p", "s", "t", "r"].contains(key),
           let current = items.first(where: { $0.id == selection }), !current.trashed {
            let ids = selectionIDsForCopy
            let batch = ids.count > 1 ? ids : []
            switch key {
            case "p": organize("star", ids: ids); return .handled
            case "s" where !model.spaceRows.isEmpty:
                organization = OrganizationAction(item: current, batchIDs: batch)
                return .handled
            case "t":
                newTag = ""
                newTagIDs = ids
                return .handled
            case "r" where batch.isEmpty:
                captureTitle = current.title
                captureToRename = current
                return .handled
            default: break
            }
        }
        guard let selected else { return .ignored }
        switch key {
        case .return:
            guard !repeating else { return .handled }
            let count = showStacks ? stacks[selected.id].flatMap { stackCounts[$0] } ?? 0 : 0
            openLibraryCapture(selected, stackCount: count)
        default: return .ignored
        }
        return .handled
    }

    private func triage(_ item: Capture, _ fields: [String: Any]) {
        let items = model.items
        if selection == item.id, let index = items.firstIndex(where: { $0.id == item.id }) {
            selectOnly(items.dropFirst(index + 1).first?.id ?? items.prefix(index).last?.id)
        }
        model.update(item.id, fields)
    }

    private func trash(_ item: Capture) {
        triage(item, ["trashed": true])
    }

    private func aspect(_ item: Capture) -> CGFloat {
        switch item.kind {
        case "image": return item.file.flatMap { imageMetadata[$0]?.aspect } ?? 1
        case "video": return 1.6
        case "pdf": return 0.72
        default: return 1.45
        }
    }

    private func showsCardTitle(_ item: Capture, mode: LibraryLayout) -> Bool {
        let show = mode == .justified ? showJustifiedNames : showNames
        return mode != .list && LinkCoverSource.supported(item)
            ? linkTitleVisibility.visible(layoutShowsNames: show) : show
    }

    @ViewBuilder
    private func captureCell(_ item: Capture, mode: LibraryLayout, stackCount: Int,
                             wallArtworkHeight: CGFloat? = nil) -> some View {
        let active = selectedIDs.contains(item.id)
        let showsTitle = showsCardTitle(item, mode: mode)
        let trashCountdown = item.trashCountdown()
        let fileType = mode != .list && showFileType ? item.displayFileType : nil
        let cardStatus = trashCountdown ?? item.swatch?.hex
            ?? (mode == .list ? listSavedDate(item).formatted(date: .abbreviated, time: .omitted) : nil)
        let cell = Button {
            let modifiers = NSApp.currentEvent?.modifierFlags ?? []
            if !selectingCaptures && LibraryCardOpening.fitsBeside(contentWidth: libraryContentWidth)
                && LibraryCardOpening.opensBeside(modifiers: modifiers) {
                openBeside(item)
                return
            }
            pick(item.id, extending: modifiers.contains(.shift), toggling: selectingCaptures || modifiers.contains(.command))
            resultsFocused = true
        } label: {
            Group {
                if mode == .grid {
                    gridTile(item, active: active, showsTitle: showsTitle, fileType: fileType)
                } else if mode != .list {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: wallArtworkHeight)
                            .overlay { preview(item).clipped() }
                            .overlay(alignment: .topLeading) { fileTypeBadge(fileType) }
                        if showsTitle {
                            Text(item.displayTitle)
                                .font(.callout.weight(.medium))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10)
                                .frame(height: LibraryWallGeometry.wallCaptionHeight)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    listRow(item, selected: active)
                }
            }
            .background(mode == .grid || mode == .list ? Color.clear : Color(nsColor: .controlBackgroundColor),
                        in: RoundedRectangle(cornerRadius: 10))
            .overlay {
                if mode != .grid && mode != .list {
                    RoundedRectangle(cornerRadius: 10)
                        .strokeBorder(active ? Color.accentColor : Color.secondary.opacity(0.16),
                                      lineWidth: active ? 2 : 1)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.11), value: active)
            .overlay(alignment: .bottomTrailing) {
                if mode != .list, let trashCountdown {
                    Text(trashCountdown)
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3)
                        .background(.regularMaterial, in: Capsule())
                        .padding(6)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.displayTitle)
        .accessibilityAction(named: Text("Open")) {
            guard !selectingCaptures else { return }
            selectOnly(item.id)
            openLibraryCapture(item, stackCount: stackCount)
        }
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityValue([cardStatus, fileType].compactMap { $0 }.joined(separator: ", "))
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            guard !selectingCaptures, LibraryCardOpening.opens(on: 2, modifiers: NSApp.currentEvent?.modifierFlags ?? []) else { return }
            selectOnly(item.id)
            openLibraryCapture(item, stackCount: stackCount)
        })
        .contextMenu {
            if active && selectedIDs.count > 1 {
                bulkActions(selectionIDsForCopy)
            } else {
                itemActions(item)
            }
        }
        .modifier(CaptureHoverActions(alignment: mode == .list ? .trailing : .topTrailing, id: item.id, hover: peekHover) { hovered in
            if mode != .list {
                HStack(spacing: 6) {
                    if hovered && !selectingCaptures {
                        peekButton(item)
                    }
                    if stackCount > 1 {
                        Button { showStack(item) } label: {
                            Label("\(stackCount)", systemImage: "square.stack")
                                .font(.caption)
                                .padding(6)
                                .background(.regularMaterial, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Open stack of \(stackCount) captures")
                    }
                }
                .padding(6)
            } else {
                HStack(spacing: 4) {
                    if hovered && !selectingCaptures { peekButton(item) }
                    if stackCount > 1 {
                        Button { showStack(item) } label: {
                            Label("Open stack of \(stackCount) captures", systemImage: "square.stack").labelStyle(.iconOnly)
                        }
                        .buttonStyle(.borderless)
                    }
                    Menu { itemActions(item) } label: {
                        Label("Actions for \(item.displayTitle)", systemImage: "ellipsis").labelStyle(.iconOnly)
                    }
                    .menuStyle(.borderlessButton)
                    .menuIndicator(.hidden)
                    .fixedSize()
                }
                .padding(.trailing, 8)
            }
        })
        if item.trashed {
            cell
        } else {
            cell.captureDrag(id: item.id) {
                let order = orderedStackSelection
                let ids = selectedIDs.contains(item.id) ? (Set(order) == selectedIDs ? order : selectionIDsForCopy) : [item.id]
                let payload = LibraryStackTransfer.data(ids: ids, library: model.spaceDragLibrary)
                if ids.count == 1 { return [CaptureDrag(item, vault: model.vault, payload: payload)] }
                let lookup = Dictionary(model.items.filter { selectedIDs.contains($0.id) && !$0.trashed }
                    .map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
                return ids.compactMap { lookup[$0] }.map { CaptureDrag($0, vault: model.vault, payload: payload) }
            }
        }
    }

    private func peekButton(_ item: Capture) -> some View {
        Button { showPeek(item.id) } label: {
            Label("Peek", systemImage: "eye")
                .labelStyle(.iconOnly)
                .padding(6)
                .background(.regularMaterial, in: Circle())
        }
        .buttonStyle(.plain)
        .help("Peek at \(item.displayTitle)")
    }

    private func listSavedDate(_ item: Capture) -> Date {
        Date(timeIntervalSince1970: Double(item.created_at))
    }

    private func listRow(_ item: Capture, selected: Bool) -> some View {
        let size = LibraryWallGeometry.listPreviewSize(compact: compactList)
        return HStack(spacing: compactList ? 12 : 18) {
            Group {
                if let swatch = item.swatch {
                    swatch.color
                } else if item.kind == "image", let file = item.file {
                    CaptureThumbnail(path: file, version: imageMetadata[file]?.version)
                } else if let thumbnail = item.attachments?.first(where: { ["pdf_thumbnail", "video_thumbnail"].contains($0.kind) })?.fileURL {
                    CaptureThumbnail(path: thumbnail.path, version: nil)
                } else if LinkCoverSource.supported(item), let path = LinkCoverSource.image(in: item, preferred: preferredLinkCover) {
                    CaptureThumbnail(path: path, version: nil)
                } else {
                    VStack(alignment: .leading, spacing: 2) {
                        Image(systemName: icon(item.kind)).font(.system(size: compactList ? 7 : 9))
                        if !compactList && !item.body.isEmpty {
                            Text(item.body.prefix(96)).font(.system(size: 5)).lineLimit(2)
                        }
                    }
                    .foregroundStyle(.secondary)
                    .padding(compactList ? 2 : 4)
                }
            }
            .frame(width: size.width, height: size.height)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 3))
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .accessibilityHidden(true)
            Text(item.displayTitle).font(.callout).lineLimit(1)
            if item.favorite { Image(systemName: "star.fill").foregroundStyle(.secondary) }
            Spacer(minLength: 4)
            Group {
                if let countdown = item.trashCountdown() { Text(countdown) }
                else { Text(listSavedDate(item), format: .relative(presentation: .numeric, unitsStyle: .abbreviated)) }
            }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .accessibilityHidden(true)
        }
        .padding(.leading, compactList ? 6 : 10)
        .padding(.trailing, 68)
        .frame(height: LibraryWallGeometry.listRowHeight(compact: compactList))
        .background(selected ? Color.accentColor.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 6))
        .overlay(alignment: .bottom) { Divider().opacity(0.65) }
    }

    private func gridTile(_ item: Capture, active: Bool, showsTitle: Bool, fileType: String?) -> some View {
        let ext = item.file.map { URL(fileURLWithPath: $0).pathExtension } ?? ""
        let suffix = ext.isEmpty ? "" : "." + ext
        let filename: String
        if item.kind == "post" {
            filename = item.title
        } else if let original = item.attachments?.first(where: \.isOriginal)?.original_filename {
            filename = original
        } else {
            let title = item.displayTitle
            filename = title.lowercased().hasSuffix(suffix.lowercased()) ? title : title + suffix
        }
        return VStack(spacing: 0) {
            Color.clear.aspectRatio(LibraryWallGeometry.gridAspect, contentMode: .fit)
                .overlay { preview(item) }
                .overlay(alignment: .topLeading) { fileTypeBadge(fileType) }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay {
                    if active {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(Color.accentColor, lineWidth: 2)
                    }
                }
            if showsTitle {
                Text(filename)
                    .font(.callout)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity)
                    .frame(height: LibraryWallGeometry.gridCaptionHeight)
            }
        }
    }

    @ViewBuilder
    private func fileTypeBadge(_ fileType: String?) -> some View {
        if let fileType {
            Text(fileType)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(.black.opacity(0.66), in: Capsule())
                .padding(6)
                .accessibilityHidden(true)
        }
    }

    private func preview(_ item: Capture) -> some View {
        Group {
            if LinkCoverSource.supported(item), let path = LinkCoverSource.image(in: item, preferred: preferredLinkCover) {
                CaptureThumbnail(path: path, version: nil).id(path)
            } else if LinkCoverSource.supported(item),
                      let icon = item.attachments?.first(where: { $0.kind == "link_favicon" })?.fileURL?.path {
                CaptureThumbnail(path: icon, version: nil).frame(width: 32, height: 32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if item.kind == "video",
                      let thumbnail = item.attachments?.first(where: { $0.kind == "video_thumbnail" }) {
                CaptureThumbnail(path: thumbnail.path, version: nil)
            } else if item.kind == "image", let file = item.file {
                CaptureThumbnail(path: file, version: imageMetadata[file]?.version)
            } else if let swatch = item.swatch {
                swatch.color.clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: icon(item.kind)).font(.title3)
                    if !item.body.isEmpty {
                        Text(item.body.prefix(240)).font(.caption).lineLimit(3)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .foregroundStyle(.secondary)
            }
        }
        .background(Color.accentColor.opacity(0.07))
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func inspectorPane(width: Double) -> some View {
        Color(nsColor: .separatorColor)
            .frame(width: 1 / displayScale)
            .overlay {
                Color.clear.frame(width: 8).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("Library Scene"))
                        .onChanged { value in
                            if inspectorDragStart == nil { inspectorDragStart = width }
                            inspectorWidth = min(440, max(180, (inspectorDragStart ?? width) - value.translation.width))
                        }
                        .onEnded { _ in inspectorDragStart = nil })
            }
            .zIndex(1)
            .accessibilityLabel("Resize Inspector")
            .accessibilityValue("\(Int(width)) points")
            .accessibilityAdjustableAction { direction in
                let change = direction == .increment ? 10.0 : -10.0
                inspectorWidth = min(440, max(180, width + change))
            }
        ZStack { inspectorContent }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(panelAnimation, value: inspectorTab)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(spacing: 4) {
                    HStack(spacing: 0) {
                        ForEach(InspectorTab.allCases, id: \.self) { tab in
                            let active = inspectorTab == tab
                            Button { withAnimation(panelAnimation) { inspectorTab = tab } } label: {
                                Text(tab.rawValue)
                                    .font(.system(size: width < 220 ? 12 : 13, weight: .semibold))
                                    .lineLimit(1).fixedSize()
                                    .padding(.horizontal, width < 220 ? 5 : 10)
                                    .frame(height: 28)
                                    .background(.primary.opacity(active ? 0.085 : 0), in: Capsule())
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(LibraryPressStyle())
                            .foregroundStyle(active ? .primary : .secondary)
                            .accessibilityAddTraits(active ? .isSelected : [])
                        }
                    }
                    .padding(3)
                    .background { FrostedSurface(Capsule()) }
                    Spacer(minLength: 0)
                    Button("Close Inspector", systemImage: "xmark") { setInspectorVisible(false) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(FrostedIconButtonStyle())
                }
                .padding(.horizontal, width < 220 ? 6 : 10)
                .frame(height: LibraryTitleBar.height)
            }
            .frame(width: width)
            .frame(maxHeight: .infinity, alignment: .top)
            .background { SidebarSurface() }
            .ignoresSafeArea(.container, edges: .top)
    }

    @ViewBuilder
    private var inspectorContent: some View {
        if inspectorTab == .chat {
            ChatInspector(chat: model.chat, model: model, selection: selectedIDs.sorted())
                .transition(panelTransition)
        } else if inspectorTab == .info {
            if let item = selected {
                captureInfo(item, note: CaptureNoteEditor(item: item, model: model))
                    .id(model.vault.appendingPathComponent(item.id))
            } else {
                ContentUnavailableView("Select a capture", systemImage: "info.circle",
                                       description: Text("Select one capture to see its details."))
            }
        } else if let item = selected {
            similarityResults(item, expanded: false)
        } else if let request = similaritySelection {
            if let seeded = seededSimilarity, seeded.selection == request {
                if let anchor = seeded.anchor {
                    similarityResults(anchor, expanded: false)
                } else {
                    ContentUnavailableView(seeded.error == nil ? "Select images" : "Could not load references",
                        systemImage: "photo.on.rectangle.angled",
                        description: Text(seeded.error ?? "Select images to compare their visual style."))
                }
            } else {
                ProgressView("Loading references…").controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ContentUnavailableView("Select a capture", systemImage: "photo.on.rectangle.angled",
                                   description: Text("Select an image to compare visual style or a text capture to find related ideas."))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func toggleSimilarPane() {
        if showsInspectorPane, inspectorTab == .similar {
            setInspectorVisible(false)
        } else if canShowInspectorPane {
            inspectorTab = .similar
            setInspectorVisible(true)
        }
    }

    private func toggleInspectorPane() {
        if !inspectorVisible, selectedIDs.count > 1, inspectorTab != .chat { inspectorTab = .similar }
        setInspectorVisible(!inspectorVisible)
    }

    private func setInspectorVisible(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
            inspectorVisible = visible
        }
    }

    private func showCaptureInfo(_ item: Capture, toggle: Bool = false) {
        guard canShowInspectorPane else { detailsCapture = item; return }
        if toggle, showsInspectorPane, inspectorTab == .info, selected?.id == item.id {
            setInspectorVisible(false)
            return
        }
        selectOnly(item.id)
        inspectorTab = .info
        setInspectorVisible(true)
    }

    private func seedSimilarity(_ request: SimilaritySelection) async {
        guard seededSimilarity?.selection != request else { return }
        do {
            var images: [String: Capture] = [:]
            for start in stride(from: 0, to: request.ids.count, by: 200) {
                let batch = Array(request.ids[start..<min(start + 200, request.ids.count)])
                let data = try await VaultRPC.call("list", ["kind": "image", "related_ids": batch,
                    "limit": batch.count], vault: request.vault)
                try Task.checkCancellation()
                for item in try JSONDecoder().decode([Capture].self, from: data) where item.file != nil {
                    images[item.id] = item
                }
            }
            guard similaritySelection == request else { return }
            let ordered = request.ids.compactMap { images[$0] }
            similarityCuration = ImageCuration(references: ordered.dropFirst().compactMap { item in
                item.file.map { .init(id: item.id, title: item.displayTitle, file: URL(fileURLWithPath: $0)) }
            })
            seededSimilarity = SeededSimilarity(selection: request, anchor: ordered.first)
        } catch {
            guard !Task.isCancelled, similaritySelection == request else { return }
            seededSimilarity = SeededSimilarity(selection: request, anchor: nil, error: error.localizedDescription)
        }
    }

    private func showGraphSimilar(_ items: [GraphEntry]) {
        guard let first = items.first else { return }
        let vault = model.vault, library = model.spaceDragLibrary
        let space = graphSession.space
        graphSession.comparison = Task {
            do {
                let data = try await VaultRPC.call("read", ["id": first.id], vault: vault)
                guard !Task.isCancelled, model.spaceDragLibrary == library, directory == .graph,
                      reader == nil, similarityWorkspace == nil else { return }
                let item = try JSONDecoder().decode(Capture.self, from: data)
                guard !item.trashed else { throw LibraryFailure("This capture is in Trash.") }
                let references = try items.dropFirst().map { entry -> ImageCuration.Image in
                    guard item.kind == "image", let path = entry.source.file else {
                        throw LibraryFailure("Select only available images to use several references.")
                    }
                    return .init(id: entry.id, title: entry.title, file: URL(fileURLWithPath: path))
                }
                similarityCuration = ImageCuration(references: references)
                similarityWorkspace = SimilarityWorkspace(id: library, item: item, graphSpace: space)
            } catch {
                if !Task.isCancelled, model.spaceDragLibrary == library, directory == .graph, reader == nil {
                    model.error = error.localizedDescription
                }
            }
        }
    }

    private func similarityResults(_ item: Capture, expanded: Bool) -> some View {
        let library = model.spaceDragLibrary
        let scope = directory == .graph ? similarityWorkspace?.graphSpace : model.space
        return SimilarCaptureInspector(
            item: item, vault: model.vault, threshold: model.meaningThreshold, dateRevision: model.captureDateRevision,
            libraryRevision: model.generation, space: scope, spaceName: scope.map(model.spaceLabel),
            openCapture: { id in
                guard library == model.spaceDragLibrary else { return }
                similarityWorkspace = nil
                model.incomingID = id
            },
            showInLibrary: { mode, references, excludedSpace in
                guard library == model.spaceDragLibrary else { return }
                similarityWorkspace = nil
                showRelatedResults(from: item, mode: mode, references: references, excludedSpace: excludedSpace)
            },
            selectionActions: { ids in AnyView(bulkActions(ids)) },
            expanded: expanded,
            expand: { similarityWorkspace = SimilarityWorkspace(id: library, item: item) },
            curation: $similarityCuration
        )
        .id(model.vault.appendingPathComponent(item.id))
    }

    private func captureDetails(_ original: Capture) -> some View {
        let item = model.items.first(where: { $0.id == original.id }) ?? original
        return VStack(spacing: 0) {
            HStack {
                Text("Capture Details").font(.headline)
                Spacer()
                Button("Done") { detailsCapture = nil }.keyboardShortcut(.cancelAction)
            }
            .padding(14)
            Divider()
            captureInfo(item, note: CaptureNoteEditor(item: item, model: model))
        }
        .frame(width: 410, height: 620)
    }

    private func captureInfo(_ item: Capture, note: CaptureNoteEditor) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(spacing: 16) {
                        inspectorCover(item)
                        if let path = inspectorArtworkPath(item) {
                            CaptureInspectorPalette(path: path, version: item.version)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 8)
                    HStack(spacing: 6) {
                        Button {
                            captureTitle = item.title
                            captureToRename = item
                        } label: {
                            Text(item.displayTitle).font(.headline).multilineTextAlignment(.leading)
                        }
                        .buttonStyle(.plain)
                        .disabled(item.trashed)
                        .accessibilityLabel("Edit title")
                        .accessibilityValue(item.displayTitle)
                        Spacer(minLength: 0)
                        if !item.trashed {
                            Group {
                                preferenceButton("like", symbol: "hand.thumbsup", item: item)
                                preferenceButton("dislike", symbol: "hand.thumbsdown", item: item)
                            }.labelStyle(.iconOnly).buttonStyle(FrostedIconButtonStyle())
                        }
                    }
                    .padding(.horizontal, 8)
                    if item.kind == "image" || item.description?.isEmpty == false {
                        CaptureStyleInspector(item: item, vault: model.vault).padding(.horizontal, 8)
                    }
                    Divider().opacity(0.4).padding(.horizontal, 8)
                    note
                    inspectorMetadata(item)
                        .padding(.horizontal, 8)
                        .padding(.top, 12)
                    CaptureInspectorComments(item: item, vault: model.vault, revision: model.generation)
                        .padding(.horizontal, 8)
                        .padding(.top, 12)
                }
                .padding(.horizontal, 12)
                .padding(.top, 20)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                inspectorFooter(item)
            }
        }
    }

    @ViewBuilder
    private func inspectorCover(_ item: Capture) -> some View {
        if let source = activeLinkSource(item) {
            Menu { linkCoverActions(item, source: source) } label: {
                inspectorArtwork(item).accessibilityHidden(true)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .accessibilityLabel("Change cover")
        } else {
            Button { reader = item } label: { inspectorArtwork(item) }
                .buttonStyle(.plain)
                .draggable(CaptureDrag(item, vault: model.vault, payload: LibraryStackTransfer.data(ids: [item.id], library: model.spaceDragLibrary)))
                .accessibilityLabel("Open in Reader")
        }
    }

    @ViewBuilder
    private func inspectorArtwork(_ item: Capture) -> some View {
        if item.kind == "quote" || item.kind == "note" {
            Text(verbatim: String(item.body.prefix(240)))
                .font(.system(size: 10, design: item.kind == "quote" ? .serif : .default).weight(.regular))
                .lineLimit(4)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(.background.opacity(0.9), in: RoundedRectangle(cornerRadius: 5))
                .padding(.horizontal, 10)
                .frame(width: 158, height: 118)
                .background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 6))
        } else if let path = inspectorArtworkPath(item) {
            CaptureThumbnail(path: path, version: imageMetadata[path]?.version, fillsFrame: false)
                .frame(height: 118)
        } else {
            preview(item).frame(height: 118).clipped()
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
    }

    private func inspectorArtworkPath(_ item: Capture) -> String? {
        if LinkCoverSource.supported(item) {
            return LinkCoverSource.image(in: item, preferred: preferredLinkCover)
        }
        return item.kind == "image" ? item.file : nil
    }

    private func inspectorMetadata(_ item: Capture) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            let spaces = model.spaceRows.map { row in
                CaptureMembershipSection.Entry(id: row.selector, label: row.name,
                                               searchLabel: model.spaceMenuLabel(row), icon: "folder.fill")
            }
            let selectedSpaces = (item.space_ids ?? item.spaces).map { id in
                spaces.first { $0.id == id } ?? .init(id: id, label: model.spaceLabel(id), icon: "folder.fill")
            }
            CaptureMembershipSection(kind: .space, entries: spaces, selected: selectedSpaces, readOnly: item.trashed,
                                     open: { detailsCapture = nil; navigate("all", space: $0) }) { id, add in
                await model.changeCaptureMembership(item.id, id, field: add ? "add_spaces" : "remove_spaces")
            }
            CaptureMembershipSection(kind: .tag, entries: model.tags.map { .init(id: $0, label: $0, icon: "number") },
                                     selected: item.tags.map { .init(id: $0, label: $0, icon: "number") },
                                     readOnly: item.trashed, open: { detailsCapture = nil; navigate("all", tags: [$0]) }) { tag, add in
                await model.changeCaptureMembership(item.id, tag, field: add ? "add_tags" : "remove_tags")
            }
            CaptureAITaggingButton(item: item, model: model)
                .controlSize(.small)
            CaptureAuthorsView(captureID: item.id, vault: model.vault, onChange: model.refresh)
                .disabled(item.trashed)
                .padding(.bottom, 12)
            Button {
                captureDetailsExpanded.toggle()
            } label: {
                HStack {
                    Text("Details").font(.caption.weight(.medium)).textCase(.uppercase)
                    Spacer()
                    Image(systemName: captureDetailsExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption)
                }
                .foregroundStyle(.secondary)
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(captureDetailsExpanded ? "Expanded" : "Collapsed")
            if captureDetailsExpanded {
                VStack(spacing: 0) {
                    Divider()
                    CaptureInspectorRow("Type", value: LibraryCaptureTypes.title(for: item.kind))
                    if let path = item.file {
                        let filename = item.attachments?.first { $0.path == path }?.original_filename
                        CaptureInspectorFileDetails(path: path, filename: filename,
                                                    showsDimensions: item.kind == "image", version: item.version)
                    }
                    Divider()
                    if let device = item.device_name {
                        HStack {
                            Text("Device").foregroundStyle(.secondary)
                            Spacer()
                            Text(device).lineLimit(1).truncationMode(.middle)
                        }
                        .padding(.vertical, 10)
                        Divider()
                    }
                    CaptureDateControl(item: item, inspector: true) { model.setCaptureDate(item, to: $0) }
                        .padding(.vertical, 10)
                    if let updated = item.updated_at {
                        Divider()
                        HStack {
                            Text("Updated").foregroundStyle(.secondary)
                            Spacer()
                            let date = Date(timeIntervalSince1970: Double(updated) / 1_000)
                            Text(date.formatted(date: .abbreviated, time: .omitted))
                                .help(date.formatted(date: .complete, time: .shortened))
                        }
                        .padding(.vertical, 10)
                    }
                    if let due = item.due_at, item.triage == "later" {
                        Divider()
                        LabeledContent("Due", value: Date(timeIntervalSince1970: Double(due)).formatted(date: .abbreviated, time: .shortened))
                            .padding(.vertical, 10)
                    }
                    if let file = inspectorOriginal(item) {
                        Divider()
                        CaptureInfoOriginal(file: file).padding(.vertical, 10)
                    }
                    Divider()
                    CaptureInfoSource(item: item, vault: model.vault, save: model.saveCaptureSource)
                        .padding(.vertical, 10)
                }
                .font(.callout)
            }
        }
    }

    private func inspectorOriginal(_ item: Capture) -> URL? {
        item.file.flatMap { path in
            FileManager.default.isReadableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
        }
    }

    private func inspectorFooter(_ item: Capture) -> some View {
        HStack(spacing: 6) {
            let copyText = item.url ?? (item.body.isEmpty ? item.displayTitle : item.body)
            let file = inspectorOriginal(item)
            Button(item.kind == "image" && file != nil ? "Copy Image" : file == nil ? "Copy Text" : "Copy File", systemImage: "square.on.square") {
                if item.kind == "image", let file {
                    ImageClipboard.copy(file, model: model)
                    return
                }
                let clipboard = NSPasteboard.general
                clipboard.clearContents()
                if let file {
                    clipboard.writeObjects([file as NSURL])
                } else {
                    clipboard.setString(copyText, forType: .string)
                }
            }
            Button("Show in Finder", systemImage: "folder") {
                NSWorkspace.shared.activateFileViewerSelecting([file ?? model.vault.appendingPathComponent("files")])
            }
            Spacer(minLength: 2)
            if item.trashed {
                Button("Restore from Trash", systemImage: "arrow.uturn.backward") {
                    model.update(item.id, ["trashed": false])
                }
            } else {
                Button {
                    model.update(item.id, ["favorite": !item.favorite])
                } label: {
                    Label("Favorite", systemImage: "bookmark")
                        .foregroundStyle(item.favorite ? Color.accentColor : Color.primary)
                }
                .help(item.favorite ? "Remove Favorite" : "Add Favorite")
                .accessibilityAddTraits(item.favorite ? .isSelected : [])
                Button("Move to Trash", systemImage: "trash") { trash(item) }
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(FrostedIconButtonStyle())
        .padding(.horizontal, 12)
        .frame(height: 58)
    }

    private func preferenceButton(_ value: String, symbol: String, item: Capture) -> some View {
        let active = item.preference == value
        return Button {
            model.update(item.id, ["preference": active ? "neutral" : value])
        } label: {
            Label(value.capitalized, systemImage: active ? "\(symbol).fill" : symbol)
                .foregroundStyle(active ? Color.accentColor : Color.primary)
        }
        .help(active ? "Clear \(value)" : value.capitalized)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    @ViewBuilder
    private func itemActions(_ item: Capture) -> some View {
        if item.kind == "image", let file = item.file {
            Button("Copy Image", systemImage: "doc.on.doc") {
                ImageClipboard.copy(URL(fileURLWithPath: file), model: model)
            }
            Divider()
        }
        Button("Open in Reader") { reader = item }
        Button("Capture Details…") { showCaptureInfo(item) }
        if visibleCaptures.contains(where: { $0.id == item.id }) {
            Button("Open Beside") { openBeside(item) }
            Button("Peek") { showPeek(item.id) }
        }
        Button("Edit…") { editor = CaptureDraft(item, vault: model.vault, library: model.spaceDragLibrary) }
        if !item.trashed {
            if let stackID = stacks[item.id], let stack = stackDetails.first(where: { $0.id == stackID }) {
                if showStacks { Button("Open Stack") { showStack(item) } }
                stackManagementActions(stack)
            }
        }
        if let url = webURL(item) {
            Button("Open Source") { openURL(url) }
        }
        if let source = activeLinkSource(item) {
            Menu("Cover image") { linkCoverActions(item, source: source) }
        }
        if let file = item.file {
            Button("Reveal File in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file)])
            }
        }
        Divider()
        if item.trashed {
            Button("Restore from Trash") { model.update(item.id, ["trashed": false]) }
            Button("Delete Forever", role: .destructive) { permanentlyDelete([item.id]) }
                .disabled(bulkBusy)
        } else {
            preferenceButton("like", symbol: "hand.thumbsup", item: item)
            preferenceButton("dislike", symbol: "hand.thumbsdown", item: item)
            Button(item.favorite ? "Remove Favorite" : "Add Favorite") {
                model.update(item.id, ["favorite": !item.favorite])
            }
            if !model.spaces.isEmpty || !item.spaces.isEmpty {
                Button("Assign Spaces…") { organization = OrganizationAction(item: item) }
            }
            Button("Move to Trash", role: .destructive) { trash(item) }

        }
    }

    private func captureActionsMenu(_ item: Capture?) -> some View {
        Menu {
            if selectedIDs.count > 1 {
                bulkActions(selectionIDsForCopy)
            } else if let item {
                itemActions(item)
            }
            if model.scope != "trash", selectedIDs.count <= 1 {
                if item != nil { Divider() }
                Button("Tag New or Untagged in Library…") {
                    taggingTarget = TaggingTarget(ids: nil, mode: .untagged)
                }
                .disabled(model.scopeCounts["all", default: 0] == 0)
                Button("Retag Entire Library with AI…") {
                    taggingTarget = TaggingTarget(ids: nil, mode: .all)
                }
                .disabled(model.scopeCounts["all", default: 0] == 0)
            }
        } label: {
            libraryToolbarLabel("Capture Actions", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .modifier(LibraryToolbarCapsule(horizontalPadding: 3.5))
        .help("Capture Actions")
    }

    private func activeLinkSource(_ item: Capture) -> URL? {
        guard !item.trashed, LinkCoverSource.supported(item), let source = webURL(item),
              ContentExtraction.isWebURL(source) else { return nil }
        return source
    }

    @ViewBuilder
    private func linkCoverActions(_ item: Capture, source: URL) -> some View {
        let hasCustom = LinkCoverSource.custom.image(in: item) != nil
        Button(hasCustom ? "Replace image…" : "Upload image…") {
            linkCoverTarget = (item, model.spaceDragLibrary)
            choosingLinkCover = true
        }
        Divider()
        Button("Use default") { model.changeLinkCover(item, useDefault: true, clearCustom: true) }
        ForEach([LinkCoverSource.screenshot, .page], id: \.self) { kind in
            if kind.image(in: item) != nil {
                Button {
                    model.changeLinkCover(item, selection: kind, clearCustom: true)
                } label: {
                    if !hasCustom && item.link_cover == kind.rawValue { Label(kind.label, systemImage: "checkmark") }
                    else { Text(kind.label) }
                }
            }
        }
        if hasCustom {
            Button("Remove custom cover", role: .destructive) {
                model.changeLinkCover(item, useDefault: item.link_cover == LinkCoverSource.custom.rawValue,
                                      image: .custom)
            }
        }
        Divider()
        Button("Refresh cover") {
            refreshPageCover(item, source: source)
        }
    }

    private var externalCoverPresented: Binding<Bool> {
        Binding(get: { pendingExternalLinkCover != nil }, set: { if !$0 { pendingExternalLinkCover = nil } })
    }

    @ViewBuilder
    private func externalCoverActions(_ pending: ExternalLinkCover) -> some View {
        Button("Cancel", role: .cancel) {}
        Button("Load Image") {
            guard pending.library == model.spaceDragLibrary else { return }
            model.changeLinkCover(pending.item, image: .page) {
                try await ContentExtraction.webImage(from: pending.image)
            }
        }
    }

    private func externalCoverMessage(_ pending: ExternalLinkCover) -> Text {
        let target = pending.image
        let port = target.port.map { ":\($0)" } ?? ""
        return Text("Download the image from \(target.scheme ?? "")://\(target.host() ?? "")\(port)?")
    }

    private func refreshPageCover(_ item: Capture, source: URL) {
        let library = model.spaceDragLibrary
        Task {
            do {
                let article = try await ContentExtraction.webArticle(from: source)
                guard library == model.spaceDragLibrary else { return }
                guard let image = article.imageURL else { throw LibraryFailure("This page has no supported cover image.") }
                if LinkCoverSource.automaticImage(for: article) != nil {
                    model.changeLinkCover(item, image: .page) { try await ContentExtraction.webImage(from: image) }
                } else {
                    pendingExternalLinkCover = ExternalLinkCover(item: item, image: image, library: library)
                }
            } catch {
                if library == model.spaceDragLibrary { model.error = "Could not change the link cover. " + error.localizedDescription }
            }
        }
    }

    private var capturePicker: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Create capture").font(.headline).padding(.bottom, 4)
            ForEach([("Note","note.text","n"), ("Quote","quote.opening","q"), ("Link","link","l"),
                     ("Media","photo.on.rectangle","m")], id: \.0) { choice in
                Button {
                    createPicker = false
                    switch choice.0 {
                    case "Media": model.reviewMediaCapture()
                    default: newCapture(prefill: ["kind": choice.0.lowercased()])
                    }
                } label: {
                    HStack { Label(choice.0, systemImage: choice.1); Spacer(); Text(choice.2.uppercased()).foregroundStyle(.secondary) }
                        .contentShape(Rectangle()).padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(choice.2)), modifiers: [])
            }
        }
        .padding(14).frame(width: 180)
        .onExitCommand { createPicker = false }
    }

    private func reviewIncomingCapture() {
        guard editor == nil else { return }
        if let fields = model.incomingDraft {
            newCapture(prefill: fields)
            model.incomingDraft = nil
        } else if let attachment = SharedAttachment.next() {
            var draft = CaptureDraft()
            draft.attachment = attachment
            draft.kind = ContentExtraction.attachmentKind(for: attachment.file)
            draft.title = attachment.file.lastPathComponent
            draft.spaces = model.space.map { [$0] } ?? []
            editor = draft
        }
    }

    private func newCapture(prefill: [String: String] = [:]) {
        guard editor == nil else { return }
        var draft = CaptureDraft(library: model.spaceDragLibrary)
        draft.kind = prefill["kind"] ?? (prefill["url"] == nil ? "note" : "link")
        draft.title = prefill["title"] ?? ""
        draft.url = prefill["url"] ?? ""
        draft.body = prefill["body"] ?? ""
        draft.spaces = model.space.map { [$0] } ?? []
        editor = draft
    }

    private func webURL(_ item: Capture) -> URL? {
        guard let value = item.url, let url = URL(string: value),
              let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
              url.host != nil else { return nil }
        return url
    }

    private func icon(_ kind: String) -> String {
        switch kind {
        case "link": return "link"
        case "image": return "photo"
        case "audio": return "waveform"
        case "voiceNote": return "waveform.circle"
        case "video": return "film"
        case "pdf": return "doc.richtext"
        case "note": return "note.text"
        case "color": return "eyedropper"
        default: return "doc"
        }
    }
}

struct LibraryPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.4)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: configuration.isPressed)
    }
}

private struct CaptureDateControl: View {
    let item: Capture
    var inspector = false
    let onChange: (Date) -> Void
    @Environment(\.calendar) private var calendar
    @State private var editing = false
    @State private var day = Date.now

    private var saved: Date { Date(timeIntervalSince1970: Double(item.created_at)) }

    var body: some View {
        HStack {
            Text("Created").foregroundStyle(.secondary)
            if inspector { Spacer() }
            let label = saved.formatted(date: .abbreviated, time: .omitted)
            if item.trashed {
                Text(label)
            } else {
                Button {
                    day = saved
                    editing = true
                } label: {
                    HStack(spacing: 6) {
                        Text(label)
                        if inspector { Image(systemName: "chevron.down").font(.caption) }
                    }
                }
                .buttonStyle(.link)
                .foregroundStyle(inspector ? Color.primary : Color.accentColor)
                .accessibilityLabel("Created, \(label)")
                .help("Change creation date")
                .popover(isPresented: $editing) {
                    DatePicker("Creation date", selection: $day, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .labelsHidden()
                        .padding()
                        .frame(width: 264)
                        .onChange(of: day) { _, selected in
                            guard !calendar.isDate(selected, inSameDayAs: saved) else { return }
                            let time = calendar.dateComponents([.hour, .minute, .second], from: saved)
                            let date = calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0,
                                                     second: time.second ?? 0, of: selected,
                                                     matchingPolicy: .nextTimePreservingSmallerComponents) ?? selected
                            editing = false
                            onChange(date)
                        }
                }
            }
        }
    }
}

struct CaptureThumbnail: View {
    let path: String
    let version: LibraryImages.Version?
    var fillsFrame = true
    @State private var thumbnail: CGImage?
    @Environment(\.displayScale) private var displayScale

    private struct Request: Equatable {
        let path: String
        let version: LibraryImages.Version?
        let size: Int
    }

    var body: some View {
        GeometryReader { geometry in
            let size = LibraryImages.thumbnailSize(for: max(geometry.size.width, geometry.size.height) * displayScale)
            Group {
                if let thumbnail {
                    if fillsFrame {
                        Image(decorative: thumbnail, scale: 1)
                            .resizable().scaledToFill()
                            .frame(width: geometry.size.width, height: geometry.size.height)
                    } else {
                        Image(decorative: thumbnail, scale: 1)
                            .resizable().scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                } else {
                    Image(systemName: "photo")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .task(id: Request(path: path, version: version, size: size)) {
                let image = await LibraryImages.shared.thumbnail(for: path, pixelSize: size)
                if !Task.isCancelled { thumbnail = image }
            }
        }
        .clipped()
        .onChange(of: path) { _, _ in thumbnail = nil }
    }
}

struct CaptureDraft: Identifiable {
    let id = UUID()
    let captureID: String?
    let originalURL: String?
    let library: UUID?
    var attachment: SharedAttachment?
    var inlineImage: Data?
    var kind: String
    var title: String
    var body: String
    var url: String
    var spaces: [String]
    var tags: String
    var attribution: String

    init(_ item: Capture? = nil, vault: URL? = nil, library: UUID? = nil) {
        captureID = item?.id
        self.library = library
        kind = item?.kind ?? "note"
        originalURL = item?.url
        title = item?.title ?? ""
        body = item?.body ?? ""
        url = item?.url ?? ""
        spaces = item?.space_ids ?? item?.spaces ?? []
        tags = item?.tags.joined(separator: ", ") ?? ""
        attribution = item?.attribution ?? ""
        if let vault, let item, InlineNoteImage.hasMarker(item.body), let url = InlineNoteImage.path(in: item) {
            inlineImage = InlineNoteImage.managedData(url, vault: vault)
        }
    }

    var supportsInlineImage: Bool { ["note", "markdown", "md"].contains(kind) }

    var cleanedURL: String { url.trimmingCharacters(in: .whitespacesAndNewlines) }

    var hasNoteContent: Bool {
        [title, body, url, tags].contains { !$0.allSatisfy(\.isWhitespace) }
    }

    var invalidSource: Bool {
        !cleanedURL.isEmpty && cleanedURL != originalURL && URL(string: cleanedURL).map(ContentExtraction.isWebURL) != true
    }

    var canSave: Bool {
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasURL = !cleanedURL.isEmpty
        if invalidSource || (kind == "link" && !hasURL && cleanedURL != originalURL) { return false }
        return hasTitle || hasURL || !body.allSatisfy(\.isWhitespace)
    }

    var fields: [String: Any] {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = body.split(whereSeparator: \.isNewline).first { line in
            !line.trimmingCharacters(in: .whitespaces).isEmpty && (!supportsInlineImage || InlineNoteImage.width(for: String(line)) == nil)
        }
        var fields: [String: Any] = [
            "kind": kind,
            "body": body,
            "tags": tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        ]
        if kind == "note", cleanedURL.isEmpty || !body.allSatisfy(\.isWhitespace) {
            if captureID != nil || !cleanedTitle.isEmpty { fields["title"] = cleanedTitle }
        } else {
            let fallback = firstLine.map { String($0.prefix(100)) } ?? "Untitled"
            fields["title"] = cleanedTitle.isEmpty ? (cleanedURL.isEmpty ? fallback : cleanedURL) : cleanedTitle
        }
        if kind == "quote" {
            let source = attribution.trimmingCharacters(in: .whitespacesAndNewlines)
            fields["attribution"] = source.isEmpty ? NSNull() as Any : source
        }
        fields["spaces"] = spaces
        if captureID == nil && !spaces.isEmpty { fields["triage"] = "archive" }
        if !cleanedURL.isEmpty { fields["url"] = cleanedURL }
        else if captureID != nil { fields["url"] = NSNull() }
        return fields
    }
}

struct CaptureEditor: View {
    @State private var saving = false
    @State private var saved = false
    @State private var failure: String?
    @State private var pendingInlineImage: Data?
    @State private var showingNoteDetails = false
    @State private var showingNoteFormatting = false
    @State var draft: CaptureDraft
    let spaces: [LibraryModel.SpaceAppearance]
    var libraryComposer = false
    var leadingToolbarClearance: CGFloat = 0
    @State private var confirmingDiscard = false
    var showNoteShortcuts: () -> Void = {}
    let close: () -> Void
    let save: ([String: Any]) async throws -> Bool

    var body: some View {
        Group {
            if libraryComposer { noteComposer } else { captureForm }
        }
        .disabled(saving)
        .alert("Couldn’t save capture", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }

    private var captureForm: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.captureID == nil ? "New " + draft.kind.capitalized : "Edit Capture").font(.title2.weight(.semibold))
            Form {
                TextField("Title", text: $draft.title)
                if let attachment = draft.attachment {
                    LabeledContent("Attachment", value: attachment.file.lastPathComponent)
                }
                if draft.kind == "quote" { TextField("Attribution", text: $draft.attribution) }
                if draft.kind == "link" || !draft.url.isEmpty { TextField("URL", text: $draft.url) }
                if !spaces.isEmpty || !draft.spaces.isEmpty {
                    LabeledContent("Spaces") {
                        SpacesMenu(spaces: spaces, selected: $draft.spaces)
                    }
                }
                TextField("Tags", text: $draft.tags, prompt: Text("Comma-separated"))
                LabeledContent("Body") {
                    markdown
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { close() }.keyboardShortcut(.cancelAction)
                saveButton
            }
        }
        .padding(24)
        .frame(maxWidth: 780, maxHeight: .infinity)
    }

    private var noteComposer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Button("Close note", systemImage: "xmark") {
                    if draft.hasNoteContent || pendingInlineImage != nil { confirmingDiscard = true }
                    else { close() }
                }
                .keyboardShortcut(.cancelAction)
                .labelStyle(.iconOnly)
                .buttonStyle(FrostedIconButtonStyle())
                .help("Close note")
                .confirmationDialog("Discard this note?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                    Button("Discard Note", role: .destructive, action: close)
                    Button("Keep Editing", role: .cancel) {}
                }
                if !spaces.isEmpty || !draft.spaces.isEmpty {
                    SpacesMenu(spaces: spaces, selected: $draft.spaces, libraryLabel: true)
                        .menuStyle(.borderlessButton)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: 146)
                        .modifier(LibraryToolbarCapsule(horizontalPadding: 10))
                }
                Spacer(minLength: 0)
                Button("Note details", systemImage: "slider.horizontal.3") { showingNoteDetails.toggle() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(FrostedIconButtonStyle())
                    .foregroundStyle(draft.invalidSource ? Color.orange : Color.primary)
                    .help(draft.invalidSource ? "Check the source URL" : "Title, tags, source and formatting")
                    .popover(isPresented: $showingNoteDetails, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Note details").font(.headline)
                            TextField("Title", text: $draft.title).accessibilityLabel("Title")
                            TextField("Tags", text: $draft.tags, prompt: Text("Tags, separated by commas"))
                            TextField("Source URL", text: $draft.url)
                            if draft.invalidSource {
                                Text("Enter a web address starting with http:// or https://.")
                                    .font(.callout).foregroundStyle(.secondary)
                            }
                            Toggle("Show formatting tools", isOn: $showingNoteFormatting)
                        }
                        .padding(16)
                        .frame(width: 290)
                    }
                saveButton
                    .font(.system(size: 13, weight: .medium))
                    .buttonStyle(.borderless)
                    .frame(width: 60)
                    .modifier(LibraryToolbarCapsule())
                    .help(draft.invalidSource ? "Check the source URL in Note details" : "Save note (⌘Return)")
            }
            .padding(.horizontal, 12)
            .padding(.leading, leadingToolbarClearance)
            .frame(height: LibraryTitleBar.height)
            markdown
                .frame(maxWidth: 650, maxHeight: .infinity)
                .padding(.horizontal, 28)
                .padding(.top, 28)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottomTrailing) {
            Button(action: showNoteShortcuts) {
                Text("M↓")
                    .font(.system(size: 8, weight: .bold))
                    .padding(2)
                    .overlay { RoundedRectangle(cornerRadius: 2).strokeBorder(lineWidth: 1) }
                    .frame(width: 16, height: 16)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel("Markdown shortcuts")
            .help("Markdown shortcuts")
            .padding(.trailing, 18)
            .padding(.bottom, 18)
        }
    }

    private var markdown: some View {
        MarkdownEditor(text: $draft.body, inlineImageAllowed: draft.supportsInlineImage,
                       inlineImage: pendingInlineImage ?? draft.inlineImage, pendingImage: pendingInlineImage,
                       onImage: { pendingInlineImage = $0 }, pageStyle: libraryComposer,
                       showingFormatting: $showingNoteFormatting)
    }

    private var saveButton: some View {
        Button("Save") {
            saving = true
            Task {
                defer { saving = false }
                do {
                    guard try await persist() else { return }
                    saved = true
                    close()
                } catch { failure = error.localizedDescription }
            }
        }
        .keyboardShortcut(libraryComposer ? KeyboardShortcut(.return, modifiers: .command) : .defaultAction)
        .disabled(!draft.canSave || saving || saved)
    }

    private func persist() async throws -> Bool {
        var fields = draft.fields
        guard let png = pendingInlineImage, InlineNoteImage.hasMarker(draft.body) else { return try await save(fields) }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Scrollable-note-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appendingPathComponent("Pasted image.png")
        try png.write(to: file, options: .atomic)
        fields[InlineNoteImage.kind] = file.path
        return try await save(fields)
    }
}

private struct SpacesMenu: View {
    let spaces: [LibraryModel.SpaceAppearance]
    @Binding var selected: [String]
    var libraryLabel = false

    var body: some View {
        let groups = Dictionary(grouping: spaces) { $0.name.folding(options: .caseInsensitive, locale: nil) }
        Menu {
            if libraryLabel {
                Button("Library", systemImage: "tray.fill") { selected = [] }
                if !spaces.isEmpty { Divider() }
            }
            ForEach(spaces, id: \.selector) { space in
                let key = space.name.folding(options: .caseInsensitive, locale: nil)
                let duplicate = groups[key, default: []].count > 1
                Toggle(duplicate ? space.name + " — " + space.selector : space.name, isOn: Binding(
                    get: { selected.contains(space.selector) },
                    set: { active in
                        if active {
                            if !selected.contains(space.selector) { selected.append(space.selector) }
                        } else {
                            selected.removeAll { $0 == space.selector }
                        }
                    }
                ))
            }
        } label: {
            let title = selected.isEmpty ? (libraryLabel ? "Library" : "None")
                : selected.map { id in spaces.first { $0.selector == id }?.name ?? id }.joined(separator: ", ")
            if libraryLabel {
                Label(selected.count > 1 ? "\(selected.count) spaces" : title,
                      systemImage: selected.isEmpty ? "tray.fill" : "folder")
                    .lineLimit(1).help(title)
                    .accessibilityLabel("Space, \(title)")
            } else {
                Text(title).lineLimit(1)
            }
        }
    }
}

private struct SpaceAssignment: View {
    @Environment(\.dismiss) private var dismiss
    let spaces: [LibraryModel.SpaceAppearance]
    @State var selected: [String]
    var additive = false
    let save: ([String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(additive ? "Add to Spaces" : "Assign Spaces").font(.headline)
            SpacesMenu(spaces: spaces, selected: $selected)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(selected)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(additive && selected.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}

enum LibraryTitleBar {
    static let height: CGFloat = 46
    static let sidebarControlsLeading: CGFloat = 86
    static let compactControlsWidth: CGFloat = 186
    static let windowControlsLeadingCenter: CGFloat = 20
    static let windowControlsSpacing: CGFloat = 23
}

private struct LibraryFilterChip: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        content
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(active ? Color.primary : Color.secondary)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(active ? Color.primary.opacity(0.08) : Color.clear, in: Capsule())
    }
}

enum LibraryLayout: String, Codable, CaseIterable {
    case grid = "Grid", masonry = "Masonry", justified = "Justified", list = "List"

    var usesAdjustableGap: Bool { self != .list }

    var icon: String {
        switch self {
        case .grid: return "square.grid.2x2"
        case .masonry: return "rectangle.split.2x1"
        case .justified: return "rectangle.split.1x2"
        case .list: return "list.bullet"
        }
    }
}

private struct CaptureWall<Cell: View>: View {
    let items: [Capture]
    let layout: LibraryWallGeometry.ViewportIndex
    let width: CGFloat
    let selectedIndex: Int?
    let cell: (Capture, CGRect) -> Cell
    private let band: CGFloat = 256
    @State private var viewport = Viewport(first: 0, last: 5)

    private struct Viewport: Equatable {
        let first: Int
        let last: Int
    }

    var body: some View {
        let height = layout.height
        let frames = layout.frames
        let window = CGFloat(max(0, viewport.first - 1)) * band ..< CGFloat(max(1, viewport.last + 2)) * band
        let tiles = layout.visibleIndices(y: window)
            .map { WallTile(capture: items[$0], frame: frames[$0]) }
        Color.clear
            .frame(width: width, height: height)
            .overlay(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(tiles) { tile in
                        cell(tile.capture, tile.frame)
                            .frame(width: tile.frame.width, height: tile.frame.height, alignment: .top)
                            .position(x: tile.frame.midX, y: tile.frame.midY)
                    }
                }
                .frame(width: width, height: height, alignment: .topLeading)
            }
            .background(alignment: .topLeading) {
                if let index = selectedIndex, frames.indices.contains(index) {
                    CaptureWallScrollTarget(id: items[index].id, frame: frames[index])
                        .frame(width: 0, height: 0)
                }
            }
            .onGeometryChange(for: Viewport.self) { geometry in
                let space = NamedCoordinateSpace.scrollView(axis: .vertical)
                let height = geometry.bounds(of: space)?.height ?? 900
                let y = max(0, -geometry.frame(in: space).minY)
                return Viewport(first: Int(y / band), last: Int((y + height) / band))
            } action: { viewport = $0 }
    }

    private struct WallTile: Identifiable {
        let capture: Capture
        let frame: CGRect
        var id: Capture.ID { capture.id }
    }
}

private struct CaptureWallScrollTarget: NSViewRepresentable {
    let id: Capture.ID
    let frame: CGRect

    final class Anchor: NSView {
        var target: Capture.ID?
        var tile: CGRect = .null
        var revealed: CGRect?
    }

    func makeNSView(context: Context) -> Anchor { Anchor() }

    func updateNSView(_ anchor: Anchor, context: Context) {
        guard anchor.target != id || anchor.tile != frame else { return }
        if anchor.target != id { anchor.revealed = nil }
        anchor.target = id
        anchor.tile = frame
        DispatchQueue.main.async { [weak anchor] in
            guard let anchor, anchor.target == id, anchor.tile == frame, let scroll = anchor.enclosingScrollView,
                  let document = scroll.documentView else { return }
            let origin = anchor.convert(CGPoint.zero, to: document)
            func position(_ tile: CGRect) -> CGRect {
                let y = document.isFlipped ? origin.y + tile.minY : origin.y - tile.maxY
                return CGRect(x: origin.x, y: y, width: 1, height: tile.height)
            }
            // Metadata can reflow a selected tile. Avoid pulling it back after a manual scroll.
            if let previous = anchor.revealed, !scroll.documentVisibleRect.intersects(position(previous)) { return }
            anchor.revealed = frame
            document.scrollToVisible(position(frame))
        }
    }
}

private final class CaptureHover {
    var id: Capture.ID?
}

private struct CaptureHoverActions<Actions: View>: ViewModifier {
    let alignment: Alignment
    let id: Capture.ID
    let hover: CaptureHover
    @ViewBuilder let actions: (Bool) -> Actions
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .overlay(alignment: alignment) {
                actions(hovering).animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovering)
            }
            .onHover { inside in
                hovering = inside
                if inside { hover.id = id }
                else if hover.id == id { hover.id = nil }
            }
            .onDisappear {
                if hover.id == id { hover.id = nil }
            }
    }
}
