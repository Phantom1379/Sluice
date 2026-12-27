import Foundation
import WebKit
import UIKit

@MainActor
final class WebKitHarvester: NSObject, WKNavigationDelegate {
    static let shared = WebKitHarvester()
    private var networkURLs: [URL] = []
    private var loadContinuation: CheckedContinuation<Void, Never>?

    private static let ageGateDismissJS = """
    (function() {
        var rx = /^(enter|i am 18|im 18|over 18|18|yes, i am|continue|agree|accept|confirm|proceed)/i;
        var nodes = document.querySelectorAll('button, a, input[type="button"], input[type="submit"]');
        for (var i = 0; i < nodes.length; i++) {
            var el = nodes[i];
            var txt = (el.innerText || el.value || el.getAttribute('aria-label') || '').trim();
            if (txt.length > 0 && txt.length <= 36 && rx.test(txt)) {
                try { el.click(); } catch (e) {}
            }
        }
    })();
    """

    func harvest(_ url: URL, settle: TimeInterval = 0.9) async -> String {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        let screenBounds = UIScreen.main.bounds
        let view = WKWebView(frame: CGRect(origin: .zero, size: screenBounds.size), configuration: config)
        view.navigationDelegate = self
        view.customUserAgent = MediaValidator.userAgent
        networkURLs = []
        view.load(URLRequest(url: url))

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            loadContinuation = cont
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.finishLoad()
            }
        }

        // Dismiss common 18+ age-gate or cookie overlays before scrolling
        _ = try? await view.evaluateJavaScript(Self.ageGateDismissJS)
        try? await Task.sleep(for: .milliseconds(450))

        for step in 1...3 {
            if Task.isCancelled { break }
            _ = try? await view.evaluateJavaScript("window.scrollTo(0, document.body.scrollHeight * \(step) / 4);")
            try? await Task.sleep(for: .milliseconds(300))
        }
        try? await Task.sleep(for: .seconds(settle))

        let html = (try? await view.evaluateJavaScript("document.documentElement.outerHTML")) as? String ?? ""
        var extra = networkURLs.map(\.absoluteString).joined(separator: "\n")
        if let entriesJSON = try? await view.evaluateJavaScript(
            "JSON.stringify(performance.getEntriesByType('resource').map(function(e){return e.name}))") as? String,
           let data = entriesJSON.data(using: .utf8),
           let names = try? JSONSerialization.jsonObject(with: data) as? [String] {
            extra += "\n" + names.joined(separator: "\n")
        }
        networkURLs = []
        view.stopLoading()
        view.navigationDelegate = nil
        return html + "\n" + extra
    }

    private func finishLoad() {
        loadContinuation?.resume()
        loadContinuation = nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        finishLoad()
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finishLoad()
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url { networkURLs.append(url) }
        decisionHandler(.allow)
    }
}
