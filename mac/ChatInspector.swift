import SwiftUI

struct ChatInspector: View {
    @ObservedObject var chat: ACPClient
    @ObservedObject var model: LibraryModel
    let selection: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var configuration = ACPConfiguration.current
    @State private var configured = false
    private let suggestions = [
        (text: "Describe the visual style", icon: "paintpalette"),
        (text: "Find similar references", icon: "photo.on.rectangle.angled"),
        (text: "Suggest groups for this space", icon: "square.grid.2x2")
    ]
    @State private var follow = true
    @State private var showingHistory = false
    @State private var discardConfirmation = false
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
            historyBar
            Group {
                if !chat.entries.isEmpty { transcript.id(chat.conversation?.id) }
                else { welcome }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            if let permission = chat.approval { approval(permission) }
            if let error = chat.historySaveError {
                saveWarning(error)
            } else {
                // Keep the popover anchor alive across agent switches, including setup and loading.
                composer
            }
        }
        .onAppear { refreshAgent() }
        .onChange(of: model.vault) { showingHistory = false }
        .task(id: SessionKey(agent: configuration, vault: model.vault)) {
            await Task.yield()
            if !Task.isCancelled, configuration.agent != nil, !chat.connected { prepareAgent() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refreshAgent() }
        .onReceive(NotificationCenter.default.publisher(for: ACPConfiguration.didChangeNotification)) { _ in
            refreshAgent()
        }
    }

    private func saveWarning(_ error: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Reply not saved", systemImage: "exclamationmark.triangle")
                .font(.callout.weight(.semibold))
            Text(error).font(.callout).foregroundStyle(.secondary)
                .lineLimit(3).help(error).textSelection(.enabled)
            HStack {
                Button("Retry", action: chat.saveConversation)
                Button("Discard…") { discardConfirmation = true }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
        .padding(10)
        .alert("Discard the unsaved reply?", isPresented: $discardConfirmation) {
            Button("Discard", role: .destructive) {
                chat.discardUnsavedChat()
                prepareAgent()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Previously saved messages stay in Chat history.")
        }
    }

    private func newChat() {
        guard !chat.busy else { return }
        chat.reset(keepingDraft: true)
        prepareAgent()
        focused = true
    }

    private var historyBar: some View {
        HStack(spacing: 6) {
            Button { showingHistory = true } label: {
                HStack(spacing: 7) {
                    Image(systemName: "clock.arrow.circlepath").frame(width: 18)
                    if let title = chat.conversation?.title {
                        Text(verbatim: title).lineLimit(1).truncationMode(.tail)
                    } else {
                        ViewThatFits(in: .horizontal) {
                            Text("Chat history").fixedSize()
                            Text("History").fixedSize()
                        }
                    }
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .padding(.horizontal, 10).frame(height: 32)
                .background { FrostedSurface(Capsule(), highlighted: showingHistory) }
                .contentShape(Capsule())
            }
            .accessibilityLabel("Chat history")
            .accessibilityValue(chat.conversation?.title ?? "")
            .help(chat.conversation?.title ?? "View past chats")
            .popover(isPresented: $showingHistory, arrowEdge: .bottom) {
                ChatHistoryList(chat: chat, vault: model.vault) { [vault = model.vault] saved in
                    showingHistory = false
                    guard vault == model.vault, !chat.busy, let agent = ACPAgent(rawValue: saved.agent) else { return }
                    agent.select()
                    refreshAgent()
                    chat.reopen(saved, configuration: configuration, vault: vault, helper: VaultRPC.helper)
                    follow = true
                }
                .id(model.vault)
            }
            Spacer(minLength: 0)
            Button(action: newChat) {
                Image(systemName: "square.and.pencil").font(.system(size: 14, weight: .medium))
                    .frame(width: 32, height: 32).contentShape(Circle())
            }
            .background { FrostedSurface(Circle()) }
            .accessibilityLabel("New chat").help("New chat")
            .disabled(chat.entries.isEmpty)
        }
        .buttonStyle(LibraryPressStyle()).foregroundStyle(.primary)
        .font(.callout.weight(.medium)).padding(.horizontal, 10).padding(.vertical, 4)
        .disabled(chat.busy || chat.historySaveError != nil)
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
            VStack(spacing: 18) {
                VStack(spacing: 9) {
                    AgentBadge(agent: configuration.agent ?? .custom, size: 44)
                        .shadow(color: .black.opacity(0.08), radius: 6, y: 3)
                    Text(configured ? "Curate with \(configuration.name)" : "Connect \(configuration.name)")
                        .font(.system(size: 17, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(configured ? "Select captures or open a Space to give your agent context." :
                            (configuration.setup ?? "Choose a custom ACP adapter in Providers."))
                        .font(.callout).lineSpacing(2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 250)
                }
                if configured {
                    VStack(spacing: 4) {
                        ForEach(suggestions, id: \.text) { suggestion in
                            Button { addPrompt(suggestion.text) } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: suggestion.icon)
                                        .foregroundStyle(.secondary).frame(width: 17)
                                    Text(suggestion.text).font(.callout.weight(.medium))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Image(systemName: "arrow.up.left").font(.caption).foregroundStyle(.secondary)
                                }
                                .padding(.horizontal, 11).padding(.vertical, 11)
                                .background(.primary.opacity(0.037), in: RoundedRectangle(cornerRadius: 12))
                            }
                            .buttonStyle(LibraryPressStyle()).multilineTextAlignment(.leading)
                        }
                    }
                    .frame(maxWidth: 330)
                    Button("Manage library access", systemImage: "lock") {
                        UserDefaults.standard.set("mcp", forKey: "settingsPane")
                        model.openSettings?()
                    }
                    .font(.caption).foregroundStyle(.secondary).buttonStyle(.plain)
                    .help("Review agent permissions in Providers → Library MCP")
                } else {
                    Button("Open Providers…", action: configure).buttonStyle(.borderedProminent).controlSize(.regular)
                }
            }
            .frame(maxWidth: .infinity)
            .multilineTextAlignment(.center).padding(.horizontal, 14).padding(.top, 28).padding(.bottom, 12)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var transcript: some View {
        let rows = ACPClient.transcriptRows(chat.entries)
        let liveActivity = chat.runningTurn ? rows.last(where: { row in
            if case .activity = row { return true }
            if case .message(let entry) = row { return entry.kind == .user }
            return false
        }) : nil
        return ScrollViewReader { reader in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    ForEach(rows) { row in
                        switch row {
                        case .message(let entry):
                            ChatMessage(entry: entry, agent: configuration.agent ?? .custom)
                        case .activity(let steps):
                            ChatActivity(steps: steps, live: row.id == liveActivity?.id && chat.approval == nil)
                        }
                    }
                    if let phase = chat.phase, chat.runningTurn, chat.approval == nil,
                       case .message = liveActivity {
                        HStack(spacing: 7) {
                            ProgressView().controlSize(.small)
                            Text(phase).font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    Color.clear.frame(height: 1).id("end")
                        .onAppear { follow = true }.onDisappear { follow = false }
                }.padding(.horizontal, 14).padding(.top, 16)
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
                    Button {
                        follow = true
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { reader.scrollTo("end", anchor: .bottom) }
                    } label: {
                        Label("Latest", systemImage: "arrow.down").labelStyle(.iconOnly)
                            .frame(width: 32, height: 32).contentShape(Circle())
                    }
                    .buttonStyle(LibraryPressStyle())
                    .background { FrostedSurface(Circle()) }
                    .help("Jump to latest message").padding(6)
                }
            }
        }
    }

    private func approval(_ permission: ACPClient.Permission) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Permission required", systemImage: "lock").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: permission.title)
                    if !permission.detail.isEmpty {
                        Text(verbatim: permission.detail).font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .frame(maxHeight: 108)
            .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Deny") { chat.decide(allow: false) }
                if permission.once != nil {
                    Button("Allow once") { chat.decide(allow: true) }
                }
            }.controlSize(.small)
        }
        .padding(12)
        .background { FrostedSurface(RoundedRectangle(cornerRadius: 15), highlighted: true) }
        .padding(.horizontal, 10)
    }

    private func addPrompt(_ suggestion: String) {
        chat.draft += (chat.draft.isEmpty ? "" : "\n") + suggestion
        focused = true
    }

    private func contextMenu(compact: Bool) -> some View {
        Menu {
            Button("New chat", systemImage: "square.and.pencil", action: newChat)
                .disabled(chat.entries.isEmpty || chat.busy)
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
                ForEach(suggestions, id: \.text) { suggestion in
                    Button(suggestion.text) { addPrompt(suggestion.text) }
                }
            }
        } label: {
            Image(systemName: "plus").font(.system(size: 14, weight: .medium))
                .frame(width: compact ? 22 : 27, height: 30)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("Context and prompts").accessibilityValue(context).help(context)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 9) {
            TextField("Work with \(configuration.name)", text: $chat.draft, axis: .vertical)
                .font(.system(size: 14)).textFieldStyle(.plain)
                .lineLimit(2...(chat.approval == nil ? 7 : 2)).focused($focused)
                .frame(minHeight: 40, alignment: .topLeading)
                .padding(.horizontal, 5)
                .onKeyPress(keys: [.return], phases: .down) { press in
                    guard !press.modifiers.contains(.shift) else { return .ignored }
                    if !chat.busy { submit() }
                    return .handled
                }
            GeometryReader { geometry in
                let width = geometry.size.width
                let compact = width < 190
                HStack(spacing: compact ? 1 : 3) {
                    contextMenu(compact: compact)
                    if !selection.isEmpty || space != nil {
                        HStack(spacing: 4) {
                            Image(systemName: chat.includeSpace && space != nil ? "folder" : "square.stack")
                            if width >= 205 {
                                Text(verbatim: context).lineLimit(1).truncationMode(.tail)
                            }
                        }
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, compact ? 5 : 7).frame(height: 26)
                        .background(.primary.opacity(0.05), in: Capsule())
                        .accessibilityElement(children: .ignore).accessibilityLabel("Context: \(context)")
                        .help(context)
                    }
                    Spacer(minLength: 0)
                    ChatOptionPicker(chat: chat, configuration: configuration, isModel: true, width: width,
                                     connect: prepareAgent, manage: configure)
                    if chat.effortOption != nil {
                        ChatOptionPicker(chat: chat, configuration: configuration, isModel: false, width: width,
                                         connect: prepareAgent, manage: configure)
                    } else if chat.busy && !chat.runningTurn {
                        ProgressView().controlSize(.small)
                    } else if configured && !chat.connected {
                        Button(action: prepareAgent) {
                            if width < 280 { Image(systemName: "link") } else { Text("Connect") }
                        }.accessibilityLabel("Connect")
                            .buttonStyle(.plain).font(.callout).foregroundStyle(.secondary)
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
            }
            .frame(height: 32)
        }
        .padding(.horizontal, 9).padding(.top, 13).padding(.bottom, 8)
        .background { FrostedSurface(RoundedRectangle(cornerRadius: 19, style: .continuous), highlighted: focused) }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: focused)
        .padding(10)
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

private struct ChatHistoryList: View {
    @ObservedObject var chat: ACPClient
    let vault: URL
    let open: (ChatHistory.Conversation) -> Void
    @State private var conversations: [ChatHistory.Conversation] = []
    @State private var query = ""
    @State private var loading = true
    @State private var removal: ChatHistory.Conversation?
    @State private var error: String?

    private var matches: [ChatHistory.Conversation] {
        guard !query.isEmpty else { return conversations }
        return conversations.filter { chat in
            chat.agent.localizedCaseInsensitiveContains(query) || chat.turns.contains {
                $0.question.localizedCaseInsensitiveContains(query) || $0.answer.localizedCaseInsensitiveContains(query)
                    || $0.label.localizedCaseInsensitiveContains(query)
            }
        }
    }

    var body: some View {
        let filtered = matches
        VStack(spacing: 8) {
            Text("Chat history").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
            TextField("Search chats", text: $query).textFieldStyle(.roundedBorder)
            if let error { Text(error).font(.callout).foregroundStyle(.secondary) }
            if loading {
                ProgressView().controlSize(.small).padding()
            } else if filtered.isEmpty {
                Text(query.isEmpty ? "Completed chats in this library appear here." : "No matching chats.")
                    .foregroundStyle(.secondary).padding(.vertical, 16)
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filtered) { saved in
                            HStack(spacing: 4) {
                                Button { open(saved) } label: {
                                    HStack(spacing: 9) {
                                        AgentBadge(agent: ACPAgent(rawValue: saved.agent) ?? .custom)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(verbatim: saved.title).fontWeight(.medium).lineLimit(2)
                                            HStack(spacing: 5) {
                                                Text(saved.turns.last.flatMap { $0.label.isEmpty ? nil : $0.label } ?? saved.agent).lineLimit(1)
                                                Spacer(minLength: 2)
                                                Text(saved.updated.formatted(.relative(presentation: .named))).lineLimit(1)
                                            }
                                            .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                                }
                                .help("Open with \(saved.agent)").multilineTextAlignment(.leading)
                                Button { removal = saved } label: {
                                    Image(systemName: "trash").frame(width: 26, height: 30).foregroundStyle(.secondary)
                                }
                                .accessibilityLabel("Delete local chat").help("Delete local chat")
                            }
                            .buttonStyle(LibraryPressStyle()).padding(7)
                            .background(.primary.opacity(chat.conversation?.id == saved.id ? 0.075 : 0),
                                        in: RoundedRectangle(cornerRadius: 9))
                        }
                    }
                }.frame(height: min(350, CGFloat(filtered.count) * 66))
            }
        }
        .padding(12).frame(width: 314)
        .task {
            let store = chat.history(for: vault)
            do { conversations = try await Task.detached { try store.conversations() }.value }
            catch { self.error = error.localizedDescription }
            loading = false
        }
        .alert("Delete this chat from Palette?", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }), presenting: removal) { saved in
                Button("Delete", role: .destructive) {
                    do {
                        try chat.history(for: vault).delete(saved.id)
                        conversations.removeAll { $0.id == saved.id }
                        if chat.conversation?.id == saved.id {
                            chat.reset(keepingDraft: true)
                            chat.prepare(configuration: .current, vault: vault, helper: VaultRPC.helper)
                        }
                    } catch { self.error = error.localizedDescription }
                }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("The agent may retain its own copy.") }
    }
}

private struct ChatOptionPicker: View {
    @ObservedObject var chat: ACPClient
    let configuration: ACPConfiguration
    let isModel: Bool
    let width: CGFloat
    let connect: () -> Void
    let manage: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var presented = false
    @State private var hovered = false
    @State private var hoveredID: String?
    @State private var preview: ACPAgent?
    @State private var highlighted: String?
    @State private var search = ""
    @FocusState private var pickerFocused: Bool

    private var agent: ACPAgent { configuration.agent ?? .custom }
    private var candidate: ACPAgent { preview ?? agent }
    private var option: ACPClient.Option? { isModel ? chat.modelOption : chat.effortOption }
    private var title: String { option?.title ?? agent.rawValue }
    private var label: String { isModel ? "Agent and model" : "Thinking level" }
    private var compactTitle: String { isModel ? ACPClient.Option.composerTitle(title) : title }
    private var effortSymbol: String {
        switch option?.value.lowercased() {
        case "low", "light", "minimal": "gauge.with.dots.needle.33percent"
        case "high": "gauge.with.dots.needle.67percent"
        case "xhigh", "max", "ultra": "gauge.with.dots.needle.100percent"
        default: "gauge.with.dots.needle.50percent"
        }
    }
    private var filtered: [ACPClient.Option.Choice] {
        guard let option else { return [] }
        guard !search.isEmpty else { return option.choices }
        return option.choices.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        Button { presented.toggle() } label: {
            HStack(spacing: 4) {
                if isModel {
                    AgentBadge(agent: agent, size: 18)
                } else {
                    Image(systemName: effortSymbol)
                        .font(.system(size: 12, weight: .medium))
                }
                if width >= (isModel ? 245 : 333) {
                    Text(verbatim: compactTitle)
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1).truncationMode(.tail)
                        .frame(maxWidth: isModel ? min(120, width * 0.29) : 65)
                        .fixedSize(horizontal: true, vertical: false)
                    if isModel {
                        Image(systemName: presented ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }
            }
            .foregroundStyle(isModel ? Color.primary : Color.secondary)
            .padding(.horizontal, width < 190 ? 4 : (isModel ? 5 : 7))
            .frame(height: 28)
            .background(.primary.opacity(hovered || presented ? 0.09 : (isModel ? 0 : 0.045)), in: Capsule())
            .contentShape(Rectangle())
        }
        .buttonStyle(LibraryPressStyle())
        .layoutPriority(1)
        .disabled(chat.runningTurn || (!isModel && chat.busy))
        .onHover { hovered = $0 }
        .help("\(label) • \(title)")
        .accessibilityLabel(label).accessibilityValue(isModel && option != nil ? "\(agent.rawValue) • \(title)" : title)
        .popover(isPresented: $presented, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 6) {
                if isModel {
                    carousel
                } else {
                    Text("Effort").font(.headline).padding(.horizontal, 9).padding(.top, 6)
                }
                if let option {
                    choices(option)
                        .disabled(candidate != agent || chat.busy)
                        .opacity(candidate == agent ? 1 : 0.45)
                } else if isModel {
                    connectionStatus
                }
            }
            .padding(8).frame(width: isModel ? 306 : 266)
            .focusable().focusEffectDisabled().focused($pickerFocused)
            .onKeyPress(keys: [.leftArrow, .rightArrow, .downArrow, .upArrow, .return],
                        phases: [.down, .repeat], action: navigate)
            .onExitCommand { presented = false }
            .onAppear { pickerFocused = true }
            .onChange(of: agent) { _, _ in clearSelection(); pickerFocused = true }
            .onDisappear { clearSelection() }
        }
    }

    private var carousel: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Text(candidate.rawValue).font(.headline)
                Spacer()
                if candidate != agent {
                    Button { confirm(candidate) } label: {
                        Label("Use", systemImage: "return").font(.callout.weight(.medium))
                    }
                    .buttonStyle(.plain).foregroundStyle(Color.accentColor)
                    .help("Switch agents and start a new chat")
                }
                Button { presented = false; manage() } label: {
                    Image(systemName: "gearshape").frame(width: 26, height: 26).contentShape(Rectangle())
                }
                .buttonStyle(LibraryPressStyle()).foregroundStyle(.secondary)
                .accessibilityLabel("Manage agents").help("Manage agents")
            }.padding(.leading, 8)
            HStack(spacing: 5) {
                ForEach(ACPAgent.allCases, id: \.self) { item in
                    Button { confirm(item) } label: {
                        AgentBadge(agent: item, size: 29)
                            .frame(width: 36, height: 36)
                            .overlay {
                                Circle().strokeBorder(candidate == item ? Color.accentColor : .clear, lineWidth: 2)
                            }
                            .overlay(alignment: .bottom) {
                                if item == agent && item != candidate {
                                    Circle().fill(Color.accentColor).frame(width: 5, height: 5).offset(y: 3)
                                }
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(LibraryPressStyle()).help(item.rawValue)
                    .accessibilityLabel(item.rawValue)
                    .accessibilityAddTraits(agent == item ? .isSelected : [])
                    .accessibilityHint("Switch agents and start a new chat")
                }
            }
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: candidate)
            if candidate != agent && !chat.entries.isEmpty {
                Text("Switching starts a new chat and keeps your draft.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Divider().padding(.top, 3)
        }
    }

    @ViewBuilder private var connectionStatus: some View {
        VStack(spacing: 8) {
            if chat.busy {
                ProgressView().controlSize(.small)
                Text(chat.phase ?? "Connecting…")
            } else if !configuration.isConfigured {
                Text(configuration.setup ?? "Choose a custom adapter in Providers.")
                Button("Open Providers…") { presented = false; manage() }
            } else if !chat.connected {
                Text("Connect to \(agent.rawValue) to load models.")
                Button("Connect", action: connect)
            } else {
                Text("\(agent.rawValue) uses its own default model.")
            }
        }
        .frame(maxWidth: .infinity).padding(10)
        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
        .disabled(candidate != agent)
    }

    private func clearSelection() {
        preview = nil
        search = ""
        hoveredID = nil
        highlighted = nil
    }

    private func confirm(_ item: ACPAgent) {
        guard !chat.runningTurn else { return }
        clearSelection()
        pickerFocused = true
        if item != agent { item.select() }
    }

    private func navigate(_ key: KeyPress) -> KeyPress.Result {
        switch key.key {
        case .leftArrow, .rightArrow:
            guard isModel, search.isEmpty else { return .ignored }
            pickerFocused = true
            highlighted = nil
            preview = candidate.adjacent(key.key == .leftArrow ? -1 : 1)
        case .return:
            guard key.phase == .down else { return .handled }
            if candidate != agent { confirm(candidate) }
            else if let highlighted { select(highlighted) }
            else { return .ignored }
        case .upArrow, .downArrow:
            guard candidate == agent, !chat.busy, !filtered.isEmpty else { return .handled }
            let options = filtered
            let last = options.count - 1
            let index = options.firstIndex { $0.id == highlighted }
            let next = key.key == .downArrow ? min(last, (index ?? -1) + 1) : max(0, (index ?? options.count) - 1)
            highlighted = options[next].id
            hoveredID = nil
        default: return .ignored
        }
        return .handled
    }

    private func select(_ id: String) {
        guard let option, !chat.busy, candidate == agent, option.choices.contains(where: { $0.id == id }) else { return }
        presented = false
        chat.choose(option, value: id)
    }

    @ViewBuilder private func choices(_ option: ACPClient.Option) -> some View {
        if option.choices.count > 8 {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search models", text: $search).textFieldStyle(.plain)
                    .onSubmit { if let id = highlighted ?? filtered.first?.id { select(id) } }
                    .onChange(of: search) { _, _ in highlighted = nil }
            }
            .padding(7).background(.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 4)
        }
        if filtered.isEmpty {
            Text("No matching models").foregroundStyle(.secondary).padding(10)
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(filtered) { choice in
                            row(choice, selected: choice.id == option.value)
                        }
                    }
                }
                .frame(height: min(314, CGFloat(filtered.reduce(0) { $0 + ($1.detail == nil ? 36 : 60) })))
                .onAppear { reader.scrollTo(option.value, anchor: .center) }
                .onChange(of: highlighted) { _, id in if let id { reader.scrollTo(id) } }
            }
        }
    }


    private func row(_ choice: ACPClient.Option.Choice, selected: Bool) -> some View {
        Button { select(choice.id) } label: {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: choice.name).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                    if let detail = choice.detail {
                        Text(verbatim: detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Color.accentColor)
                }
            }
            .padding(.horizontal, 9).frame(height: choice.detail == nil ? 34 : 58)
            .contentShape(Rectangle())
            .background(.primary.opacity((hoveredID ?? highlighted) == choice.id ? 0.08 : 0), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(LibraryPressStyle())
        .onHover { hovering in
            if hovering { hoveredID = choice.id }
            else if hoveredID == choice.id { hoveredID = nil }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help(choice.name + (choice.detail.map { "\n" + $0 } ?? ""))
    }
}

private struct ChatMessage: View {
    let entry: ACPClient.Entry
    let agent: ACPAgent
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false

    var body: some View {
        switch entry.kind {
        case .user:
            VStack(alignment: .trailing, spacing: 5) {
                if !entry.detail.isEmpty {
                    Text(verbatim: entry.detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        .padding(.horizontal, 4)
                }
                Text(verbatim: entry.text)
                    .textSelection(.enabled).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 13).padding(.vertical, 10)
                    .background(.primary.opacity(scheme == .dark ? 0.12 : 0.075),
                                in: UnevenRoundedRectangle(topLeadingRadius: 17, bottomLeadingRadius: 17,
                                                          bottomTrailingRadius: 5, topTrailingRadius: 17))
            }.padding(.leading, 16).frame(maxWidth: .infinity, alignment: .trailing)
        case .reply:
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    AgentBadge(agent: agent, size: 19)
                    Text(agent.rawValue).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    Button {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(entry.text, forType: .string)
                    } label: {
                        Label(copied ? "Copied" : "Copy response", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .labelStyle(.iconOnly)
                            .frame(width: 26, height: 26)
                            .contentShape(Rectangle())
                            .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                    }
                    .buttonStyle(LibraryPressStyle()).foregroundStyle(.secondary)
                    .help(copied ? "Copied" : "Copy response")
                    .onChange(of: entry.text) { copied = false }
                    .task(id: copied) {
                        if copied { try? await Task.sleep(for: .seconds(1)); copied = false }
                    }
                }
                ChatMarkdown(text: entry.text).equatable()
            }
        case .notice:
            Label { Text(verbatim: entry.text).textSelection(.enabled) } icon: { Image(systemName: "info.circle") }
                .font(.callout).foregroundStyle(.secondary)
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
        case .plan, .tool, .progress:
            EmptyView()
        }
    }
}

private struct ChatActivity: View {
    let steps: ArraySlice<ACPClient.Entry>
    let live: Bool
    @State private var expanded = false
    @State private var failuresOnly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let calls = steps.filter { $0.kind == .tool }
        let failures = calls.filter { $0.status == "failed" }
        let current = calls.last { $0.status == "in_progress" || $0.status == "pending" }
        let heading = live ? current.map { ChatStep.title($0) } ?? "Working…" : "Activity"
        VStack(alignment: .leading, spacing: 2) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { expanded.toggle() }
            } label: {
                HStack(spacing: 7) {
                    if live {
                        ProgressView().controlSize(.mini).frame(width: 16)
                    } else {
                        Image(systemName: failures.isEmpty ? "checkmark.circle" : "wrench.and.screwdriver").frame(width: 16)
                    }
                    Text(verbatim: heading).fontWeight(.medium).lineLimit(1).layoutPriority(1)
                    Spacer(minLength: 0)
                    if !failures.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            Text("\(failures.count) of \(calls.count) calls failed").fixedSize()
                            Text("\(failures.count) failed").fixedSize()
                            Label("\(failures.count)", systemImage: "exclamationmark.circle").fixedSize()
                        }
                        .font(.caption).monospacedDigit().foregroundStyle(.orange)
                        .accessibilityLabel("\(failures.count) of \(calls.count) calls failed")
                    } else if !calls.isEmpty {
                        ViewThatFits(in: .horizontal) {
                            Text(calls.count == 1 ? "1 tool call" : "\(calls.count) tool calls").fixedSize()
                            Text("\(calls.count)").fixedSize()
                        }
                        .font(.caption).monospacedDigit().layoutPriority(-1)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .font(.callout).foregroundStyle(.secondary)
                .padding(.horizontal, 10).frame(minHeight: 32).contentShape(Rectangle())
            }
            .buttonStyle(LibraryPressStyle())
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .accessibilityHint(expanded ? "Hide activity" : "Show agent updates and tool calls")
            if expanded {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !failures.isEmpty {
                        Toggle("Failed calls only", isOn: $failuresOnly)
                            .toggleStyle(.checkbox).font(.caption).padding(.vertical, 6)
                    }
                    ForEach(failuresOnly && !failures.isEmpty ? failures[...] : steps) { step in
                        ChatStep(entry: step, live: live)
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 8)
                .transition(.opacity)
            }
        }
        .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct ChatStep: View {
    let entry: ACPClient.Entry
    let live: Bool
    @State private var expanded = false

    static func title(_ entry: ACPClient.Entry) -> String {
        switch entry.kind {
        case .progress: return "Thinking"
        case .plan: return "Plan"
        case .reply: return "Progress update"
        default:
            let title = entry.text
            switch title.lowercased() {
            case "scrollable: scrollable_organize": return "Organize captures"
            case "scrollable: scrollable_find", "scrollable: search": return "Search library"
            case "scrollable: scrollable_get": return "Read capture"
            case "scrollable: scrollable_find_similar_images", "scrollable_find_similar_images": return "Find similar images"
            case "scrollable: scrollable_find_meaning", "scrollable_find_meaning": return "Search by meaning"
            case "guardian review": return "Permission review"
            default: return title
            }
        }
    }

    var body: some View {
        let failed = entry.status == "failed"
        let pending = entry.status == "in_progress" || entry.status == "pending"
        let symbol = switch entry.kind {
        case .progress: "sparkles"
        case .plan: "checklist"
        case .reply: "text.alignleft"
        default: failed ? "exclamationmark.circle" : (entry.status == "completed" ? "checkmark.circle" : "wrench.and.screwdriver")
        }
        VStack(alignment: .leading, spacing: 2) {
            Button { expanded.toggle() } label: {
                HStack(spacing: 7) {
                    Image(systemName: symbol).frame(width: 16).foregroundStyle(failed ? Color.orange : .secondary)
                    Text(verbatim: Self.title(entry)).lineLimit(1).truncationMode(.tail)
                    Spacer(minLength: 0)
                    if failed || pending {
                        Text(failed ? "Failed" : (live ? "Running" : "Stopped")).foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary).rotationEffect(.degrees(expanded ? 90 : 0))
                }
                .frame(minHeight: 27).contentShape(Rectangle())
            }
            .buttonStyle(.plain).font(.callout)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            .help(entry.text)
            if !expanded, let message = entry.failureMessage {
                Text(verbatim: message).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(3).padding(.leading, 23).padding(.bottom, 6)
            }
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    if entry.kind == .tool {
                        Text(verbatim: entry.text).fontWeight(.medium)
                        if !entry.detail.isEmpty {
                            Text(verbatim: entry.detail).font(.system(.caption, design: .monospaced))
                        }
                    } else if entry.kind == .plan {
                        Text(verbatim: entry.text)
                    } else {
                        ChatMarkdown(text: entry.text).equatable()
                    }
                }
                .font(.callout).foregroundStyle(.secondary).textSelection(.enabled)
                .padding(.leading, 14).padding(.bottom, 7)
                .overlay(alignment: .leading) { Rectangle().fill(.quaternary).frame(width: 1) }
                .padding(.leading, 8)
            }
        }
    }
}
