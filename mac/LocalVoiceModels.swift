import CryptoKit
import Foundation
import SwiftUI

enum LocalVoiceModel: String, CaseIterable, Identifiable, Sendable {
    static let preference = "voice.localModel"
    static let languagePreference = "voice.localModelLanguage"
    static let legacyPreference = "voice.locale"
    private static let weightsRevision = "5359861c739e955e79d9a303bcbc70fb988958b1"

    case tinyEnglish, baseEnglish, smallEnglish, baseMultilingual, appleSpeech

    var id: Self { self }

    var title: String {
        switch self {
        case .tinyEnglish: "Tiny English"
        case .baseEnglish: "Base English"
        case .smallEnglish: "Small English"
        case .baseMultilingual: "Base multilingual"
        case .appleSpeech: "macOS Speech Recognition"
        }
    }

    struct Weights: Sendable {
        let filename: String
        let bytes: Int64
        let sha256: String

        var url: URL {
            URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/\(LocalVoiceModel.weightsRevision)/\(filename)")!
        }

        var menuSize: String { "\(Int((Double(bytes) / 1_048_576).rounded())) MB" }
    }

    var weights: Weights? {
        switch self {
        case .tinyEnglish:
            Weights(filename: "ggml-tiny.en-q8_0.bin", bytes: 43_550_795,
                    sha256: "5bc2b3860aa151a4c6e7bb095e1fcce7cf12c7b020ca08dcec0c6d018bb7dd94")
        case .baseEnglish:
            Weights(filename: "ggml-base.en.bin", bytes: 147_964_211,
                    sha256: "a03779c86df3323075f5e796cb2ce5029f00ec8869eee3fdfb897afe36c6d002")
        case .smallEnglish:
            Weights(filename: "ggml-small.en.bin", bytes: 487_614_201,
                    sha256: "c6138d6d58ecc8322097e0f987c32f1be8bb0a18532a3f88f734d1bbf9c41e5d")
        case .baseMultilingual:
            Weights(filename: "ggml-base.bin", bytes: 147_951_465,
                    sha256: "60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe")
        case .appleSpeech:
            nil
        }
    }

    @MainActor static func selection(in defaults: UserDefaults = .standard) -> Self {
        if let value = defaults.string(forKey: preference).flatMap(Self.init(rawValue:)) { return value }
        return defaults.bool(forKey: VoiceTranscription.preference)
            || defaults.string(forKey: legacyPreference)?.isEmpty == false ? .appleSpeech : .baseEnglish
    }

    func language(_ selected: String) -> String {
        guard self == .baseMultilingual else { return "en" }
        return VoiceTranscriptionMode.cloudLanguages.contains(selected) ? selected : "auto"
    }
}

@MainActor
final class LocalVoiceModels: ObservableObject {
    static let shared = LocalVoiceModels()

    @Published private(set) var active: LocalVoiceModel?
    @Published private(set) var progress = 0.0
    @Published private(set) var failure: String?
    private var download: Task<Void, Never>?
    let directory: URL

    init(directory: URL = .applicationSupportDirectory.appendingPathComponent("Scrollable/VoiceModels", isDirectory: true)) {
        self.directory = directory
    }

    func installed(_ model: LocalVoiceModel) -> URL? {
        guard let weights = model.weights else { return nil }
        let path = directory.appendingPathComponent(weights.filename)
        guard let values = try? path.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]),
              values.isRegularFile == true, values.isSymbolicLink == false,
              let size = values.fileSize, Int64(size) == weights.bytes else { return nil }
        return path
    }

    func install(_ model: LocalVoiceModel) {
        guard active == nil, installed(model) == nil, let weights = model.weights else { return }
        active = model
        progress = 0
        failure = nil
        let directory = directory
        download = Task { [self] in
            defer { active = nil; download = nil }
            do {
                try await Self.download(weights, to: directory) { [weak self] fraction in
                    Task { @MainActor in
                        guard self?.active == model else { return }
                        self?.progress = fraction
                    }
                }
            } catch {
                if !Task.isCancelled { failure = "Could not download \(model.title). \(error.localizedDescription)" }
            }
        }
    }

    func cancel() { download?.cancel() }

    func remove(_ model: LocalVoiceModel) {
        guard let file = installed(model) else { return }
        failure = nil
        do {
            try FileManager.default.removeItem(at: file)
            objectWillChange.send()
        } catch {
            failure = "Could not remove \(model.title). \(error.localizedDescription)"
        }
    }

    nonisolated static func download(_ weights: LocalVoiceModel.Weights, to directory: URL,
                                     progress: @escaping @Sendable (Double) -> Void = { _ in }) async throws {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 1800
        let delegate = WeightDownload(size: weights.bytes, progress: progress)
        let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (file, response) = try await session.download(for: URLRequest(url: weights.url), delegate: delegate)
        defer { try? FileManager.default.removeItem(at: file) }
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw LibraryFailure("The model server did not return a file.")
        }
        try installVerified(file, weights: weights, in: directory)
    }

    nonisolated static func installVerified(_ file: URL, weights: LocalVoiceModel.Weights, in directory: URL) throws {
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var hash = SHA256()
        var length: Int64 = 0
        while let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            length += Int64(chunk.count)
            guard length <= weights.bytes else { throw LibraryFailure("The model size did not match.") }
            hash.update(data: chunk)
        }
        guard length == weights.bytes, hash.finalize().map({ String(format: "%02x", $0) }).joined() == weights.sha256
        else { throw LibraryFailure("The model checksum did not match.") }
        try Task.checkCancellation()
        let fs = FileManager.default
        try fs.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let staging = directory.appendingPathComponent(".download-\(UUID().uuidString)")
        defer { try? fs.removeItem(at: staging) }
        try fs.moveItem(at: file, to: staging)
        let target = directory.appendingPathComponent(weights.filename)
        try Task.checkCancellation()
        if fs.fileExists(atPath: target.path) {
            _ = try fs.replaceItemAt(target, withItemAt: staging)
        } else {
            try fs.moveItem(at: staging, to: target)
        }
    }
}

private final class WeightDownload: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let size: Int64
    private let progress: @Sendable (Double) -> Void
    private var lastPercent = -1

    init(size: Int64, progress: @escaping @Sendable (Double) -> Void) {
        self.size = size
        self.progress = progress
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {}

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesWritten <= size, totalBytesExpectedToWrite < 0 || totalBytesExpectedToWrite == size else {
            downloadTask.cancel()
            return
        }
        let percent = Int(100 * totalBytesWritten / size)
        if percent != lastPercent {
            lastPercent = percent
            progress(Double(percent) / 100)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        let url = request.url
        let host = url?.host()?.lowercased()
        let allowed = host == "huggingface.co" || host?.hasSuffix(".cdn.hf.co") == true
            || host?.hasSuffix(".hfusercontent.com") == true
        completionHandler(allowed && url?.scheme == "https" && url?.user == nil && url?.password == nil
                          && (url?.port == nil || url?.port == 443) ? request : nil)
    }
}
