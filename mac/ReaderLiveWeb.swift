import SwiftUI
import WebKit

struct ReaderLiveWeb: View {
    let source: URL
    @State private var pendingLink: URL?
    @State private var failure: String?
    @State private var finalURL: URL?
    @State private var reload = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let pendingLink {
                HStack {
                    Text(pendingLink.host ?? pendingLink.absoluteString).lineLimit(1)
                    Link("Open Link in Browser", destination: pendingLink)
                    Button("Dismiss") { self.pendingLink = nil }
                }
            }
            if let finalURL, finalURL != source {
                LabeledContent("Loaded page", value: finalURL.absoluteString)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            if let failure {
                HStack {
                    Text(failure).foregroundStyle(.secondary)
                    Button("Retry") {
                        self.failure = nil
                        finalURL = nil
                        reload += 1
                    }
                }
            }
            LiveWebSurface(source: source, pendingLink: $pendingLink, failure: $failure, finalURL: $finalURL)
                .id(reload)
        }
    }
}

struct LiveWebSurface: NSViewRepresentable {
    let source: URL
    @Binding var pendingLink: URL?
    @Binding var failure: String?
    @Binding var finalURL: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator(source: source, pendingLink: $pendingLink, failure: $failure, finalURL: $finalURL)
    }

    func makeNSView(context: Context) -> WKWebView {
        Self.makeWebView(source: source, coordinator: context.coordinator)
    }

    static func makeWebView(source: URL, coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = coordinator
        view.uiDelegate = coordinator
        coordinator.load(source, in: view)
        return view
    }

    @MainActor static func screenshot(of source: URL) async throws -> Data {
        let coordinator = Coordinator(source: source, pendingLink: .constant(nil), failure: .constant(nil))
        let view = makeWebView(source: source, coordinator: coordinator)
        view.frame.size = CGSize(width: 1000, height: 625)
        defer {
            coordinator.stop()
            view.stopLoading()
            view.navigationDelegate = nil
            view.uiDelegate = nil
        }
        let deadline = ContinuousClock.now + .seconds(20)
        while coordinator.completed == nil, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        guard coordinator.completed == true else { throw LibraryFailure("The website could not be loaded for a screenshot.") }
        let snapshot = WKSnapshotConfiguration()
        snapshot.rect = view.bounds
        snapshot.snapshotWidth = NSNumber(value: 1000)
        let image = try await view.takeSnapshot(configuration: snapshot)
        guard let raster = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let bytes = InlineNoteImage.png(raster) else { throw URLError(.cannotDecodeContentData) }
        return bytes
    }

    func updateNSView(_ view: WKWebView, context: Context) {}

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.stop()
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
    }

    enum Decision: Equatable { case allow, block, offerBrowser }

    static func decision(source: URL, target: URL?, mainFrame: Bool?, clicked: Bool, download: Bool) -> Decision {
        guard let target, ContentExtraction.isWebURL(target), !download else { return .block }
        if mainFrame != nil, ContentExtraction.allowsWebNavigation(from: source, to: target) { return .allow }
        return clicked ? .offerBrowser : .block
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let source: URL
        @Binding var pendingLink: URL?
        @Binding var failure: String?
        @Binding var finalURL: URL?
        private var loadingRules: Task<Void, Never>?
        private(set) var completed: Bool?

        init(source: URL, pendingLink: Binding<URL?>, failure: Binding<String?>,
             finalURL: Binding<URL?> = .constant(nil)) {
            self.source = source
            _pendingLink = pendingLink
            _failure = failure
            _finalURL = finalURL
        }

        func stop() {
            loadingRules?.cancel()
        }

        func load(_ url: URL, in view: WKWebView) {
            guard ContentExtraction.isWebURL(url), let host = url.host else { return }
            let hostPattern = NSRegularExpression.escapedPattern(for: host)
            let secure = url.scheme?.lowercased() == "https"
            let port = url.port ?? (secure ? 443 : 80)
            func origin(_ scheme: String, _ port: Int, defaultPort: Int) -> String {
                let portPattern = port == defaultPort ? "(:\(port))?" : ":\(port)"
                return "^\(scheme)://\(hostPattern)\(portPattern)/"
            }
            var origins = [origin(secure ? "https" : "http", port, defaultPort: secure ? 443 : 80)]
            if !secure && port == 80 { origins.append(origin("https", 443, defaultPort: 443)) }
            var rules = [["trigger": ["url-filter": ".*"], "action": ["type": "block"]]]
            rules += origins.map { ["trigger": ["url-filter": $0], "action": ["type": "ignore-previous-rules"]] }

            loadingRules = Task { [weak self, weak view] in
                do {
                    let data = try JSONSerialization.data(withJSONObject: rules)
                    let identifier = "scrollable-live-" + UUID().uuidString
                    guard let store = WKContentRuleListStore.default() else { throw URLError(.cannotLoadFromNetwork) }
                    let list = try await store.compileContentRuleList(forIdentifier: identifier,
                                                                      encodedContentRuleList: String(decoding: data, as: UTF8.self))
                    try? await store.removeContentRuleList(forIdentifier: identifier)
                    guard let list else { throw URLError(.cannotLoadFromNetwork) }
                    guard !Task.isCancelled, let view else { return }
                    view.configuration.userContentController.add(list)
                    view.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData))
                } catch {
                    if !Task.isCancelled {
                        self?.failure = "Could not configure the live page."
                        self?.completed = false
                    }
                }
            }
        }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let target = action.request.url
            let decision = LiveWebSurface.decision(source: source, target: target,
                                                  mainFrame: action.targetFrame?.isMainFrame,
                                                  clicked: action.navigationType == .linkActivated,
                                                  download: action.shouldPerformDownload)
            if decision == .offerBrowser { pendingLink = target }
            if decision == .block, action.targetFrame?.isMainFrame == true {
                failure = "This navigation can’t be opened in the reader."
                completed = false
            }
            decisionHandler(decision == .allow ? .allow : .cancel)
        }

        func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let allowed = LiveWebSurface.decision(source: source, target: response.response.url,
                                                 mainFrame: response.isForMainFrame, clicked: false, download: false)
            let http = response.response as? HTTPURLResponse
            let show = allowed == .allow && response.canShowMIMEType
                && http.map { (200..<300).contains($0.statusCode) && !ContentExtraction.isAttachment($0) } == true
            if !show && response.isForMainFrame {
                failure = "This page can’t be displayed here."
                completed = false
            }
            decisionHandler(show ? .allow : .cancel)
        }

        func webView(_ view: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            if action.navigationType == .linkActivated, !action.shouldPerformDownload,
               let url = action.request.url, ContentExtraction.isWebURL(url) {
                pendingLink = url
            }
            return nil
        }

        func webView(_ view: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                     initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
            completionHandler(nil)
        }

        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
            finalURL = view.url
            failure = nil
            completed = true
        }

        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            failure = "The live page stopped responding."
            completed = false
        }

        private func report(_ error: Error) {
            let issue = error as NSError
            if issue.domain == NSURLErrorDomain && issue.code == NSURLErrorCancelled { return }
            failure = "Could not load the live page."
            completed = false
        }
    }
}
