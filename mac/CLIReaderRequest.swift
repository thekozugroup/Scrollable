import Foundation

struct CLIReaderRequest {
    let captureID: String
    let vault: URL
    private let token: String

    init?(_ url: URL) {
        guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              parts.scheme == "scrollable", parts.host == "capture-reader", parts.path.isEmpty,
              parts.port == nil, parts.user == nil, parts.password == nil, parts.fragment == nil,
              let items = parts.queryItems, items.count == 3,
              let id = items.first(where: { $0.name == "id" })?.value,
              !id.isEmpty, id.utf8.count <= 128,
              id.trimmingCharacters(in: .whitespacesAndNewlines) == id,
              id.rangeOfCharacter(from: CharacterSet(charactersIn: "/?#:").union(.controlCharacters)) == nil,
              let path = items.first(where: { $0.name == "vault" })?.value, path.hasPrefix("/"),
              !path.contains("\0"), path.utf8.count <= 4096,
              let token = items.first(where: { $0.name == "token" })?.value,
              token.utf8.count == 64, token.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
        else { return nil }
        captureID = id
        vault = URL(fileURLWithPath: path, isDirectory: true).resolvingSymlinksInPath()
        self.token = token
    }

    func matchesVault() -> Bool {
        let database = vault.appendingPathComponent("scrollable.sqlite3")
        guard let values = try? database.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
              values.isRegularFile == true, values.isSymbolicLink != true else { return false }
        return WidgetSnapshot.vaultToken(for: vault) == token
    }
}
