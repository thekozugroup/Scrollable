import SwiftUI

struct ChatInspector: View {
    @ObservedObject var chat: ACPClient
    let model: LibraryModel
    let selection: [String]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var configuration = ACPConfiguration.current
    @State private var configured = false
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
            if configured && !chat.entries.isEmpty { transcript }
            else { welcome }
            if let permission = chat.approval { approval(permission) }
            // Keep the popover anchor alive across agent switches, including setup and loading.
            composer
                .confirmationDialog("Clear this conversation?", isPresented: $resetRequested) {
                    Button("New chat") { chat.reset(); prepareAgent(); focused = true }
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
            Button("New chat", systemImage: "square.and.pencil") { resetRequested = true }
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
                ChatOptionPicker(chat: chat, configuration: configuration, isModel: true,
                                 connect: prepareAgent, manage: configure)
                if chat.effortOption != nil {
                    ChatOptionPicker(chat: chat, configuration: configuration, isModel: false,
                                     connect: prepareAgent, manage: configure)
                } else if chat.busy && !chat.runningTurn {
                    ProgressView().controlSize(.small)
                } else if configured && !chat.connected {
                    Button("Connect", action: prepareAgent)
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
    @ObservedObject var chat: ACPClient
    let configuration: ACPConfiguration
    let isModel: Bool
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
    private var label: String { isModel ? "Agent and model" : "Effort" }
    private var filtered: [ACPClient.Option.Choice] {
        guard let option else { return [] }
        guard !search.isEmpty else { return option.choices }
        return option.choices.filter {
            $0.name.localizedCaseInsensitiveContains(search) || $0.id.localizedCaseInsensitiveContains(search)
        }
    }

    var body: some View {
        Button { presented.toggle() } label: {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) {
                    if isModel { AgentBadge(agent: agent, size: 18) }
                    Text(title).font(.system(size: 12, weight: isModel ? .medium : .regular))
                        .lineLimit(1).truncationMode(.middle)
                    if isModel {
                        Image(systemName: presented ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary)
                    }
                }.fixedSize().padding(.horizontal, 5)
                if isModel {
                    AgentBadge(agent: agent).frame(width: 28)
                } else {
                    Image(systemName: "gauge.with.dots.needle.50percent").frame(width: 26)
                }
            }
            .foregroundStyle(isModel ? Color.primary : Color.secondary)
            .frame(height: 30)
            .background(.primary.opacity(hovered || presented ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 8))
            .contentShape(Rectangle())
        }
        .buttonStyle(LibraryPressStyle())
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
