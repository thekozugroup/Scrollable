import Foundation

@main
enum SafariCaptureFixture {
    static func main() {
        let url = SafariCaptureHandler.draftURL([
            "action": "openDraft", "url": "https://example.invalid/page?q=one%26two",
            "title": "A & B", "body": "Selected text #1"
        ])!
        let fields = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        precondition(url.scheme == "scrollable" && url.host == "capture")
        precondition(fields == [
            .init(name: "url", value: "https://example.invalid/page?q=one%26two"),
            .init(name: "title", value: "A & B"),
            .init(name: "body", value: "Selected text #1")
        ])
        for source in ["file:///tmp/file", "javascript:alert(1)", "https://user:pass@example.invalid", "https://"] {
            precondition(SafariCaptureHandler.draftURL(["action": "openDraft", "url": source]) == nil)
        }
        precondition(SafariCaptureHandler.draftURL(["action": "save", "url": "https://example.invalid"]) == nil)
        let image = "https://example.invalid/image.png"
        let imageDraft = SafariCaptureHandler.draftURL(["action": "openDraft", "url": image, "body": "Image note"])!
        let imageFields = URLComponents(url: imageDraft, resolvingAgainstBaseURL: false)?.queryItems
        precondition(imageDraft.host == "capture" && imageFields == [
            .init(name: "url", value: image), .init(name: "body", value: "Image note")
        ])
        let bundle = URL(fileURLWithPath: "/tmp/Scrollable.app/Contents/PlugIns/ScrollableSafari.appex")
        precondition(SafariCaptureHandler.containingApp(bundle)?.path == "/tmp/Scrollable.app")
        precondition(SafariCaptureHandler.containingApp(bundle.deletingLastPathComponent()) == nil)
        print("Safari native draft validation and containing-app routing passed")
    }
}
