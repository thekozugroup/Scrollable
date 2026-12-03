import SwiftUI
import WebKit

struct ReaderLiveWeb: View {
    let source: URL
    @State private var pendingLink: URL?
    @State private var failure: String?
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
            if let failure {
                HStack {
                    Text(failure).foregroundStyle(.secondary)
                    Button("Retry") {
                        self.failure = nil
                        reload += 1
                    }
                }
            }
            LiveWebSurface(source: source, pendingLink: $pendingLink, failure: $failure)
                .id(reload)
        }
    }
}

struct LiveWebSurface: NSViewRepresentable {
    let source: URL
    @Binding var pendingLink: URL?
    @Binding var failure: String?

    func makeCoordinator() -> Coordinator { Coordinator(source: source, pendingLink: $pendingLink, failure: $failure) }

    func makeNSView(context: Context) -> WKWebView {
        Self.makeWebView(source: source, coordinator: context.coordinator)
    }

    static func makeWebView(source: URL, coordinator: Coordinator) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = false
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = coordinator
        view.uiDelegate = coordinator
        if ContentExtraction.isWebURL(source) { view.load(URLRequest(url: source)) }
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {}

    static func dismantleNSView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
        view.uiDelegate = nil
    }

    enum Decision: Equatable { case allow, block, offerBrowser }

    static func decision(source: URL, target: URL?, mainFrame: Bool?, clicked: Bool, download: Bool) -> Decision {
        guard let target, ContentExtraction.isWebURL(target), !download else { return .block }
        let scheme = target.scheme?.lowercased()
        let sourceScheme = source.scheme?.lowercased()
        let sourcePort = source.port ?? (sourceScheme == "https" ? 443 : 80)
        let targetPort = target.port ?? (scheme == "https" ? 443 : 80)
        let sameHost = source.host?.lowercased() == target.host?.lowercased()
        let sameOrigin = sourceScheme == scheme && sourcePort == targetPort
        let secureUpgrade = sourceScheme == "http" && sourcePort == 80 && scheme == "https" && targetPort == 443
        if mainFrame == true && sameHost && (sameOrigin || secureUpgrade) { return .allow }
        // HTTP(S) subframes can render in place. A new window or cross-origin top-level link needs an explicit browser action.
        if mainFrame == false && !clicked { return .allow }
        return clicked ? .offerBrowser : .block
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let source: URL
        @Binding var pendingLink: URL?
        @Binding var failure: String?

        init(source: URL, pendingLink: Binding<URL?>, failure: Binding<String?>) {
            self.source = source
            _pendingLink = pendingLink
            _failure = failure
        }

        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let target = action.request.url
            let decision = LiveWebSurface.decision(source: source, target: target,
                                                  mainFrame: action.targetFrame?.isMainFrame,
                                                  clicked: action.navigationType == .linkActivated,
                                                  download: action.shouldPerformDownload)
            if decision == .offerBrowser { pendingLink = target }
            if decision == .block, action.targetFrame?.isMainFrame == true, view.url == nil {
                failure = "This navigation can’t be opened in the reader."
            }
            decisionHandler(decision == .allow ? .allow : .cancel)
        }

        func webView(_ view: WKWebView, decidePolicyFor response: WKNavigationResponse,
                     decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            let allowed = LiveWebSurface.decision(source: source, target: response.response.url,
                                                 mainFrame: response.isForMainFrame, clicked: false, download: false)
            let attachment = (response.response as? HTTPURLResponse)?
                .value(forHTTPHeaderField: "Content-Disposition")?
                .lowercased().hasPrefix("attachment") == true
            let show = allowed == .allow && response.canShowMIMEType && !attachment
            if !show && response.isForMainFrame { failure = "This page can’t be displayed here." }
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

        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { failure = nil }

        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            report(error)
        }

        func webViewWebContentProcessDidTerminate(_ view: WKWebView) {
            failure = "The live page stopped responding."
        }

        private func report(_ error: Error) {
            let issue = error as NSError
            if issue.domain == NSURLErrorDomain && issue.code == NSURLErrorCancelled { return }
            failure = "Could not load the live page."
        }
    }
}
