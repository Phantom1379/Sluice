import SwiftUI
import WebKit

@MainActor
private final class SluiceBrowserController: ObservableObject {
    @Published var webView: WKWebView?
    @Published var currentURL = ""
    @Published var pageTitle = ""
    @Published var isLoading = false
    @Published var canGoBack = false
    @Published var canGoForward = false
    @Published var scanStatus = "Open a page, then scan its live content."
    @Published var isScanning = false
    @Published var lastScanCount = 0

    func attach(_ view: WKWebView) {
        webView = view
        sync(view)
    }

    func load(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let value = trimmed.contains("://") ? trimmed : "https://" + trimmed
        guard let url = URL(string: value), ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            scanStatus = "Enter a valid website address."
            return
        }
        webView?.load(URLRequest(url: url, timeoutInterval: 30))
    }

    func sync(_ view: WKWebView) {
        currentURL = view.url?.absoluteString ?? ""
        pageTitle = view.title ?? ""
        isLoading = view.isLoading
        canGoBack = view.canGoBack
        canGoForward = view.canGoForward
    }

    func scan(store: SluiceStore) {
        guard let view = webView, let page = view.url else {
            scanStatus = "Open a webpage before scanning."
            return
        }
        guard !isScanning else { return }
        isScanning = true
        scanStatus = "Scanning the page you are viewing…"
        Task {
            defer { isScanning = false }
            let script = """
            (async function() {
              const found = new Set();
              const add = v => {
                if (!v || typeof v !== 'string') return;
                v = v.trim();
                if (!v || v.startsWith('data:') || v.startsWith('blob:')) return;
                try { found.add(new URL(v, document.baseURI).href); } catch(e) {}
              };
              const attrs = ['src','href','currentSrc','poster','data-src','data-original','data-lazy-src',
                'data-lazy','data-full','data-large','data-large-file','data-image','data-video','data-mp4',
                'data-gif','data-poster','srcset','data-srcset','content'];
              const collect = () => {
                document.querySelectorAll('*').forEach(el => {
                  attrs.forEach(a => {
                    const v = el.getAttribute && el.getAttribute(a);
                    if (!v) return;
                    if (a.includes('srcset')) v.split(',').forEach(x => add(x.trim().split(/\\s+/)[0]));
                    else add(v);
                  });
                  if (el.currentSrc) add(el.currentSrc);
                  try {
                    const bg = getComputedStyle(el).backgroundImage;
                    for (const m of bg.matchAll(/url\\(["']?(.*?)["']?\\)/g)) add(m[1]);
                  } catch(e) {}
                });
                document.querySelectorAll('video,audio,source').forEach(el => {
                  add(el.src); add(el.currentSrc); add(el.poster);
                });
                document.querySelectorAll('meta[property^="og:"],meta[name^="twitter:"]').forEach(el => add(el.content));
                try { performance.getEntriesByType('resource').forEach(e => add(e.name)); } catch(e) {}
                try {
                  if (window.__sluiceObserved) window.__sluiceObserved.forEach(add);
                } catch(e) {}
              };
              if (!window.__sluiceObserver) {
                window.__sluiceObserved = [];
                const observer = new MutationObserver(records => records.forEach(r => {
                  if (r.type === 'attributes') addObserved(r.target);
                  r.addedNodes && r.addedNodes.forEach(n => {
                    if (n.nodeType !== 1) return;
                    if (n.getAttributeNames) n.getAttributeNames().forEach(a => {
                      const v=n.getAttribute(a); if(v) window.__sluiceObserved.push(v);
                    });
                    if (n.querySelectorAll) n.querySelectorAll('*').forEach(el =>
                      el.getAttributeNames().forEach(a => { const v=el.getAttribute(a); if(v) window.__sluiceObserved.push(v); }));
                  });
                }));
                function addObserved(el) {
                  if (el && el.getAttributeNames) el.getAttributeNames().forEach(a => {
                    const v=el.getAttribute(a); if(v) window.__sluiceObserved.push(v);
                  });
                }
                observer.observe(document.documentElement, {subtree:true, childList:true, attributes:true});
                window.__sluiceObserver = observer;
              }
              const oldY = window.scrollY;
              const steps = 12;
              for (let i=0; i<=steps; i++) {
                const maxY = Math.max(document.body.scrollHeight, document.documentElement.scrollHeight);
                window.scrollTo(0, Math.round(maxY * i / steps));
                await new Promise(resolve => setTimeout(resolve, 350));
                collect();
              }
              window.scrollTo(0, oldY);
              collect();
              return JSON.stringify(Array.from(found));
            })();
            """
            do {
                // Await the async page scan and return JSON text. WebKit cannot
                // bridge a JavaScript array/Promise returned by evaluateJavaScript.
                let result = try await view.callAsyncJavaScript(
                    script,
                    arguments: [:],
                    in: nil,
                    contentWorld: .page
                )
                let json = result as? String ?? "[]"
                let data = Data(json.utf8)
                let urls = (try? JSONSerialization.jsonObject(with: data)) as? [String] ?? []
                lastScanCount = urls.count
                await store.importBrowserMedia(urls, pageURL: page)
                scanStatus = store.status
            } catch {
                scanStatus = "Scan failed: \(error.localizedDescription)"
            }
        }
    }
}

struct SluiceBrowserView: View {
    @EnvironmentObject private var store: SluiceStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var browser = SluiceBrowserController()
    @State private var address = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Button { browser.webView?.goBack() } label: {
                        Image(systemName: "chevron.left").frame(width: 30, height: 38)
                    }.disabled(!browser.canGoBack)
                    Button { browser.webView?.goForward() } label: {
                        Image(systemName: "chevron.right").frame(width: 30, height: 38)
                    }.disabled(!browser.canGoForward)
                    TextField("Website address", text: $address)
                        .font(.system(size: 13)).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .keyboardType(.URL).onSubmit { browser.load(address) }
                        .padding(.horizontal, 10).frame(height: 38)
                        .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                    Button { browser.load(address) } label: {
                        Image(systemName: "arrow.right").frame(width: 34, height: 38)
                    }
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                if browser.currentURL.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "globe").font(.system(size: 34, weight: .light))
                            .foregroundStyle(.secondary)
                        Text("Manual browser fallback").font(.system(size: 17, weight: .semibold))
                        Text("Enter a website only if the automatic URL scan cannot read its content.")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).frame(maxWidth: 260)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                BrowserWebView(controller: browser)
                    .frame(height: browser.currentURL.isEmpty ? 0 : nil)
                    .ignoresSafeArea(edges: .bottom)
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(browser.scanStatus).font(.system(size: 11, weight: .medium)).lineLimit(2)
                        if !browser.pageTitle.isEmpty {
                            Text(browser.pageTitle).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    Button { browser.scan(store: store) } label: {
                        HStack(spacing: 6) {
                            if browser.isScanning { ProgressView().tint(.black) }
                            else { Image(systemName: "viewfinder") }
                            Text(browser.isScanning ? "Scanning" : "Scan page")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black).padding(.horizontal, 13).padding(.vertical, 11)
                        .background(Color(red: 0.72, green: 0.94, blue: 0.30), in: Capsule())
                    }.disabled(browser.isScanning || browser.currentURL.isEmpty)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .background(Color(uiColor: .secondarySystemBackground))
            }
            .navigationTitle("Manual browser fallback")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { browser.webView?.reload() } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .onChange(of: browser.currentURL) { _, value in
                if !value.isEmpty { address = value }
            }
        }
        .preferredColorScheme(.dark)
    }
}

private struct BrowserWebView: UIViewRepresentable {
    @ObservedObject var controller: SluiceBrowserController

    func makeCoordinator() -> Coordinator { Coordinator(controller: controller) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.allowsBackForwardNavigationGestures = true
        view.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1"
        view.navigationDelegate = context.coordinator
        controller.attach(view)
        return view
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate {
        let controller: SluiceBrowserController
        init(controller: SluiceBrowserController) { self.controller = controller }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            controller.sync(webView)
            controller.currentURL = webView.url?.absoluteString ?? ""
        }
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            controller.sync(webView)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            controller.scanStatus = "Page load failed: \(error.localizedDescription)"
            controller.sync(webView)
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            controller.scanStatus = "Page load failed: \(error.localizedDescription)"
            controller.sync(webView)
        }
    }
}
