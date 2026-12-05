import AppKit
import CryptoKit
import SwiftUI
import Vision

@main
enum OnboardingFinalFixture {
    @MainActor static func main() async throws {
        let args = CommandLine.arguments
        precondition(args.count == 3 || args.count == 4)
        precondition(NSApplication.shared.setActivationPolicy(.prohibited))

        let work = URL(fileURLWithPath: args[1], isDirectory: true)
        let model = LibraryModel()
        let vault = model.vault
        precondition(vault.deletingLastPathComponent().path == work.path)

        let blocked = work.appendingPathComponent("Blocked folder")
        try Data("file instead of directory".utf8).write(to: blocked)
        let receipt = ReceiptSelection(ids: ["first-photo", "last-photo"], library: model.spaceDragLibrary,
                                       destination: nil, space: nil)
        model.incomingReceipt = receipt
        var completed = false
        do {
            try await WelcomeLibraryOpening.open(blocked, model: model, from: model.spaceDragLibrary) { completed = true }
            preconditionFailure("A regular file cannot be opened as a vault")
        } catch {
            precondition(!completed && model.vault == vault && model.incomingReceipt == receipt)
        }

        let bounds = CGRect(x: 0, y: 0, width: 820, height: 580)
        let host = NSHostingView(rootView: WelcomeView(model: model, startAtFinish: true) {}
            .environment(\.colorScheme, .light))
        let panel = NSPanel(contentRect: bounds, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        panel.appearance = NSAppearance(named: .aqua)
        panel.contentView = host
        host.frame = bounds
        defer { panel.contentView = nil }
        for _ in 0..<5 {
            try await Task.sleep(for: .milliseconds(20))
            host.layoutSubtreeIfNeeded()
        }
        precondition(!panel.isVisible && !panel.isKeyWindow && host.bounds.size == bounds.size)
        let bitmap = host.bitmapImageRepForCachingDisplay(in: bounds)!
        host.cacheDisplay(in: bounds, to: bitmap)
        let png = bitmap.representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: args[2]))

        let candidate = try measure(png, name: "candidate")
        let open = candidate.first { $0.text.lowercased() == "open library" }!
        let change = candidate.first { $0.text.localizedCaseInsensitiveContains("Change folder") }!
        precondition(abs(open.x - 675) < 8 && abs(open.y - 494) < 8)
        precondition(abs(change.x - open.x) < 8 && abs(open.y - change.y - 47) < 8)
        precondition(candidate.contains { $0.text.localizedCaseInsensitiveContains("Synthetic Library") })
        precondition(!candidate.contains { $0.text.localizedCaseInsensitiveContains("Ready on this Mac") })
        if args.count == 4 {
            let reference = try measure(Data(contentsOf: URL(fileURLWithPath: args[3])), name: "reference")
            let start = reference.first { $0.text.lowercased() == "start using resurf" }!
            precondition(abs(open.x - start.x) < 8 && abs(open.y - start.y) < 8)
            print(String(format: "finish action center delta x=%.1f y=%.1f", open.x - start.x, open.y - start.y))
        }

        try await WelcomeLibraryOpening.open(vault, model: model, from: model.spaceDragLibrary) {
            completed = true
            precondition(model.incomingReceipt == ReceiptSelection(ids: receipt.ids, library: model.spaceDragLibrary,
                                                                    destination: nil, space: nil))
        }
        precondition(completed && model.vault == vault)
        precondition(model.spaceDragLibrary != receipt.library)
        let otherVault = work.appendingPathComponent("Other Synthetic Library", isDirectory: true)
        try await WelcomeLibraryOpening.open(otherVault, model: model, from: model.spaceDragLibrary) {
            precondition(model.incomingReceipt == nil && model.vault == otherVault)
        }
        let newerVault = work.appendingPathComponent("Newer Synthetic Library", isDirectory: true)
        let library = model.spaceDragLibrary
        let opened = try await WelcomeLibraryOpening.open(vault, model: model, from: library, validate: { target in
            precondition(target == vault)
            try model.switchVault(newerVault)
            _ = try await VaultRPC.call("list", ["limit": 1], vault: target)
        }) {
            preconditionFailure("A stale open must not complete onboarding")
        }
        precondition(!opened && model.vault == newerVault)
        precondition(UserDefaults.standard.string(forKey: "libraryPath") == newerVault.path)
        let started = try await WelcomeLibraryOpening.open(vault, model: model, from: library, validate: { _ in
            preconditionFailure("A stale open must not start validation")
        }) {
            preconditionFailure("A stale open must not complete onboarding")
        }
        precondition(!started)
        print("Opening a valid synthetic vault completed; opening a regular file did not.")
        print("Onboarding retained the batch receipt in the same vault and discarded it when changing vaults.")
        print("A library selected during validation stayed active and onboarding did not complete.")
    }

    private struct Label {
        let text: String
        let x: CGFloat
        let y: CGFloat
    }

    private static func measure(_ data: Data, name: String) throws -> [Label] {
        let bitmap = NSBitmapImageRep(data: data)!
        precondition([820, 1640].contains(bitmap.pixelsWide))
        precondition(bitmap.pixelsWide * 580 == bitmap.pixelsHigh * 820)
        print("\(name) \(bitmap.pixelsWide) × \(bitmap.pixelsHigh) sha256 \(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())")
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        try VNImageRequestHandler(data: data).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            let rect = observation.boundingBox
            let label = Label(text: text, x: rect.midX * 820, y: (1 - rect.midY) * 580)
            print(String(format: "  x=%.1f y=%.1f %@", label.x, label.y, label.text))
            return label
        }
    }
}
