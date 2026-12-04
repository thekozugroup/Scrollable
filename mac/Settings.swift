import AppKit
import SwiftUI
import Speech

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(WidgetSnapshot.enabledKey) private var widgetEnabled = false
    @Environment(\.openWindow) private var openWindow
    @AppStorage("capture.groupFiles") private var groupFiles = false
    @AppStorage("voice.locale") private var voiceLocale = ""
    @AppStorage("search.nativeMeaning") private var nativeMeaning = true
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
                case "providers": AISettings(includeActions: false)
                case "capture":
                    Form {
                        CopyHintSettings()
                        Section("Media") {
                            Toggle("Group multiple files as one post by default", isOn: $groupFiles)
                        }
                    }.formStyle(.grouped)
                case "voice":
                    Form {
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
                        Button("Open Search by Meaning…") { openWindow(id: "semantic-search") }
                    }.formStyle(.grouped)
                case "sync": SyncSettings(model: model).formStyle(.grouped)
                case "backup": BackupSettings(model: model).formStyle(.grouped)
                case "data": DataSettings(model: model).formStyle(.grouped)
                case "appearance":
                    Form {
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system"); Text("Light").tag("light"); Text("Dark").tag("dark")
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
                        LaterNotificationSettings()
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

    var body: some View {
        Toggle("Enable Library Assistant", isOn: $enabled)
        Toggle("Enable Capture AI Actions", isOn: $captureAIEnabled)
        Text("Review the selected capture and provider before each request. Apply only the suggestions you select.")
            .foregroundStyle(.secondary)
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
