import Darwin
import Foundation
import GemmaEmbed
import ImageIO
import UniformTypeIdentifiers

@main
struct ScrollableEmbed {
    private static let dimensions = 768
    private static let maxImages = 8
    private static let maxImageBytes = 2 * 1_024 * 1_024
    // Eight base64 images, with room for padding and JSON delimiters.
    private static let maxRequestBytes = 24 * 1_024 * 1_024

    private struct Request: Decodable { let images: [String] }
    private struct Ready: Encodable {
        let ready = true
        let dimensions: Int
    }
    private struct Result: Encodable { let embeddings: [[Float]] }
    private struct Failure: Encodable { let error: String }

    static func main() async {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            FileHandle.standardError.write(Data("Usage: scrollable-embed MAIN_GGUF MMPROJ_GGUF\n".utf8))
            exit(64)
        }
        // The library's optional tracing writes to stdout, which is reserved for responses.
        unsetenv("GEMMA_EMBED_TRACE")
        do {
            let model = try await EmbeddingModel.load(
                from: URL(fileURLWithPath: arguments[1]),
                options: LoadOptions(imageEncoder: URL(fileURLWithPath: arguments[2]))
            )
            try write(Ready(dimensions: dimensions))
            try await serve(model)
        } catch {
            FileHandle.standardError.write(Data("scrollable-embed: \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }

    private static func serve(_ model: EmbeddingModel) async throws {
        var pending = Data()
        var oversized = false
        while true {
            let chunk = FileHandle.standardInput.availableData
            guard !chunk.isEmpty else { return }
            var start = chunk.startIndex
            while start < chunk.endIndex {
                let newline = chunk[start...].firstIndex(of: 0x0A)
                let end = newline ?? chunk.endIndex
                if !oversized {
                    if pending.count + end - start > maxRequestBytes {
                        pending = Data()
                        oversized = true
                    } else {
                        pending.append(contentsOf: chunk[start..<end])
                    }
                }
                guard let newline else { break }
                if oversized {
                    try write(Failure(error: "Request exceeds 24 MiB."))
                } else {
                    try await respond(to: pending, with: model)
                }
                pending = Data()
                oversized = false
                start = chunk.index(after: newline)
            }
        }
    }

    private static func respond(to line: Data, with model: EmbeddingModel) async throws {
        guard let request = try? JSONDecoder().decode(Request.self, from: line) else {
            try write(Failure(error: "Expected a JSON object with an images array of base64 strings."))
            return
        }
        guard (1...maxImages).contains(request.images.count) else {
            try write(Failure(error: "Send one to eight images per request."))
            return
        }
        let inputs = request.images.compactMap { encoded -> ImageInput? in
            guard let data = Data(base64Encoded: encoded), data.count <= maxImageBytes,
                  let source = CGImageSourceCreateWithData(data as CFData, nil),
                  let type = CGImageSourceGetType(source),
                  type == UTType.jpeg.identifier as CFString || type == UTType.png.identifier as CFString,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int,
                  (1...4_096).contains(width), (1...4_096).contains(height) else {
                return nil
            }
            return .data(data)
        }
        guard inputs.count == request.images.count else {
            try write(Failure(error: "Each image must be a base64 JPEG or PNG up to 2 MiB and 4096 px per side."))
            return
        }

        let vectors: [[Float]]
        do {
            vectors = try await model.embed(
                images: inputs,
                options: ImageEmbedOptions(dimensions: dimensions, maxImageTokens: 256, batchSize: 1)
            ).map(\.vector)
        } catch {
            try write(Failure(error: error.localizedDescription))
            return
        }
        guard vectors.count == inputs.count, vectors.allSatisfy({
            $0.count == dimensions && $0.allSatisfy(\.isFinite)
        }) else {
            try write(Failure(error: "The model returned invalid embeddings."))
            return
        }
        try write(Result(embeddings: vectors))
    }

    private static func write(_ response: some Encodable) throws {
        var data = try JSONEncoder().encode(response)
        data.append(0x0A)
        try FileHandle.standardOutput.write(contentsOf: data)
    }
}
