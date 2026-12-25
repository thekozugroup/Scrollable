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
        let model = LibraryModel()
        precondition(model.vault.standardizedFileURL == expectedVault)
        let rows = LibraryCommand.settingsSections.flatMap(\.1).map(\.1)
        precondition(rows == ["General", "Appearance", "Capture", "Shortcuts",
                              "Providers", "Sync", "Backup", "Data"])

        let before = try FileManager.default.contentsOfDirectory(atPath: expectedVault.path).sorted()
        let general = try render(pane: "general", model: model, defaults: defaults)
        let generalText = try recognize(general)
        precondition(has(generalText, "Show Library count") && has(generalText, "Library folder"), "\(generalText)")
        precondition(!has(generalText, "Choose assistant"))

        let sync = try render(pane: "sync", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let syncText = try recognize(sync)
        for label in ["Mode", "This Mac", "iCloud", "Status", "Sync is off for this device"] {
            precondition(has(syncText, label), "Missing \(label) in \(syncText)")
        }
        precondition(!has(syncText, "Sync Now"))

        let capture = try render(pane: "capture", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let captureText = try recognize(capture)
        precondition(has(captureText, "Copy Hint"), "\(captureText)")
        precondition(!has(captureText, "Chrome") && !has(captureText, "Safari"), "\(captureText)")

        let data = try render(pane: "data", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let dataText = try recognize(data)
        for label in ["Import & export", "Import from CSV", "Export to CSV", "Import from Library Archive"] {
            precondition(has(dataText, label), "Missing \(label) in \(dataText)")
        }
        precondition(!has(dataText, "Duplicates"))

        for removedPane in ["voice", "ai"] {
            let fallback = try render(pane: removedPane, model: model, defaults: defaults)
            let text = try recognize(fallback, region: CGRect(x: 0.23, y: 0.92, width: 0.77, height: 0.08))
            precondition(has(text, "General"), "\(text)")
        }

        for (pane, controls) in [
            ("appearance", ["Theme", "Dock icon", "Original", "Tinted", "Graphite", "Space icons", "Default layout"]),
            ("ai-tagging", ["Tagging provider", "Tag new captures", "Save descriptions when blank"]),
            ("experiments", ["Similar images", "Search by meaning", "Use in library search", "Similarity threshold"])
        ] {
            let image = try render(pane: pane, model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
            let text = try recognize(image)
            for control in controls {
                precondition(has(text, control), "Missing \(control) in \(text)")
            }
        }

        let providers = try render(pane: "acp", model: model, defaults: defaults)
        let providerText = try recognize(providers)
        precondition(["Codex", "Claude Code", "Antigravity"].allSatisfy { has(providerText, $0) }, "\(providerText)")
        let mcp = try render(pane: "agents", model: model, defaults: defaults, size: CGSize(width: 660, height: 660))
        let strings = try recognize(mcp)
        let header = try recognize(mcp, region: CGRect(x: 0.23, y: 0.92, width: 0.77, height: 0.08))
        precondition(has(header, "Providers"), "\(header)")
        let controls = ["Assistant", "Codex", "Try a prompt", "Manual setup", "Test connection", "Access",
                        "Add", "Create captures and comments", "Organize", "Move to Trash", "Recoverable until you empty Trash", "Advanced"]
        for control in controls {
            precondition(has(strings, control), "Missing \(control) in \(strings)")
        }
        let detail = try recognize(mcp, region: CGRect(x: 0.23, y: 0, width: 0.77, height: 1))
        let assistant = detail.firstIndex { $0 == "Assistant" }!
        let access = detail.firstIndex { $0.localizedCaseInsensitiveContains("Library access") }!
        let advanced = detail.firstIndex { $0.localizedCaseInsensitiveContains("Advanced") }!
        precondition(assistant < access && access < advanced, "\(detail)")
        precondition(!has(strings, "Library folder"))
        precondition(!has(strings, "Allow CLI and MCP search by meaning"))

        // Crop past the sidebar symbols so OCR tests the actual rendered labels.
        let sidebar = try recognize(mcp, region: CGRect(x: 0.052, y: 0, width: 0.20, height: 1))
            .map { $0.trimmingCharacters(in: CharacterSet.alphanumerics.inverted) }
        for pair in zip(rows, rows.dropFirst()) {
            let first = sidebar.firstIndex(of: pair.0)
            let second = sidebar.firstIndex(of: pair.1)
            precondition(first != nil && second != nil && first! < second!, "\(sidebar)")
        }

        let returned = try render(pane: "general", model: model, defaults: defaults)
        let returnedText = try recognize(returned)
        precondition(has(returnedText, "Show Library count"))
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
        print("General → MCP → General routing passed. MCP render OCR:")
        print(strings.joined(separator: " | "))
    }

    @MainActor
    private static func render(pane: String, model: LibraryModel, defaults: UserDefaults,
                               size: CGSize = CGSize(width: 820, height: 700)) throws -> Data {
        defaults.set(pane, forKey: "settingsPane")
        let rect = CGRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: ScrollableSettings(model: model)
            .defaultAppStorage(defaults).environment(\.colorScheme, .light)
            .background(Color(nsColor: .windowBackgroundColor)))
        host.sizingOptions = []
        host.safeAreaRegions = []
        host.frame = rect
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: true)
        window.appearance = NSAppearance(named: .aqua)
        window.contentView = host
        // The window stays unordered. Run the local view lifecycle before drawing its backing view.
        for _ in 0..<5 {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))
            host.layoutSubtreeIfNeeded()
        }
        // Keep the raster size independent of the current monitor's backing scale.
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0) else {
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
        request.recognitionLanguages = ["en-US"]
        request.minimumTextHeight = 0.008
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
