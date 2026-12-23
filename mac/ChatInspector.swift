import SwiftUI

struct ChatInspector: View {
    @ObservedObject var chat: ACPClient
    let model: LibraryModel
    let selection: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var configuration = ACPConfiguration.current
    @State private var configured = false
    @State private var showingAgents = false
    @State private var hoveringAgent = false
    @State private var hoveredAgent: ACPAgent?
    private let suggestions = ["Describe the visual style", "Find similar references", "Suggest groups for this space"]
    @State private var follow = true
    @State private var resetRequested = false
    @FocusState private var focused: Bool
    private struct SessionKey: Equatable {
        let agent: ACPConfiguration
        let vault: URL
    }
    private var space: String? { model.space.map(model.spaceLabel) }
    private var context: String {
        let label = ACPClient.contextLabel(chat.includeSelection ? selection.count : 0, chat.includeSpace ? space : nil)
        return label.isEmpty ? "Library" : label
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                agentPicker
                Spacer(minLength: 0)
                Button("New chat", systemImage: "square.and.pencil") { resetRequested = true }
                    .buttonStyle(.plain).labelStyle(.iconOnly).help("New chat")
                    .disabled(chat.entries.isEmpty || chat.busy)
                    .confirmationDialog("Clear this conversation?", isPresented: $resetRequested) {
                        Button("New chat") { chat.reset(); prepareAgent(); focused = true }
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
        .task(id: SessionKey(agent: configuration, vault: model.vault)) {
            await Task.yield()
            if !Task.isCancelled, configuration.agent != nil, !chat.connected { prepareAgent() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshAgent() }
        .onReceive(NotificationCenter.default.publisher(for: ACPConfiguration.didChangeNotification)) { _ in
            refreshAgent()
        }
    }

    private var agentPicker: some View {
        Button { showingAgents.toggle() } label: {
            HStack(spacing: 6) {
                AgentBadge(agent: configuration.agent ?? .custom)
                Text(configuration.name).font(.callout.weight(.medium)).lineLimit(1)
                Image(systemName: showingAgents ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 5).frame(height: 30)
            .background(.primary.opacity(showingAgents || hoveringAgent ? 0.06 : 0), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(LibraryPressStyle()).disabled(chat.runningTurn)
        .onHover { hoveringAgent = $0 }
        .accessibilityLabel("Chat agent").accessibilityValue(configuration.name)
        .help("Choose an agent. Switching starts a new chat.")
        .popover(isPresented: $showingAgents, arrowEdge: .top) {
            VStack(spacing: 1) {
                ForEach(ACPAgent.allCases, id: \.self) { agent in
                    let selected = agent == (configuration.agent ?? .custom)
                    Button {
                        showingAgents = false
                        agent.select()
                    } label: {
                        HStack(spacing: 9) {
                            AgentBadge(agent: agent)
                            Text(agent.rawValue)
                            Spacer()
                            if selected {
                                Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.horizontal, 9).frame(height: 34).contentShape(Rectangle())
                        .background(.primary.opacity(hoveredAgent == agent ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .buttonStyle(LibraryPressStyle())
                    .onHover { hovering in
                        if hovering { hoveredAgent = agent }
                        else if hoveredAgent == agent { hoveredAgent = nil }
                    }
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
                Divider().padding(.vertical, 4)
                Button {
                    showingAgents = false
                    configure()
                } label: {
                    Label("Manage Agents…", systemImage: "gearshape")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle()).padding(9)
                }.buttonStyle(LibraryPressStyle())
            }.padding(6).frame(width: 214)
        }
    }

    private func refreshAgent() {
        configuration = .current
        configured = configuration.isConfigured
    }

    private func prepareAgent() {
        chat.prepare(configuration: configuration, vault: model.vault, helper: VaultRPC.helper)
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
                    Text("Select references or open a Space to focus your chat. Enable Organize in Providers to allow changes.")
                        .font(.callout).foregroundStyle(.secondary)
                    ForEach(suggestions, id: \.self) { suggestion in
                        Button { addPrompt(suggestion) } label: {
                            HStack(spacing: 8) {
                                Text(suggestion).font(.callout).frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(10).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
                        }.buttonStyle(LibraryPressStyle()).multilineTextAlignment(.leading)
                    }
                } else {
                    Text(configuration.setup ?? "Choose a custom ACP adapter in Providers.")
                        .font(.callout).foregroundStyle(.secondary)
                    Button("Open Providers…", action: configure).buttonStyle(.borderedProminent).controlSize(.regular)
                }
            }
            .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.top, 34).padding(.bottom, 12)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var transcript: some View {
        ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(chat.entries) { entry in ChatMessage(entry: entry) }
                    if let phase = chat.phase, chat.runningTurn, chat.approval == nil {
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

    private func addPrompt(_ suggestion: String) {
        chat.draft += (chat.draft.isEmpty ? "" : "\n") + suggestion
        focused = true
    }

    private var contextMenu: some View {
        Menu {
            Section("Context • \(context)") {
                if !selection.isEmpty {
                    Toggle("Include selection (\(selection.count))", isOn: $chat.includeSelection)
                }
                if let space {
                    Toggle("Include \(space)", isOn: $chat.includeSpace)
                }
                if selection.isEmpty && space == nil {
                    Text("Select captures or open a Space to focus your prompt.")
                }
            }
            Section("Add to prompt") {
                ForEach(suggestions, id: \.self) { suggestion in
                    Button(suggestion) { addPrompt(suggestion) }
                }
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 14, weight: .medium))
                .frame(width: 27, height: 30)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Context and prompts").accessibilityValue(context).help(context)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField("Work with \(configuration.name)", text: $chat.draft, axis: .vertical)
                .font(.system(size: 14)).textFieldStyle(.plain)
                .lineLimit(2...7).focused($focused)
                .frame(minHeight: 40, alignment: .topLeading)
                .padding(.horizontal, 5)
                .onKeyPress(keys: [.return], phases: .down) { press in
                    guard !press.modifiers.contains(.shift) else { return .ignored }
                    if !chat.busy { submit() }
                    return .handled
                }
            HStack(spacing: 3) {
                contextMenu
                if !selection.isEmpty || space != nil {
                    ViewThatFits(in: .horizontal) {
                        Text(context).font(.caption).foregroundStyle(.secondary).fixedSize()
                        Color.clear.frame(width: 0)
                    }.layoutPriority(-1).help(context)
                }
                Spacer(minLength: 0)
                if chat.busy && !chat.runningTurn {
                    ProgressView().controlSize(.small)
                    Text(chat.phase ?? "").font(.caption).lineLimit(1).foregroundStyle(.secondary)
                } else if !chat.connected {
                    Button("Connect", action: prepareAgent)
                        .buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
                } else {
                    if let option = chat.modelOption {
                        ChatOptionPicker(option: option, isModel: true) { chat.choose(option, value: $0) }
                            .disabled(chat.busy)
                    }
                    if let option = chat.effortOption {
                        ChatOptionPicker(option: option, isModel: false) { chat.choose(option, value: $0) }
                            .disabled(chat.busy)
                    }
                }
                Button {
                    if chat.runningTurn { chat.stop() } else { submit() }
                } label: {
                    Image(systemName: chat.runningTurn ? "stop.fill" : "arrow.up")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(nsColor: .textBackgroundColor))
                        .frame(width: 30, height: 30).background(Color.primary, in: Circle())
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(LibraryPressStyle())
                .disabled(!chat.runningTurn && (chat.busy || !canSend))
                .accessibilityLabel(chat.runningTurn ? "Stop" : "Send")
                .help(chat.runningTurn ? "Stop" : "Send (Return)")
                .padding(.leading, 3)
            }
            .frame(height: 32)
        }
        .padding(.horizontal, 9).padding(.top, 13).padding(.bottom, 8)
        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.primary.opacity(focused ? 0.20 : 0.09))
        }
        .shadow(color: .black.opacity(focused ? 0.065 : 0.035), radius: 5, y: 2)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
        .padding(.horizontal, 9).padding(.vertical, 10)
    }

    private var canSend: Bool { chat.connected && !chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func submit() {
        guard canSend else { return }
        let vault = model.vault
        chat.send(chat.draft, configuration: configuration, vault: vault, helper: VaultRPC.helper,
                  ids: chat.includeSelection ? selection : [], space: chat.includeSpace ? space : nil,
                  spaceSelector: chat.includeSpace ? model.space : nil) { [weak model] in
            if model?.vault == vault { model?.refresh() }
        }
    }
}

private struct ChatOptionPicker: View {
    let option: ACPClient.Option
    let isModel: Bool
    let choose: (String) -> Void
    @State private var presented = false
    @State private var hovered = false
    @State private var hoveredID: String?
    @State private var search = ""
    private var label: String { isModel ? "Model" : "Effort" }
    private var filtered: [ACPClient.Option.Choice] {
        guard !search.isEmpty else { return option.choices }
        return option.choices.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        Button { presented.toggle() } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    Text(option.title).font(.system(size: 12, weight: isModel ? .medium : .regular))
                        .lineLimit(1).truncationMode(.middle)
                    if isModel {
                        Image(systemName: presented ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }.fixedSize().padding(.horizontal, 5)
                Image(systemName: isModel ? "cpu" : "gauge.with.dots.needle.50percent")
                    .frame(width: 26)
            }
            .foregroundStyle(isModel ? Color.primary : Color.secondary)
            .frame(height: 30)
            .background(.primary.opacity(hovered || presented ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(LibraryPressStyle())
        .onHover { hovered = $0 }
        .help("\(label) • \(option.title)")
        .accessibilityLabel(label).accessibilityValue(option.title)
        .popover(isPresented: $presented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                Text(label).font(.headline).padding(.horizontal, 9).padding(.top, 6)
                if option.choices.count > 8 {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Search models", text: $search).textFieldStyle(.plain)
                    }
                    .padding(7).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 4)
                }
                Divider()
                if filtered.isEmpty {
                    Text("No matching models").foregroundStyle(.secondary).padding(10)
                } else {
                    ScrollViewReader { reader in
                        ScrollView {
                            VStack(spacing: 2) {
                                ForEach(filtered) { choice in
                                    row(choice)
                                }
                            }
                        }
                        .frame(height: min(314, CGFloat(filtered.reduce(0) { $0 + ($1.detail == nil ? 36 : 60) })))
                        .onAppear { reader.scrollTo(option.value, anchor: .center) }
                    }
                }
            }
            .padding(7).frame(width: isModel ? 294 : 266)
            .onDisappear { search = ""; hoveredID = nil }
        }
    }

    private func row(_ choice: ACPClient.Option.Choice) -> some View {
        Button {
            presented = false
            choose(choice.id)
        } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: choice.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if let detail = choice.detail {
                        Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if choice.id == option.value {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 9).frame(height: choice.detail == nil ? 34 : 58)
            .contentShape(Rectangle())
            .background(.primary.opacity(hoveredID == choice.id ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(LibraryPressStyle())
        .onHover { hovering in
            if hovering { hoveredID = choice.id }
            else if hoveredID == choice.id { hoveredID = nil }
        }
        .accessibilityAddTraits(choice.id == option.value ? .isSelected : [])
        .help(choice.name + (choice.detail.map { "\n" + $0 } ?? ""))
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
