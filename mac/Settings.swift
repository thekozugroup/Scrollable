import AppKit
import SwiftUI
import Speech

enum AppVisibility: String, CaseIterable {
    static let preference = "appVisibility"
    static let menuCountPreference = "showMenuInboxCount"
    static let dockBadgePreference = "showDockInboxCount"
    case dock, menuBar, background

    var title: String {
        switch self {
        case .dock: return "Dock"
        case .menuBar: return "Menu bar"
        case .background: return "Background"
        }
    }

    var icon: String {
        switch self {
        case .dock: return "desktopcomputer"
        case .menuBar: return "menubar.rectangle"
        case .background: return "eye.slash"
        }
    }

    var explanation: String {
        switch self {
        case .dock: return "Closing a window keeps capture, shortcuts, and sync running. ⌘Q quits Scrollable."
        case .menuBar: return "The Dock icon shows only while a window is open. Quit from the menu bar."
        case .background: return "No icons. Open Scrollable with your Quick Search shortcut or Spotlight."
        }
    }

    func activationPolicy(hasWindow: Bool) -> NSApplication.ActivationPolicy {
        self == .dock || (self == .menuBar && hasWindow) ? .regular : .accessory
    }
}

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @ObservedObject private var shortcuts = ShortcutBindings.shared
    var openMeaningSearch: () -> Void = {}
    var openUpdates: () -> Void = {}
    var generalSettingsChanged: () -> Void = {}
    #if SCROLLABLE_FIXTURE
    var startsWithDisconnectedVoiceCloudHint = false
    #endif
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage(AppVisibility.preference) private var appVisibility = AppVisibility.dock
    @AppStorage(AppVisibility.menuCountPreference) private var showMenuInboxCount = true
    @AppStorage(AppVisibility.dockBadgePreference) private var showDockInboxCount = false
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(DockIcon.preference) private var dockIcon = DockIcon.blue
    @AppStorage(SpaceIconStyle.preference) private var spaceIcons = SpaceIconStyle.folders
    @AppStorage("library.videoHover") private var videoHover = VideoHoverMode.scrub
    @AppStorage(LibraryCardOpening.preference) private var cardOpening = LibraryCardOpening.singleClick
    @AppStorage(LibraryLinkOpening.preference) private var linkOpening = LibraryLinkOpening.reader
    @AppStorage(LinkCoverSource.preference) private var preferredLinkCover = LinkCoverSource.page
    @AppStorage(LinkCoverSource.externalImagesPreference) private var downloadExternalLinkCovers = LinkCoverSource.downloadsExternalImagesByDefault
    @AppStorage(LinkTitleVisibility.preference) private var linkTitleVisibility = LinkTitleVisibility.automatic
    @AppStorage(LinkArticleReader.controlsPreference) private var alwaysShowReaderControls = false
    @AppStorage("libraryLayouts") private var savedLayouts = Data()
    @AppStorage("libraryDefaultLayout") private var defaultLayout = ""
    @AppStorage("libraryCompactList") private var compactList = false
    @AppStorage("libraryTileSize") private var tileSize = 155.0
    @AppStorage("libraryTileGap") private var tileGap = 32.0
    @AppStorage("libraryShowNames") private var showNames = true
    @AppStorage("libraryShowJustifiedNames") private var showJustifiedNames = false
    @AppStorage(WidgetSnapshot.enabledKey) private var widgetEnabled = false
    @AppStorage(WidgetSnapshot.coversKey) private var widgetCovers = false
    @AppStorage("capture.groupFiles") private var groupFiles = false
    @AppStorage(CaptureService.chromeCapturePreference) private var acceptChromeCapture = true
    @AppStorage(SocialLinkPreference.key) private var socialLinks = SocialLinkPreference.ask
    @AppStorage("voice.locale") private var voiceLocale = ""
    @AppStorage(LocalVoiceModel.preference) private var voiceLocalModel = ""
    @AppStorage(LocalVoiceModel.languagePreference) private var voiceLocalLanguage = ""
    @AppStorage(VoiceTranscriptionMode.cloudLanguagePreference) private var voiceCloudLanguage = ""
    @AppStorage(VoiceTranscription.preference) private var autoVoiceTranscription = false
    @AppStorage(VoiceTranscriptionMode.preference) private var voiceMode = VoiceTranscriptionMode.onDevice
    @AppStorage("assistant.providerConfigurations") private var voiceProviderConfigurations = Data()
    @AppStorage("search.nativeMeaning") private var nativeMeaning = true
    @AppStorage(SimilarCaptureInspector.visibilityPreference) private var showSimilarInspector = true
    @Environment(\.colorScheme) private var colorScheme
    @State private var query = ""
    @State private var voiceCloudHelp = false
    @State private var confirmVoiceUpload = false
    @State private var confirmVoiceModelRemoval: LocalVoiceModel?
    @ObservedObject private var voiceModels = LocalVoiceModels.shared
    @State private var safariSetupUnavailable = false



    var body: some View {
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
                                                    .foregroundStyle(pane == row.0 ? Color.primary : Color.secondary)
                                                    .frame(width: 17)
                                                    .accessibilityHidden(true)
                                                Text(row.1)
                                                    .fontWeight(pane == row.0 ? .semibold : .regular)
                                                Spacer(minLength: 0)
                                            }
                                            .padding(.horizontal, 11)
                                            .frame(height: 34)
                                            .background(pane == row.0 ? Color.primary.opacity(0.10) : .clear,
                                                        in: RoundedRectangle(cornerRadius: 8))
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityAddTraits(pane == row.0 ? .isSelected : [])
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
                Text(LibraryCommand.settingsSections.flatMap(\.1).first(where: { $0.0 == pane })?.1 ?? "General")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 32)
                    .frame(height: 48)
                    .accessibilityAddTraits(.isHeader)
                Divider()
                switch pane {
                case "agents": AgentSettings(model: model).formStyle(.grouped)
                case "ai":
                    Form {
                        AIActionSettings()
                        CaptureWritingSettings()
                    }.formStyle(.grouped)
                case "providers": ProviderSettings()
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
                            Toggle("Group multiple files as one post by default", isOn: $groupFiles)
                        }
                    }.formStyle(.grouped).scrollContentBackground(.hidden)
                        .alert("Safari Extension Settings", isPresented: $safariSetupUnavailable) {
                            Button("OK", role: .cancel) {}
                        } message: { Text(CaptureService.safariSettingsHelp) }
                case "voice":
                    voiceSettings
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
                            appearanceChoices("Dock icon", choices: DockIcon.allCases.map { ($0, $0.rawValue) },
                                              selection: Binding(get: { dockIcon }, set: { icon in
                                dockIcon = icon
                                icon.apply()
                            })) { icon in
                                Image(nsImage: icon.image).resizable().scaledToFit().frame(width: 32, height: 32)
                            }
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
                            Toggle("Always show reader controls", isOn: $alwaysShowReaderControls)
                            Toggle("Download covers from other websites", isOn: $downloadExternalLinkCovers)
                            Text("Saving a link can send an image request to a different website.")
                                .font(.caption).foregroundStyle(.secondary)
                        }.toggleStyle(.switch)
                        Section {
                            appearanceChoices("On hover", choices: [
                                (VideoHoverMode.scrub, "Scrub", "arrow.left.arrow.right"),
                                (VideoHoverMode.play, "Play", "play.fill")
                            ], selection: $videoHover)
                        } header: {
                            Text("Video previews")
                        } footer: {
                            Text(videoHover == .scrub ? "Shows frames as you move across a video cover." : "Plays the video when you point at its cover.")
                        }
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
                        Section {
                            appearanceChoices("Keep Scrollable in", choices: AppVisibility.allCases.map {
                                ($0, $0.title, $0.icon)
                            }, selection: $appVisibility)
                            Toggle("Show Inbox count", isOn: $showMenuInboxCount)
                        } header: {
                            Text("App visibility")
                        } footer: {
                            Text(appVisibility.explanation)
                        }
                        Section {
                            appearanceChoices("Open links in", choices: [
                                (LibraryLinkOpening.reader, "Scrollable", "square.stack.3d.up"),
                                (LibraryLinkOpening.browser, "Browser", "globe")
                            ], selection: $linkOpening)
                        } header: {
                            Text("Links")
                        } footer: {
                            Text("Select a link and press ⌘Return or O to open it in your default browser.")
                        }
                        Section("Social link capture") {
                            Picker("Capture", selection: $socialLinks) {
                                Text("Ask each time").tag(SocialLinkPreference.ask)
                                Text("Media").tag(SocialLinkPreference.photos)
                                Text("Link").tag(SocialLinkPreference.link)
                            }.pickerStyle(.segmented)
                        }
                        Section {
                            Toggle("Dock icon", isOn: $showDockInboxCount)
                        } header: {
                            Text("Inbox badge")
                        } footer: {
                            Text("\(model.scopeCounts["inbox", default: 0]) in Inbox right now. Later isn't counted.")
                        }
                        LaterNotificationSettings()
                        Section("Startup") {
                            LaunchAtLoginControl()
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
            .onChange(of: appVisibility) { _, _ in generalSettingsChanged() }
            .onChange(of: showMenuInboxCount) { _, _ in generalSettingsChanged() }
            .onChange(of: showDockInboxCount) { _, _ in generalSettingsChanged() }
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

    private var voiceSettings: some View {
        let configurations = try? JSONDecoder().decode([String: String].self, from: voiceProviderConfigurations)
        let hasCloudProvider = configurations?[AIProvider.openAI.rawValue] != nil
        let local = LocalVoiceModel(rawValue: voiceLocalModel)
            ?? LocalVoiceModel.selection()
        #if SCROLLABLE_FIXTURE
        let showCloudHelp = voiceCloudHelp || startsWithDisconnectedVoiceCloudHint
        #else
        let showCloudHelp = voiceCloudHelp
        #endif
        return ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Transcription")
                    .fontWeight(.semibold)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 16)
                    .accessibilityAddTraits(.isHeader)
                voiceCard {
                    VStack(alignment: .leading, spacing: 10) {
                        appearanceChoices("Transcribe with", choices: [
                            (VoiceTranscriptionMode.onDevice, "On-device"),
                            (VoiceTranscriptionMode.cloud, "Cloud")
                        ], selection: Binding(get: { voiceMode }, set: { mode in
                            voiceCloudHelp = mode == .cloud && !hasCloudProvider
                            if !voiceCloudHelp && voiceMode != mode {
                                autoVoiceTranscription = false
                                voiceMode = mode
                            }
                        })) { mode in
                            Image(systemName: mode == .onDevice ? "laptopcomputer" : "cloud")
                                .font(.system(size: mode == .onDevice ? 10 : 16, weight: .semibold))
                        }
                        if showCloudHelp && !hasCloudProvider {
                            Label {
                                Text("Connect OpenAI to use cloud transcription")
                            } icon: {
                                Image(systemName: "info.circle.fill").accessibilityHidden(true)
                            }
                            .labelStyle(.titleAndIcon)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    Divider()
                    voiceLanguageRow(local).padding(.horizontal, 16).frame(minHeight: 60)
                    Divider()
                    Group {
                        if voiceMode == .cloud {
                            LabeledContent("Model", value: "OpenAI · gpt-transcribe")
                        } else {
                            voiceLocalModelRow(local)
                        }
                    }.padding(.horizontal, 16).frame(minHeight: 60)
                    if voiceMode == .onDevice, let failure = voiceModels.failure {
                        Text(failure).font(.caption).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding([.horizontal, .bottom], 16)
                    }
                }
                Text(voiceMode == .cloud
                     ? "Cloud transcription sends new recordings to OpenAI when enabled."
                     : "Audio stays on this Mac.")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                if autoVoiceTranscription || voiceMode == .cloud || local == .appleSpeech || voiceModels.installed(local) != nil {
                    voiceCard {
                        Toggle("Automatically transcribe new voice recordings", isOn: Binding(get: { autoVoiceTranscription }, set: { enabled in
                            if voiceLocalModel.isEmpty { voiceLocalModel = local.rawValue }
                            if enabled && voiceMode == .cloud {
                                if hasCloudProvider { confirmVoiceUpload = true }
                                else { voiceCloudHelp = true }
                            } else {
                                autoVoiceTranscription = enabled
                            }
                        })).toggleStyle(.switch)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 46)
                    }
                    .padding(.top, 8)
                }
                if voiceMode == .onDevice && local == .appleSpeech {
                    Text("macOS may ask for Speech Recognition permission.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                }
            }.padding(16)
        }.font(.system(size: 13))
            .onDisappear { voiceCloudHelp = false }
            .confirmationDialog("Send new recordings to OpenAI?", isPresented: $confirmVoiceUpload) {
                Button("Enable Cloud Transcription") {
                    if voiceMode == .cloud && hasCloudProvider { autoVoiceTranscription = true }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Scrollable will send new saved voice recordings to api.openai.com for transcription using your connected OpenAI account.")
            }
            .confirmationDialog("Remove downloaded model?", isPresented: Binding(
                get: { confirmVoiceModelRemoval != nil }, set: { if !$0 { confirmVoiceModelRemoval = nil } }),
                presenting: confirmVoiceModelRemoval) { model in
                    Button("Remove \(model.title)", role: .destructive) { voiceModels.remove(model) }
                    Button("Cancel", role: .cancel) {}
                } message: { model in
                    Text("Download \(model.title) again to use it for on-device transcription.")
                }
    }

    private func voiceCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return VStack(spacing: 0, content: content)
            .frame(maxWidth: .infinity)
            .background(Color(white: colorScheme == .dark ? 0.23 : 0.97), in: shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.10)).allowsHitTesting(false) }
    }

    private func voiceLanguageRow(_ local: LocalVoiceModel) -> some View {
        let modern = voiceMode == .cloud || local != .appleSpeech
        let selection = voiceMode == .cloud ? $voiceCloudLanguage : (modern ? $voiceLocalLanguage : $voiceLocale)
        let automatic = modern ? "Auto detect" : "System language"
        let choices = modern ? VoiceTranscriptionMode.cloudLanguages : SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted()
        func name(_ id: String) -> String {
            if id.isEmpty { return automatic }
            return (modern ? Locale.current.localizedString(forLanguageCode: id) : Locale.current.localizedString(forIdentifier: id)) ?? id
        }
        return HStack {
            Text("Language")
            Spacer()
            Menu {
                ForEach([""] + choices, id: \.self) { id in
                    Button {
                        selection.wrappedValue = id
                    } label: {
                        if selection.wrappedValue == id { Label(name(id), systemImage: "checkmark") }
                        else { Text(name(id)) }
                    }
                }
            } label: {
                voiceMenuLabel(name(selection.wrappedValue))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("Language, \(name(selection.wrappedValue))")
        }
    }

    private func voiceMenuLabel(_ value: String) -> some View {
        let chevron = Text(Image(systemName: "chevron.down"))
            .font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
        return Text("\(Text(value).fontWeight(.regular))  \(chevron)")
    }

    private func voiceLocalModelRow(_ local: LocalVoiceModel) -> some View {
        let installed = voiceModels.installed(local) != nil
        let isDownloading = voiceModels.active == local
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Model")
                if local != .appleSpeech {
                    Text(isDownloading ? "Downloading… \(Int(voiceModels.progress * 100))%" :
                         (installed ? "Downloaded" : "Not downloaded"))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 6)
            if isDownloading {
                Button("Cancel") { voiceModels.cancel() }
                    .accessibilityLabel("Cancel \(local.title) download")
            } else if installed {
                Button("Remove…") { confirmVoiceModelRemoval = local }
                    .accessibilityLabel("Remove \(local.title)")
            } else if local != .appleSpeech {
                Button { voiceModels.install(local) } label: {
                    let shape = RoundedRectangle(cornerRadius: 10)
                    Text("Download")
                        .fontWeight(.semibold)
                        .frame(minWidth: 86, minHeight: 30)
                        .background(Color(white: colorScheme == .dark ? 0.30 : 0.98), in: shape)
                        .overlay { shape.strokeBorder(Color.primary.opacity(0.15)).allowsHitTesting(false) }
                        .contentShape(shape)
                }
                    .buttonStyle(.plain)
                    .disabled(voiceModels.active != nil)
                    .accessibilityLabel("Download \(local.title)")
            }
            Menu {
                ForEach(LocalVoiceModel.allCases) { model in
                    let label = model.weights.map { "\(model.title) · \($0.menuSize)" } ?? model.title
                    Button {
                        voiceLocalModel = model.rawValue
                        voiceModels.install(model)
                    } label: {
                        if model == local { Label(label, systemImage: "checkmark") }
                        else { Text(label) }
                    }
                }
            } label: {
                voiceMenuLabel(local.title)
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden)
            .accessibilityLabel("Model, \(local.title)")
            .fixedSize()
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .accessibilityElement(children: .contain)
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

struct AIActionSettings: View {
    @AppStorage(CaptureAIActionView.enabledPreference) private var captureAIEnabled = false
    @AppStorage("assistant.enabled") private var enabled = false
    @AppStorage("assistant.provider") private var provider = AIProvider.openAI
    @AppStorage("assistant.model") private var modelID = ""
    @AppStorage(AutomaticCaptureAI.preference) private var automaticApproval = Data()
    @State private var showAutomaticConsent = false

    private var active: AutomaticCaptureAI? {
        let model = modelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (try? provider.validateModel(model)) != nil else { return nil }
        return AutomaticCaptureAI(provider: provider, model: model)
    }

    var body: some View {
        Toggle("Enable Library Assistant", isOn: $enabled)
        Toggle("Enable Capture AI Actions", isOn: $captureAIEnabled)
        Toggle("Suggest as you capture", isOn: Binding(get: {
            active != nil && (try? JSONDecoder().decode(AutomaticCaptureAI.self, from: automaticApproval)) == active
        }, set: { value in
            if value { showAutomaticConsent = true }
            else { automaticApproval = Data() }
        }))
        .disabled(!captureAIEnabled || active == nil)
        .alert("Enable automatic suggestions?", isPresented: $showAutomaticConsent, presenting: active) { approval in
            Button("Cancel", role: .cancel) {}
            Button("Enable") {
                if captureAIEnabled, approval == active { automaticApproval = (try? JSONEncoder().encode(approval)) ?? Data() }
            }
        } message: { approval in
            Text("New captures send their title, a bounded text excerpt, and up to 32 Space names to \(approval.provider.destination) using \(approval.model). Review suggestions before applying them.")
        }
        .onChange(of: captureAIEnabled) { _, enabled in if !enabled { automaticApproval = Data() } }
        .onChange(of: active) { _, _ in automaticApproval = Data() }
        Text("Apply only the suggestions you select. Automatic suggestions use the approved provider and model.")
            .foregroundStyle(.secondary)
    }
}

struct ProviderSettings: View {
    @AppStorage("assistant.provider") private var active = AIProvider.openAI
    @AppStorage("assistant.model") private var activeModel = ""
    @AppStorage("assistant.providerConfigurations") private var configurationData = Data()
    @AppStorage("assistant.providerModels") private var modelData = Data()
    @AppStorage(VoiceTranscriptionMode.preference) private var voiceMode = VoiceTranscriptionMode.onDevice
    @AppStorage(VoiceTranscription.preference) private var autoVoiceTranscription = false
    @State private var selected: AIProvider?
    @State private var showActiveSettings = false

    private var configurations: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: configurationData)) ?? [:]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    ForEach(AIProvider.allCases) { provider in
                        if provider != AIProvider.allCases.first { Divider() }
                        HStack(spacing: 10) {
                            Image(systemName: provider.requiresKey ? "sparkles" : "desktopcomputer")
                                .frame(width: 18)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(provider.displayName)
                                Text(provider.connectionDescription)
                                    .font(.system(size: 12)).foregroundStyle(.secondary)
                                if configurations[provider.rawValue] != nil {
                                    Text("Previously connected").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer(minLength: 8)
                            Button("Connect") { selected = provider }
                                .buttonStyle(.bordered)
                                .controlSize(.large)
                                .accessibilityLabel("Connect \(provider.displayName)")
                        }
                        .padding(.horizontal, 15)
                        .frame(minHeight: 57)
                    }
                }
                .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16))
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(.quaternary) }
                Text("Sent content goes to the provider. Keys stay in your Keychain.")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
                    .padding(.horizontal, 15)
                DisclosureGroup("Active provider and model", isExpanded: $showActiveSettings) {
                    VStack(alignment: .leading, spacing: 8) {
                        activeProviderPicker
                        TextField("Active model ID", text: $activeModel)
                    }
                    .padding(.top, 8)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 15)
            }
            .font(.system(size: 13))
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .sheet(item: $selected) { provider in
            ProviderConnectionSheet(provider: provider,
                initialModel: AIProviderModels(data: modelData).model(for: provider, active: active,
                                                                      activeModel: activeModel, verified: configurations),
                connected: { model in
                    if provider == .openAI && voiceMode == .cloud { autoVoiceTranscription = false }
                    var updated = configurations
                    updated[provider.rawValue] = model
                    configurationData = (try? JSONEncoder().encode(updated)) ?? configurationData
                    var models = AIProviderModels(data: modelData)
                    models.values[provider.rawValue] = model
                    modelData = models.data
                    if provider == active { activeModel = model }
                }, removed: {
                    if provider == .openAI && voiceMode == .cloud {
                        autoVoiceTranscription = false
                        voiceMode = .onDevice
                    }
                    var updated = configurations
                    updated.removeValue(forKey: provider.rawValue)
                    configurationData = (try? JSONEncoder().encode(updated)) ?? configurationData
                })
        }
    }

    private var activeProviderPicker: some View {
        Picker("Active provider", selection: Binding(get: { active }, set: { provider in
            guard provider != active else { return }
            var models = AIProviderModels(data: modelData)
            let nextModel = models.switchModel(from: active, current: activeModel, to: provider, verified: configurations)
            modelData = models.data
            active = provider
            activeModel = nextModel
        })) {
            ForEach(AIProvider.allCases) { Text($0.displayName).tag($0) }
        }
    }
}

private extension AIProvider {
    var connectionDescription: String {
        switch self {
        case .openAI: "Uses an OpenAI API key"
        case .anthropic: "Uses an Anthropic API key"
        case .gemini: "Uses a Google AI API key"
        case .openRouter: "Uses an OpenRouter API key"
        case .ollama: "Runs models on this Mac"
        }
    }
}

private struct ProviderConnectionSheet: View {
    let provider: AIProvider
    let connected: (String) -> Void
    let removed: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var model: String
    @State private var key = ""
    @State private var status: String?
    @State private var connecting = false
    @State private var showKey = false
    @State private var showModel: Bool
    @FocusState private var keyFocused: Bool

    init(provider: AIProvider, initialModel: String, connected: @escaping (String) -> Void, removed: @escaping () -> Void) {
        self.provider = provider
        self.connected = connected
        self.removed = removed
        _model = State(initialValue: initialModel)
        _showModel = State(initialValue: (try? provider.validateModel(initialModel)) == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Connect \(provider.displayName)")
                        .fontWeight(.semibold)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 17))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Close")
                    .disabled(connecting)
                }
                Text(provider.requiresKey
                     ? "Paste an API key. Scrollable sends one test request to verify it."
                     : "Scrollable connects to Ollama at localhost:11434.")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if provider.requiresKey {
                VStack(alignment: .leading, spacing: 8) {
                    keyField
                    DisclosureGroup("Model and saved key", isExpanded: $showModel) {
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Model ID", text: $model)
                            Button("Remove Saved Key") {
                                do { try provider.removeKey(); removed(); status = "Saved key removed." }
                                catch { status = "Could not remove the saved key." }
                            }
                        }
                        .padding(.top, 8)
                    }
                    .font(.system(size: 12))
                }
                .disabled(connecting)
            } else {
                TextField("Model ID", text: $model).disabled(connecting)
            }
            if let status { Text(status).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .disabled(connecting)
                Button(connecting ? "Connecting…" : "Connect", action: connect)
                    .keyboardShortcut(.defaultAction)
                    .buttonBorderShape(.capsule)
                    .disabled(connecting || model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || (provider.requiresKey && key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            }
        }
        .font(.system(size: 13))
        .padding(20).frame(width: 400)
        .task {
            await Task.yield()
            keyFocused = provider.requiresKey
        }
    }

    private var keyField: some View {
        HStack(spacing: 8) {
            Image(systemName: "key").foregroundStyle(.secondary).accessibilityHidden(true)
            Group {
                if showKey { TextField("API key", text: $key) }
                else { SecureField("API key", text: $key) }
            }
            .textFieldStyle(.plain)
            .focused($keyFocused)
            .accessibilityLabel("API key")
            Button {
                showKey.toggle()
                keyFocused = true
            } label: {
                Image(systemName: showKey ? "eye.slash" : "eye")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel(showKey ? "Hide API key" : "Show API key")
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(keyFocused ? Color.accentColor : Color.secondary.opacity(0.24),
                              lineWidth: keyFocused ? 1.5 : 1)
        }
    }

    private func connect() {
        let requestedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let credential = key
        connecting = true
        Task {
            do {
                try await provider.connect(model: requestedModel, credential: credential)
                key = ""
                showKey = false
                connected(requestedModel)
                status = "Connected."
            } catch {
                status = "Could not connect. Check the model, credential, and connection."
            }
            connecting = false
        }
    }
}

private struct CaptureWritingSettings: View {
    @AppStorage("capture.writingPreferences") private var data = Data()

    private func field(_ key: WritableKeyPath<CaptureWritingPreferences, String>) -> Binding<String> {
        Binding(get: { CaptureWritingPreferences.decode(data)[keyPath: key] }, set: { value in
            var prefs = CaptureWritingPreferences.decode(data)
            prefs[keyPath: key] = value
            if let encoded = try? JSONEncoder().encode(prefs) { data = encoded }
        })
    }

    var body: some View {
        DisclosureGroup("Custom instructions") {
            TextField("General", text: field(\.general), axis: .vertical)
            TextField("Title", text: field(\.title), axis: .vertical)
            TextField("Tags", text: field(\.tags), axis: .vertical)
            TextField("Spaces", text: field(\.spaces), axis: .vertical)
            TextField("Summary", text: field(\.summary), axis: .vertical)
        }
    }
}
