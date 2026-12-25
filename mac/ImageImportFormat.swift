import Foundation
import SwiftUI

enum ImageImportFormat: String, CaseIterable {
    case original, high, balanced, small

    static let preference = "imageImportFormat"
    static var current: Self {
        UserDefaults.standard.string(forKey: preference).flatMap(Self.init(rawValue:)) ?? .original
    }

    struct Prepared {
        let file: URL
        let cleanup: URL?
    }

    // Cleanup is the temporary directory holding a smaller file. Nil means use the original.
    static func prepare(_ file: URL, format: Self, vault: URL) async -> Prepared {
        guard format != .original else { return Prepared(file: file, cleanup: nil) }
        struct Response: Decodable {
            let file: String
            let applied: String
            let cleanup_directory: String?
        }
        guard let data = try? await VaultRPC.call(
            "prepare_import_storage",
            ["file": file.path, "storage": format.rawValue],
            vault: vault
        ), let response = try? JSONDecoder().decode(Response.self, from: data),
              response.applied == "compressed" else {
            return Prepared(file: file, cleanup: nil)
        }
        return Prepared(
            file: URL(fileURLWithPath: response.file),
            cleanup: response.cleanup_directory.map { URL(fileURLWithPath: $0, isDirectory: true) }
        )
    }

    static func validFilename(_ name: String) -> String? {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              name.utf8.count <= 1024, name != ".", name != "..",
              name.rangeOfCharacter(from: CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "/\\"))) == nil
        else { return nil }
        return name
    }
}

struct ImageImportFormatSetting: View {
    @AppStorage(ImageImportFormat.preference) private var format = ImageImportFormat.original

    var body: some View {
        HStack {
            Text("Imported file storage")
            Spacer()
            Picker("Imported file storage", selection: $format) {
                Text("Keep Original").tag(ImageImportFormat.original)
                Text("High Quality").tag(ImageImportFormat.high)
                Text("Balanced").tag(ImageImportFormat.balanced)
                Text("Smaller").tag(ImageImportFormat.small)
            }.labelsHidden().fixedSize()
        }.frame(minHeight: 42)
        Text("Compatible PNGs can be saved as JPEG. Other media require FFmpeg. Palette keeps the original format if conversion fails or saves no space.")
            .padding(.bottom, 9).font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
