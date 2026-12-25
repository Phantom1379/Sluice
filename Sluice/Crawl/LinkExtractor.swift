import Foundation

struct LinkExtractor {
    private static let anchorRegex = try! NSRegularExpression(
        pattern: #"<a\b[^>]+href\s*=\s*["']([^"'#]{4,400})["']"#, options: [.caseInsensitive])

    func internalLinks(in html: String, pageURL: URL, host: String) -> [URL] {
        var found = Set<URL>()
        let ns = html as NSString
        for match in Self.anchorRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let raw = ns.substring(with: match.range(at: 1))
                .replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                  let urlHost = url.host?.lowercased(),
                  urlHost == host || urlHost == "www." + host else { continue }
            guard url.scheme == "https" || url.scheme == "http" else { continue }

            var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
            comps?.fragment = nil
            comps?.scheme = "https"
            guard let clean = comps?.url, isPageLike(clean) else { continue }
            found.insert(clean)
        }
        return Array(found)
    }

    private func isPageLike(_ url: URL) -> Bool {
        let path = url.path.lowercased()
        if path.contains("/tag/") || path.contains("/category/") || path.contains("/gallery/") || path.contains("/album/") {
            return true
        }
        let ext = url.pathExtension.lowercased()
        if ext.isEmpty || ["html", "htm", "php", "asp", "aspx"].contains(ext) { return true }
        return false
    }
}
