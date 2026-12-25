import CryptoKit
import Darwin
import SwiftUI

@MainActor
final class SimilarityModel: ObservableObject {
    enum State: Equatable {
        case idle, downloading(Int64), preparing, ready, failed
    }

    private struct Weight: Sendable {
        let name: String
        let size: Int64
        let hash: String

        var url: URL {
            URL(string: "https://huggingface.co/ggml-org/embeddinggemma-2-GGUF/resolve/6ea3e3a309d12a4779cfda98b8c19800d2d5da71/\(name)?download=true")!
        }
    }

    static let shared = SimilarityModel()
    private nonisolated static let weights = [
        Weight(name: "embeddinggemma-2-Q8_0.gguf", size: 309_855_456,
               hash: "2188ac1deca4b77dffefd603c2776a9d76d9d74ec01841392982ebb840b09135"),
        Weight(name: "mmproj-embeddinggemma-2-Q8_0.gguf", size: 554_821_056,
               hash: "0531309472a6bc6f4b146c3736eee7795ec9db1903c25490d3c937490cef6dd8")
    ]
    nonisolated static let size = weights.reduce(Int64(0)) { $0 + $1.size }
    nonisolated static let dimensions = 768

    @Published private(set) var state = State.idle
    private(set) var model: EmbeddingGemmaProcess?
    private let cacheRoot: URL
    private let executable: URL?
    private var task: Task<Void, Never>?
    private var requestID: UUID?

    init(cacheRoot: URL = URL.cachesDirectory.appendingPathComponent("Scrollable/Models/EmbeddingGemma2-Q8-r1"),
         executable: URL? = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/scrollable-embed")) {
        self.cacheRoot = cacheRoot
        self.executable = executable
    }

    var supportsEmbeddings: Bool {
        #if arch(arm64)
        executable.map { FileManager.default.isExecutableFile(atPath: $0.path) } ?? false
        #else
        false
        #endif
    }

    // Presence is a hint. Preparation verifies both files before launching the helper.
    var filesPresent: Bool {
        Self.weights.allSatisfy { weight in
            let file = cacheRoot.appendingPathComponent(weight.name)
            return (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) == Int(weight.size)
        }
    }

    // Saved searches may reuse a local model, but must never trigger a download.
    func cachedModel() async -> EmbeddingGemmaProcess? {
        if let model { return model }
        guard !Task.isCancelled, supportsEmbeddings, filesPresent else { return nil }
        if state == .idle { start(allowDownload: false) }
        if state == .preparing { await task?.value }
        return model
    }

    func start() { start(allowDownload: true) }

    private func start(allowDownload: Bool) {
        guard task == nil, state != .ready else { return }
        #if arch(x86_64)
        state = .ready
        #else
        guard let executable, FileManager.default.isExecutableFile(atPath: executable.path) else {
            state = .ready
            return
        }
        let id = UUID()
        requestID = id
        state = .preparing
        task = Task { [self] in
            defer { if requestID == id { task = nil } }
            do {
                if allowDownload {
                    try FileManager.default.createDirectory(at: cacheRoot, withIntermediateDirectories: true,
                                                            attributes: [.posixPermissions: 0o700])
                }
                var completed: Int64 = 0
                var assets: [URL] = []
                for weight in Self.weights {
                    let destination = cacheRoot.appendingPathComponent(weight.name)
                    try Task.checkCancellation()
                    if try await !Self.verified(destination, size: weight.size, hash: weight.hash) {
                        try Task.checkCancellation()
                        guard allowDownload else { throw CocoaError(.fileReadCorruptFile) }
                        let partial = cacheRoot.appendingPathComponent(".\(id)-\(weight.name)")
                        defer { try? FileManager.default.removeItem(at: partial) }
                        let offset = completed
                        state = .downloading(offset)
                        try await Self.download(weight, to: partial) { count in
                            guard self.requestID == id, case .downloading = self.state else { return }
                            self.state = .downloading(offset + count)
                        }
                        try Task.checkCancellation()
                        if FileManager.default.fileExists(atPath: destination.path) {
                            _ = try FileManager.default.replaceItemAt(destination, withItemAt: partial)
                        } else {
                            try FileManager.default.moveItem(at: partial, to: destination)
                        }
                    }
                    completed += weight.size
                    assets.append(destination)
                }
                try Task.checkCancellation()
                state = .preparing
                let runner = EmbeddingGemmaProcess(executable: executable, weights: assets)
                try await runner.prepare()
                try Task.checkCancellation()
                model = runner
                state = .ready
            } catch {
                guard !Task.isCancelled, requestID == id else { return }
                state = .failed
            }
        }
        #endif
    }

    func cancel() {
        guard let task else { return }
        requestID = nil
        task.cancel()
        self.task = nil
        state = .idle
    }

    // Stream cached weights once before opening them. Size alone cannot detect a damaged download.
    nonisolated static func verified(_ url: URL, size: Int64, hash: String) async throws -> Bool {
        try Task.checkCancellation()
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        if descriptor == -1 && errno == ENOENT { return false }
        guard descriptor >= 0 else { throw CocoaError(.fileReadUnknown) }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
            throw CocoaError(.fileReadUnsupportedScheme)
        }
        guard info.st_size == size else { return false }
        var digest = SHA256()
        var total: Int64 = 0
        while let chunk = try file.read(upToCount: 2 * 1024 * 1024), !chunk.isEmpty {
            try Task.checkCancellation()
            total += Int64(chunk.count)
            guard total <= size else { return false }
            digest.update(data: chunk)
        }
        return total == size && digest.finalize().map { String(format: "%02x", $0) }.joined() == hash
    }

    private nonisolated static func download(_ weight: Weight, to destination: URL,
                                            report: @MainActor (Int64) -> Void) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 900
        let session = URLSession(configuration: configuration, delegate: ModelRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(from: weight.url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.expectedContentLength < 0 || response.expectedContentLength == weight.size else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard FileManager.default.createFile(atPath: destination.path, contents: nil,
                                             attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        let file = try FileHandle(forWritingTo: destination)
        defer { try? file.close() }
        let chunkSize = 2 * 1024 * 1024
        var chunk = Data(capacity: chunkSize)
        var total: Int64 = 0
        var digest = SHA256()
        for try await byte in stream {
            guard total < weight.size else { throw CocoaError(.fileReadCorruptFile) }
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
        guard total == weight.size else { throw CocoaError(.fileReadCorruptFile) }
        digest.update(data: chunk)
        guard digest.finalize().map({ String(format: "%02x", $0) }).joined() == weight.hash else {
            throw CocoaError(.fileReadCorruptFile)
        }
        try file.write(contentsOf: chunk)
        await report(weight.size)
    }

    private final class ModelRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            let url = request.url
            let host = url?.host ?? ""
            let allowed = host == "huggingface.co" || host.hasSuffix(".aws.cdn.hf.co") || host.hasSuffix(".xethub.hf.co")
            completionHandler(allowed && url?.scheme == "https" && url?.user == nil && url?.password == nil
                && url?.port == nil ? request : nil)
        }
    }
}

actor EmbeddingGemmaProcess {
    private let executable: URL
    private let weights: [URL]
    private var session: Session?

    init(executable: URL, weights: [URL]) {
        self.executable = executable
        self.weights = weights
    }

    func prepare() throws {
        if session?.process.isRunning == true { return }
        let active = try Session(executable: executable, weights: weights)
        let ready = try active.read(Ready.self, timeout: 30)
        guard ready.ready, ready.dimensions == SimilarityModel.dimensions else {
            throw CocoaError(.fileReadCorruptFile)
        }
        session = active
    }

    func embeddings(_ images: [Data]) throws -> [[Float]] {
        try Task.checkCancellation()
        guard (1...8).contains(images.count) else { throw CocoaError(.fileReadCorruptFile) }
        try prepare()
        guard let session else { throw CocoaError(.executableLoad) }
        do {
            var bytes = try JSONEncoder().encode(Request(images: images.map { $0.base64EncodedString() }))
            bytes.append(0x0A)
            try session.input.write(contentsOf: bytes)
            let response = try session.read(Response.self, timeout: 15)
            guard let vectors = response.embeddings, vectors.count == images.count,
                  vectors.allSatisfy(Self.valid) else { throw CocoaError(.fileReadCorruptFile) }
            return vectors
        } catch {
            self.session = nil
            throw error
        }
    }

    nonisolated static func valid(_ vector: [Float]) -> Bool {
        vector.count == SimilarityModel.dimensions && vector.allSatisfy(\.isFinite)
    }

    nonisolated static func normalized(_ vector: [Float]) -> [Float]? {
        guard valid(vector) else { return nil }
        let length = sqrt(vector.reduce(0.0) { $0 + Double($1) * Double($1) })
        guard length.isFinite, length > 0 else { return nil }
        return vector.map { Float(Double($0) / length) }
    }

    private struct Request: Encodable { let images: [String] }
    private struct Ready: Decodable { let ready: Bool; let dimensions: Int }
    private struct Response: Decodable { let embeddings: [[Float]]? }

    private final class Session {
        let process = Process()
        let input: FileHandle
        private let output: FileHandle
        private var buffer = Data()

        init(executable: URL, weights: [URL]) throws {
            let stdin = Pipe(), stdout = Pipe()
            input = stdin.fileHandleForWriting
            output = stdout.fileHandleForReading
            guard fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1) != -1 else {
                throw CocoaError(.fileWriteUnknown)
            }
            process.standardInput = stdin
            process.standardOutput = stdout
            process.standardError = FileHandle.nullDevice
            process.executableURL = executable
            process.arguments = weights.map(\.path)
            try process.run()
        }

        deinit {
            try? input.close()
            try? output.close()
            if process.isRunning { process.terminate() }
        }

        func read<T: Decodable>(_ type: T.Type, timeout: TimeInterval) throws -> T {
            let deadline = ProcessInfo.processInfo.systemUptime + timeout
            var bytes = [UInt8](repeating: 0, count: 8192)
            while buffer.count < 128 * 1024 {
                if let end = buffer.firstIndex(of: 0x0A) {
                    let result = try JSONDecoder().decode(type, from: buffer.prefix(upTo: end))
                    buffer.removeSubrange(...end)
                    return result
                }
                try Task.checkCancellation()
                var descriptor = pollfd(fd: output.fileDescriptor, events: Int16(POLLIN), revents: 0)
                let remaining = deadline - ProcessInfo.processInfo.systemUptime
                guard remaining > 0 else { throw CocoaError(.fileReadUnknown) }
                let status = poll(&descriptor, 1, Int32(min(250, remaining * 1000)))
                if status == 0 || (status < 0 && errno == EINTR) { continue }
                guard status > 0 else { throw CocoaError(.fileReadUnknown) }
                let count = Darwin.read(output.fileDescriptor, &bytes, bytes.count)
                guard count > 0 else { throw CocoaError(.fileReadCorruptFile) }
                buffer.append(contentsOf: bytes.prefix(count))
            }
            throw CocoaError(.fileReadCorruptFile)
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
                Button("Use Built-In Similarity", action: useBuiltIn).buttonStyle(.plain)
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
