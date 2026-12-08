import CoreML
import CryptoKit
import SwiftUI
import Vision

@MainActor
final class SimilarityModel: ObservableObject {
    enum State: Equatable {
        case idle, downloading(Int64), preparing, ready, failed
    }

    static let shared = SimilarityModel()
    nonisolated static let size: Int64 = 170_926_288
    private nonisolated static let url = URL(string: "https://huggingface.co/nodevorg/siglip2-base-patch16-256-coreml/resolve/bb17c8bd6db2961640e0a5551fd8e34171f47082/ImageEncoder.mlpackage.zip?download=true")!
    private nonisolated static let hash = "406938456c8f8e91f01632cb74131fdfb993064d8d0bc8f6fbbd142709f1ba66"

    @Published private(set) var state = State.idle
    private(set) var model: VNCoreMLModel?
    private let compiled: URL
    private var task: Task<Void, Never>?
    private var requestID: UUID?

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/Models")) {
        compiled = cacheRoot.appendingPathComponent("SigLIP2-base-patch16-256-r1.mlmodelc")
    }

    func start() {
        guard task == nil, state != .ready else { return }
        guard #available(macOS 15, *) else {
            state = .ready
            return
        }
        let id = UUID()
        requestID = id
        state = .preparing
        task = Task { [self] in
            defer { if requestID == id { task = nil } }
            do {
                if FileManager.default.fileExists(atPath: compiled.path),
                   let cached = try? await Self.load(compiled) {
                    try Task.checkCancellation()
                    model = cached
                    state = .ready
                    return
                }
                state = .downloading(0)
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ScrollableModel-\(id)", isDirectory: true)
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
                defer { try? FileManager.default.removeItem(at: folder) }
                try await Self.download(to: folder.appendingPathComponent("image-encoder.zip")) { count in
                    guard self.requestID == id, case .downloading = self.state else { return }
                    self.state = .downloading(count)
                }
                try Task.checkCancellation()
                state = .preparing
                let loaded = try await Self.prepare(from: folder, compiled: compiled)
                try Task.checkCancellation()
                model = loaded
                state = .ready
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                state = .failed
            }
        }
    }

    func cancel() {
        guard let task else { return }
        requestID = nil
        task.cancel()
        self.task = nil
        state = .idle
    }

    nonisolated static func embedding(_ image: CGImage, using model: VNCoreMLModel) throws -> [Float] {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let result = request.results?.compactMap({ $0 as? VNCoreMLFeatureValueObservation })
            .first(where: { $0.featureName == "image_embedding" }),
              let vector = result.featureValue.multiArrayValue, vector.count == 768 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let values = (0..<vector.count).map { vector[$0].floatValue }
        guard values.allSatisfy(\.isFinite) else { throw CocoaError(.fileReadCorruptFile) }
        return values
    }

    private nonisolated static func load(_ file: URL) async throws -> VNCoreMLModel {
        let config = MLModelConfiguration()
        config.computeUnits = .cpuAndNeuralEngine
        return try await VNCoreMLModel(for: MLModel.load(contentsOf: file, configuration: config))
    }

    private nonisolated static func download(to archive: URL, report: @MainActor (Int64) -> Void) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 300
        let session = URLSession(configuration: configuration, delegate: ModelRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(from: Self.url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength < 0 || response.expectedContentLength == Self.size else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard FileManager.default.createFile(atPath: archive.path, contents: nil,
                                             attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = try FileHandle(forWritingTo: archive)
        defer { try? file.close() }
        let chunkSize = 512 * 1024
        var chunk = Data(capacity: chunkSize)
        var total: Int64 = 0
        var digest = SHA256()
        for try await byte in stream {
            guard total < Self.size else { throw CocoaError(.fileReadCorruptFile) }
            total += 1
            chunk.append(byte)
            if chunk.count == chunkSize {
                try Task.checkCancellation()
                try file.write(contentsOf: chunk)
                digest.update(data: chunk)
                chunk.removeAll(keepingCapacity: true)
                await report(total)
            }
        }
        guard total == Self.size else { throw CocoaError(.fileReadCorruptFile) }
        digest.update(data: chunk)
        guard digest.finalize().map({ String(format: "%02x", $0) }).joined() == Self.hash else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try file.write(contentsOf: chunk)
        await report(Self.size)
    }

    private nonisolated static func prepare(from folder: URL, compiled: URL) async throws -> VNCoreMLModel {
        let files = FileManager.default
        let source = folder.appendingPathComponent("ImageEncoder.mlpackage", isDirectory: true)
        let archive = folder.appendingPathComponent("image-encoder.zip")
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        unzip.arguments = ["-qq", archive.path, "ImageEncoder.mlpackage/*", "-d", folder.path]
        unzip.standardOutput = FileHandle.nullDevice
        unzip.standardError = FileHandle.nullDevice
        try unzip.run()
        unzip.waitUntilExit()
        guard unzip.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
        try Task.checkCancellation()
        let staging = try await MLModel.compileModel(at: source)
        defer { try? files.removeItem(at: staging) }
        try Task.checkCancellation()
        try files.createDirectory(at: compiled.deletingLastPathComponent(), withIntermediateDirectories: true)
        if files.fileExists(atPath: compiled.path) {
            _ = try files.replaceItemAt(compiled, withItemAt: staging)
        } else {
            try files.moveItem(at: staging, to: compiled)
        }
        return try await load(compiled)
    }

    private final class ModelRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            let url = request.url
            let host = url?.host ?? ""
            let allowed = host == "huggingface.co" || host == "us.aws.cdn.hf.co" || host.hasSuffix(".xethub.hf.co")
            completionHandler(allowed && url?.scheme == "https" && url?.user == nil && url?.password == nil
                && url?.port == nil ? request : nil)
        }
    }
}

struct SimilarityModelStatus: View {
    let state: SimilarityModel.State
    let cancel: () -> Void
    let retry: () -> Void
    let useBuiltIn: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "square.3.layers.3d").font(.system(size: 24)).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            switch state {
            case .downloading(let bytes):
                Text("Downloading the model").font(.headline)
                Text("Similar captures appear once the model is ready.").foregroundStyle(.secondary)
                ProgressView(value: Double(bytes), total: Double(SimilarityModel.size))
                    .frame(maxWidth: 210)
                    .accessibilityLabel("Model download")
                Text("\(megabytes(bytes)) of \(megabytes(SimilarityModel.size)) MB")
                    .monospacedDigit().foregroundStyle(.secondary)
                Button("Cancel", action: cancel)
            case .preparing:
                Text("Preparing the model").font(.headline)
                ProgressView().controlSize(.small)
                Button("Cancel", action: cancel)
            case .failed:
                Text("Could not prepare the model").font(.headline)
                Button("Retry", action: retry)
                Button("Use Built-In Similarity", action: useBuiltIn).buttonStyle(.plain)
            case .idle, .ready:
                Button("Find Similar Images", action: retry)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 20)
    }

    private func megabytes(_ bytes: Int64) -> String {
        (Double(bytes) / 1_000_000).formatted(.number.precision(.fractionLength(1)))
    }
}
