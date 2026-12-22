import AppKit
import Foundation
import SwiftUI

struct ACPConfiguration: Codable, Equatable, Sendable {
    let executable: String
    let arguments: [String]

    static let preference = "agent.acp.configuration"
    static let didChangeNotification = Notification.Name("ScrollableACPConfigurationDidChange")

    static var current: ACPConfiguration {
        decode(UserDefaults.standard.data(forKey: preference) ?? Data())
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

struct ACPSettings: View {
    @AppStorage(ACPConfiguration.preference) private var saved = Data()
    @State private var executable = ""
    @State private var arguments = ""
    @State private var installedAdapters: [ACPConfiguration] = []
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                if !installedAdapters.isEmpty {
                    Menu("Use installed adapter") {
                        ForEach(installedAdapters, id: \.executable) { adapter in
                            Button(URL(fileURLWithPath: adapter.executable).lastPathComponent) {
                                load(adapter)
                            }
                        }
                    }
                }
                HStack {
                    TextField("Executable", text: $executable, prompt: Text("/absolute/path/to/codex-acp"))
                    Button("Choose…", action: chooseExecutable)
                        .accessibilityLabel("Choose adapter executable")
                }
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
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            } header: {
                Label("Agent Client Protocol", systemImage: "terminal")
            } footer: {
                Text("Choose a trusted adapter. It runs as your Mac user and can send library content to its provider. Sign in through the agent. Avoid secrets in arguments.")
            }
        }
        .formStyle(.grouped)
        .onAppear {
            load(ACPConfiguration.decode(saved))
            installedAdapters = Self.findInstalledAdapters()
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

    private static func findInstalledAdapters() -> [ACPConfiguration] {
        let path = ProcessInfo.processInfo.environment["PATH"] ?? ""
        let home = FileManager.default.homeDirectoryForCurrentUser
        let userDirectories = [".local/bin", ".cargo/bin", ".npm-global/bin", ".opencode/bin"]
            .map { home.appendingPathComponent($0).path }
        let directories = path.split(separator: ":").map(String.init).filter { $0.hasPrefix("/") }
            + userDirectories + ["/opt/homebrew/bin", "/usr/local/bin"]
        let adapters: [(name: String, arguments: [String])] = [
            ("codex-acp", []),
            ("claude-agent-acp", []),
            ("hermes-acp", []),
            ("gemini", ["--acp"]),
            ("opencode", ["acp"])
        ]
        return adapters.compactMap { adapter in
            directories.lazy.map { directory in
                let path = URL(fileURLWithPath: directory, isDirectory: true).appendingPathComponent(adapter.name).path
                return ACPConfiguration(executable: path, arguments: adapter.arguments)
            }.first(where: \.isConfigured)
        }
    }
}
