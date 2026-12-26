import AppKit
import Foundation
import SwiftUI

enum ACPAgent: String, CaseIterable, Sendable {
    case codex = "Codex", claude = "Claude Code", antigravity = "Antigravity"
    case gemini = "Gemini CLI", openCode = "OpenCode", hermes = "Hermes", custom = "Custom"

    static let preference = "agent.acp.selected"

    static func selected(in defaults: UserDefaults = .standard) -> Self {
        if let value = defaults.string(forKey: preference), let agent = Self(rawValue: value) { return agent }
        return defaults.data(forKey: ACPConfiguration.preference)?.isEmpty == false ? .custom : .codex
    }

    func adjacent(_ step: Int) -> Self {
        let agents = Self.allCases
        guard let index = agents.firstIndex(of: self) else { return self }
        return agents[(index + (step % agents.count) + agents.count) % agents.count]
    }

    func select() {
        guard self != Self.selected() else { return }
        UserDefaults.standard.set(rawValue, forKey: Self.preference)
        NotificationCenter.default.post(name: ACPConfiguration.didChangeNotification, object: nil)
    }

    private var command: (name: String, arguments: [String]) {
        switch self {
        case .codex: ("codex-acp", [])
        case .claude: ("claude-agent-acp", [])
        case .antigravity: ("agy", ["acp"])
        case .gemini: ("gemini", ["--acp"])
        case .openCode: ("opencode", ["acp"])
        case .hermes: ("hermes-acp", [])
        case .custom: ("", [])
        }
    }

    var loginHint: String {
        switch self {
        case .codex: "Run codex login in Terminal, then try again."
        case .claude: "Run claude auth login in Terminal, then try again."
        case .antigravity: "Sign in through the Antigravity CLI, then try again."
        default: "Sign in through the agent, then try again."
        }
    }

    func resolve(directories: [String] = ACPConfiguration.directories,
                 managed: URL = ACPAdapters.location) -> ACPConfiguration {
        if self == .custom {
            return ACPConfiguration.decode(UserDefaults.standard.data(forKey: ACPConfiguration.preference) ?? Data())
        }
        let (name, arguments) = command
        var cli: String?
        var adapter = ACPConfiguration.find(name, in: directories)
        var hint = "Install \(rawValue) (\(name)) and sign in, then refresh."
        if self == .codex || self == .claude {
            let tool = self == .codex ? "codex" : "claude"
            // The desktop runtime understands the models available to the signed-in ChatGPT account.
            let preferDesktop = self == .codex && directories.contains(ACPConfiguration.desktopCLI)
            let paths = preferDesktop ? [ACPConfiguration.desktopCLI] + directories : directories
            cli = ACPConfiguration.find(tool, in: paths)
            if adapter == nil {
                if cli == nil {
                    hint = "Install the \(rawValue) CLI and sign in, then refresh."
                } else if ACPConfiguration.find("node", in: directories) == nil {
                    hint = "Install Node.js 22 or later with npm, then refresh."
                } else {
                    adapter = ACPConfiguration.find(name, in: [managed.appendingPathComponent("node_modules/.bin").path])
                    hint = "Install the ACP adapters in Providers to use \(rawValue)."
                }
            }
        }
        return ACPConfiguration(executable: adapter ?? "", arguments: arguments, agent: self,
                                cli: cli, setup: adapter == nil ? hint : nil)
    }
}

enum ACPAdapters {
    static let codex = "2.16.1", claude = "0.119.0"
    static var location: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Scrollable/ACP/\(codex)-\(claude)", isDirectory: true)
    }

    // Install only on request. Never run package lifecycle scripts or change global npm packages.
    static func install(at destination: URL = location) throws {
        let fm = FileManager.default
        guard let npm = ACPConfiguration.find("npm", in: ACPConfiguration.directories) else {
            throw CocoaError(.fileNoSuchFile)
        }
        let stage = destination.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: stage, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: stage) }
        let prefix = stage.appendingPathComponent("runtime")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: npm)
        task.currentDirectoryURL = stage
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = ACPConfiguration.directories.joined(separator: ":")
        task.environment = environment
        task.arguments = ["install", "--prefix", prefix.path, "--cache", stage.appendingPathComponent("cache").path,
                          "--ignore-scripts", "--no-fund", "--no-audit", "--omit=optional", "--no-package-lock",
                          "--no-save", "--fetch-retries=1", "--fetch-timeout=30000", "--registry=https://registry.npmjs.org",
                          "@agentclientprotocol/codex-acp@\(codex)", "@agentclientprotocol/claude-agent-acp@\(claude)"]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try task.run()
        task.waitUntilExit()
        let bin = prefix.appendingPathComponent("node_modules/.bin").path
        guard task.terminationStatus == 0,
              ["codex-acp", "claude-agent-acp"].allSatisfy({ ACPConfiguration.find($0, in: [bin]) != nil })
        else { throw CocoaError(.executableNotLoadable) }
        try fm.moveItem(at: prefix, to: destination)
    }
}

struct ACPConfiguration: Codable, Equatable, Sendable {
    let executable: String
    let arguments: [String]
    var agent: ACPAgent?
    var cli: String?
    var setup: String?
    enum CodingKeys: CodingKey { case executable, arguments }

    static let preference = "agent.acp.configuration"
    static let didChangeNotification = Notification.Name("ScrollableACPConfigurationDidChange")
    static var current: Self { ACPAgent.selected().resolve() }
    var name: String { (agent ?? .custom).rawValue }

    static let desktopCLI = "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS"

    static var directories: [String] {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        let home = FileManager.default.homeDirectoryForCurrentUser
        let userDirectories = [".local/bin", ".cargo/bin", ".npm-global/bin", ".opencode/bin", ".volta/bin", ".nvm/current/bin"]
            .map { home.appendingPathComponent($0).path }
        return path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
            + userDirectories + ["/opt/homebrew/bin", "/usr/local/bin", desktopCLI]
    }

    static func find(_ name: String, in directories: [String]) -> String? {
        directories.lazy.map { URL(fileURLWithPath: $0).appendingPathComponent(name).path }
            .first { ACPConfiguration(executable: $0, arguments: []).isConfigured }
    }

    var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = Self.directories.joined(separator: ":")
        if agent == .codex, let cli { env["CODEX_PATH"] = cli }
        if agent == .claude, let cli { env["CLAUDE_CODE_EXECUTABLE"] = cli }
        return env
    }

    var isConfigured: Bool {
        guard executable.hasPrefix("/"), !executable.utf8.contains(0),
              arguments.allSatisfy({ !$0.utf8.contains(0) }),
              FileManager.default.isExecutableFile(atPath: executable) else { return false }
        let file = URL(fileURLWithPath: executable).resolvingSymlinksInPath()
        return (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true
    }

    fileprivate static func decode(_ data: Data) -> Self {
        (try? JSONDecoder().decode(Self.self, from: data)) ?? Self(executable: "", arguments: [])
    }
}

struct AgentBadge: View {
    let agent: ACPAgent
    var size: CGFloat = 22

    private static let artwork: [ACPAgent: NSImage] = {
        let files: [ACPAgent: String] = [
            .codex: "codex-color", .claude: "claude-color", .antigravity: "antigravity-color",
            .gemini: "gemini-color", .openCode: "opencode", .hermes: "hermesagent"
        ]
        return files.compactMapValues { name in
            guard let url = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "AgentIcons")
            else { return nil }
            return NSImage(contentsOf: url)
        }
    }()

    var body: some View {
        ZStack {
            if let image = Self.artwork[agent] {
                Color.white
                Image(nsImage: image).renderingMode(.original).resizable().interpolation(.high)
                    .scaledToFit().padding(agent == .codex ? 0 : size * 0.15)
            } else {
                Color.accentColor
                Image(systemName: "slider.horizontal.3").font(.system(size: size * 0.56)).foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size).clipShape(Circle())
        .overlay(Circle().strokeBorder(.black.opacity(0.08), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}


struct ACPSettings: View {
    @ObservedObject var chat: ACPClient
    @AppStorage(ACPConfiguration.preference) private var saved = Data()
    @State private var executable = ""
    @State private var arguments = ""
    @State private var selected = ACPAgent.selected()
    @State private var configurations: [ACPAgent: ACPConfiguration] = [:]
    @State private var installing = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if let blocker = chat.interruptionBlocker {
                Label(blocker, systemImage: "info.circle").foregroundStyle(.secondary)
            }
            SettingsPanel(title: "Chat agent (ACP)", icon: "bubble.left.and.bubble.right",
                          detail: "Use the agent’s own sign-in. Switching starts a new chat. The agent runs as your Mac user and can send library content to its provider.") {
                ForEach([ACPAgent.codex, .claude, .antigravity], id: \.self) { agent in
                    Button { agent.select() } label: {
                        HStack(spacing: 12) {
                            AgentBadge(agent: agent, size: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(agent.rawValue).fontWeight(.medium)
                                Text(configurations[agent]?.isConfigured == true ? "Available" : "Setup needed")
                                    .foregroundStyle(.secondary).font(.callout)
                            }
                            Spacer()
                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                                .opacity(selected == agent ? 1 : 0)
                        }.frame(minHeight: 54).contentShape(Rectangle())
                    }
                    .buttonStyle(LibraryPressStyle())
                    .accessibilityAddTraits(selected == agent ? .isSelected : [])
                    Divider()
                }
                HStack {
                    Menu {
                        ForEach([ACPAgent.gemini, .openCode, .hermes, .custom], id: \.self) { agent in
                            Button(agent.rawValue) { agent.select() }
                        }
                    } label: {
                        Text([ACPAgent.gemini, .openCode, .hermes, .custom].contains(selected) ? selected.rawValue : "Other agents")
                    }.fixedSize()
                    Spacer()
                    Button("Refresh", systemImage: "arrow.clockwise", action: refresh)
                        .labelStyle(.iconOnly).help("Refresh installed agents")
                }.frame(minHeight: 42)
                if let setup = configurations[selected]?.setup {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text(setup).foregroundStyle(.secondary).textSelection(.enabled)
                        if configurations[selected]?.cli != nil {
                            Button(installing ? "Installing…" : "Install Codex and Claude Code Adapters", action: install)
                                .disabled(installing)
                        }
                    }.padding(.vertical, 10)
                }
            }
            if selected == .custom { customFields }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .disabled(chat.interruptionBlocker != nil)
        .onAppear { load(ACPConfiguration.decode(saved)); refresh() }
        .onReceive(NotificationCenter.default.publisher(for: ACPConfiguration.didChangeNotification)) { _ in refresh() }
    }

    private func refresh() {
        error = nil
        selected = ACPAgent.selected()
        configurations = Dictionary(uniqueKeysWithValues: ACPAgent.allCases.map { ($0, $0.resolve()) })
    }

    private func install() {
        error = nil
        installing = true
        Task {
            defer { installing = false }
            do {
                try await Task.detached(priority: .utility) { try ACPAdapters.install() }.value
                NotificationCenter.default.post(name: ACPConfiguration.didChangeNotification, object: nil)
            } catch {
                self.error = "Couldn’t install the adapters. Check Node.js 22 or later, npm and your connection, then retry."
            }
        }
    }

    private var customFields: some View {
        SettingsPanel(title: "Custom ACP adapter", icon: "slider.horizontal.3",
                      detail: "Choose a trusted executable. Arguments are stored in preferences. Keep secrets out of them.") {
            HStack {
                TextField("Executable", text: $executable, prompt: Text("/absolute/path/to/codex-acp"))
                Button("Choose…", action: chooseExecutable)
                    .accessibilityLabel("Choose adapter executable")
            }
            .padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 6) {
                Text("Arguments")
                TextEditor(text: $arguments)
                    .font(.system(.body, design: .monospaced))
                    .frame(minHeight: 76)
                    .scrollContentBackground(.hidden)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                    .accessibilityLabel("Adapter arguments")
                Text("Enter one argument per line. Empty lines are ignored. Spaces and quotes are passed literally.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Button("Save Connection", action: save)
                    .disabled(executable.isEmpty)
                if !saved.isEmpty {
                    Button("Remove Connection", action: remove)
                }
            }
            .padding(.vertical, 8)
            let configuration = ACPConfiguration.decode(saved)
            if !configuration.executable.isEmpty {
                LabeledContent("Saved adapter") {
                    Text(configuration.executable)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                if !configuration.isConfigured {
                    Text("The saved adapter is unavailable or cannot be executed.")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func chooseExecutable() {
        let panel = NSOpenPanel()
        panel.prompt = "Choose"
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.begin { result in
            if result == .OK, let url = panel.url {
                executable = url.path
                error = nil
            }
        }
    }

    private func load(_ configuration: ACPConfiguration) {
        executable = configuration.executable
        arguments = configuration.arguments.joined(separator: "\n")
        error = nil
    }

    private func save() {
        let configuration = ACPConfiguration(executable: executable,
                                             arguments: arguments.split(whereSeparator: \.isNewline).map(String.init))
        guard configuration.isConfigured else {
            error = "Enter the absolute path to an executable file and use valid arguments."
            return
        }
        guard let data = try? JSONEncoder().encode(configuration) else {
            error = "Could not save the adapter settings."
            return
        }
        error = nil
        if configuration != ACPConfiguration.decode(saved) { store(data) }
    }

    private func remove() {
        store(Data())
        load(ACPConfiguration.decode(Data()))
    }

    private func store(_ data: Data) {
        saved = data
        NotificationCenter.default.post(name: ACPConfiguration.didChangeNotification, object: nil)
    }
}
