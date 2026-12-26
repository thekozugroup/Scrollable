import AppKit
import SwiftUI

private enum ProviderSettingsSection: String, CaseIterable {
    case agent = "Agent (ACP)"
    case mcp = "Library MCP"
    case tagging = "AI Tagging"
    case meaning = "Search"

    static func linked(from pane: String) -> Self? {
        switch pane {
        case "acp": return .agent
        case "agents", "mcp": return .mcp
        case "ai-tagging": return .tagging
        case "experiments": return .meaning
        default: return nil
        }
    }
}

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    var openMeaningSearch: () -> Void = {}
    var openUpdates: () -> Void = {}
    var generalSettingsChanged: () -> Void = {}
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage("providersSection") private var providersSection = ProviderSettingsSection.agent
    @AppStorage("showMenuInboxCount") private var showMenuInboxCount = true
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(DockIcon.preference) private var dockIcon = DockIcon.blue
    @AppStorage(SpaceIconStyle.preference) private var spaceIcons = SpaceIconStyle.folders
    @AppStorage(LinkCoverSource.preference) private var preferredLinkCover = LinkCoverSource.page
    @AppStorage(LinkCoverSource.externalImagesPreference) private var downloadExternalLinkCovers = LinkCoverSource.downloadsExternalImagesByDefault
    @AppStorage(LinkTitleVisibility.preference) private var linkTitleVisibility = LinkTitleVisibility.automatic
    @AppStorage("libraryLayouts") private var savedLayouts = Data()
    @AppStorage("libraryDefaultLayout") private var defaultLayout = ""
    @AppStorage("libraryCompactList") private var compactList = false
    @AppStorage("libraryTileSize") private var tileSize = 155.0
    @AppStorage("libraryTileGap") private var tileGap = 32.0
    @AppStorage("libraryShowNames") private var showNames = true
    @AppStorage("libraryShowFileType") private var showFileType = true
    @AppStorage("libraryShowJustifiedNames") private var showJustifiedNames = false
    @AppStorage(WidgetSnapshot.enabledKey) private var widgetEnabled = false
    @AppStorage(WidgetSnapshot.coversKey) private var widgetCovers = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @State private var query = ""

    static func hasPane(_ pane: String) -> Bool {
        ProviderSettingsSection.linked(from: pane) != nil
            || LibraryCommand.settingsSections.flatMap(\.1).contains { $0.0 == pane }
    }

    var body: some View {
        let linkedSection = ProviderSettingsSection.linked(from: pane)
        let currentPane = LibraryCommand.settingsSections.flatMap(\.1).first { $0.0 == (linkedSection == nil ? pane : "providers") }
        let selectedPane = currentPane?.0 ?? "general"
        let searching = !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let results = searching ? LibraryCommand.settingsResults(query) : []
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                    TextField("Search", text: $query)
                        .textFieldStyle(.plain).accessibilityLabel("Search settings")
                        .onSubmit { if let first = results.first { pane = first.pane } }
                        .onExitCommand { query = "" }
                    if !query.isEmpty {
                        Button("Clear search", systemImage: "xmark.circle.fill") { query = "" }
                            .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Color.primary.opacity(0.10), in: Capsule())
                .overlay {
                    if contrast == .increased { Capsule().strokeBorder(.primary.opacity(0.46)) }
                }
                if searching && results.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    ScrollView {
                        if searching {
                            VStack(spacing: 2) {
                                ForEach(results, id: \.pane) { result in
                                    let section = ProviderSettingsSection.linked(from: result.pane)
                                    sidebarRow(section?.rawValue ?? result.entry.title, icon: result.entry.icon,
                                               detail: [section == nil ? nil : "Providers", result.feature]
                                                   .compactMap { $0 }.joined(separator: " · "),
                                               selected: section.map { selectedPane == "providers" && providersSection == $0 }
                                                   ?? (selectedPane == result.pane)) {
                                        pane = result.pane
                                    }
                                }
                            }
                        } else {
                            VStack(alignment: .leading, spacing: 20) {
                                ForEach(LibraryCommand.settingsSections, id: \.0) { section in
                                    VStack(alignment: .leading, spacing: 8) {
                                        if !section.0.isEmpty {
                                            Text(section.0)
                                                .font(.system(size: 11, weight: .medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.leading, 11)
                                                .accessibilityAddTraits(.isHeader)
                                        }
                                        VStack(spacing: 2) {
                                            ForEach(section.1, id: \.0) { row in
                                                sidebarRow(row.1, icon: row.2, selected: selectedPane == row.0) {
                                                    pane = row.0
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            .font(.system(size: 13))
            .padding(12)
            .padding(.top, 36)
            .frame(width: 200)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(Color(white: colorScheme == .dark ? 0.15 : 0.89))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(currentPane?.1 ?? "General")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 32)
                    .frame(height: 48).layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                Divider()
                switch selectedPane {
                case "providers": providerSettings
                case "capture":
                    SettingsPage {
                        SettingsPanel(title: "Import", icon: "square.and.arrow.down", detail: "") {
                            ImageImportFormatSetting()
                        }
                        CopyHintSettings()
                    }
                case "sync": SyncSettings(model: model)
                case "backup": BackupSettings(model: model)
                case "data": DataSettings(model: model)
                case "appearance": appearanceSettings
                case "shortcuts":
                    ShortcutSettings(shortcuts: shortcuts)
                default: generalSettings
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .scrollContentBackground(.hidden)
            .background(Color(white: colorScheme == .dark ? 0.13 : 0.94))
        }.frame(width: 660, height: 660)
            .onChange(of: showMenuInboxCount) { _, _ in generalSettingsChanged() }
            .onChange(of: pane, initial: true) { _, value in
                if let section = ProviderSettingsSection.linked(from: value) {
                    providersSection = section
                    pane = "providers"
                }
            }
    }

    private func sidebarRow(_ title: String, icon: String, detail: String = "", selected: Bool,
                            action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8)
        return Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .foregroundStyle(selected ? Color.primary : Color.secondary)
                    .frame(width: 17)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).fontWeight(selected ? .semibold : .regular)
                    if !detail.isEmpty {
                        Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 3)
            .frame(minHeight: 34)
            .background(selected ? Color.primary.opacity(0.10) : .clear, in: shape)
            .overlay {
                if selected && contrast == .increased { shape.strokeBorder(.primary.opacity(0.46)) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(LibraryPressStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var generalSettings: some View {
        SettingsPage {
            SettingsPanel(title: "Menu bar", icon: "menubar.rectangle", detail: "") {
                SettingsSwitch(title: "Show Library count", isOn: $showMenuInboxCount)
            }
            SettingsPanel(title: "Updates", icon: "arrow.down.circle", detail: "") {
                UpdateSettings(openUpdates: openUpdates).frame(minHeight: 42)
            }
            SettingsPanel(title: "Library folder", icon: "folder", detail: "") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.vault.lastPathComponent).fontWeight(.medium)
                    Text(model.vault.path).font(.callout).foregroundStyle(.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(model.vault.path)
                }.padding(.vertical, 9)
                Divider()
                HStack {
                    Spacer()
                    Button("Choose Library…", action: model.chooseVault)
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.vault]) }
                }.frame(minHeight: 42)
            }
            SettingsPanel(title: "Capture Highlights widget", icon: "square.grid.2x2", detail: "") {
                SettingsSwitch(title: "Share captures with Capture Highlights", isOn: Binding(
                    get: { widgetEnabled },
                    set: { enabled in
                        if !enabled {
                            do { try WidgetBridge.shared.clear() }
                            catch { model.error = "Could not clear widget data: \(error.localizedDescription)"; return }
                        }
                        widgetEnabled = enabled
                        if enabled { WidgetBridge.shared.refresh(model: model) }
                    }
                ))
                if widgetEnabled {
                    Divider()
                    SettingsSwitch(title: "Show cover images in widget", isOn: Binding(get: { widgetCovers }, set: { enabled in
                        if !enabled {
                            do { try WidgetBridge.shared.clear() }
                            catch { model.error = "Could not clear widget covers: \(error.localizedDescription)"; return }
                        }
                        widgetCovers = enabled
                        WidgetBridge.shared.refresh(model: model)
                    }))
                }
            }
        }
    }

    private var appearanceSettings: some View {
        SettingsPage {
            SettingsPanel(title: "App appearance", icon: "circle.lefthalf.filled", detail: "") {
                appearanceChoices("Theme", choices: [
                    ("system", "System", "circle.lefthalf.filled"),
                    ("light", "Light", "sun.max"),
                    ("dark", "Dark", "moon")
                ], selection: $appearance)
                Divider()
                appearanceChoices("Dock icon", choices: DockIcon.allCases.map { ($0, $0.title) },
                                  selection: $dockIcon) { choice in
                    Image(nsImage: choice.image).resizable().scaledToFit().frame(width: 40, height: 40)
                }
                Divider()
                appearanceChoices("Space icons", choices: [
                    (SpaceIconStyle.folders, "Folders", "folder.fill"),
                    (SpaceIconStyle.symbols, "Symbols", "square.on.circle")
                ], selection: $spaceIcons)
            }
            SettingsPanel(title: "Library layout", icon: "rectangle.grid.2x2", detail: "") {
                appearanceChoices("Default layout", choices: LibraryLayout.allCases.map {
                    ($0, $0.rawValue, $0.icon)
                }, selection: Binding(
                    get: { LibraryLayout(rawValue: defaultLayout) ?? .masonry },
                    set: { defaultLayout = $0.rawValue }
                ))
                let overrideCount = (try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts))?.count ?? 0
                if overrideCount > 0 {
                    Divider()
                    HStack {
                        Text(overrideCount == 1 ? "1 view has its own layout" : "\(overrideCount) views have their own layout")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Use everywhere") { savedLayouts = Data() }
                            .help("Apply the default layout to all views")
                    }.frame(minHeight: 42)
                }
                Divider()
                appearanceChoices("List density", choices: [
                    (true, "Compact", "line.3.horizontal"), (false, "Comfortable", "equal")
                ], selection: $compactList)
            }
            SettingsPanel(title: "Cards", icon: "rectangle.on.rectangle", detail: "") {
                appearanceSlider("Card size", value: Binding(
                    get: { LibraryWallGeometry.tilePercent(for: tileSize) },
                    set: { tileSize = LibraryWallGeometry.tileSize(for: $0) }
                ), range: LibraryWallGeometry.tilePercentRange, rounds: false, unit: "%", accessibilityUnit: "percent")
                Divider()
                appearanceSlider("Spacing", value: Binding(get: { LibraryWallGeometry.tileSpacing(tileGap) }, set: { tileGap = $0 }),
                                 range: LibraryWallGeometry.tileGapRange, rounds: true, unit: " pt", accessibilityUnit: "points")
                Divider()
                SettingsSwitch(title: "Show names", isOn: $showNames)
                Divider()
                SettingsSwitch(title: "Show names in Justified", isOn: $showJustifiedNames)
                Divider()
                SettingsSwitch(title: "Show file type", isOn: $showFileType)
            }
            SettingsPanel(title: "Link previews", icon: "link", detail: "Refreshing a page cover can send an image request to a different website.") {
                appearanceChoices("Default cover", choices: [
                    (LinkCoverSource.screenshot, "Screenshot", "camera.viewfinder"),
                    (LinkCoverSource.page, "Page image", "photo")
                ], selection: $preferredLinkCover)
                Divider()
                appearanceChoices("Show title", choices: [
                    (LinkTitleVisibility.automatic, "Automatic", "a.circle"),
                    (LinkTitleVisibility.always, "Always", "eye"),
                    (LinkTitleVisibility.hidden, "Hidden", "eye.slash")
                ], selection: $linkTitleVisibility)
                Divider()
                SettingsSwitch(title: "Download covers from other websites", isOn: $downloadExternalLinkCovers)
            }
        }
    }

    private var providerSettings: some View {
        VStack(spacing: 0) {
            Picker("Provider settings section", selection: $providersSection) {
                ForEach(ProviderSettingsSection.allCases, id: \.self) { section in
                    Text(section.rawValue).tag(section)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.regular)
            .padding(.horizontal, 16)
            .padding(.top, 14).padding(.bottom, 6)

            SettingsPage {
                switch providersSection {
                case .agent: ACPSettings(chat: model.chat)
                case .mcp: AgentSettings(model: model)
                case .tagging: CaptureAITaggingSettings(library: model)
                case .meaning: SearchSettings(model: model, open: openMeaningSearch)
                }
            }
            .id(providersSection)
        }
    }

    private func appearanceSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>,
                                  rounds: Bool, unit: String, accessibilityUnit: String) -> some View {
        HStack {
            Text(label).accessibilityHidden(true)
            Spacer(minLength: 10)
            LibraryDisplaySlider(value: value, range: range, roundsPointerValue: rounds, unit: unit,
                                 label: label, accessibilityUnit: accessibilityUnit, width: 144)
        }
        .frame(minHeight: 42)
    }
}

func appearanceChoices<Value: Hashable>(_ title: String, choices: [(Value, String, String)],
                                       selection: Binding<Value>) -> some View {
    appearanceChoices(title, choices: choices.map { ($0.0, $0.1) }, selection: selection) { value in
        Image(systemName: choices.first { $0.0 == value }?.2 ?? "")
            .font(.system(size: 18, weight: .semibold))
    }
}

private func appearanceChoices<Value: Hashable, Artwork: View>(_ title: String, choices: [(Value, String)],
                                                                selection: Binding<Value>,
                                                                @ViewBuilder artwork: @escaping (Value) -> Artwork) -> some View {
    VStack(alignment: .leading, spacing: 8) {
        Text(title).accessibilityAddTraits(.isHeader)
        HStack(spacing: 8) {
            ForEach(choices, id: \.0) { value, label in
                let selected = selection.wrappedValue == value
                Button {
                    selection.wrappedValue = value
                } label: {
                    VStack(spacing: 6) {
                        artwork(value)
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.05),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: 12)
                                        .strokeBorder(Color.accentColor, lineWidth: 2)
                                }
                            }
                            .accessibilityHidden(true)
                        Text(label)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.72))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
    .padding(.vertical, 10)
}

struct SettingsPage<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(17)
        }
    }
}

struct SettingsPanel<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    let title: String
    let icon: String
    let detail: String
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        VStack(alignment: .leading, spacing: 9) {
            Label(title, systemImage: icon).font(.body.weight(.semibold))
                .padding(.horizontal, 12).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) {
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 3)
            .background(Color(white: scheme == .dark ? 0.18 : 0.985), in: shape)
            .overlay { shape.strokeBorder(.primary.opacity(contrast == .increased ? 0.42 : 0.09)).allowsHitTesting(false) }
            if !detail.isEmpty {
                Text(detail).font(.callout).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12)
            }
        }
        .toggleStyle(.switch)
    }
}

struct SettingsSwitch: View {
    let title: String
    var detail = ""
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).controlSize(.small)
        .padding(.vertical, 7).frame(minHeight: 40)
        .accessibilityLabel(title).accessibilityHint(detail)
    }
}

private struct SearchSettings: View {
    @ObservedObject var model: LibraryModel
    let open: () -> Void
    @ObservedObject private var engine = SimilarityModel.shared

    var body: some View {
        SettingsPanel(title: "Similar images", icon: "photo.on.rectangle.angled",
                      detail: "Color, layout and texture are measured on this Mac. Your notes, tags, saved descriptions and ratings help rank close matches.") {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(engine.supportsEmbeddings ? "EmbeddingGemma 2" : "Apple Vision")
                    Text(engine.supportsEmbeddings ? "Local image embeddings · \((SimilarityModel.size + 500_000) / 1_000_000) MB" : "Built-in visual comparison")
                        .foregroundStyle(.secondary).font(.callout)
                }
                Spacer(minLength: 4)
                if engine.supportsEmbeddings {
                    switch engine.state {
                    case .ready:
                        Label("Ready", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
                    case .preparing, .downloading:
                        Button("Cancel", action: engine.cancel)
                    case .failed:
                        Button("Retry", action: engine.start)
                    case .idle:
                        Button(engine.filesPresent ? "Prepare" : "Download", action: engine.start)
                    }
                }
            }.padding(.vertical, 10)
            if case .downloading(let bytes) = engine.state {
                ProgressView(value: Double(bytes), total: Double(SimilarityModel.size)) {
                    Text("\(bytes / 1_000_000) of \((SimilarityModel.size + 500_000) / 1_000_000) MB").monospacedDigit()
                }.padding(.bottom, 10)
            } else if engine.state == .preparing {
                ProgressView("Preparing the model…").controlSize(.small).padding(.bottom, 10)
            } else if engine.state == .failed {
                Text("Couldn’t prepare the model. Built-in comparison is still available.").foregroundStyle(.secondary).padding(.bottom, 10)
            }
        }
        SettingsPanel(title: "Search by meaning", icon: "magnifyingglass",
                      detail: "Higher thresholds return closer text matches. Exact word matches stay available. This setting doesn’t change image similarity.") {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Apple sentence embeddings")
                    Text("On this Mac").foregroundStyle(.secondary).font(.callout)
                }
                Spacer()
                Button("Open Search…", action: open)
            }.padding(.vertical, 10)
            Divider()
            SettingsSwitch(title: "Use in library search", isOn: $model.useMeaningInLibrary)
            Divider()
            HStack {
                Text("Similarity threshold")
                Spacer(minLength: 10)
                Slider(value: Binding(get: { model.meaningThreshold }, set: model.setMeaningThreshold),
                       in: MeaningThreshold.range, step: MeaningThreshold.increment) {
                    Text("Similarity threshold")
                }.labelsHidden().frame(maxWidth: 155)
                    .accessibilityValue(model.meaningThreshold.formatted(.number.precision(.fractionLength(2))))
                Text(model.meaningThreshold.formatted(.number.precision(.fractionLength(2))))
                    .monospacedDigit().accessibilityHidden(true)
            }.frame(minHeight: 44)
        }
    }
}
