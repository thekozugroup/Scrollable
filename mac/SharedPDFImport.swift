import Foundation
import Darwin
import PDFKit

extension SharedAttachment {
    struct SaveResult { let id: String; let vault: URL; let reused: Bool }

    /// The app owns routing and the helper owns the receipt. The extension stages bytes only.
    @discardableResult
    func savePDF(to activeVault: URL, helper: URL = VaultRPC.helper) async throws -> SaveResult? {
        try await Task.detached(priority: .userInitiated) {
            let lock = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
            if lock < 0 && errno == ENOENT { return nil }
            guard lock >= 0 else { throw LibraryFailure("Could not open the pending PDF.") }
            defer { close(lock) }
            guard flock(lock, LOCK_EX) == 0 else { throw LibraryFailure("Could not lock the pending PDF.") }
            guard FileManager.default.fileExists(atPath: directory.path) else { return nil }
            let staged = try Self.resolve(id, in: directory.deletingLastPathComponent())
            guard staged.directPDF, Self.isPDF(staged.file),
                  let pdf = PDFDocument(url: staged.file), pdf.pageCount > 0 || pdf.isLocked else {
                throw LibraryFailure("The pending attachment is not a readable PDF.")
            }

            let route = directory.appendingPathComponent(".vault")
            if !FileManager.default.fileExists(atPath: route.path) {
                try Data(activeVault.standardizedFileURL.path.utf8).write(to: route, options: .atomic)
            }
            let target = try String(contentsOf: route, encoding: .utf8)
            guard target.hasPrefix("/") else { throw LibraryFailure("The pending PDF has no valid destination library.") }
            let retry = directory.appendingPathComponent(".retry")
            let attempt = (try? String(contentsOf: retry, encoding: .utf8)).flatMap(Int.init) ?? 0
            let token = "share-pdf-\(id.uuidString.lowercased())-\(attempt)"
            let request: [String: Any] = ["requestID": token, "items": [[
                "id": "pdf",
                "content": ["kind": "asset", "asset": [
                    "attachmentID": "pdf", "filename": staged.file.lastPathComponent, "mimeType": "application/pdf"
                ]],
                "metadata": ["title": staged.file.lastPathComponent]
            ]]]
            let requestFile = directory.appendingPathComponent(".request")
            let pathsFile = directory.appendingPathComponent(".paths")
            try JSONSerialization.data(withJSONObject: request).write(to: requestFile, options: .atomic)
            try JSONSerialization.data(withJSONObject: ["pdf": staged.file.path]).write(to: pathsFile, options: .atomic)

            let output = Pipe()
            let process = Process()
            process.executableURL = helper
            process.arguments = ["capture", "submit", "--vault", target, "--request", requestFile.path,
                                 "--attachment-paths", pathsFile.path, "--json"]
            process.environment = VaultRPC.captureEnvironment
            process.standardOutput = output
            process.standardError = FileHandle.nullDevice
            try process.run()
            let bytes = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let receipt = try? JSONDecoder().decode(PDFShareReceipt.self, from: bytes)
            if let item = receipt?.data?.items.first, item.state == "rejected", item.captureID == nil,
               item.failure?.retryable == true {
                // A definitive rejection committed no capture. An unknown outcome reuses its receipt token.
                try Data(String(attempt + 1).utf8).write(to: retry, options: .atomic)
            }
            guard process.terminationStatus == 0, let item = receipt?.data?.items.first,
                  let captureID = item.captureID, ["saved", "reused"].contains(item.state) else {
                throw LibraryFailure(receipt?.data?.items.first?.failure?.message
                    ?? receipt?.error?.message ?? "Could not save the shared PDF. Open Scrollable to retry.")
            }
            try discard()
            return SaveResult(id: captureID, vault: URL(fileURLWithPath: target).standardizedFileURL,
                              reused: item.state == "reused")
        }.value
    }
}

private struct PDFShareReceipt: Decodable {
    struct Failure: Decodable { let message: String; let retryable: Bool? }
    struct Item: Decodable { let state: String; let captureID: String?; let failure: Failure? }
    struct Payload: Decodable { let items: [Item] }
    let data: Payload?
    let error: Failure?
}
