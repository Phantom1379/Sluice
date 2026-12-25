import Foundation

struct Candidate {
    let url: URL
    let title: String?
    let tags: [String]
    let category: String?
}

struct HTMLExtractor {
    static let gifExtensions: Set<String> = ["gif"]
    static let imageExtensions: Set<String> = ["webp", "png", "jpg", "jpeg", "avif", "heic", "heif"]
    static let videoExtensions: Set<String> = ["mp4", "webm", "mov", "m4v", "mkv"]
    static let mediaExtensions: Set<String> = gifExtensions.union(imageExtensions).union(videoExtensions)
    static let textExtensions: Set<String> = ["svg", "txt", "pdf", "json", "xml", "css", "js", "html", "rss", "ico"]
    static let chromeFragments = ["logo", "favicon", "sprite", "spinner", "placeholder", "1x1",
                                  "avatar", "badge", "divider", "separator", "border", "shadow", "pattern"]
    static let genericSegments: Set<String> = ["img", "images", "image", "media", "static", "assets",
                                               "content", "uploads", "wp-content", "files", "cache", "thumb",
                                               "thumbs", "thumbnails", "photos", "pics", "gallery"]
    static let knownHosts = ["giphy.com", "media.giphy.com", "imgur.com", "i.imgur.com", "tenor.com",
                             "media.tenor.com", "[link removed]", "external-preview.redd.it",
                             "preview.redd.it", "i.redd.it", "gfycat.com", "media.discordapp.net"]

    private static let imgTag = try! NSRegularExpression(pattern: #"<img\b[^>]*>"#, options: [.caseInsensitive])
    private static let attributePattern = try! NSRegularExpression(
        pattern: #"(?:src|href|data-src|data-original|data-gif|data-full|data-mp4|data-video|data-hi-res-src)\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let titlePattern = try! NSRegularExpression(
        pattern: #"\b(?:alt|title|aria-label)\s*=\s*["']([^"']{1,200})["']"#, options: [.caseInsensitive])
    private static let metaPattern = try! NSRegularExpression(
        pattern: #"<meta[^>]+(?:property|name)\s*=\s*["'](?:og:image|og:video|og:video:secure_url|twitter:image|twitter:player:stream)["'][^>]+content\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let sourcePattern = try! NSRegularExpression(
        pattern: #"<(?:source|video|audio)[^>]+src\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])

    func candidates(in html: String, pageURL: URL) -> [Candidate] {
        var byURL: [URL: Candidate] = [:]
        let ns = html as NSString

        for tag in Self.imgTag.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let block = ns.substring(with: tag.range)
            guard let raw = firstCapture(Self.attributePattern, in: block),
                  let url = resolve(raw, pageURL) else { continue }
            let title = firstCapture(Self.titlePattern, in: block)
            byURL[url] = candidate(url: url, title: title)
        }

        for regex in [Self.attributePattern, Self.metaPattern, Self.sourcePattern] {
            for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                guard match.numberOfRanges > 1,
                      let url = resolve(ns.substring(with: match.range(at: 1)), pageURL) else { continue }
                if byURL[url] == nil { byURL[url] = candidate(url: url, title: nil) }
            }
        }
        return Array(byURL.values)
    }

    func pagination(in html: String, pageURL: URL, pattern: String?, limit: Int) -> [URL] {
        guard let pattern, pattern.contains("{n}") else { return [] }
        return (2...max(2, limit)).compactMap { n in
            URL(string: pattern.replacingOccurrences(of: "{n}", with: "\(n)"), relativeTo: pageURL)?.absoluteURL
        }
    }

    private func candidate(url: URL, title: String?) -> Candidate {
        Candidate(url: url, title: clean(title), tags: tags(for: url), category: category(for: url))
    }

    private func clean(_ text: String?) -> String? {
        guard var text = text?.removingPercentEncoding else { return nil }
        text = text.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > 2 else { return nil }
        return String(text.prefix(140))
    }

    private func tags(for url: URL) -> [String] {
        segments(of: url)
    }

    private func category(for url: URL) -> String? {
        let meaningful = segments(of: url).filter { !Self.genericSegments.contains($0) }
        return meaningful.last ?? url.host
    }

    private func segments(of url: URL) -> [String] {
        url.path.split(separator: "/")
            .map { $0.lowercased().replacingOccurrences(of: "-", with: " ") }
            .filter { $0.count > 2 && $0.count < 40 && !Self.genericSegments.contains($0) }
    }

    private func firstCapture(_ regex: NSRegularExpression, in text: String) -> String? {
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }

    private func resolve(_ raw: String, _ pageURL: URL) -> URL? {
        let cleaned = raw.replacingOccurrences(of: "&amp;", with: "&")
        guard var url = URL(string: cleaned, relativeTo: pageURL)?.absoluteURL else { return nil }
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        comps.fragment = nil
        comps.queryItems = comps.queryItems?.filter { !$0.name.hasPrefix("utm_") }
        url = comps.url ?? url
        return isCandidate(url) ? url : nil
    }

    private func isCandidate(_ url: URL) -> Bool {
        guard url.scheme == "https" || url.scheme == "http" else { return false }
        if AdFilter.isAdURL(url) { return false }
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
}
