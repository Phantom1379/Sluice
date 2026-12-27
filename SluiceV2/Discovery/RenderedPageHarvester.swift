import Foundation
import WebKit

@MainActor
final class RenderedPageHarvester {
    static let shared = RenderedPageHarvester()

    func harvest(_ url: URL) async -> String {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 1024, height: 1400), configuration: configuration)
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1"
        webView.load(URLRequest(url: url, timeoutInterval: 30))

        // Wait for WebKit's real navigation state instead of assuming a fixed
        // seven-second delay. A page that loads quickly is harvested quickly;
        // a JavaScript-heavy page gets time to finish its initial navigation.
        for _ in 0..<120 {
            if Task.isCancelled { webView.stopLoading(); return "" }
            let readyState = (try? await webView.evaluateJavaScript("document.readyState")) as? String
            if !webView.isLoading && webView.url != nil && readyState == "complete" { break }
            do { try await Task.sleep(for: .milliseconds(250)) }
            catch { webView.stopLoading(); return "" }
        }

        let ageGateScript = """
        (function() {
          var rx = /^(enter|i am 18|i'm 18|im 18|18\\+|18|over 18|yes, i am|yes i am|continue|agree|accept|confirm|proceed)/i;
          var nodes = document.querySelectorAll('button, a, input[type="button"], input[type="submit"]');
          var clicked = 0;
          for (var i = 0; i < nodes.length; i++) {
            var el = nodes[i];
            var txt = (el.innerText || el.value || el.getAttribute('aria-label') || '').trim();
            if (txt.length > 0 && txt.length <= 36 && rx.test(txt)) {
              try { el.click(); clicked++; } catch (e) {}
            }
          }
          return clicked;
        })();
        """
        _ = try? await webView.evaluateJavaScript(ageGateScript)
        do { try await Task.sleep(for: .milliseconds(450)) }
        catch { webView.stopLoading(); return "" }

        // Let deferred scripts and lazy image loaders run, then traverse the
        // document to trigger below-the-fold media.
        for step in 0...4 {
            if Task.isCancelled { webView.stopLoading(); return "" }
            _ = try? await webView.evaluateJavaScript("window.scrollTo(0, Math.max(document.body.scrollHeight, document.documentElement.scrollHeight) * \(step) / 4)")
            do { try await Task.sleep(for: .milliseconds(450)) }
            catch { webView.stopLoading(); return "" }
        }

        let script = """
        (function(){
          var values=[];
          var attrs=['src','href','data-src','data-original','data-lazy-src','data-lazy','data-full','data-large','data-large-file','data-image','data-video','data-mp4','data-gif','data-poster','poster','srcset','data-srcset','content'];
          document.querySelectorAll('*').forEach(function(el){
            attrs.forEach(function(a){var v=el.getAttribute(a);if(v)values.push(v);});
            if(el.src)values.push(el.src);
            if(el.currentSrc)values.push(el.currentSrc);
            if(el.srcset)values.push(el.srcset);
            if(el.currentSrc && el.currentSrc.length)values.push(el.currentSrc);
            try {
              var bg=getComputedStyle(el).backgroundImage;
              var matches=bg.matchAll(/url\\(["']?(.*?)["']?\\)/g);
              for(var m of matches)values.push(m[1]);
            } catch(e) {}
          });
          document.querySelectorAll('video').forEach(function(v){
            if(v.currentSrc)values.push(v.currentSrc);
            if(v.poster)values.push(v.poster);
            v.querySelectorAll('source').forEach(function(s){if(s.src)values.push(s.src);});
          });
          try{performance.getEntriesByType('resource').forEach(function(e){values.push(e.name);});}catch(e){}
          try{document.querySelectorAll('script[type="application/ld+json"]').forEach(function(s){values.push(s.textContent);});}catch(e){}
          return document.documentElement.outerHTML+'\\n'+values.join('\\n');
        })();
        """
        // Match the original harvester's post-scroll settling window. Many
        // galleries hydrate media after the initial document load and after
        // lazy-loaded sections enter the viewport.
        do { try await Task.sleep(for: .milliseconds(2200)) }
        catch { webView.stopLoading(); return "" }

        let html = (try? await webView.evaluateJavaScript(script)) as? String ?? ""
        webView.stopLoading()
        return html
    }
}
