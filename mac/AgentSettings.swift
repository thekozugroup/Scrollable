import SwiftUI
import AppKit

struct AgentSettings: View {
    @ObservedObject var model: LibraryModel
    @State private var permissions = Permissions()
    @State private var status = ""
    @State private var client = "Codex"
    @State private var testing = false
    @State private var testVault: URL?
    @State private var connectionCount: Int?
    @State private var showManualSetup = false
    @State private var showAdvanced = false
    @Environment(\.colorScheme) private var colorScheme

    private static let samplePrompt = "Find notes I saved about a project."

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
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                card {
                    HStack {
                        Text("Assistant")
                        Spacer()
                        Picker("Choose assistant", selection: $client) {
                            ForEach(["Codex", "Claude Code", "Claude Desktop", "Cursor", "VS Code", "Gemini CLI", "Other client"], id: \.self) { Text($0) }
                        }
                        .labelsHidden()
                        .pickerStyle(.menu)
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Choose assistant")
                        .fixedSize()
                    }
                    .padding(.horizontal, 16).frame(minHeight: 58)
                    Divider()
                    HStack(spacing: 10) {
                        if let connectionCount {
                            Text(connectionCount > 0 ? "Connected" : "Not connected")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(.primary.opacity(0.07), in: Capsule())
                                .accessibilityLabel("Library connection, \(connectionCount > 0 ? "Connected" : "Not connected")")
                        }
                        Text("Connect this library in your assistant.")
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Button("Test connection", action: testConnection)
                            .disabled(testing)
                            .fixedSize()
                    }
                    .padding(.horizontal, 16).frame(minHeight: 56)
                    if !status.isEmpty {
                        Text(status).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 16).padding(.bottom, 10)
                    }
                    Divider()
                    HStack {
                        Text("Try a prompt")
                        Spacer()
                        Button("Copy") { copy(Self.samplePrompt) }
                            .accessibilityLabel("Copy sample prompt")
                            .help(Self.samplePrompt)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 54)
                    Divider()
                    disclosure("Manual setup", expanded: $showManualSetup) {
                        Text(setup).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        Button(isCLI ? "Copy setup command" : "Copy configuration") { copy(setup) }
                    }
                }
                VStack(alignment: .leading, spacing: 10) {
                    Text("Access").fontWeight(.semibold).foregroundStyle(.secondary)
                        .padding(.leading, 16).accessibilityAddTraits(.isHeader)
                    card {
                        accessRow("Add", detail: "Create captures and comments", key: \.add)
                        Divider()
                        accessRow("Organize", detail: "Title, description, source, pin, tag, triage, Spaces", key: \.organize)
                        Divider()
                        accessRow("Move to Trash", detail: "Recoverable until you empty Trash", key: \.trash)
                    }
                    Text("Agents cannot edit note content or permanently delete captures. Update your connection to enable write access.")
                        .foregroundStyle(.secondary).padding(.horizontal, 16)
                }
                card {
                    disclosure("Advanced", expanded: $showAdvanced) {
                        Toggle("Allow CLI and MCP search by meaning", isOn: Binding(
                            get: { permissions.meaning == true },
                            set: { setMeaning($0) }
                        ))
                        .toggleStyle(.switch)
                        Text("Search uses Apple embeddings on this Mac. Words-only requests and unavailable models use keyword results.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.padding(16)
        }
        .font(.system(size: 13))
        .onAppear(perform: load)
        .onChange(of: model.vault) { _, _ in
            testVault = nil
            connectionCount = nil
            load()
        }
        .task(id: model.vault) { await observeConnection(model.vault) }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16)
        return VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(white: colorScheme == .dark ? 0.23 : 0.97), in: shape)
            .overlay { shape.strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.035 : 0.10)).allowsHitTesting(false) }
    }

    private func accessRow(_ title: String, detail: String, key: WritableKeyPath<Permissions, Bool>) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityHidden(true)
            Spacer(minLength: 8)
            Toggle(title, isOn: binding(key))
                .labelsHidden()
                .toggleStyle(.switch)
                .accessibilityLabel(title)
                .accessibilityHint(detail)
        }
        .padding(.horizontal, 16).frame(minHeight: 58)
    }

    private func disclosure<Content: View>(_ title: String, expanded: Binding<Bool>, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                expanded.wrappedValue.toggle()
            } label: {
                HStack {
                    Text(title)
                    Spacer()
                    Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                        .foregroundStyle(.secondary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded.wrappedValue ? "Expanded" : "Collapsed")
            if expanded.wrappedValue { content() }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 46)
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func testConnection() {
        let vault = model.vault
        testing = true
        testVault = vault
        status = ""
        Task {
            defer { testing = false }
            do {
                let result = try await Task.detached { try Self.checkServer(VaultRPC.helper, vault: vault) }.value
                guard testVault == vault else { return }
                status = "Server \(result.version) · \(result.tools) tools · Read-only"
            } catch {
                guard testVault == vault else { return }
                status = "Connection failed: \(error.localizedDescription)"
            }
        }
    }

    private func observeConnection(_ vault: URL) async {
        struct Status: Decodable { let active: Int }
        connectionCount = nil
        while !Task.isCancelled {
            let data = try? await VaultRPC.call("mcp_connection_status", [:], vault: vault)
            guard !Task.isCancelled, model.vault == vault else { return }
            connectionCount = data.flatMap { try? JSONDecoder().decode(Status.self, from: $0).active }
            try? await Task.sleep(for: .seconds(2))
        }
    }

    nonisolated static func checkServer(_ helper: URL, vault: URL) throws -> (version: String, tools: Int) {
        let requests = """
        {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"scrollable-settings","version":"1"}}}
        {"jsonrpc":"2.0","method":"notifications/initialized"}
        {"jsonrpc":"2.0","id":2,"method":"tools/list"}

        """
        let process = Process()
        let input = Pipe(), output = Pipe()
        process.executableURL = helper
        process.arguments = ["mcp", "serve", "--no-connection-status", "--vault", vault.path]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let writer = input.fileHandleForWriting
        // A helper that exits during startup can close the read side at any time.
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
            throw LibraryFailure("Could not prepare the MCP request.")
        }
        try process.run()
        defer { try? writer.close() }
        do {
            try writer.write(contentsOf: Data(requests.utf8))
            try writer.close()
        } catch {
            try? writer.close()
            process.waitUntilExit()
            throw LibraryFailure("Could not start the MCP server for this library.")
        }
        let data = try output.fileHandleForReading.readToEnd() ?? Data()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            throw LibraryFailure("Could not start the MCP server for this library.")
        }
        let responses = try data.split(separator: 10).compactMap {
            try JSONSerialization.jsonObject(with: Data($0)) as? [String: Any]
        }
        let initialization = responses.first { $0["id"] as? Int == 1 }?["result"] as? [String: Any]
        let server = initialization?["serverInfo"] as? [String: Any]
        let discovery = responses.first { $0["id"] as? Int == 2 }?["result"] as? [String: Any]
        let tools = discovery?["tools"] as? [[String: Any]]
        let names = Set(tools?.compactMap { $0["name"] as? String } ?? [])
        guard initialization?["protocolVersion"] as? String == "2025-06-18",
              server?["name"] as? String == "scrollable",
              let version = server?["version"] as? String, !version.isEmpty,
              names.isSuperset(of: ["scrollable_find", "scrollable_get", "scrollable_read"]) else {
            throw LibraryFailure("MCP initialization or tool discovery failed.")
        }
        return (version, names.count)
    }
}
