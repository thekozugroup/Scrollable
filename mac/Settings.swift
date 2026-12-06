import AppKit
import SwiftUI

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    var openMeaningSearch: () -> Void = {}
    var openUpdates: () -> Void = {}
    var generalSettingsChanged: () -> Void = {}
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage("showMenuInboxCount") private var showMenuInboxCount = true
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(SpaceIconStyle.preference) private var spaceIcons = SpaceIconStyle.folders
    @AppStorage(LibraryCardOpening.preference) private var cardOpening = LibraryCardOpening.singleClick
    @AppStorage(LinkCoverSource.preference) private var preferredLinkCover = LinkCoverSource.page
    @AppStorage(LinkCoverSource.externalImagesPreference) private var downloadExternalLinkCovers = LinkCoverSource.downloadsExternalImagesByDefault
    @AppStorage(LinkTitleVisibility.preference) private var linkTitleVisibility = LinkTitleVisibility.automatic
    @AppStorage("libraryLayouts") private var savedLayouts = Data()
    @AppStorage("libraryDefaultLayout") private var defaultLayout = ""
    @AppStorage("libraryCompactList") private var compactList = false
    @AppStorage("libraryTileSize") private var tileSize = 155.0
    @AppStorage("libraryTileGap") private var tileGap = 32.0
    @AppStorage("libraryShowNames") private var showNames = true
    @AppStorage("libraryShowJustifiedNames") private var showJustifiedNames = false
    @AppStorage(WidgetSnapshot.enabledKey) private var widgetEnabled = false
    @AppStorage(WidgetSnapshot.coversKey) private var widgetCovers = false
    @AppStorage(CaptureService.chromeCapturePreference) private var acceptChromeCapture = true
    @AppStorage("search.nativeMeaning") private var nativeMeaning = true
    @AppStorage(SimilarCaptureInspector.visibilityPreference) private var showSimilarInspector = true
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var safariSetupUnavailable = false

    var body: some View {
        let currentPane = LibraryCommand.settingsSections.flatMap(\.1).first { $0.0 == pane }
        let selectedPane = currentPane?.0 ?? "general"
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    TextField("Search", text: $query)
                        .textFieldStyle(.plain).accessibilityLabel("Search settings")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(Color.primary.opacity(0.10), in: Capsule())
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        ForEach(LibraryCommand.settingsSections, id: \.0) { section in
                            let rows = section.1.filter { query.isEmpty || $0.1.localizedCaseInsensitiveContains(query) }
                            if !rows.isEmpty {
                                if !section.0.isEmpty {
                                    Text(section.0)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .padding(.leading, 11)
                                        .accessibilityAddTraits(.isHeader)
                                }
                                VStack(spacing: 2) {
                                    ForEach(rows, id: \.0) { row in
                                        Button {
                                            pane = row.0
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: row.2)
                                                    .foregroundStyle(selectedPane == row.0 ? Color.primary : Color.secondary)
                                                    .frame(width: 17)
                                                    .accessibilityHidden(true)
                                                Text(row.1)
                                                    .fontWeight(selectedPane == row.0 ? .semibold : .regular)
                                                Spacer(minLength: 0)
                                            }
                                            .padding(.horizontal, 11)
                                            .frame(height: 34)
                                            .background(selectedPane == row.0 ? Color.primary.opacity(0.10) : .clear,
                                                        in: RoundedRectangle(cornerRadius: 8))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(selectedPane == row.0 ? .isSelected : [])
                                    }
                                }
                            }
                        }
                    }
                }
                Spacer()
            }
            .font(.system(size: 13))
            .padding(12)
            .padding(.top, 36)
            .frame(width: 200)
            .background(Color(white: colorScheme == .dark ? 0.15 : 0.89))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(currentPane?.1 ?? "General")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 32)
                    .frame(height: 48)
                    .accessibilityAddTraits(.isHeader)
                Divider()
                switch selectedPane {
                case "agents": AgentSettings(model: model)
                case "capture":
                    Form {
                        CopyHintSettings()
                        Section("Extension") {
                            Toggle(isOn: $acceptChromeCapture) { Label("Chrome", systemImage: "globe") }
                                .toggleStyle(.switch)
                                .help("Accept capture requests from the Scrollable Chromium extension.")
                            Button {
                                CaptureService.openSafariExtensionSettings { safariSetupUnavailable = true }
                            } label: {
                                HStack {
                                    Label("Safari", systemImage: "safari")
                                    Spacer()
                                    Image(systemName: "chevron.right").foregroundStyle(.secondary).accessibilityHidden(true)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityHint("Open Safari extension settings")
                        }
                        Section("Media") {
                        }
                    }.formStyle(.grouped).scrollContentBackground(.hidden)
                        .alert("Safari Extension Settings", isPresented: $safariSetupUnavailable) {
                            Button("OK", role: .cancel) {}
                        } message: { Text(CaptureService.safariSettingsHelp) }
                case "experiments":
                    Form {
                        Toggle("Search by meaning", isOn: $nativeMeaning)
                        Toggle("Use in library search", isOn: $model.useMeaningInLibrary)
                        HStack {
                            Slider(value: Binding(get: { model.meaningThreshold }, set: model.setMeaningThreshold),
                                   in: MeaningThreshold.range, step: MeaningThreshold.increment) {
                                Text("Similarity threshold")
                            }
                            .accessibilityValue(model.meaningThreshold.formatted(.number.precision(.fractionLength(2))))
                            Text(model.meaningThreshold.formatted(.number.precision(.fractionLength(2))))
                                .monospacedDigit()
                                .accessibilityHidden(true)
                        }
                        .help("Adjusts meaning matches. Exact word matches stay available.")
                        Button("Open Search by Meaning…", action: openMeaningSearch)
                        Section("Similar captures") {
                            Toggle("Show beside Info", isOn: $showSimilarInspector)
                        }
                    }.formStyle(.grouped)
                case "sync": SyncSettings(model: model)
                case "backup": BackupSettings(model: model)
                case "data": DataSettings(model: model)
                case "appearance":
                    Form {
                        Section("App appearance") {
                            appearanceChoices("Theme", choices: [
                                ("system", "System", "circle.lefthalf.filled"),
                                ("light", "Light", "sun.max"),
                                ("dark", "Dark", "moon")
                            ], selection: $appearance)
                            appearanceChoices("Space icons", choices: [
                                (SpaceIconStyle.folders, "Folders", "folder.fill"),
                                (SpaceIconStyle.symbols, "Symbols", "square.on.circle")
                            ], selection: $spaceIcons)
                        }
                        Section("Library layout") {
                            appearanceChoices("Default layout", choices: LibraryLayout.allCases.map {
                                ($0, $0.rawValue, $0.icon)
                            }, selection: Binding(
                                get: { LibraryLayout(rawValue: defaultLayout) ?? .masonry },
                                set: { defaultLayout = $0.rawValue }
                            ))
                            let overrideCount = (try? JSONDecoder().decode([String: LibraryLayout].self, from: savedLayouts))?.count ?? 0
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Apply default to all views")
                                    if overrideCount > 0 {
                                        Text(overrideCount == 1 ? "1 view has its own layout" : "\(overrideCount) views have their own layout")
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button("Use everywhere") {
                                    if defaultLayout.isEmpty { defaultLayout = LibraryLayout.masonry.rawValue }
                                    savedLayouts = Data()
                                }
                            }
                            appearanceChoices("List density", choices: [
                                (true, "Compact", "line.3.horizontal"), (false, "Comfortable", "equal")
                            ], selection: $compactList)
                        }
                        Section("Cards") {
                            appearanceSlider("Card size", value: Binding(
                                get: { LibraryWallGeometry.tilePercent(for: tileSize) },
                                set: { tileSize = LibraryWallGeometry.tileSize(for: $0) }
                            ), range: LibraryWallGeometry.tilePercentRange, rounds: false, unit: "%", accessibilityUnit: "percent")
                            appearanceSlider("Spacing", value: Binding(get: { LibraryWallGeometry.tileSpacing(tileGap) }, set: { tileGap = $0 }),
                                             range: LibraryWallGeometry.tileGapRange, rounds: true, unit: " pt", accessibilityUnit: "points")
                            Toggle("Show names", isOn: $showNames)
                            Toggle("Show names in Justified", isOn: $showJustifiedNames)
                        }.toggleStyle(.switch)
                        Section("Link previews") {
                            appearanceChoices("Default cover", choices: [
                                (LinkCoverSource.screenshot, "Screenshot", "camera.viewfinder"),
                                (LinkCoverSource.page, "Page image", "photo")
                            ], selection: $preferredLinkCover)
                            appearanceChoices("Show title", choices: [
                                (LinkTitleVisibility.automatic, "Automatic", "a.circle"),
                                (LinkTitleVisibility.always, "Always", "eye"),
                                (LinkTitleVisibility.hidden, "Hidden", "eye.slash")
                            ], selection: $linkTitleVisibility)
                            Toggle("Download covers from other websites", isOn: $downloadExternalLinkCovers)
                            Text("Refreshing a page cover can send an image request to a different website.")
                                .font(.caption).foregroundStyle(.secondary)
                        }.toggleStyle(.switch)
                        Section("Library interaction") {
                            appearanceChoices("Open captures", choices: [
                                (LibraryCardOpening.singleClick, "Single click", "cursorarrow"),
                                (LibraryCardOpening.doubleClick, "Double click", "cursorarrow.click")
                            ], selection: $cardOpening)
                        }
                    }.formStyle(.grouped)
                case "shortcuts":
                    ShortcutSettings(shortcuts: shortcuts)
                default:
                    Form {
                        Section("Menu bar") {
                            Toggle("Show Inbox count", isOn: $showMenuInboxCount)
                        }
                        Section("Updates") {
                            UpdateSettings(openUpdates: openUpdates)
                        }
                        Section("Library folder") {
                            LabeledContent("Location") {
                                Text(model.vault.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                            }
                            HStack {
                                Button("Choose Library…", action: model.chooseVault)
                                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.vault]) }
                            }
                        }
                        Section("Resurface widget") {
                            Toggle("Share captures with Resurface widget", isOn: Binding(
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
                                Toggle("Show cover images in widget", isOn: Binding(get: { widgetCovers }, set: { enabled in
                                    if !enabled {
                                        do { try WidgetBridge.shared.clear() }
                                        catch { model.error = "Could not clear widget covers: \(error.localizedDescription)"; return }
                                    }
                                    widgetCovers = enabled
                                    WidgetBridge.shared.refresh(model: model)
                                }))
                            }
                        }
                    }.formStyle(.grouped).toggleStyle(.switch)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color(white: colorScheme == .dark ? 0.12 : 0.94))
        }.frame(width: 660, height: 660)
            .onChange(of: showMenuInboxCount) { _, _ in generalSettingsChanged() }
    }

    private func appearanceSlider(_ label: String, value: Binding<Double>, range: ClosedRange<Double>,
                                  rounds: Bool, unit: String, accessibilityUnit: String) -> some View {
        HStack {
            Text(label).accessibilityHidden(true)
            Spacer(minLength: 10)
            LibraryDisplaySlider(value: value, range: range, roundsPointerValue: rounds, unit: unit,
                                 label: label, accessibilityUnit: accessibilityUnit, width: 144)
        }
        .frame(minHeight: 32)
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
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(selected ? Color.primary : Color.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}
