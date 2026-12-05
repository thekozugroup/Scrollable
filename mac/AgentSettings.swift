import SwiftUI
import AppKit

struct AgentSettings: View {
    @ObservedObject var model: LibraryModel
    @State private var permissions = Permissions()
    @State private var status = ""
    @State private var client = "Codex"

    private struct Permissions: Codable {
        var add = false
        var organize = false
        var trash = false
        var meaning: Bool? = nil
    }

    private var permissionsURL: URL { model.vault.appendingPathComponent("agent-permissions.json") }
    private func load() {
        do {
            let data = try Data(contentsOf: permissionsURL)
            permissions = try JSONDecoder().decode(Permissions.self, from: data)
            status = ""
        } catch {
            permissions = Permissions()
            if (error as NSError).code != NSFileReadNoSuchFileError { status = "Could not read permissions: \(error.localizedDescription)" }
        }
    }
    private func setMeaning(_ value: Bool) {
        var updated = permissions
        updated.meaning = value
        save(updated)
    }
    private func set(_ key: WritableKeyPath<Permissions, Bool>, _ value: Bool) {
        var updated = permissions
        updated[keyPath: key] = value
        save(updated)
    }
    private func save(_ updated: Permissions) {
        do {
            try FileManager.default.createDirectory(at: model.vault, withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(updated)
            try data.write(to: permissionsURL, options: .atomic)
            permissions = updated
            status = ""
        } catch { status = "Could not save permissions: \(error.localizedDescription)" }
    }
    private func binding(_ key: WritableKeyPath<Permissions, Bool>) -> Binding<Bool> {
        Binding(get: { permissions[keyPath: key] }, set: { set(key, $0) })
    }
    private func quote(_ value: String) -> String { Self.shellQuote(value) }
    static func shellQuote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    private var setup: String {
        let writable = permissions.add || permissions.organize || permissions.trash
        let args = ["mcp", "serve", "--vault", model.vault.path] + (writable ? ["--allow-write"] : [])
        let invocation = ([VaultRPC.helper.path] + args).map(quote).joined(separator: " ")
        switch client {
        case "Codex": return "codex mcp add scrollable -- " + invocation
        case "Claude Code": return "claude mcp add --scope user scrollable -- " + invocation
        case "Gemini CLI": return "gemini mcp add --scope user scrollable " + invocation
        default:
            let server: [String: Any] = ["command": VaultRPC.helper.path, "args": args]
            let config = [client == "VS Code" ? "servers" : "mcpServers": ["scrollable": server]]
            guard let data = try? JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return "" }
            return String(decoding: data, as: UTF8.self)
        }
    }
    private var isCLI: Bool { ["Codex", "Claude Code", "Gemini CLI"].contains(client) }

    var body: some View {
        Form {
            Section("Assistant") {
                Picker("Choose assistant", selection: $client) {
                    ForEach(["Codex", "Claude Code", "Claude Desktop", "Cursor", "VS Code", "Gemini CLI", "Other client"], id: \.self) { Text($0) }
                }
                Text("Connect your assistant to this library using the setup below.")
                    .foregroundStyle(.secondary)
                LabeledContent("Try asking", value: "Find notes I saved about a project.")
                Button("Copy sample prompt") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("Find notes I saved about a project.", forType: .string)
                }
                DisclosureGroup("Manual setup") {
                    Text(setup).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                    Button(isCLI ? "Copy setup command" : "Copy configuration") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(setup, forType: .string)
                    }
                }
                Button("Test connection") {
                    let vault = model.vault
                    let helper = VaultRPC.helper
                    Task {
                        do {
                            try await Task.detached {
                                let process = Process()
                                let input = Pipe(), output = Pipe()
                                process.executableURL = helper
                                process.arguments = ["mcp", "serve", "--vault", vault.path]
                                process.standardInput = input
                                process.standardOutput = output
                                process.standardError = Pipe()
                                try process.run()
                                input.fileHandleForWriting.write(Data("{\"jsonrpc\":\"2.0\",\"id\":1,\"method\":\"initialize\",\"params\":{\"protocolVersion\":\"2025-06-18\",\"capabilities\":{},\"clientInfo\":{\"name\":\"scrollable-settings\",\"version\":\"1\"}}}\n".utf8))
                                try input.fileHandleForWriting.close()
                                let data = output.fileHandleForReading.readDataToEndOfFile()
                                process.waitUntilExit()
                                guard process.terminationStatus == 0,
                                      let response = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                                      let result = response["result"] as? [String: Any],
                                      result["protocolVersion"] is String else {
                                    throw NSError(domain: "AgentSettings", code: 1, userInfo: [NSLocalizedDescriptionKey: "MCP initialization failed."])
                                }
                            }.value
                            status = "Connection successful."
                        } catch { status = "Connection failed: \(error.localizedDescription)" }
                    }
                }
                if !status.isEmpty { Text(status).textSelection(.enabled) }
            }
            Section("Access") {
                Text("Agents can read this vault. Changes require a permission below and a connection started with write access.")
                    .foregroundStyle(.secondary)
                Toggle("Add", isOn: binding(\.add))
                Toggle("Organize", isOn: binding(\.organize))
                Toggle("Move to Trash", isOn: binding(\.trash))
                Text("Agents cannot edit note content or permanently delete captures.")
                    .foregroundStyle(.secondary)
            }
            Section {
                DisclosureGroup("Advanced") {
                    Toggle("Allow CLI and MCP search by meaning", isOn: Binding(
                        get: { permissions.meaning == true },
                        set: { setMeaning($0) }
                    ))
                    Text("Search uses Apple embeddings on this Mac. Words-only requests and unavailable models use keyword results.")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onAppear(perform: load)
        .onChange(of: model.vault) { _, _ in load() }
    }
}
