import AppKit

@main
enum ScreenshotSourceFixture {
    @MainActor static func main() {
        let sample = "https://example.test/board?item=10#detail"
        precondition(ScreenshotSource.webURL("  " + sample + "\n")?.absoluteString == sample)
        for text in ["", "   ", "Untitled", "file:///tmp/page.html", "chrome://settings",
                     "javascript:void(0)", "https://user:pass@example.test/private", "https:///path"] {
            precondition(ScreenshotSource.webURL(text) == nil)
        }
        precondition(ScreenshotSource.isBrowser("com.apple.Safari", defaultID: nil))
        precondition(ScreenshotSource.isBrowser("org.example.TestBrowser", defaultID: "org.example.TestBrowser"))
        precondition(!ScreenshotSource.isBrowser("com.apple.TextEdit", defaultID: "com.apple.Safari"))
        print("Screenshot source accepts public web addresses and recognized or default browsers.")
    }
}
