import AppKit
import SwiftUI
import Speech

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage("library.videoHover") private var videoHover = VideoHoverMode.scrub
    @AppStorage(LibraryCardOpening.preference) private var cardOpening = LibraryCardOpening.singleClick
    @AppStorage(LibraryLinkOpening.preference) private var linkOpening = LibraryLinkOpening.reader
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
    @Environment(\.openWindow) private var openWindow
    @AppStorage("capture.groupFiles") private var groupFiles = false
    @AppStorage(SocialLinkPreference.key) private var socialLinks = SocialLinkPreference.ask
    @AppStorage("voice.locale") private var voiceLocale = ""
    @AppStorage(VoiceTranscription.preference) private var autoVoiceTranscription = false
    @AppStorage("search.nativeMeaning") private var nativeMeaning = true
    @AppStorage(SimilarCaptureInspector.visibilityPreference) private var showSimilarInspector = true
    @State private var query = ""



    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Search", text: $query)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("Search settings")
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(LibraryCommand.settingsSections, id: \.0) { section in
                            let rows = section.1.filter { query.isEmpty || $0.1.localizedCaseInsensitiveContains(query) }
                            if !rows.isEmpty {
                                if !section.0.isEmpty {
                                    Text(section.0).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                }
                                VStack(spacing: 2) {
                                    ForEach(rows, id: \.0) { row in
                                        Button {
                                            pane = row.0
                                        } label: {
                                            Label(row.1, systemImage: row.2)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                                .padding(.horizontal, 8).padding(.vertical, 5)
                                                .background(pane == row.0 ? Color.primary.opacity(0.09) : .clear,
                                                            in: RoundedRectangle(cornerRadius: 6))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }
                }
                Spacer()
            }
            .padding(12).frame(width: 182)
            .background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(LibraryCommand.settingsSections.flatMap(\.1).first(where: { $0.0 == pane })?.1 ?? "General")
                    .font(.title2.bold()).padding(18)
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
                        Section("Media") {
                            Toggle("Group multiple files as one post by default", isOn: $groupFiles)
                        }
                    }.formStyle(.grouped)
                case "voice":
                    Form {
                        Toggle("Automatically transcribe new voice recordings", isOn: $autoVoiceTranscription)
                        Text("After saving a voice recording, macOS asks for Speech Recognition permission on first use. Audio stays on this Mac. The recording is saved even if transcription fails.")
                            .font(.caption).foregroundStyle(.secondary)
                        LabeledContent("Transcribe with", value: "On-device")
                        Picker("Language", selection: $voiceLocale) {
                            Text("System language").tag("")
                            ForEach(SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted(), id: \.self) { id in
                                Text(Locale.current.localizedString(forIdentifier: id) ?? id).tag(id)
                            }
                        }
                    }.formStyle(.grouped)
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
                        Button("Open Search by Meaning…") { openWindow(id: "semantic-search") }
                        Section("Similar captures") {
                            Toggle("Show beside Info", isOn: $showSimilarInspector)
                        }
                    }.formStyle(.grouped)
                case "sync": SyncSettings(model: model).formStyle(.grouped)
                case "backup": BackupSettings(model: model).formStyle(.grouped)
                case "data": DataSettings(model: model).formStyle(.grouped)
                case "appearance":
                    Form {
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
                        }
                        Section("Library layout") {
                            Picker("Default layout", selection: Binding(
                                get: { LibraryLayout(rawValue: defaultLayout) ?? .masonry },
                                set: { defaultLayout = $0.rawValue }
                            )) {
                                ForEach(LibraryLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }.pickerStyle(.segmented)
                            Button("Use everywhere") {
                                if defaultLayout.isEmpty { defaultLayout = LibraryLayout.masonry.rawValue }
                                savedLayouts = Data()
                            }
                            Picker("List density", selection: $compactList) {
                                Text("Compact").tag(true)
                                Text("Comfortable").tag(false)
                            }.pickerStyle(.segmented)
                        }
                        Section("Cards") {
                            Slider(value: Binding(
                                get: { LibraryWallGeometry.tilePercent(for: tileSize) },
                                set: { tileSize = LibraryWallGeometry.tileSize(for: $0) }
                            ), in: LibraryWallGeometry.tilePercentRange, step: 1) { Text("Card size") }
                                .accessibilityValue("\(Int(LibraryWallGeometry.tilePercent(for: tileSize).rounded())) percent")
                            Slider(value: $tileGap, in: LibraryWallGeometry.tileGapRange, step: 2) { Text("Spacing") }
                                .accessibilityValue("\(Int(LibraryWallGeometry.tileSpacing(tileGap).rounded())) points")
                            Toggle("Show names", isOn: $showNames)
                            Toggle("Show names in Justified", isOn: $showJustifiedNames)
                        }
                        Section("Video previews") {
                            Picker("On hover", selection: $videoHover) {
                                Text("Scrub").tag(VideoHoverMode.scrub)
                                Text("Play").tag(VideoHoverMode.play)
                            }.pickerStyle(.segmented)
                        }
                        Section("Link previews") {
                            Picker("Default cover", selection: $preferredLinkCover) {
                                Text("Page image").tag(LinkCoverSource.page)
                                Text("Screenshot").tag(LinkCoverSource.screenshot)
                            }.pickerStyle(.segmented)
                            Toggle("Download covers from other websites", isOn: $downloadExternalLinkCovers)
                            Text("Saving a link can send an image request to a different website.")
                                .font(.caption).foregroundStyle(.secondary)
                            Picker("Show title", selection: $linkTitleVisibility) {
                                Text("Automatic").tag(LinkTitleVisibility.automatic)
                                Text("Always").tag(LinkTitleVisibility.always)
                                Text("Hidden").tag(LinkTitleVisibility.hidden)
                            }.pickerStyle(.segmented)
                        }
                        Section("Library interaction") {
                            Picker("Open captures", selection: $cardOpening) {
                                Text("Single click").tag(LibraryCardOpening.singleClick)
                                Text("Double click").tag(LibraryCardOpening.doubleClick)
                            }.pickerStyle(.segmented)
                        }
                    }.formStyle(.grouped)
                case "shortcuts":
                    Form {
                        LabeledContent("Quick capture", value: "⇧⌘C")
                        LabeledContent("Quick search", value: "⇧⌘F")
                        LabeledContent("Screenshot selection", value: "⇧⌘2")
                        LabeledContent("New capture", value: "⌘N")
                        LabeledContent("Find in library", value: "⌘F")
                        LabeledContent("Assistant", value: "⌘J")
                        LabeledContent("Import files", value: "⇧⌘I")
                    }.formStyle(.grouped)
                default:
                    Form {
                        LaunchAtLoginControl()
                        LaterNotificationSettings()
                        Section {
                            Picker("Open links in", selection: $linkOpening) {
                                Text("Reader").tag(LibraryLinkOpening.reader)
                                Text("Browser").tag(LibraryLinkOpening.browser)
                            }
                            Picker("Social link capture", selection: $socialLinks) {
                                Text("Ask each time").tag(SocialLinkPreference.ask)
                                Text("Save photos").tag(SocialLinkPreference.photos)
                                Text("Save link").tag(SocialLinkPreference.link)
                            }
                        } header: {
                            Text("Links")
                        } footer: {
                            Text("In the Library, select one link and press ⌘Return or O to open it in your default browser.")
                        }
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
                        LabeledContent("Library folder") {
                            Text(model.vault.path).lineLimit(2).truncationMode(.middle).textSelection(.enabled)
                        }
                        HStack {
                            Button("Choose Library…", action: model.chooseVault)
                            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([model.vault]) }
                        }
                    }.formStyle(.grouped)
                }
                Spacer(minLength: 0)
            }.frame(maxWidth: .infinity, alignment: .topLeading)
        }.frame(minWidth: 730, idealWidth: 780, minHeight: 500, idealHeight: 580)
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
    var includeActions = false
    @AppStorage("assistant.provider") private var active = AIProvider.openAI
    @AppStorage("assistant.model") private var activeModel = ""
    @AppStorage("assistant.providerConfigurations") private var configurationData = Data()
    @AppStorage("assistant.providerModels") private var modelData = Data()
    @State private var selected: AIProvider?

    private var configurations: [String: String] {
        (try? JSONDecoder().decode([String: String].self, from: configurationData)) ?? [:]
    }

    var body: some View {
        Form {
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
            TextField("Active model ID", text: $activeModel)
            ForEach(AIProvider.allCases) { provider in
                HStack {
                    VStack(alignment: .leading) {
                        Text(provider.displayName)
                        Text(provider.requiresKey ? "Uses an API key" : "Runs models on this Mac")
                            .font(.caption).foregroundStyle(.secondary)
                        if configurations[provider.rawValue] != nil { Text("Previously connected").font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button("Connect…") { selected = provider }
                }
            }
            Text("Sent content goes to the provider. Keys stay in your Keychain.")
                .foregroundStyle(.secondary)
            if includeActions { AIActionSettings() }
        }
        .formStyle(.grouped)
        .sheet(item: $selected) { provider in
            ProviderConnectionSheet(provider: provider,
                initialModel: AIProviderModels(data: modelData).model(for: provider, active: active,
                                                                      activeModel: activeModel, verified: configurations),
                connected: { model in
                    var updated = configurations
                    updated[provider.rawValue] = model
                    configurationData = (try? JSONEncoder().encode(updated)) ?? configurationData
                    var models = AIProviderModels(data: modelData)
                    models.values[provider.rawValue] = model
                    modelData = models.data
                    if provider == active { activeModel = model }
                }, removed: {
                    var updated = configurations
                    updated.removeValue(forKey: provider.rawValue)
                    configurationData = (try? JSONEncoder().encode(updated)) ?? configurationData
                })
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

    init(provider: AIProvider, initialModel: String, connected: @escaping (String) -> Void, removed: @escaping () -> Void) {
        self.provider = provider
        self.connected = connected
        self.removed = removed
        _model = State(initialValue: initialModel)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Connect \(provider.displayName)").font(.title2.bold())
            Text(provider.requiresKey ? "Connect sends a test request before saving your key." : "Connect tests a local model at localhost:11434.")
            TextField("Model ID", text: $model)
            if provider.requiresKey {
                SecureField("API key", text: $key)
                Button("Remove Saved Key") {
                    do { try provider.removeKey(); removed(); status = "Saved key removed." }
                    catch { status = "Could not remove the saved key." }
                }.disabled(connecting)
            }
            if let status { Text(status).foregroundStyle(.secondary) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.disabled(connecting)
                Button(connecting ? "Connecting…" : "Connect") {
                    connecting = true
                    Task {
                        do {
                            try await provider.connect(model: model, credential: key,
                                verify: { try await $0.verifyConnection(model: $1, credential: $2) },
                                save: { try $0.saveKey($1) })
                            key = ""
                            connected(model)
                            status = "Connected."
                        } catch {
                            status = "Could not connect. Check the model, credential, and connection."
                        }
                        connecting = false
                    }
                }.disabled(connecting || model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (provider.requiresKey && key.isEmpty))
            }
        }
        .padding(24).frame(width: 440)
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
