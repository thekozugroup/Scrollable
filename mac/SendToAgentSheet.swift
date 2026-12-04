import AppKit
import SwiftUI

struct SendToAgentSheet: View {
    let selection: AgentSelection
    @Environment(\.dismiss) private var dismiss
    @State private var ids: [String]?
    @State private var question = ""
    @State private var useHandoff = false
    @State private var installedRecipients: [AgentDraftRecipient] = []
    @State private var busy = false
    @State private var message: String?
    @State private var failure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Send to Agent").font(.title2.weight(.semibold))
            if let ids {
                Text("\(ids.count) \(ids.count == 1 ? "capture" : "captures")\((selection.spaceLabel ?? selection.space).map { " in \($0)" } ?? "")")
                    .foregroundStyle(.secondary)
            } else if failure == nil {
                ProgressView("Loading selection…").controlSize(.small)
            }
            TextField("Question (optional)", text: $question, axis: .vertical)
                .textFieldStyle(.roundedBorder)
                .lineLimit(2...5)
            Picker("Include in draft", selection: $useHandoff) {
                Text("Capture text").tag(false)
                Text("MCP link").tag(true).disabled((ids?.count ?? 0) > 1000)
            }
            .pickerStyle(.segmented)
            Text(useHandoff ? "The recipient needs an MCP connection to this library." : "Include the selected captures as Markdown.")
                .font(.callout).foregroundStyle(.secondary)
            if let failure { Text(failure).font(.callout).foregroundStyle(.red) }
            if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
            HStack {
                Group {
                    Button("Copy as Markdown") { compose(.copy) }
                    if !installedRecipients.isEmpty {
                        Menu("Open In…") {
                            ForEach(installedRecipients, id: \.self) { recipient in
                                Button(recipient.rawValue) { compose(.open(recipient)) }
                            }
                        }
                        .fixedSize()
                    }
                    Button("Copy MCP Link") {
                        let question = question
                        perform { ids in
                            try copy(try await selection.handoffPrompt(ids, question: question))
                            return "Link copied. It works with this library’s MCP connection for 30 days."
                        }
                    }
                    .disabled((ids?.count ?? 0) > 1000)
                    Button("Export Files…", action: export)
                }
                .disabled(ids?.isEmpty != false || busy)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
                    .disabled(busy)
            }
        }
        .padding(22)
        .frame(width: 565)
        .interactiveDismissDisabled(busy)
        .task {
            installedRecipients = AgentDraftRecipient.allCases.filter { $0 == .chatGPTBrowser || applicationURL(for: $0) != nil }
            do {
                ids = try await selection.captureIDs()
                if ids?.isEmpty == true { message = "This selection contains no captures." }
            } catch is CancellationError {
            } catch { failure = error.localizedDescription }
        }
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
        perform { ids in
            let prompt: String
            if case .open = action, useHandoff {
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
