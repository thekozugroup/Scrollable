import Foundation

enum LibraryClipboard {
    static func markdown(_ captures: [Capture], space: String? = nil) -> String {
        let content = captures.map { capture in
            let encodedID = capture.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? capture.id
            var lines = [
                "## \(capture.title.components(separatedBy: .newlines).joined(separator: " "))",
                "",
                "Capture: scrollable://open/\(encodedID)",
                "Preference: \(capture.preference)"
            ]
            if let attribution = capture.attribution, !attribution.isEmpty { lines.append("Attribution: \(attribution)") }
            if let url = capture.url, !url.isEmpty { lines.append("Source: \(url)") }
            if let file = capture.file {
                lines.append("Attachment: \(URL(fileURLWithPath: file).lastPathComponent)")
            }
            if !capture.tags.isEmpty { lines.append("Tags: \(capture.tags.joined(separator: ", "))") }
            if !capture.body.isEmpty { lines += ["", capture.body] }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n---\n\n")
        return space.map { "# \($0.components(separatedBy: .newlines).joined(separator: " "))\n\n" + content } ?? content
    }

    static func webURL(_ text: String) -> URL? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let url = URL(string: value), ContentExtraction.isWebURL(url)
        else { return nil }
        return url
    }
}
