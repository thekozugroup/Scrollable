import SwiftUI

struct ChatInspector: View {
    @ObservedObject var chat: ACPClient
    let model: LibraryModel
    let selection: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var configuration = ACPConfiguration.current
    @State private var configured = false
    @State private var follow = true
    @State private var resetRequested = false
    @FocusState private var focused: Bool
    private var space: String? { model.space.map(model.spaceLabel) }
    private var context: String {
        let label = ACPClient.contextLabel(selection.count, space)
        return label.isEmpty ? "Library" : label
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(ACPAgent.allCases, id: \.self) { agent in
                        Button { agent.select() } label: {
                            if agent == (configuration.agent ?? .custom) {
                                Label(agent.rawValue, systemImage: "checkmark")
                            } else {
                                Text(agent.rawValue)
                            }
                        }
                    }
                    Divider()
                    Button("Manage Agents…", action: configure)
                } label: {
                    Label(configuration.name, systemImage: "terminal")
                        .lineLimit(1).truncationMode(.tail)
                }
                .menuStyle(.borderlessButton).fixedSize().disabled(chat.busy)
                .help("Choose an agent. Switching starts a new chat.")
                Spacer(minLength: 0)
                Button("New chat", systemImage: "square.and.pencil") { resetRequested = true }
                    .buttonStyle(.plain).labelStyle(.iconOnly).help("New chat")
                    .disabled(chat.entries.isEmpty || chat.busy)
                    .confirmationDialog("Clear this conversation?", isPresented: $resetRequested) {
                        Button("New chat") { chat.reset(); focused = true }
                    }
            }
            .font(.callout).padding(.horizontal, 14).frame(height: 32)
            if configured {
                if chat.entries.isEmpty { welcome }
                else { transcript }
                if let permission = chat.approval { approval(permission) }
                composer
            } else {
                welcome
            }
        }
        .onAppear { refreshAgent() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshAgent() }
        .onReceive(NotificationCenter.default.publisher(for: ACPConfiguration.didChangeNotification)) { _ in
            refreshAgent()
        }
    }

    private func refreshAgent() {
        configuration = .current
        configured = configuration.isConfigured
    }

    private func configure() {
        UserDefaults.standard.set("acp", forKey: "settingsPane")
        model.openSettings?()
    }

    private var welcome: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 27, weight: .light)).foregroundStyle(.secondary)
                Text(configured ? "Curate with \(configuration.name)" : "Connect \(configuration.name)")
                    .font(.headline)
                if configured {
                    Text("Your agent can use Scrollable MCP to explore your library. Enable Organize in Providers to let it make changes.")
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(["Describe the visual style", "Find similar references", "Suggest groups for this space"], id: \.self) { suggestion in
                        Button { chat.draft = suggestion; focused = true } label: {
                            Text(suggestion).frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10).background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(LibraryPressStyle()).multilineTextAlignment(.leading)
                    }
                } else {
                    Text(configuration.setup ?? "Choose a custom ACP adapter in Providers.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Open Providers…", action: configure).buttonStyle(.borderedProminent).controlSize(.regular)
                }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.top, 48)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var transcript: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(chat.entries) { entry in ChatMessage(entry: entry) }
                    if let phase = chat.phase, chat.approval == nil {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.small)
                            Text(phase).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                        .onAppear { follow = true }.onDisappear { follow = false }
                }.padding(.horizontal, 14).padding(.top, 12)
            }
            .onAppear { reader.scrollTo("end", anchor: .bottom) }
            .onChange(of: chat.entries.count) { _, _ in
                if follow || chat.entries.last?.kind == .user {
                    follow = true
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.14)) { reader.scrollTo("end", anchor: .bottom) }
                }
            }
            .onChange(of: chat.entries.last?.text.utf8.count) { _, _ in
                if follow { reader.scrollTo("end", anchor: .bottom) }
            }
            .overlay(alignment: .bottom) {
                if !follow {
                    Button("Latest", systemImage: "arrow.down") { reader.scrollTo("end", anchor: .bottom) }
                        .labelStyle(.iconOnly).buttonStyle(.bordered).padding(6)
                }
            }
        }
    }

    private func approval(_ permission: ACPClient.Permission) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Permission required", systemImage: "lock").font(.headline)
            ScrollView {
                Text(verbatim: permission.title).frame(maxWidth: .infinity, alignment: .leading)
                if !permission.detail.isEmpty {
                    Text(verbatim: permission.detail).font(.system(.caption, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }.textSelection(.enabled).frame(maxHeight: 108)
            HStack {
                Button("Deny") { chat.decide(allow: false) }
                if permission.once != nil {
                    Button("Allow once") { chat.decide(allow: true) }
                }
            }.controlSize(.small)
        }.padding(12).background(.background, in: RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 10)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField("Ask your agent…", text: $chat.draft, axis: .vertical)
                .textFieldStyle(.plain).lineLimit(2...7).focused($focused)
                .onKeyPress(keys: [.return], phases: .down) { press in
                    guard !press.modifiers.contains(.shift) else { return .ignored }
                    if !chat.busy { submit() }
                    return .handled
                }
            HStack(spacing: 5) {
                Label(context, systemImage: selection.isEmpty ? "folder" : "photo.stack")
                    .font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary).help(context)
                Spacer(minLength: 0)
                Button {
                    if chat.busy { chat.stop() } else { submit() }
                } label: {
                    Image(systemName: chat.busy ? "stop.fill" : "arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                        .frame(width: 30, height: 30).background(Color.primary, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(LibraryPressStyle()).disabled(!chat.busy && !canSend)
                .accessibilityLabel(chat.busy ? "Stop" : "Send").help(chat.busy ? "Stop" : "Send (Return)")
            }
        }
        .padding(10).background(.background, in: RoundedRectangle(cornerRadius: 15))
        .overlay { RoundedRectangle(cornerRadius: 15).strokeBorder(.primary.opacity(focused ? 0.22 : 0.09)) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: focused)
        .padding(10)
    }

    private var canSend: Bool { !chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func submit() {
        guard canSend else { return }
        let vault = model.vault
        chat.send(chat.draft, configuration: configuration, vault: vault, helper: VaultRPC.helper,
                  ids: selection, space: space, spaceSelector: model.space) { [weak model] in
            if model?.vault == vault { model?.refresh() }
        }
    }
}

private struct ChatMessage: View {
    let entry: ACPClient.Entry
    @State private var expanded = false
    @State private var copied = false

    var body: some View {
        switch entry.kind {
        case .user:
            VStack(alignment: .trailing, spacing: 5) {
                if !entry.detail.isEmpty {
                    Text(verbatim: entry.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Text(verbatim: entry.text).textSelection(.enabled)
                    .padding(10).background(.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            }.padding(.leading, 14).frame(maxWidth: .infinity, alignment: .trailing)
        case .reply:
            VStack(alignment: .leading, spacing: 5) {
                ChatMarkdown(text: entry.text)
                Button(copied ? "Copied" : "Copy response", systemImage: copied ? "checkmark" : "doc.on.doc") {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(entry.text, forType: .string)
                }
                .labelStyle(.iconOnly).buttonStyle(.plain).foregroundStyle(.secondary)
                .help("Copy response").task(id: copied) {
                    if copied { try? await Task.sleep(for: .seconds(1)); copied = false }
                }
            }
        case .notice:
            Label { Text(verbatim: entry.text).textSelection(.enabled) } icon: { Image(systemName: "info.circle") }
                .font(.callout).foregroundStyle(.secondary)
        case .plan:
            VStack(alignment: .leading, spacing: 4) {
                Text("Plan").font(.headline)
                Text(verbatim: entry.text).font(.callout).textSelection(.enabled)
            }
        case .tool, .progress:
            DisclosureGroup(isExpanded: $expanded) {
                if entry.kind == .progress { ChatMarkdown(text: entry.text) }
                else {
                    Text(verbatim: entry.detail.isEmpty ? entry.text : entry.detail)
                        .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Label(entry.kind == .tool ? entry.text : "Thinking", systemImage: symbol).lineLimit(2)
                    if !entry.status.isEmpty {
                        Text(entry.status.replacingOccurrences(of: "_", with: " ").capitalized)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }.font(.callout.weight(.medium))
            }
        }
    }

    private var symbol: String {
        if entry.kind == .progress { return "sparkles" }
        switch entry.status {
        case "completed": return "checkmark.circle"
        case "failed": return "exclamationmark.circle"
        default: return "wrench.and.screwdriver"
        }
    }
}
