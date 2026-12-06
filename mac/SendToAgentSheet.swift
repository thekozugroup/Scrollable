import AppKit
import SwiftUI

struct SendToAgentSheet: View {
    let selection: AgentSelection
    let connect: () -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var questionFocused: Bool
    @State private var ids: [String]?
    @State private var covers: [Capture] = []
    @State private var question = ""
    @State private var handoffOverride: Bool?
    @State private var connectionStatus: MCPConnectionStatus = .checking
    @State private var installedRecipients: [AgentDraftRecipient] = []
    @State private var recipient: AgentDraftRecipient = .chatGPTBrowser
    @State private var showingActions = false
    @State private var busy = false
    @State private var message: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let ids {
                    HStack(spacing: 6) {
                        if !covers.isEmpty { captureCovers }
                        Text("\(ids.count) \(ids.count == 1 ? "capture" : "captures")\((selection.spaceLabel ?? selection.space).map { " in \($0)" } ?? "")")
                            .lineLimit(1)
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityElement(children: .combine)
                } else if failure == nil {
                    ProgressView("Loading selection…").controlSize(.small)
                }
                Spacer()
                Button("Close", systemImage: "xmark.circle.fill") { dismiss() }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .keyboardShortcut(.cancelAction)
                    .disabled(busy)
            }
            TextField("Question (optional)", text: $question,
                      prompt: Text("Ask \(recipient.composerName) about these, or leave it blank"), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .lineLimit(3...6)
                .focused($questionFocused)
                .padding(.horizontal, 4)
                .padding(.bottom, 12)
            if let failure { Text(failure).font(.callout).foregroundStyle(.red) }
            else if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
            else if !useHandoff || !connectionStatus.contains(recipient) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Label(draftNotice, systemImage: "info.circle.fill")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !connectionStatus.contains(recipient), recipient.connectionKey != nil {
                        Button("Connect") { dismiss(); connect() }
                            .buttonStyle(.link)
                            .disabled(busy)
                            .accessibilityLabel("Connect to MCP")
                    }
                }
                .font(.system(size: 11))
                .padding(.horizontal, 4)
            }
            footer
        }
        .padding(12)
        .frame(width: 496)
        .interactiveDismissDisabled(busy)
        .onChange(of: recipient) { _, _ in handoffOverride = nil }
        .task(id: selection.vault) {
            connectionStatus = .checking
            while !Task.isCancelled {
                let status = await MCPConnectionStatus.read(vault: selection.vault)
                guard !Task.isCancelled else { return }
                connectionStatus = status
                try? await Task.sleep(for: .seconds(2))
            }
        }
        .task {
            questionFocused = true
            installedRecipients = AgentDraftRecipient.allCases.filter { $0 == .chatGPTBrowser || applicationURL(for: $0) != nil }
            recipient = installedRecipients.contains(.codex) ? .codex : installedRecipients.first ?? .chatGPTBrowser
            do {
                let selectionIDs = try await selection.captureIDs()
                ids = selectionIDs
                if selectionIDs.isEmpty { message = "This selection contains no captures." }
                else { covers = (try? await selection.captures(Array(selectionIDs.prefix(3)))) ?? [] }
            } catch is CancellationError {
            } catch { failure = error.localizedDescription }
        }
    }

    private var supportsHandoff: Bool { (1...1000).contains(ids?.count ?? 0) }

    private var useHandoff: Bool {
        supportsHandoff && (handoffOverride ?? connectionStatus.contains(recipient))
    }

    private var draftNotice: String {
        if useHandoff {
            return "The recipient needs MCP access to this library."
        }
        if case .unavailable = connectionStatus, recipient.connectionKey != nil {
            return "Connection status unavailable. The draft includes a copy of the text."
        }
        return "The draft includes a copy of the capture text."
    }

    private func contextLabel(for choice: AgentDraftRecipient) -> String {
        let connected = connectionStatus.contains(choice)
        let isLink = choice == recipient ? useHandoff : supportsHandoff && connected
        if isLink { return connected ? "Full context" : "MCP link" }
        return "Text only"
    }

    private var captureCovers: some View {
        HStack(spacing: -5) {
            ForEach(covers) { capture in
                Group {
                    if capture.kind == "image", let file = capture.file {
                        CaptureThumbnail(path: file, version: nil)
                    } else {
                        Image(systemName: capture.kind == "note" ? "doc.text" : "tray")
                            .font(.system(size: 9))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .frame(width: 17, height: 18)
                .background(.background, in: RoundedRectangle(cornerRadius: 4))
                .clipShape(.rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.background, lineWidth: 1))
            }
        }
        .accessibilityHidden(true)
    }

    private var footer: some View {
        HStack(spacing: 7) {
            Menu {
                Picker("Recipient", selection: $recipient) {
                    ForEach(installedRecipients, id: \.self) { choice in
                        Label("\(choice.composerName) · \(contextLabel(for: choice))", systemImage: choice.composerIcon).tag(choice)
                    }
                }
                Divider()
                Button("Copy MCP Link") {
                    let question = question
                    perform { ids in
                        try copy(try await selection.handoffPrompt(ids, question: question))
                        return "Link copied. It works with this library’s MCP connection for 30 days."
                    }
                }
                .disabled(!supportsHandoff)
                Toggle("Use MCP link in draft", isOn: Binding(get: { useHandoff }, set: { handoffOverride = $0 }))
                    .disabled(!supportsHandoff)
            } label: {
                Label(recipient.composerName, systemImage: recipient.composerIcon)
                    .font(.system(size: 13, weight: .medium))
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuOrder(.fixed)
            .fixedSize()
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 9))
            .overlay(alignment: .bottomLeading) {
                if connectionStatus.contains(recipient) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                        .padding(.leading, 17).padding(.bottom, 5)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Recipient, \(recipient.composerName), \(contextLabel(for: recipient))")
            .disabled(busy)
            Spacer()
            Button("More ways to send", systemImage: "ellipsis") { showingActions = true }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .frame(width: 28, height: 28)
                .background(.quaternary.opacity(0.45), in: Circle())
                .accessibilityLabel("More ways to send")
                .disabled(ids?.isEmpty != false || busy)
                .popover(isPresented: $showingActions, arrowEdge: .bottom) {
                    actions
                }
            Button {
                compose(.open(recipient))
            } label: {
                HStack(spacing: 6) {
                    Text("Open in \(recipient.composerName)")
                    Image(systemName: "return")
                }
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 29)
                .foregroundStyle(Color(nsColor: .windowBackgroundColor))
                .background(Color(nsColor: .labelColor), in: Capsule())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.return, modifiers: .command)
            .help("Prepare a draft in \(recipient.composerName)")
            .disabled(ids?.isEmpty != false || busy)
        }
    }

    private var actions: some View {
        VStack(spacing: 0) {
            actionRow("Copy as Markdown") {
                showingActions = false
                compose(.copy)
            }
            actionRow("Export files…") {
                showingActions = false
                DispatchQueue.main.async { export() }
            }
        }
        .padding(6)
        .frame(width: 212)
    }

    private func actionRow(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func perform(_ operation: @escaping @MainActor ([String]) async throws -> String) {
        guard let ids, !ids.isEmpty, !busy else { return }
        busy = true
        message = nil
        failure = nil
        Task {
            defer { busy = false }
            do { message = try await operation(ids) }
            catch { failure = error.localizedDescription }
        }
    }

    private func compose(_ action: AgentDraftAction) {
        let question = question
        let useLink = useHandoff
        perform { ids in
            let prompt: String
            if case .open = action, useLink {
                prompt = try await selection.handoffPrompt(ids, question: question)
            } else {
                prompt = try await selection.markdown(ids, question: question)
            }
            return try await action.perform(prompt, copy: copy, open: openDraft)
        }
    }

    private func applicationURL(for recipient: AgentDraftRecipient) -> URL? {
        let workspace = NSWorkspace.shared
        guard let id = recipient.bundleIdentifier,
              let application = workspace.urlForApplication(withBundleIdentifier: id) else { return nil }
        guard let promptRoute = recipient.promptRoute else { return application }
        guard let route = URL(string: promptRoute.base),
              workspace.urlsForApplications(toOpen: route).contains(where: {
                  $0.resolvingSymlinksInPath() == application.resolvingSymlinksInPath()
              }) else { return nil }
        return application
    }

    private func openDraft(_ recipient: AgentDraftRecipient, _ draft: URL?) async throws {
        if recipient == .chatGPTBrowser {
            guard let draft, NSWorkspace.shared.open(draft) else { throw LibraryFailure("Could not open the browser.") }
            return
        }
        guard let application = applicationURL(for: recipient) else {
            throw LibraryFailure("The draft recipient is unavailable.")
        }
        let configuration = NSWorkspace.OpenConfiguration()
        if let draft {
            _ = try await NSWorkspace.shared.open([draft], withApplicationAt: application, configuration: configuration)
        } else {
            _ = try await NSWorkspace.shared.openApplication(at: application, configuration: configuration)
        }
    }

    private func copy(_ text: String) throws {
        let clipboard = NSPasteboard.general
        clipboard.clearContents()
        guard clipboard.setString(text, forType: .string) else {
            throw LibraryFailure("Could not write to the clipboard.")
        }
    }

    private func export() {
        let picker = NSOpenPanel()
        picker.title = "Export Capture Files"
        picker.prompt = "Export"
        picker.message = "Choose a folder for the Markdown and original files."
        picker.canChooseFiles = false
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        guard picker.runModal() == .OK, let parent = picker.url else { return }
        let question = question
        perform { ids in
            let folder = try await selection.exportFolder(ids, question: question, in: parent)
            NSWorkspace.shared.activateFileViewerSelecting([folder])
            return "Files exported."
        }
    }
}

private extension AgentDraftRecipient {
    var composerName: String {
        switch self {
        case .claude: "Claude"
        case .chatGPTBrowser: "ChatGPT"
        default: rawValue
        }
    }

    var composerIcon: String {
        switch self {
        case .claude: "sparkle"
        case .codex: "chevron.left.forwardslash.chevron.right"
        case .cursor: "cursorarrow"
        case .vsCode: "terminal"
        case .chatGPTBrowser: "globe"
        }
    }
}
