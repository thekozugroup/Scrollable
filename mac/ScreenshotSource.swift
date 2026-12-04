import AppKit
import ApplicationServices

enum ScreenshotSource {
    static func webURL(_ value: String) -> URL? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let url = URL(string: text), ContentExtraction.isWebURL(url) else { return nil }
        return url
    }

    @MainActor static func frontmost() -> URL? {
        guard let running = NSWorkspace.shared.frontmostApplication,
              let bundleID = running.bundleIdentifier,
              AXIsProcessTrusted() else { return nil }
        let defaultBrowser = NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!)
        guard isBrowser(bundleID, defaultID: defaultBrowser.flatMap { Bundle(url: $0)?.bundleIdentifier }) else { return nil }
        let app = AXUIElementCreateApplication(running.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let window = element(app, kAXFocusedWindowAttribute) else { return nil }
        for key in [kAXDocumentAttribute, kAXURLAttribute] {
            if let url = urlAttribute(window, key) { return url }
        }
        // Some browsers expose the URL on the focused page instead of its window.
        var node = element(app, kAXFocusedUIElementAttribute)
        var pageURL: URL?
        for _ in 0..<24 {
            guard let current = node else { break }
            if CFEqual(current, window) { return pageURL }
            if attribute(current, kAXRoleAttribute) as? String == "AXWebArea" {
                pageURL = urlAttribute(current, kAXURLAttribute)
            }
            node = element(current, kAXParentAttribute)
        }
        return nil
    }

    static func isBrowser(_ bundleID: String, defaultID: String?) -> Bool {
        let browsers = ["com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.google.Chrome",
                        "com.google.Chrome.beta", "com.google.Chrome.canary", "org.chromium.Chromium",
                        "org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition", "com.microsoft.edgemac",
                        "com.brave.Browser", "com.vivaldi.Vivaldi", "company.thebrowser.Browser"]
        return bundleID == defaultID || browsers.contains(bundleID)
    }

    private static func attribute(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(node, name as CFString, &value) == .success ? value : nil
    }

    private static func element(_ node: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(node, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func urlAttribute(_ node: AXUIElement, _ name: String) -> URL? {
        guard let value = attribute(node, name) else { return nil }
        if let url = value as? URL { return webURL(url.absoluteString) }
        return (value as? String).flatMap(webURL)
    }
}
