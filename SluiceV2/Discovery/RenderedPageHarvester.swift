import Foundation
import WebKit

@MainActor
final class RenderedPageHarvester {
    static let shared = RenderedPageHarvester()

    func harvest(_ url: URL) async -> String {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 900, height: 1200), configuration: configuration)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1"
        webView.load(URLRequest(url: url))
        try? await Task.sleep(for: .seconds(7))
        for step in 1...5 {
            _ = try? await webView.evaluateJavaScript("window.scrollTo(0, document.body.scrollHeight * \(step) / 5)")
            try? await Task.sleep(for: .milliseconds(500))
        }
        let script = """
        (function(){
          var values=[];
          var attrs=['src','href','data-src','data-original','data-lazy-src','data-full','data-video','data-mp4','data-gif','poster'];
          document.querySelectorAll('*').forEach(function(el){
            attrs.forEach(function(a){var v=el.getAttribute(a);if(v)values.push(v);});
            if(el.src)values.push(el.src);
            if(el.currentSrc)values.push(el.currentSrc);
            if(el.srcset)values.push(el.srcset);
          });
          try{performance.getEntriesByType('resource').forEach(function(e){values.push(e.name);});}catch(e){}
          return document.documentElement.outerHTML+'\\n'+values.join('\\n');
        })();
        """
        let html = (try? await webView.evaluateJavaScript(script)) as? String ?? ""
        webView.stopLoading()
        return html
    }
}
