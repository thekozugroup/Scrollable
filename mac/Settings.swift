import AppKit
import SwiftUI

struct ScrollableSettings: View {
    @ObservedObject var model: LibraryModel
    @AppStorage("settingsPane") private var pane = "general"
    @AppStorage("appearanceMode") private var appearance = "system"
    @AppStorage(WidgetSnapshot.enabledKey) private var widgetEnabled = false
    @State private var query = ""

    private let sections = [
        ("", [("general", "General", "gearshape"), ("appearance", "Appearance", "circle.lefthalf.filled")]),
        ("CAPTURE", [("shortcuts", "Shortcuts", "command")]),
        ("AI", [("providers", "Providers", "sparkles"), ("agents", "MCP", "point.3.connected.trianglepath.dotted")]),
        ("DATA", [("sync", "Sync", "arrow.triangle.2.circlepath"), ("backup", "Backup", "clock.arrow.circlepath"), ("data", "Data", "externaldrive")])
    ]

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                TextField("Search", text: $query)
                    .textFieldStyle(.roundedBorder).accessibilityLabel("Search settings")
                ForEach(sections, id: \.0) { section in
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
                Spacer()
            }
            .padding(12).frame(width: 182)
            .background(.bar)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(sections.flatMap(\.1).first(where: { $0.0 == pane })?.1 ?? "General")
                    .font(.title2.bold()).padding(18)
                Divider()
                switch pane {
                case "agents": AgentSettings(model: model).formStyle(.grouped)
                case "providers": AISettings().formStyle(.grouped)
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
