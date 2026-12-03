import AppKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

@MainActor
struct LibraryView: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("libraryLayouts") private var savedLayouts = Data()
    @Environment(\.openURL) private var openURL
    @Environment(\.openWindow) private var openWindow
    @AppStorage("libraryTileSize") private var tileSize = 155.0
    @AppStorage("libraryTileGap") private var tileGap = 32.0
    @AppStorage("libraryShowNames") private var showNames = true
    @AppStorage("libraryShowFileType") private var showFileType = true
    @State private var displaySettings = false
    @State private var showingSearch = false
    @State private var backStack: [Destination] = []
    @State private var forwardStack: [Destination] = []
    @FocusState private var searchFocused: Bool
    @FocusState private var resultsFocused: Bool
    @State private var showingTags = false
    @State private var collapsedAreas: Set<String> = []
    @State private var peeking = false
    @State private var organization: OrganizationAction?
    @State private var spaceToDelete: String?
    @State private var selection: String?
    @State private var selectedIDs: Set<String> = []
    @State private var anchor: String?
    @State private var stacks: [String: String] = [:]
    @State private var expandedStacks: Set<String> = []
    @State private var stackRevision = 0
    @State private var bulkBusy = false
    @State private var newTagIDs: [String] = []
    @State private var newTag = ""
    @State private var dateFilter: Int?
    @State private var aiCapture: Capture?
    @State private var inspectorVisible = true
    @State private var sidebarVisible = true
    @AppStorage("librarySidebarWidth") private var sidebarWidth = 220.0
    @State private var dragStart: Double?
    @State private var createPicker = false
    @State private var editor: CaptureDraft?
    @State private var reader: Capture?
    @State private var nameAction: NameAction?
    @State private var spaceName = ""

    private struct Destination: Equatable {
        var scope = "all"
        var space: String?
        var tag: String?
        var tagsDirectory = false
    }

    private var destination: Destination {
        Destination(scope: model.scope, space: model.space, tag: model.tag, tagsDirectory: showingTags)
    }

    private var selected: Capture? {
        guard selectedIDs.count == 1 else { return nil }
        return model.items.first { $0.id == selection }
    }

    private var selectedCaptures: [Capture] {
        filteredCaptures.filter { selectedIDs.contains($0.id) }
    }

    private var showStacks: Bool {
        model.scope == "all" && model.tag == nil && model.query.isEmpty
            && model.kind == nil && model.preference == nil && dateFilter == nil
    }

    // shortcut: filter loaded captures until LibraryModel forwards the saved-date filter to list and count.
    private var filteredCaptures: [Capture] {
        guard let days = dateFilter,
              let start = Calendar.current.date(byAdding: .day, value: -days, to: Date())
        else { return model.items }
        return model.items.filter { Double($0.created_at) >= start.timeIntervalSince1970 }
    }

    private var stackCounts: [String: Int] {
        Dictionary(grouping: filteredCaptures.compactMap { stacks[$0.id] }, by: { $0 }).mapValues(\.count)
    }

    private var visibleCaptures: [Capture] {
        guard showStacks else { return filteredCaptures }
        var seen: Set<String> = []
        return filteredCaptures.filter { item in
            guard let stack = stacks[item.id], !expandedStacks.contains(stack) else { return true }
            return seen.insert(stack).inserted
        }
    }

    private enum NameAction {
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
        let later: Bool
        var id: String { item.id }
    }

    private var isInbox: Bool { ["inbox", "later", "archive"].contains(model.scope) }

    private var layout: Binding<LibraryLayout> {
        let viewKey: String
        if let space = model.space { viewKey = "space:" + space }
        else if let tag = model.tag { viewKey = "tag:" + tag }
        else { viewKey = "scope:" + model.scope }
        return Binding {
            let values = try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts)
            return values?[viewKey] ?? (isInbox ? .list : .masonry)
        } set: { layout in
            var values = (try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts)) ?? [:]
            values[viewKey] = layout
            if let encoded = try? JSONEncoder().encode(values) { savedLayouts = encoded }
        }
    }

    private var title: String {
        if showingTags { return "Tags" }
        if let space = model.space { return space }
        if let tag = model.tag { return "#\(tag)" }
        switch model.scope {
        case "inbox": return "Inbox"
        case "favorites": return "Starred"
        case "later": return "Later"
        case "archive": return "Archive"
        case "trash": return "Trash"
        default: return "Library"
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            if sidebarVisible {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Spacer(minLength: 78)
                        Button { createPicker = true } label: { Label("Create Capture", systemImage: "plus") }
                            .popover(isPresented: $createPicker) { capturePicker }
                        Button { sidebarVisible = false } label: { Label("Hide Sidebar", systemImage: "sidebar.left") }
                            .keyboardShortcut("b")
                    }
                    .labelStyle(.iconOnly).buttonStyle(.borderless)
                    .padding(.trailing, 14).frame(height: 52)
                    sidebar
                }
                .frame(width: min(280, max(180, sidebarWidth)))
                .background(.bar)
                Rectangle().fill(Color(nsColor: .separatorColor)).frame(width: 1)
                    .overlay {
                        Color.clear.frame(width: 10).contentShape(Rectangle())
                            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("Library Scene"))
                                .onChanged { value in
                                    if dragStart == nil { dragStart = min(280, max(180, sidebarWidth)) }
                                    sidebarWidth = min(280, max(180, (dragStart ?? 220) + value.translation.width))
                                }.onEnded { _ in dragStart = nil })
                            .onTapGesture(count: 2) { sidebarWidth = 220 }
                    }
                    .accessibilityLabel("Resize sidebar")
                    .accessibilityValue("\(Int(sidebarWidth)) points")
                    .accessibilityAdjustableAction { direction in
                        sidebarWidth = min(280, max(180, sidebarWidth + (direction == .increment ? 10 : -10)))
                    }
            }
            if let draft = editor {
                CaptureEditor(draft: draft, spaces: model.spaces, close: { editor = nil }) { fields in
                    try await model.persistDraft(fields, id: draft.captureID)
                }
                .id(draft.id)
            } else {
            HSplitView {
                VStack(spacing: 0) {
                    header
                    Divider()
                    if showingTags {
                        tagsDirectory
                    } else {
                        ScrollViewReader { scroll in
                            results
                                .onChange(of: selection) { _, id in
                                    if let id { scroll.scrollTo(id) }
                                }
                        }
                        if selectedIDs.count > 1 { selectionBar } else { displayBar }
                        if isInbox && selectedIDs.count <= 1 { inboxBar }
                    }
                }
                .frame(minWidth: 330)
                .background(Color(nsColor: .windowBackgroundColor))
                if inspectorVisible, let selected {
                    inspector(selected)
                        .frame(minWidth: 235, idealWidth: 290, maxWidth: 440)
                }
            }
            }
        }
        .coordinateSpace(name: "Library Scene")
        .ignoresSafeArea(.container, edges: .top)
        .sheet(item: $reader) { item in
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button("Done") { reader = nil }
                        .keyboardShortcut(.cancelAction)
                }
                .padding(12)
                Divider()
                CaptureReader(item: item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minWidth: 640, idealWidth: 850, minHeight: 420, idealHeight: 650)
        }
        .sheet(item: $aiCapture) { item in
            CaptureAIActionView(item: item, model: model)
        }
        .alert("Add Tag", isPresented: Binding(
            get: { !newTagIDs.isEmpty }, set: { if !$0 { newTagIDs = [] } }
        )) {
            TextField("Tag", text: $newTag)
            Button("Cancel", role: .cancel) {}
            Button("Add") { organize("add_tag", ids: newTagIDs, name: newTag) }
                .disabled(newTag.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(item: $organization) { action in
            if action.later {
                LaterEditor(dueAt: action.item.due_at) { date in
                    if let date {
                        triage(action.item, ["triage": "later", "due_at": Int(date.timeIntervalSince1970)])
                    } else {
                        triage(action.item, ["triage": "inbox", "due_at": NSNull()])
                    }
                }
            } else {
                SpaceAssignment(spaces: model.spaces, selected: action.item.spaces) { spaces in
                    if action.item.triage == "inbox", !spaces.isEmpty {
                        triage(action.item, ["spaces": spaces, "triage": "archive", "due_at": NSNull()])
                    } else {
                        model.update(action.item.id, ["spaces": spaces])
                    }
                }
            }
        }
        .alert(nameAction?.title ?? "Name", isPresented: Binding(
            get: { nameAction != nil }, set: { if !$0 { nameAction = nil } }
        )) {
            TextField("Name", text: $spaceName)
            Button("Cancel", role: .cancel) {}
            Button("Save") {
                let name = spaceName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                switch nameAction {
                case .space: model.addSpace(name)
                case .area: model.addArea(name)
                case let .rename(old): if name != old { model.renameSpace(old, name) }
                case nil: break
                }
            }
        }
        .confirmationDialog("Delete Space?", isPresented: Binding(
            get: { spaceToDelete != nil }, set: { if !$0 { spaceToDelete = nil } }
        ), titleVisibility: .visible, presenting: spaceToDelete) { space in
            Button("Delete Space", role: .destructive) {
                if model.space == space { navigate("all") }
                model.deleteSpace(space)
            }
        } message: { space in
            Text("Delete “\(space)” and remove it from its captures?")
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
        .onChange(of: model.incomingDraft, initial: true) { _, fields in
            guard let fields else { return }
            newCapture(prefill: fields)
            model.incomingDraft = nil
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
        .task(id: model.vault) { await loadStacks() }
        .onChange(of: visibleCaptures.map(\.id)) { _, ids in
            selectedIDs.formIntersection(ids)
            if let selection, !selectedIDs.contains(selection) {
                self.selection = ids.first(where: selectedIDs.contains)
            }
        }
        .onChange(of: model.vault) { _, _ in
            stacks = [:]
            expandedStacks = []
            aiCapture = nil
            reader = nil
            newTagIDs = []
            selectOnly(nil)
            showingTags = false
            backStack.removeAll()
            forwardStack.removeAll()
        }
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                destination("Library", icon: "square.stack", active: !showingTags && model.scope == "all" && model.space == nil && model.tag == nil) { navigate("all") }
                destination("Inbox", icon: "tray", active: isInbox) { navigate("inbox") }
                destination("Starred", icon: "bookmark.fill", active: model.scope == "favorites") { navigate("favorites") }
                destination("Tags", icon: "tag.fill", active: showingTags || model.tag != nil) {
                    navigate("all", tagsDirectory: true)
                }
                destination("Trash", icon: "trash", active: model.scope == "trash") { navigate("trash") }

                HStack {
                    Text("Spaces")
                    Spacer()
                    Menu {
                        Button("New Space") { editName(.space) }
                        Button("New Area") { editName(.area) }
                    } label: {
                        Label("Add Space or Area", systemImage: "plus")
                    }
                    .labelStyle(.iconOnly)
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Add Space or Area")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.top, 18)
                if model.spaces.isEmpty && model.areas.isEmpty {
                    VStack(spacing: 10) {
                        Text("No spaces yet").foregroundStyle(.secondary)
                        Button { editName(.space) } label: { Label("New Space", systemImage: "plus") }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 32)
                }
                ForEach(model.spaces.filter { model.spaceAreas[$0] == nil }, id: \.self) { space in
                    spaceRow(space)
                }
                ForEach(model.areas, id: \.self) { area in
                    DisclosureGroup(isExpanded: Binding(
                        get: { !collapsedAreas.contains(area) },
                        set: { expanded in
                            if expanded { collapsedAreas.remove(area) }
                            else { collapsedAreas.insert(area) }
                        }
                    )) {
                        ForEach(model.spaces.filter { model.spaceAreas[$0] == area }, id: \.self) { space in
                            spaceRow(space)
                        }
                    } label: {
                        Text(area).font(.subheadline.weight(.medium))
                    }
                    .padding(.horizontal, 8)
                }

            }
            .padding(10)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) {
                Divider()
                Menu {
                    Button("Show Library Folder") {
                        NSWorkspace.shared.activateFileViewerSelecting([model.vault])
                    }
                    Button("Open Library Folder…", action: model.chooseVault)
                    Divider()
                    Button("Import Files…", action: model.importFiles)
                } label: {
                    Label(model.vault.lastPathComponent, systemImage: "externaldrive")
                        .lineLimit(1)
                }
                .menuStyle(.borderlessButton)
                .padding(10)
                .help("Workspace")

            }
        }
    }

    private func destination(_ name: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .foregroundStyle(active ? .primary : .secondary)
                .padding(.vertical, 9)
                .background(active ? Color.primary.opacity(0.10) : .clear, in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func spaceRow(_ space: String) -> some View {
        destination(space, icon: "folder", active: model.space == space) { navigate("all", space: space) }
            .contextMenu {
                Button("Copy Space for Agent") { copyForAgent(space: space) }
                Divider()
                Button("Rename…") { editName(.rename(space), initial: space) }
                Menu("Move to Area") {
                    ForEach(model.areas, id: \.self) { area in
                        Button(area) { model.setSpaceArea(space, area) }
                    }
                    if model.spaceAreas[space] != nil {
                        Button("Remove from Area") { model.setSpaceArea(space, nil) }
                    }
                }
                .disabled(model.areas.isEmpty && model.spaceAreas[space] == nil)
                Button("Delete Space…", role: .destructive) { spaceToDelete = space }
            }
    }

    private func editName(_ action: NameAction, initial: String = "") {
        spaceName = initial
        nameAction = action
    }

    private var tagsDirectory: some View {
        ScrollView {
            LazyVStack(spacing: 5) {
                let tags = model.tags.filter { model.query.isEmpty || $0.localizedCaseInsensitiveContains(model.query) }
                if tags.isEmpty {
                    Text(model.query.isEmpty ? "No tags" : "No matching tags")
                        .foregroundStyle(.secondary).padding()
                }
                ForEach(tags, id: \.self) { tag in
                    destination(tag, icon: "tag", active: false) {
                        model.query = ""
                        navigate("all", tag: tag)
                    }
                }
            }
            .padding(14)
        }
    }

    private var inboxBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                Picker("Inbox View", selection: Binding(get: { model.scope }, set: { navigate($0) })) {
                    Text("Inbox").tag("inbox")
                    Text("Later").tag("later")
                    Text("Archive").tag("archive")
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .fixedSize()
                Spacer()
                if let selected {
                    if !model.spaces.isEmpty {
                        Button("Assign") { organization = OrganizationAction(item: selected, later: false) }
                    }
                    if model.scope != "archive" {
                        Button("Archive") { archive(selected) }
                    }
                    Button {
                        organization = OrganizationAction(item: selected, later: true)
                    } label: {
                        Label("Later", systemImage: "clock")
                    }
                    .labelStyle(.iconOnly)
                    .help("Save for Later")
                    Button(role: .destructive) {
                        trash(selected)
                    } label: {
                        Label("Trash", systemImage: "trash")
                    }
                    .labelStyle(.iconOnly)
                    .help("Move to Trash")
                }
            }
            .padding(10)
        }
    }

    private func navigate(_ scope: String, space: String? = nil, tag: String? = nil, tagsDirectory: Bool = false) {
        let next = Destination(scope: scope, space: space, tag: tag, tagsDirectory: tagsDirectory)
        guard next != destination else { return }
        backStack.append(destination)
        forwardStack.removeAll()
        show(next)
    }

    private func show(_ next: Destination) {
        selectOnly(nil)
        peeking = false
        showingTags = next.tagsDirectory
        model.scope = next.scope
        model.space = next.space
        model.tag = next.tag
        if !searchFocused { resultsFocused = !showingTags }
    }

    private func goBack() {
        guard let previous = backStack.popLast() else { return }
        forwardStack.append(destination)
        show(previous)
    }

    private func goForward() {
        guard let next = forwardStack.popLast() else { return }
        backStack.append(destination)
        show(next)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                ZStack {
                    heading.padding(.horizontal, 135)
                    HStack {
                        historyControls
                        Spacer()
                        toolbarControls
                    }
                }
                HStack {
                    historyControls
                    Spacer(minLength: 4)
                    heading
                    Spacer(minLength: 4)
                    toolbarControls
                }
            }
            if showingSearch || !model.query.isEmpty {
                searchField
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 52)
    }

    private var heading: some View {
        let count = showingTags ? model.tags.count : dateFilter == nil ? model.totalCount : filteredCaptures.count
        return HStack(spacing: 7) {
            Text(title).font(.headline).foregroundStyle(.secondary).lineLimit(1)
            Text("\(count)")
                .font(.caption.monospacedDigit())
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .foregroundStyle(.secondary)
                .background(.quaternary, in: Capsule())
                .accessibilityLabel(showingTags ? "\(count) tags" : "\(count) captures")
        }
    }

    private var historyControls: some View {
        HStack(spacing: 9) {
            Button(action: goBack) { Label("Back", systemImage: "chevron.left") }
                .disabled(backStack.isEmpty)
            Button(action: goForward) { Label("Forward", systemImage: "chevron.right") }
                .disabled(forwardStack.isEmpty)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }

    private var searchField: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(showingTags ? "Search tags" : "Search captures", text: $model.query)
                .textFieldStyle(.plain)
                .focused($searchFocused)
                .onAppear { searchFocused = true }
            Button {
                model.query = ""
                showingSearch = false
            } label: {
                Label("Close Search", systemImage: "xmark.circle.fill").labelStyle(.iconOnly)
            }
            .buttonStyle(.plain)
        }
        .padding(7)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 7))
    }

    private var toolbarControls: some View {
        HStack(spacing: 10) {
            if !sidebarVisible {
                Button { sidebarVisible = true } label: { Label("Show Sidebar", systemImage: "sidebar.left") }
                    .keyboardShortcut("b")
                Button { createPicker = true } label: { Label("Create Capture", systemImage: "plus") }
                    .popover(isPresented: $createPicker) { capturePicker }
            }
            if !showingTags { filterMenu }
            Button {
                showingSearch = true
                searchFocused = true
            } label: {
                Label("Search", systemImage: "magnifyingglass")
            }
            .help("Search")
            Button {
                openWindow(id: "assistant")
            } label: {
                Label("Assistant", systemImage: "sparkles")
            }
            .help("Assistant")
            if let selected, !selected.trashed {
                Button { aiCapture = selected } label: {
                    Label("AI Actions", systemImage: "bolt")
                }
                .help("AI Actions")
            }
            if !showingTags {
                Button {
                    inspectorVisible.toggle()
                } label: {
                    Label("Inspector", systemImage: "sidebar.right")
                        .foregroundStyle(inspectorVisible ? Color.accentColor : Color.primary)
                }
                .help(inspectorVisible ? "Hide Inspector" : "Show Inspector")
                .accessibilityAddTraits(inspectorVisible ? .isSelected : [])
            }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .padding(.horizontal, 9).padding(.vertical, 7)
        .background(.quaternary.opacity(0.5), in: Capsule())
    }

    private var filterMenu: some View {
        Menu {
            Picker("Kind", selection: $model.kind) {
                Text("Any Kind").tag(nil as String?)
                ForEach(kinds, id: \.self) { Text($0.capitalized).tag(Optional($0)) }
            }
            Picker("Preference", selection: $model.preference) {
                Text("Any Preference").tag(nil as String?)
                ForEach(["neutral", "like", "dislike"], id: \.self) { Text($0.capitalized).tag(Optional($0)) }
            }
            Picker("Saved", selection: $dateFilter) {
                Text("Any Date").tag(nil as Int?)
                Text("Last 7 Days").tag(Optional(7))
                Text("Last 30 Days").tag(Optional(30))
                Text("Last 365 Days").tag(Optional(365))
            }
            if model.kind != nil || model.preference != nil || dateFilter != nil {
                Button("Clear Filters") {
                    model.kind = nil
                    model.preference = nil
                    dateFilter = nil
                }
            }
        } label: {
            Label("Filters", systemImage: model.kind == nil && model.preference == nil && dateFilter == nil
                  ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .labelStyle(.iconOnly)
        .help("Filter Captures")
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var displayBar: some View {
        ZStack {
            HStack(spacing: 10) {
                Menu {
                    Picker("Sort", selection: $model.sort) {
                        Text("Newest First").tag("newest")
                        Text("Oldest First").tag("oldest")
                        Text("Title").tag("title")
                        Text("Shuffle").tag("shuffle")
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down")
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Button {
                    displaySettings.toggle()
                } label: {
                    Label("Display", systemImage: layout.wrappedValue.icon)
                }
                .buttonStyle(.borderless)
                .popover(isPresented: $displaySettings, arrowEdge: .bottom) { displayOptions }
            }
            .frame(height: 34)
            .padding(.horizontal, 12)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(.quaternary))
            HStack {
                Button {
                    model.shuffleSeed = Int.random(in: 1...Int(Int32.max))
                    model.sort = "shuffle"
                    selectOnly(nil)
                } label: {
                    Label("Shuffle Captures", systemImage: "shuffle").labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .frame(width: 34, height: 34)
                .background(.regularMaterial, in: Circle())
                .overlay(Circle().strokeBorder(.quaternary))
                .disabled(model.totalCount < 2)
                Spacer()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var displayOptions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Layout", selection: layout) {
                ForEach(LibraryLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Slider(value: $tileSize, in: 120...280, step: 4) { Text("Tile Size") }
                .disabled(layout.wrappedValue == .list)
            Toggle("Show Names", isOn: $showNames)
            Toggle("Show File Type", isOn: $showFileType)
            Slider(value: $tileGap, in: 4...44, step: 2) { Text("Gap") }
                .disabled(layout.wrappedValue == .list)
        }
        .padding(16)
        .frame(width: 310)
    }

    private var kinds: [String] {
        Set(["note", "link", "image", "pdf", "audio", "video", "file", "markdown", "code", "text", "color"] + model.items.map(\.kind) + [model.kind].compactMap { $0 }).sorted()
    }

    private var results: some View {
        let mode = layout.wrappedValue
        let items = visibleCaptures
        let counts = showStacks ? stackCounts : [:]
        return Group {
            if items.isEmpty && !model.loading && !model.hasMore {
                emptyResults
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 12) {
                        switch mode {
                        case .list:
                            LazyVStack(spacing: 4) {
                                ForEach(items) { captureCell($0, mode: mode, stackCount: stacks[$0.id].flatMap { counts[$0] } ?? 0) }
                            }
                        case .grid:
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileSize), spacing: tileGap)], spacing: tileGap) {
                                ForEach(items) { captureCell($0, mode: mode, stackCount: stacks[$0.id].flatMap { counts[$0] } ?? 0) }
                            }
                        case .masonry, .justified:
                            CaptureWall(justified: mode == .justified, tileSize: tileSize, gap: tileGap) {
                                ForEach(items) { item in
                                    captureCell(item, mode: mode, stackCount: stacks[item.id].flatMap { counts[$0] } ?? 0)
                                        .layoutValue(key: CaptureAspect.self, value: aspect(item))
                                }
                            }
                        }
                        if model.loading {
                            ProgressView().controlSize(.small).accessibilityLabel("Loading Captures")
                        } else if model.hasMore {
                            Button("Load More", action: model.loadMore)
                        }
                    }
                    .padding(14)
                }
            }
        }
        .background {
            Color.clear.contentShape(Rectangle()).onTapGesture {
                selectOnly(nil)
                resultsFocused = true
            }
        }
        .onDrop(of: [.fileURL, .url, .plainText], isTargeted: nil, perform: dropCaptures)
        .focusable()
        .focusEffectDisabled()
        .focused($resultsFocused)
        .onAppear {
            if !showingSearch { resultsFocused = true }
        }
        .onCommand(#selector(NSResponder.selectAll(_:))) {
            if handlesLibraryKeys { selectAllVisible() }
        }
        .onPasteCommand(of: [.fileURL, .url, .plainText]) { providers in
            if handlesLibraryKeys { _ = dropCaptures(providers) }
        }
        .onKeyPress(phases: [.down, .repeat]) { press in
            guard handlesLibraryKeys else { return .ignored }
            if press.modifiers == .command {
                switch press.key {
                case "a":
                    selectAllVisible()
                    return .handled
                case "v": return pasteCaptures() ? .handled : .ignored
                case "c" where !selectedCaptures.isEmpty:
                    copyForAgent(selectedCaptures)
                    return .handled
                default: return .ignored
                }
            }
            guard press.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
            return handleLibraryKey(press.key, extending: press.modifiers.contains(.shift))
        }
    }

    private var emptyResults: some View {
        let unfilteredLibrary = model.scope == "all" && model.space == nil && model.tag == nil
            && model.query.isEmpty && model.kind == nil && model.preference == nil && dateFilter == nil
        return VStack(spacing: 16) {
            Image(systemName: unfilteredLibrary ? "tray.full" : model.scope == "trash" ? "trash" : "tray")
                .font(.system(size: unfilteredLibrary ? 38 : 30, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(unfilteredLibrary ? "Library is empty" : !model.query.isEmpty ? "No matching captures" : model.scope == "favorites" ? "No starred captures" : "No captures")
                .font(.system(size: 16, weight: .semibold))
            if model.scope == "favorites", model.query.isEmpty {
                Text("Star a capture to keep it here.").foregroundStyle(.secondary)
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
                HStack(spacing: 4) {
                    Text("Or press")
                    ForEach(["⇧", "⌘", "C"], id: \.self) { key in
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
                .accessibilityLabel("Or press Shift Command C in any app")
            }
        }
    }

    private var handlesLibraryKeys: Bool {
        resultsFocused && !searchFocused && !(NSApp.keyWindow?.firstResponder is NSTextView)
    }

    private func selectAllVisible() {
        let ids = visibleCaptures.map(\.id)
        selectedIDs = Set(ids)
        selection = ids.last
        anchor = ids.first
        peeking = false
    }

    private func selectOnly(_ id: String?) {
        selection = id
        anchor = id
        selectedIDs = id.map { [$0] } ?? []
        peeking = false
    }

    private func pick(_ id: String, extending: Bool, toggling: Bool = false) {
        peeking = false
        if extending, let anchor {
            let ids = visibleCaptures.map(\.id)
            if let a = ids.firstIndex(of: anchor), let b = ids.firstIndex(of: id) {
                selectedIDs = Set(ids[min(a, b)...max(a, b)])
                selection = id
                return
            }
        }
        if toggling {
            if selectedIDs.remove(id) == nil {
                selectedIDs.insert(id)
                selection = id
            } else {
                selection = visibleCaptures.first { selectedIDs.contains($0.id) }?.id
            }
            anchor = selection
        } else { selectOnly(id) }
    }

    private var selectionBar: some View {
        HStack {
            Menu("\(selectedIDs.count) selected") {
                bulkActions(selectedCaptures)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            if model.scope == "trash" {
                Button("Restore Selection", systemImage: "arrow.uturn.backward") {
                    organize("restore", captures: selectedCaptures)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .disabled(bulkBusy)
            } else {
                Button("Star Selection", systemImage: "star") { organize("star", captures: selectedCaptures) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .disabled(bulkBusy)
            }
            Button("Copy for Agent", systemImage: "doc.on.doc") { copyForAgent(selectedCaptures) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
            Button("Clear Selection", systemImage: "xmark") { selectOnly(nil) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(.quaternary))
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func bulkActions(_ captures: [Capture]) -> some View {
        let ids = captures.map(\.id)
        if model.scope == "trash" {
            Button("Restore from Trash") { organize("restore", ids: ids) }
                .disabled(bulkBusy)
        } else {
            Group {
                Button("Star") { organize("star", ids: ids) }
                Button("Unstar") { organize("unstar", ids: ids) }
                Menu("Add to Space") {
                    ForEach(model.spaces, id: \.self) { space in
                        Button(space) { organize("add_space", ids: ids, name: space) }
                    }
                }
                .disabled(model.spaces.isEmpty)
                let spaces = Set(captures.flatMap(\.spaces)).sorted()
                Menu("Remove from Space") {
                    ForEach(spaces, id: \.self) { space in
                        Button(space) { organize("remove_space", ids: ids, name: space) }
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
                let tags = Set(captures.flatMap(\.tags)).sorted()
                Menu("Remove Tag") {
                    ForEach(tags, id: \.self) { tag in
                        Button(tag) { organize("remove_tag", ids: ids, name: tag) }
                    }
                }
                .disabled(tags.isEmpty)
                Button("Move to Inbox") { organize("inbox", ids: ids) }
                Button("Archive") { organize("archive", ids: ids) }
                Divider()
                Button("Create Stack") { mutate("create_stack", ["ids": ids]) }
                if ids.contains(where: { stacks[$0] != nil }) {
                    Button("Ungroup Stack") { mutate("ungroup_stack", ["ids": ids]) }
                }
                Button("Move to Trash", role: .destructive) { organize("trash", ids: ids) }
            }
            .disabled(bulkBusy)
        }
        Button("Copy for Agent") { copyForAgent(captures) }
    }

    private func organize(_ action: String, captures: [Capture]) {
        organize(action, ids: captures.map(\.id))
    }

    private func organize(_ action: String, ids: [String], name: String? = nil) {
        var fields: [String: Any] = ["action": action, "ids": ids]
        fields["name"] = name
        mutate("bulk_organize", fields)
    }

    private func mutate(_ operation: String, _ fields: [String: Any]) {
        guard !bulkBusy else { return }
        let vault = model.vault
        bulkBusy = true
        Task {
            defer { bulkBusy = false }
            do {
                _ = try await VaultRPC.call(operation, fields, vault: vault)
                guard model.vault == vault else { return }
                if operation == "bulk_organize" {
                    model.refresh()
                } else {
                    await loadStacks()
                }
            } catch {
                if model.vault == vault { model.error = error.localizedDescription }
            }
        }
    }

    private func loadStacks() async {
        let vault = model.vault
        stackRevision += 1
        let revision = stackRevision
        do {
            let data = try await VaultRPC.call("list_stacks", [:], vault: vault)
            guard revision == stackRevision, model.vault == vault, !Task.isCancelled else { return }
            stacks = try JSONDecoder().decode([String: String].self, from: data)
            expandedStacks.formIntersection(stacks.values)
        } catch {
            if revision == stackRevision, model.vault == vault, !Task.isCancelled {
                model.error = error.localizedDescription
            }
        }
    }

    private func toggleStack(_ item: Capture) {
        guard let stack = stacks[item.id] else { return }
        if expandedStacks.remove(stack) == nil { expandedStacks.insert(stack) }
    }

    private func copyForAgent(_ captures: [Capture] = [], space: String? = nil) {
        let vault = model.vault
        let clipboard = NSPasteboard.general
        let changeCount = clipboard.changeCount
        Task {
            var items = captures
            do {
                if let space {
                    let limit = 1000
                    while true {
                        let data = try await VaultRPC.call("list",
                            ["space": space, "offset": items.count, "limit": limit], vault: vault)
                        let page = try JSONDecoder().decode([Capture].self, from: data)
                        items += page
                        if page.count < limit { break }
                    }
                }
                guard model.vault == vault, clipboard.changeCount == changeCount, !items.isEmpty else { return }
                let markdown = LibraryClipboard.markdown(items, space: space)
                clipboard.clearContents()
                if !clipboard.setString(markdown, forType: .string) {
                    throw LibraryFailure("Could not copy captures to the clipboard.")
                }
            } catch {
                if model.vault == vault { model.error = error.localizedDescription }
            }
        }
    }

    private func dropCaptures(_ providers: [NSItemProvider]) -> Bool {
        let vault = model.vault
        let space = model.space
        var accepted = false
        for provider in providers {
            if provider.canLoadObject(ofClass: NSURL.self) {
                accepted = true
                _ = provider.loadObject(ofClass: NSURL.self) { url, _ in
                    if let url = url as? NSURL {
                        Task { @MainActor in
                            guard model.vault == vault, model.space == space else { return }
                            _ = captureURLs([url as URL])
                        }
                    }
                }
            } else if provider.canLoadObject(ofClass: NSString.self) {
                accepted = true
                _ = provider.loadObject(ofClass: NSString.self) { text, _ in
                    if let text = text as? NSString {
                        Task { @MainActor in
                            guard model.vault == vault, model.space == space else { return }
                            _ = captureText(text as String)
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
        return clipboard.string(forType: .string).map(captureText) ?? false
    }

    private func captureURLs(_ urls: [URL]) -> Bool {
        let files = urls.filter(\.isFileURL)
        let links = urls.filter(ContentExtraction.isWebURL)
        if !files.isEmpty { model.importFiles(files) }
        for url in links { savePastedCapture(url.absoluteString, url: url) }
        return !files.isEmpty || !links.isEmpty
    }

    private func captureText(_ value: String) -> Bool {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        savePastedCapture(value, url: LibraryClipboard.webURL(value))
        return true
    }

    private func savePastedCapture(_ value: String, url: URL?) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = url?.absoluteString ?? String(text.prefix(100).prefix { !$0.isNewline })
        var fields: [String: Any] = ["title": title, "kind": url == nil ? "note" : "link",
                                     "body": url == nil ? value : ""]
        fields["url"] = url?.absoluteString
        fields["space"] = model.space
        model.save(fields)
    }

    private func handleLibraryKey(_ key: KeyEquivalent, extending: Bool) -> KeyPress.Result {
        let items = visibleCaptures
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
        if key == .escape, !selectedIDs.isEmpty {
            selectOnly(nil)
            return .handled
        }
        if key == .delete, !selectedIDs.isEmpty, model.scope != "trash" {
            organize("trash", captures: selectedCaptures)
            return .handled
        }
        guard let selected else { return .ignored }
        switch key {
        case .return:
            if showStacks, let stack = stacks[selected.id], stackCounts[stack, default: 0] > 1,
               !expandedStacks.contains(stack) {
                toggleStack(selected)
            } else { reader = selected }
        case .space: peeking.toggle()
        case "s" where isInbox && !model.spaces.isEmpty:
            organization = OrganizationAction(item: selected, later: false)
        case "a" where isInbox: archive(selected)
        case "l" where isInbox: organization = OrganizationAction(item: selected, later: true)
        case "d" where isInbox: trash(selected)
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

    private func archive(_ item: Capture) {
        triage(item, ["triage": "archive", "due_at": NSNull()])
    }

    private func trash(_ item: Capture) {
        triage(item, ["trashed": true])
    }

    private func aspect(_ item: Capture) -> CGFloat {
        // shortcut: use kind-based proportions until capture metadata includes image dimensions.
        switch item.kind {
        case "image": return 1.1
        case "video": return 1.6
        case "pdf": return 0.72
        default: return 1.45
        }
    }

    private func captureCell(_ item: Capture, mode: LibraryLayout, stackCount: Int) -> some View {
        let active = selectedIDs.contains(item.id)
        return Button {
            let modifiers = NSEvent.modifierFlags
            pick(item.id, extending: modifiers.contains(.shift), toggling: modifiers.contains(.command))
            resultsFocused = true
        } label: {
            Group {
                if mode != .list {
                    VStack(alignment: .leading, spacing: 0) {
                        if mode == .grid {
                            preview(item).frame(height: max(72, tileSize * 0.72)).clipped()
                        } else {
                            Color.clear.aspectRatio(aspect(item), contentMode: .fit)
                                .overlay { preview(item).clipped() }
                        }
                        if showNames || showFileType { caption(item).padding(10) }
                    }
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: icon(item.kind))
                            .frame(width: 26)
                            .foregroundStyle(.secondary)
                        caption(item)
                        if item.favorite { Image(systemName: "star.fill").foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10)
                .strokeBorder(active ? Color.accentColor : Color.secondary.opacity(0.16), lineWidth: active ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.title)
        .simultaneousGesture(TapGesture(count: 2).onEnded {
            selectOnly(item.id)
            if stackCount > 1, let stack = stacks[item.id], !expandedStacks.contains(stack) {
                toggleStack(item)
            } else { reader = item }
        })
        .id(item.id)
        .contextMenu {
            if active && selectedIDs.count > 1 {
                bulkActions(selectedCaptures)
            } else {
                itemActions(item)
            }
        }
        .overlay(alignment: .topTrailing) {
            if stackCount > 1 {
                Button { toggleStack(item) } label: {
                    Label("\(stackCount)", systemImage: "square.stack")
                        .font(.caption)
                        .padding(6)
                        .background(.regularMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
                .padding(6)
                .accessibilityLabel("Toggle stack of \(stackCount) captures")
            }
        }
        .popover(isPresented: Binding(
            get: { selection == item.id && selectedIDs.count == 1 && peeking }, set: { if !$0 { peeking = false } }
        )) {
            VStack {
                CaptureReader(item: item)
                    .frame(width: 460, height: 320)
                Button("Close Preview") { peeking = false }
                    .keyboardShortcut(.cancelAction)
                    .keyboardShortcut(.space, modifiers: [])
            }
            .padding(10)
        }
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func caption(_ item: Capture) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if showNames {
                Text(item.title).font(.callout.weight(.medium)).lineLimit(1)
            }
            if showFileType {
                Text(item.kind.capitalized)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }

        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func preview(_ item: Capture) -> some View {
        Group {
            if item.kind == "image", let file = item.file {
                CaptureThumbnail(path: file)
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

    private func inspector(_ item: Capture) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Details").font(.headline)
                Spacer()
                Menu { itemActions(item) } label: {
                    Label("Capture Actions", systemImage: "ellipsis.circle")
                }
                .labelStyle(.iconOnly)
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
            .padding(14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 15) {
                    preview(item)
                        .frame(height: 140)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text(item.title).font(.title3.weight(.semibold)).textSelection(.enabled)
                    HStack {
                        Button { reader = item } label: { Label("Open", systemImage: "book") }
                        Button { editor = CaptureDraft(item) } label: { Label("Edit", systemImage: "pencil") }
                        if !item.trashed {
                            Button { aiCapture = item } label: {
                                Label("AI Actions", systemImage: "bolt").labelStyle(.iconOnly)
                            }
                            .help("AI Actions")
                        }
                    }
                    if item.trashed {
                        Button("Restore from Trash") { model.update(item.id, ["trashed": false]) }
                    }
                    if let due = item.due_at, item.triage == "later" {
                        LabeledContent("Due", value: Date(timeIntervalSince1970: Double(due)).formatted(date: .abbreviated, time: .shortened))
                    }
                    HStack(spacing: 14) {
                        preferenceButton("like", symbol: "hand.thumbsup", item: item)
                        preferenceButton("dislike", symbol: "hand.thumbsdown", item: item)
                        Button {
                            model.update(item.id, ["favorite": !item.favorite])
                        } label: {
                            Label("Favorite", systemImage: item.favorite ? "star.fill" : "star")
                                .foregroundStyle(item.favorite ? Color.accentColor : Color.primary)
                        }
                        .help(item.favorite ? "Remove Favorite" : "Add Favorite")
                        .accessibilityAddTraits(item.favorite ? .isSelected : [])
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    Divider()
                    LabeledContent("Kind", value: item.kind.capitalized)
                    LabeledContent("Saved", value: Date(timeIntervalSince1970: Double(item.created_at)).formatted(date: .abbreviated, time: .omitted))
                    if !item.spaces.isEmpty {
                        Text("Spaces").font(.headline)
                        ForEach(item.spaces, id: \.self) { space in
                            Button(space) { navigate("all", space: space) }.buttonStyle(.link)
                        }
                    }
                    if let url = webURL(item) {
                        Link(destination: url) {
                            Label(url.host ?? url.absoluteString, systemImage: "arrow.up.right")
                                .lineLimit(1)
                        }
                    }
                    if !item.tags.isEmpty {
                        Text("Tags").font(.headline)
                        ForEach(item.tags, id: \.self) { tag in
                            Button { navigate("all", tag: tag) } label: { Label(tag, systemImage: "tag") }
                                .buttonStyle(.link)
                        }
                    }
                    if !item.body.isEmpty {
                        Text(item.body).font(.callout).textSelection(.enabled)
                    }
                    if item.kind == "image", let path = item.file {
                        ReaderImageInsights(itemID: item.id, file: URL(fileURLWithPath: path), vault: model.vault)
                            .id(item.id)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(nsColor: .underPageBackgroundColor))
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
        Button("Open in Reader") { reader = item }
        Button("Edit…") { editor = CaptureDraft(item) }
        Button("Copy for Agent") { copyForAgent([item]) }
        if showStacks, let stack = stacks[item.id], stackCounts[stack, default: 0] > 1 {
            Button(expandedStacks.contains(stack) ? "Collapse Stack" : "Open Stack") { toggleStack(item) }
        }
        if stacks[item.id] != nil {
            Button("Ungroup Stack") { mutate("ungroup_stack", ["ids": [item.id]]) }
        }
        if !item.trashed { Button("AI Actions…") { aiCapture = item } }
        if let url = webURL(item) {
            Button("Open Source") { openURL(url) }
        }
        if let file = item.file {
            Button("Reveal File in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: file)])
            }
        }
        Divider()
        if item.trashed {
            Button("Restore from Trash") { model.update(item.id, ["trashed": false]) }
        } else {
            Button(item.favorite ? "Remove Favorite" : "Add Favorite") {
                model.update(item.id, ["favorite": !item.favorite])
            }
            if item.triage != "inbox" {
                Button("Move to Inbox") { triage(item, ["triage": "inbox", "due_at": NSNull()]) }
            }
            if item.triage != "archive" {
                Button("Archive") { archive(item) }
            }
            Button("Later…") { organization = OrganizationAction(item: item, later: true) }
            if !model.spaces.isEmpty || !item.spaces.isEmpty {
                Button("Assign Spaces…") { organization = OrganizationAction(item: item, later: false) }
            }
            Button("Move to Trash", role: .destructive) { trash(item) }

        }
    }

    private var capturePicker: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Create capture").font(.headline).padding(.bottom, 4)
            ForEach([("Note","note.text","n"), ("Quote","quote.opening","q"), ("Link","link","l"),
                     ("Media","photo.on.rectangle","m"), ("Record","mic","r")], id: \.0) { choice in
                Button {
                    createPicker = false
                    switch choice.0 {
                    case "Media": model.importFiles()
                    case "Record": QuickCaptureMenu.recordVoice(model: model)
                    default: newCapture(prefill: ["kind": choice.0.lowercased()])
                    }
                } label: {
                    HStack { Label(choice.0, systemImage: choice.1); Spacer(); Text(choice.2.uppercased()).foregroundStyle(.secondary) }
                        .contentShape(Rectangle()).padding(.vertical, 3)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(Character(choice.2)), modifiers: [])
            }
        }.padding(14).frame(width: 180)
    }

    private func newCapture(prefill: [String: String] = [:]) {
        var draft = CaptureDraft()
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
        case "video": return "film"
        case "pdf": return "doc.richtext"
        case "note": return "note.text"
        default: return "doc"
        }
    }
}

private struct CaptureThumbnail: View {
    let path: String
    @State private var thumbnail: NSImage?

    var body: some View {
        GeometryReader { geometry in
            if let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
            } else {
                Image(systemName: "photo")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .clipped()
        .task(id: path) {
            thumbnail = nil
            let file = path
            let image = await Task.detached(priority: .utility) {
                let options = [kCGImageSourceShouldCache: false] as CFDictionary
                guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: file) as CFURL, options) else { return nil as CGImage? }
                return CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 640
                ] as CFDictionary)
            }.value
            if !Task.isCancelled, let image {
                thumbnail = NSImage(cgImage: image, size: .zero)
            }
        }
    }
}

private struct CaptureDraft: Identifiable {
    let id = UUID()
    let captureID: String?
    let originalURL: String?
    var kind: String
    var title: String
    var body: String
    var url: String
    var spaces: [String]
    var tags: String

    init(_ item: Capture? = nil) {
        captureID = item?.id
        kind = item?.kind ?? "note"
        originalURL = item?.url
        title = item?.title ?? ""
        body = item?.body ?? ""
        url = item?.url ?? ""
        spaces = item?.spaces ?? []
        tags = item?.tags.joined(separator: ", ") ?? ""
    }

    var cleanedURL: String { url.trimmingCharacters(in: .whitespacesAndNewlines) }

    var canSave: Bool {
        let hasTitle = !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasURL = !cleanedURL.isEmpty
        let validURL = URL(string: cleanedURL).map(ContentExtraction.isWebURL) ?? false
        if kind == "link" && !validURL && cleanedURL != originalURL { return false }
        return (!hasURL || validURL || cleanedURL == originalURL) && (hasTitle || validURL || !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var fields: [String: Any] {
        let cleanedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var fields: [String: Any] = [
            "title": cleanedTitle.isEmpty ? (cleanedURL.isEmpty ? String(body.split(whereSeparator: \.isNewline).first?.prefix(100) ?? "") : cleanedURL) : cleanedTitle,
            "kind": kind,
            "body": body,
            "tags": tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        ]
        fields["spaces"] = spaces
        if captureID == nil && !spaces.isEmpty { fields["triage"] = "archive" }
        if !cleanedURL.isEmpty { fields["url"] = cleanedURL }
        else if captureID != nil { fields["url"] = NSNull() }
        return fields
    }
}

private struct CaptureEditor: View {
    @State private var saving = false
    @State private var failure: String?
    @State var draft: CaptureDraft
    let spaces: [String]
    let close: () -> Void
    let save: ([String: Any]) async throws -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(draft.captureID == nil ? "New " + draft.kind.capitalized : "Edit Capture").font(.title2.weight(.semibold))
            Form {
                TextField("Title", text: $draft.title)
                if draft.kind == "link" || !draft.url.isEmpty { TextField("URL", text: $draft.url) }
                if !spaces.isEmpty || !draft.spaces.isEmpty {
                    LabeledContent("Spaces") {
                        SpacesMenu(spaces: spaces, selected: $draft.spaces)
                    }
                }
                TextField("Tags", text: $draft.tags, prompt: Text("Comma-separated"))
                LabeledContent("Body") {
                    MarkdownEditor(text: $draft.body)
                }
            }
            HStack {
                Spacer()
                Button("Cancel") { close() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    saving = true
                    Task {
                        defer { saving = false }
                        do { try await save(draft.fields); close() }
                        catch { failure = error.localizedDescription }
                    }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!draft.canSave || saving)
            }
        }
        .disabled(saving)
        .padding(24)
        .frame(maxWidth: 780, maxHeight: .infinity)
        .alert("Couldn’t save capture", isPresented: Binding(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("OK") { failure = nil }
        } message: { Text(failure ?? "") }
    }
}

private struct SpacesMenu: View {
    let spaces: [String]
    @Binding var selected: [String]

    var body: some View {
        Menu {
            ForEach(Array(Set(spaces).union(selected)).sorted(), id: \.self) { space in
                Toggle(space, isOn: Binding(
                    get: { selected.contains(space) },
                    set: { active in
                        if active {
                            if !selected.contains(space) { selected.append(space) }
                        } else {
                            selected.removeAll { $0 == space }
                        }
                    }
                ))
            }
        } label: {
            Text(selected.isEmpty ? "None" : selected.sorted().joined(separator: ", "))
                .lineLimit(1)
        }
    }
}

private struct SpaceAssignment: View {
    @Environment(\.dismiss) private var dismiss
    let spaces: [String]
    @State var selected: [String]
    let save: ([String]) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Assign Spaces").font(.headline)
            SpacesMenu(spaces: spaces, selected: $selected)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    save(selected)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}

private struct LaterEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    let dueAt: Int?
    let save: (Date?) -> Void

    init(dueAt: Int?, save: @escaping (Date?) -> Void) {
        self.dueAt = dueAt
        self.save = save
        _date = State(initialValue: dueAt.map { Date(timeIntervalSince1970: Double($0)) } ?? .now.addingTimeInterval(86400))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Save for Later").font(.headline)
            DatePicker("Due Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
            HStack {
                if dueAt != nil {
                    Button("Return Now") {
                        save(nil)
                        dismiss()
                    }
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Schedule") {
                    save(date)
                    dismiss()
                }
                .disabled(date <= .now)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 390)
    }
}

private enum LibraryLayout: String, Codable, CaseIterable {
    case grid = "Grid", masonry = "Masonry", justified = "Justified", list = "List"

    var icon: String {
        switch self {
        case .grid: return "square.grid.2x2"
        case .masonry: return "rectangle.grid.2x2"
        case .justified: return "rectangle.grid.1x2"
        case .list: return "list.bullet"
        }
    }
}

private struct CaptureAspect: LayoutValueKey {
    static let defaultValue: CGFloat = 1
}

private struct CaptureWall: Layout {
    let justified: Bool
    let tileSize: CGFloat
    let gap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = layoutWidth(proposal.width)
        let frames = frames(width: width, subviews: subviews)
        return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(width: layoutWidth(bounds.width), subviews: subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(width: frame.width, height: frame.height))
        }
    }

    private func layoutWidth(_ width: CGFloat?) -> CGFloat {
        guard let width, width.isFinite else { return 360 }
        return min(max(0, width), 16_384)
    }

    private func frames(width: CGFloat, subviews: Subviews) -> [CGRect] {
        guard !subviews.isEmpty, width > 0 else { return [] }
        let tileSize = tileSize.isFinite ? min(max(tileSize, 120), 280) : 155
        let gap = gap.isFinite ? min(max(gap, 0), 44) : 32
        let columns = max(1, Int((width + gap) / (tileSize + gap)))
        let columnWidth = (width - CGFloat(columns - 1) * gap) / CGFloat(columns)
        if justified {
            var frames: [CGRect] = []
            var y: CGFloat = 0
            for start in stride(from: 0, to: subviews.count, by: columns) {
                let row = subviews[start..<min(start + columns, subviews.count)]
                let ratio = row.reduce(CGFloat.zero) { $0 + $1[CaptureAspect.self] }
                let available = width - gap * CGFloat(row.count - 1)
                let fillHeight = available / ratio
                let imageHeight = row.count == columns ? fillHeight : min(fillHeight, columnWidth)
                var x: CGFloat = 0
                var rowHeight: CGFloat = 0
                for subview in row {
                    let itemWidth = imageHeight * subview[CaptureAspect.self]
                    let height = subview.sizeThatFits(ProposedViewSize(width: itemWidth, height: nil)).height
                    frames.append(CGRect(x: x, y: y, width: itemWidth, height: height))
                    rowHeight = max(height, rowHeight)
                    x += itemWidth + gap
                }
                y += rowHeight + gap
            }
            return frames
        }

        var heights = Array(repeating: CGFloat.zero, count: columns)
        return subviews.map { subview in
            let column = heights.indices.min { heights[$0] < heights[$1] } ?? 0
            let height = subview.sizeThatFits(ProposedViewSize(width: columnWidth, height: nil)).height
            let frame = CGRect(x: CGFloat(column) * (columnWidth + gap), y: heights[column], width: columnWidth, height: height)
            heights[column] = frame.maxY + gap
            return frame
        }
    }
}
