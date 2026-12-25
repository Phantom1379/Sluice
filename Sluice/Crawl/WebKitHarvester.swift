import Foundation
import WebKit

@MainActor
final class WebKitHarvester: NSObject, WKNavigationDelegate {
    static let shared = WebKitHarvester()
    private var networkURLs: [URL] = []

    func harvest(_ url: URL, settle: TimeInterval = 3.0) async -> String {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 430, height: 932), configuration: config)
        view.navigationDelegate = self
        view.customUserAgent = MediaValidator.userAgent
        networkURLs = []
        view.load(URLRequest(url: url))

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { cont.resume() }
        }
        for step in 1...3 {
            _ = try? await view.evaluateJavaScript("window.scrollTo(0, document.body.scrollHeight * \(step) / 3);")
            try? await Task.sleep(for: .milliseconds(500))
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

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if let url = action.request.url { networkURLs.append(url) }
        decisionHandler(.allow)
    }
}
