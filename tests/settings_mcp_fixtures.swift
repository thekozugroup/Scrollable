import AppKit
import SwiftUI
import Vision

@main
enum SettingsMCPFixtures {
    @MainActor
    static func main() throws {
        guard CommandLine.arguments.count == 4,
              let vault = ProcessInfo.processInfo.environment["SCROLLABLE_VAULT"] else {
            fatalError("Expected explicit fixture vault, output PNG, and isolated defaults suite")
        }
        let expectedVault = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
        precondition(URL(fileURLWithPath: vault, isDirectory: true).standardizedFileURL == expectedVault)
        let output = URL(fileURLWithPath: CommandLine.arguments[2])
        let suite = CommandLine.arguments[3]
        precondition(suite.hasPrefix("org.thekozugroup.Scrollable.QA.Settings."))
        guard let defaults = UserDefaults(suiteName: suite) else { fatalError("fixture defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }

        NSApplication.shared.setActivationPolicy(.prohibited)
        precondition(AppVisibility.dock.activationPolicy(hasWindow: false) == .regular)
        precondition(AppVisibility.menuBar.activationPolicy(hasWindow: true) == .regular)
        precondition(AppVisibility.menuBar.activationPolicy(hasWindow: false) == .accessory)
        precondition(AppVisibility.background.activationPolicy(hasWindow: true) == .accessory)
        let model = LibraryModel()
        precondition(model.vault.standardizedFileURL == expectedVault)
        let rows = LibraryCommand.settingsSections.flatMap(\.1).map(\.1)
        precondition(rows == ["General", "Appearance", "Capture", "Shortcuts", "Voice", "AI", "Providers",
                              "MCP", "Experiments", "Sync", "Backup", "Data"])

        let before = try FileManager.default.contentsOfDirectory(atPath: expectedVault.path).sorted()
        let general = try render(pane: "general", model: model, defaults: defaults)
        let generalText = try recognize(general)
        precondition(has(generalText, "App visibility") && has(generalText, "Open links in"), "\(generalText)")
        precondition(!has(generalText, "Choose assistant"))

        let sync = try render(pane: "sync", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let syncText = try recognize(sync)
        for label in ["Mode", "This Mac", "iCloud", "Status", "Sync is off for this device"] {
            precondition(has(syncText, label), "Missing \(label) in \(syncText)")
        }
        precondition(!has(syncText, "Sync Now"))

        let capture = try render(pane: "capture", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let captureText = try recognize(capture)
        precondition(["Extension", "Chrome", "Safari"].allSatisfy { has(captureText, $0) }, "\(captureText)")
        for host in ["capture", "social"] {
            let chrome = URL(string: "scrollable://\(host)/chrome")!
            let generic = URL(string: "scrollable://\(host)")!
            precondition(CaptureService.allowsBrowserCapture(chrome, chromeEnabled: true))
            precondition(!CaptureService.allowsBrowserCapture(chrome, chromeEnabled: false))
            precondition(CaptureService.allowsBrowserCapture(generic, chromeEnabled: false))
        }

        let data = try render(pane: "data", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let dataText = try recognize(data)
        for label in ["Import & export", "Import from CSV", "Export to CSV", "Import from Resurf"] {
            precondition(has(dataText, label), "Missing \(label) in \(dataText)")
        }
        precondition(!has(dataText, "Duplicates"))

        let voice = try render(pane: "voice", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let voiceText = try recognize(voice)
        for label in ["Transcription", "Transcribe with", "On-device", "Cloud", "Language", "Auto detect",
                      "Base English", "Not downloaded", "Download", "Audio stays on this Mac"] {
            precondition(has(voiceText, label), "Missing \(label) in \(voiceText)")
        }
        precondition(!has(voiceText, "Automatically transcribe"))
        let darkVoice = try render(pane: "voice", model: model, defaults: defaults,
                                   size: CGSize(width: 660, height: 660), scheme: .dark, showCloudHint: true)
        let darkVoiceText = try recognize(darkVoice)
        for label in ["to use cloud transcription", "On-device", "Auto detect",
                      "Base English", "Audio stays on this Mac"] {
            precondition(has(darkVoiceText, label), "Missing \(label) in \(darkVoiceText)")
        }
        defaults.set(true, forKey: VoiceTranscription.preference)
        precondition(LocalVoiceModel.selection(in: defaults) == .appleSpeech)
        let enabledVoice = try render(pane: "voice", model: model, defaults: defaults,
                                      size: CGSize(width: 660, height: 660))
        let enabledVoiceText = try recognize(enabledVoice)
        precondition(has(enabledVoiceText, "Automatically transcribe"), "\(enabledVoiceText)")
        defaults.set(LocalVoiceModel.baseMultilingual.rawValue, forKey: LocalVoiceModel.preference)
        precondition(LocalVoiceModel.selection(in: defaults) == .baseMultilingual)
        precondition(LocalVoiceModel.baseMultilingual.language("") == "auto")
        precondition(LocalVoiceModel.baseMultilingual.language("fr") == "fr")
        precondition(LocalVoiceModel.baseEnglish.language("fr") == "en")
        defaults.removeObject(forKey: VoiceTranscription.preference)
        defaults.removeObject(forKey: LocalVoiceModel.preference)

        let modelDirectory = output.deletingLastPathComponent().appendingPathComponent("voice-weights")
        let weights = LocalVoiceModel.Weights(filename: "fixture.bin", bytes: 3,
                                              sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        let download = output.deletingLastPathComponent().appendingPathComponent("fixture-download")
        try Data("bad".utf8).write(to: download)
        do {
            try LocalVoiceModels.installVerified(download, weights: weights, in: modelDirectory)
            preconditionFailure("Expected a model digest mismatch")
        } catch is LibraryFailure {}
        precondition(!FileManager.default.fileExists(atPath: modelDirectory.path))
        try Data("abc".utf8).write(to: download)
        try LocalVoiceModels.installVerified(download, weights: weights, in: modelDirectory)
        let installedWeight = try Data(contentsOf: modelDirectory.appendingPathComponent(weights.filename))
        precondition(installedWeight == Data("abc".utf8))
        defaults.set(VoiceTranscriptionMode.cloud.rawValue, forKey: VoiceTranscriptionMode.preference)
        defaults.set("fr", forKey: VoiceTranscriptionMode.cloudLanguagePreference)
        defaults.set(try JSONEncoder().encode([AIProvider.openAI.rawValue: "fixture"]), forKey: "assistant.providerConfigurations")
        let cloud = try render(pane: "voice", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let cloudText = try recognize(cloud)
        for label in ["French", "gpt-transcribe", "sends new recordings", "Automatically transcribe"] {
            precondition(has(cloudText, label), "Missing \(label) in \(cloudText)")
        }
        defaults.removeObject(forKey: VoiceTranscriptionMode.preference)
        defaults.removeObject(forKey: VoiceTranscriptionMode.cloudLanguagePreference)
        defaults.removeObject(forKey: "assistant.providerConfigurations")

        let mcp = try render(pane: "agents", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let strings = try recognize(mcp)
        let header = try recognize(mcp, region: CGRect(x: 0.23, y: 0.92, width: 0.77, height: 0.08))
        precondition(has(header, "MCP"), "\(header)")
        let controls = ["Assistant", "Codex", "Try a prompt", "Manual setup", "Test connection", "Access",
                        "Add", "Create captures and comments", "Organize", "Move to Trash", "Recoverable until you empty Trash", "Advanced"]
        for control in controls {
            precondition(has(strings, control), "Missing \(control) in \(strings)")
        }
        let detail = try recognize(mcp, region: CGRect(x: 0.23, y: 0, width: 0.77, height: 1))
        let assistant = detail.firstIndex { $0 == "Assistant" }!
        let access = detail.firstIndex { $0 == "Access" }!
        let advanced = detail.firstIndex { $0.localizedCaseInsensitiveContains("Advanced") }!
        precondition(assistant < access && access < advanced, "\(detail)")
        precondition(!has(strings, "Library folder"))
        precondition(!has(strings, "Allow CLI and MCP search by meaning"))

        // Crop past the sidebar symbols so OCR tests the actual rendered labels.
        let sidebar = try recognize(mcp, region: CGRect(x: 0.052, y: 0, width: 0.20, height: 1))
        // Vision does not reliably distinguish the two-letter AI label from its icon.
        let ocrRows = Array(rows.prefix(10)).filter { $0 != "AI" }
        for pair in zip(ocrRows, ocrRows.dropFirst()) {
            let first = sidebar.firstIndex(of: pair.0)
            let second = sidebar.firstIndex(of: pair.1)
            precondition(first != nil && second != nil && first! < second!, "\(sidebar)")
        }

        let returned = try render(pane: "general", model: model, defaults: defaults)
        let returnedText = try recognize(returned)
        precondition(has(returnedText, "App visibility"))
        let after = try FileManager.default.contentsOfDirectory(atPath: expectedVault.path).sorted()
        precondition(before == after, "Rendering mutated the fixture vault")
        if let helper = ProcessInfo.processInfo.environment["SCROLLABLE_MCP_TEST_HELPER"] {
            let diagnostic = try AgentSettings.checkServer(URL(fileURLWithPath: helper), vault: expectedVault)
            precondition(!diagnostic.version.isEmpty && diagnostic.tools >= 3)
            do {
                _ = try AgentSettings.checkServer(URL(fileURLWithPath: "/usr/bin/false"), vault: expectedVault)
                fatalError("A failed helper reported a valid server.")
            } catch let error as LibraryFailure {
                precondition(error.localizedDescription == "Could not start the MCP server for this library.")
            }
            print("Read-only MCP server \(diagnostic.version) advertised \(diagnostic.tools) tools.")
        }
        try mcp.write(to: output, options: .atomic)
        print("Voice render OCR (on-device): \(voiceText.joined(separator: " | "))")
        print("Voice render OCR (cloud): \(cloudText.joined(separator: " | "))")
        print("Voice render OCR (dark, disconnected Cloud): \(darkVoiceText.joined(separator: " | "))")
        print("General → MCP → General routing passed. MCP render OCR:")
        print(strings.joined(separator: " | "))
    }

    @MainActor
    private static func render(pane: String, model: LibraryModel, defaults: UserDefaults,
                               size: CGSize = CGSize(width: 820, height: 700), scheme: ColorScheme = .light,
                               showCloudHint: Bool = false) throws -> Data {
        defaults.set(pane, forKey: "settingsPane")
        let rect = CGRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: ScrollableSettings(model: model, startsWithDisconnectedVoiceCloudHint: showCloudHint)
            .defaultAppStorage(defaults).environment(\.colorScheme, scheme)
            .background(Color(nsColor: .windowBackgroundColor)))
        host.frame = rect
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: true)
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        // The window stays unordered. Run the local view lifecycle before drawing its backing view.
        for _ in 0..<5 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            host.layoutSubtreeIfNeeded()
        }
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: rect) else {
            throw CocoaError(.fileWriteUnknown)
        }
        host.cacheDisplay(in: rect, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        window.contentView = nil
        return png
    }

    private static func recognize(_ png: Data, region: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1)) throws -> [String] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.regionOfInterest = region
        try VNImageRequestHandler(data: png).perform([request])
        return (request.results ?? []).sorted {
            if abs($0.boundingBox.midY - $1.boundingBox.midY) < 0.004 {
                return $0.boundingBox.minX < $1.boundingBox.minX
            }
            return $0.boundingBox.midY > $1.boundingBox.midY
        }.compactMap { $0.topCandidates(1).first?.string }
    }

    private static func has(_ strings: [String], _ control: String) -> Bool {
        strings.contains { $0.localizedCaseInsensitiveContains(control) }
    }
}
