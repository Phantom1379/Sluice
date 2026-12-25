import Foundation

struct HTMLExtractor {
    static let gifExtensions: Set<String> = ["gif"]
    static let imageExtensions: Set<String> = ["webp", "png", "jpg", "jpeg", "avif", "heic", "heif"]
    static let videoExtensions: Set<String> = ["mp4", "webm", "mov", "m4v", "mkv"]
    static let mediaExtensions: Set<String> = gifExtensions.union(imageExtensions).union(videoExtensions)
    static let textExtensions: Set<String> = ["svg", "txt", "pdf", "json", "xml", "css", "js", "html", "rss", "ico"]
    static let chromeFragments = ["logo", "favicon", "sprite", "spinner", "placeholder", "1x1",
                                  "avatar", "badge", "divider", "separator", "border", "shadow", "pattern"]
    static let knownHosts = ["giphy.com", "media.giphy.com", "imgur.com", "i.imgur.com", "tenor.com",
                             "media.tenor.com", "[link removed]", "external-preview.redd.it",
                             "preview.redd.it", "i.redd.it", "gfycat.com", "media.discordapp.net"]

    private static let attributePattern = try! NSRegularExpression(
        pattern: #"(?:src|href|data-src|data-original|data-gif|data-full|data-mp4|data-video|data-hi-res-src|data-url)\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let metaPattern = try! NSRegularExpression(
        pattern: #"<meta[^>]+(?:property|name)\s*=\s*["'](?:og:image|og:video|og:video:secure_url|twitter:image|twitter:player:stream)["'][^>]+content\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let sourcePattern = try! NSRegularExpression(
        pattern: #"<(?:source|video|audio)[^>]+src\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])

    func candidates(in html: String, pageURL: URL) -> [URL] {
        var found = Set<URL>()
        let ns = html as NSString
        let range = NSRange(location: 0, length: ns.length)
        for regex in [Self.attributePattern, Self.metaPattern, Self.sourcePattern] {
            for match in regex.matches(in: html, range: range) {
                guard match.numberOfRanges > 1 else { continue }
                let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
                guard var url = URL(string: raw, relativeTo: pageURL)?.absoluteURL else { continue }
                url = stripNoise(url)
                if isCandidate(url) { found.insert(url) }
            }
        }
        return Array(found)
    }

    func pagination(in html: String, pageURL: URL, pattern: String?, limit: Int) -> [URL] {
        guard let pattern, pattern.contains("{n}") else { return [] }
        return (2...max(2, limit)).compactMap { n in
            URL(string: pattern.replacingOccurrences(of: "{n}", with: "\(n)"), relativeTo: pageURL)?.absoluteURL
        }
    }

    private func isCandidate(_ url: URL) -> Bool {
        guard url.scheme == "https" || url.scheme == "http" else { return false }
        let ext = url.pathExtension.lowercased()
        let path = url.path.lowercased()
        if Self.textExtensions.contains(ext) { return false }
        if Self.mediaExtensions.contains(ext) {
            return !Self.chromeFragments.contains { path.contains($0) }
        }
        guard let host = url.host?.lowercased(),
              Self.knownHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) else { return false }
        return !Self.chromeFragments.contains { path.contains($0) }
    }

    private func stripNoise(_ url: URL) -> URL {
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
        comps.fragment = nil
        comps.queryItems = comps.queryItems?.filter { !$0.name.hasPrefix("utm_") }
        return comps.url ?? url
    }
}
