import Foundation

struct Candidate: Sendable {
    let url: URL
    let title: String?
    let tags: [String]
    let category: String?
    let width: Int?
    let height: Int?
}

struct HTMLExtractor {
    static let gifExtensions: Set<String> = ["gif"]
    static let imageExtensions: Set<String> = ["webp", "png", "jpg", "jpeg", "avif", "heic", "heif"]
    static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "m3u8"]
    static let motionExtensions: Set<String> = videoExtensions.union(gifExtensions)
    static let mediaExtensions: Set<String> = gifExtensions.union(imageExtensions).union(videoExtensions)
    static let textExtensions: Set<String> = ["svg", "txt", "pdf", "json", "xml", "css", "js", "html", "rss", "ico"]
    static let chromeFragments = ["logo", "favicon", "sprite", "spinner", "placeholder", "1x1",
                                  "avatar", "badge", "divider", "separator", "border", "shadow", "pattern"]
    static let genericSegments: Set<String> = ["img", "images", "image", "media", "static", "assets",
                                               "content", "uploads", "wp-content", "files", "cache",
                                               "photos", "pics", "gallery"]
    static let knownHosts = ["giphy.com", "media.giphy.com", "imgur.com", "i.imgur.com", "tenor.com",
                             "media.tenor.com", "external-preview.redd.it",
                             "preview.redd.it", "i.redd.it", "gfycat.com", "media.discordapp.net",
                             "[link removed]", "[link removed]", "[link removed]", "[link removed]"]

    private static let imgTag = try! NSRegularExpression(pattern: #"<(?:img|video)\b[^>]*>"#, options: [.caseInsensitive])
    private static let attributePattern = try! NSRegularExpression(
        pattern: #"(?:src|href|data-src|data-original|data-gif|data-full|data-mp4|data-video|data-hi-res-src|data-lazy-src|data-poster|poster)\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let srcsetPattern = try! NSRegularExpression(
        pattern: #"(?:srcset|data-srcset)\s*=\s*["']([^"']{8,2000})["']"#,
        options: [.caseInsensitive])
    private static let cssURLPattern = try! NSRegularExpression(
        pattern: #"url\(\s*["']?([^"')]{6,500}?)['"]?\s*\)"#,
        options: [.caseInsensitive])
    private static let titlePattern = try! NSRegularExpression(
        pattern: #"\b(?:alt|title|aria-label)\s*=\s*["']([^"']{1,200})["']"#, options: [.caseInsensitive])
    private static let widthPattern = try! NSRegularExpression(
        pattern: #"\bwidth\s*=\s*["']?(\d{2,5})["']?"#, options: [.caseInsensitive])
    private static let heightPattern = try! NSRegularExpression(
        pattern: #"\bheight\s*=\s*["']?(\d{2,5})["']?"#, options: [.caseInsensitive])
    private static let metaPattern = try! NSRegularExpression(
        pattern: #"<meta[^>]+(?:property|name)\s*=\s*["'](?:og:image|og:video|og:video:secure_url|twitter:image|twitter:player:stream)["'][^>]+content\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let sourcePattern = try! NSRegularExpression(
        pattern: #"<(?:source|video)\b[^>]+src\s*=\s*["']([^"']{4,600})["']"#,
        options: [.caseInsensitive])
    private static let rawResourceURLPattern = try! NSRegularExpression(
        pattern: #"(https?://[^\s"'<>]{6,1200})"#, options: [.caseInsensitive])
    private static let bareMediaURLPattern = try! NSRegularExpression(
        pattern: #"((?:(?:https?:)?//[^\s"'<>()\[\]{}\\]{4,600}?)\.(?:mp4|mov|m4v|m3u8|gif|jpe?g|png|webp|avif)(?:\?[^\s"'<>()\[\]{}\\]{0,400})?)"#,
        options: [.caseInsensitive])
    private static let anchorPattern = try! NSRegularExpression(
        pattern: #"<a\b[^>]*href\s*=\s*["']([^"']{4,600})["']"#, options: [.caseInsensitive])
    private static let relNextPattern = try! NSRegularExpression(
        pattern: #"<(?:link|a)\b[^>]*rel\s*=\s*["']next["'][^>]*>"#, options: [.caseInsensitive])
    private static let hrefInBlockPattern = try! NSRegularExpression(
        pattern: #"href\s*=\s*["']([^"']{4,600})["']"#, options: [.caseInsensitive])
    private static let pageNumberPattern = try! NSRegularExpression(
        pattern: #"[?&](?:page|p)=(\d{1,4})(?:[&]|$)|/page/(\d{1,4})(?:[/?]|$)"#, options: [])

    func candidates(in html: String, pageURL: URL) -> [Candidate] {
        var byURL: [URL: Candidate] = [:]
        let unescaped = html.replacingOccurrences(of: "\\/", with: "/")
        let ns = unescaped as NSString
        let length = ns.length

        for tag in Self.imgTag.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
            let block = ns.substring(with: tag.range)
            guard let raw = firstCapture(Self.attributePattern, in: block),
                  let url = resolve(raw, pageURL) else { continue }
            let title = firstCapture(Self.titlePattern, in: block)
            let w = firstCapture(Self.widthPattern, in: block).flatMap(Int.init)
            let h = firstCapture(Self.heightPattern, in: block).flatMap(Int.init)
            byURL[url] = candidate(url: url, title: title, width: w, height: h)
        }

        // WebKit resource logs are plain URLs, not HTML attributes.
        for match in Self.rawResourceURLPattern.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
            guard match.numberOfRanges > 1 else { continue }
            let raw = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: CharacterSet(charactersIn: ".,);"))
            if let url = resolve(raw, pageURL), byURL[url] == nil {
                byURL[url] = candidate(url: url, title: nil, width: nil, height: nil)
            }
        }

        for regex in [Self.attributePattern, Self.metaPattern, Self.sourcePattern, Self.cssURLPattern, Self.bareMediaURLPattern] {
            for match in regex.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
                guard match.numberOfRanges > 1,
                      let url = resolve(ns.substring(with: match.range(at: 1)), pageURL) else { continue }
                if byURL[url] == nil { byURL[url] = candidate(url: url, title: nil, width: nil, height: nil) }
            }
        }

        for match in Self.srcsetPattern.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
            guard match.numberOfRanges > 1 else { continue }
            let rawSet = ns.substring(with: match.range(at: 1))
            let best = rawSet
                .split(separator: ",")
                .compactMap { entry -> (url: String, weight: Double)? in
                    let parts = entry.trimmingCharacters(in: .whitespaces).split(separator: " ")
                    guard let urlPart = parts.first else { return nil }
                    let weight: Double
                    if parts.count > 1 {
                        let descriptor = String(parts[1]).lowercased()
                        weight = Double(descriptor.trimmingCharacters(in: CharacterSet(charactersIn: "wx"))) ?? 1
                    } else {
                        weight = 1
                    }
                    return (String(urlPart), weight)
                }
                .max(by: { $0.weight < $1.weight })

            if let best, let url = resolve(best.url, pageURL), byURL[url] == nil {
                byURL[url] = candidate(url: url, title: nil, width: nil, height: nil)
            }
        }
        return Array(byURL.values)
    }

    func pagination(in html: String, pageURL: URL, pattern: String?, limit: Int) -> [URL] {
        if let pattern, pattern.contains("{n}") {
            return (2...max(2, limit + 1)).compactMap { n in
                URL(string: pattern.replacingOccurrences(of: "{n}", with: "\(n)"), relativeTo: pageURL)?.absoluteURL
            }
        }

        var out: [URL] = []
        let unescaped = html.replacingOccurrences(of: "&amp;", with: "&")
        let ns = unescaped as NSString
        let length = ns.length

        for m in Self.relNextPattern.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
            let block = ns.substring(with: m.range)
            if let href = firstCapture(Self.hrefInBlockPattern, in: block),
               let url = resolve(href, pageURL) { out.append(url) }
        }

        var numbered: [(Int, URL)] = []
        for m in Self.anchorPattern.matches(in: unescaped, range: NSRange(location: 0, length: length)) {
            let href = ns.substring(with: m.range(at: 1))
            guard let num = Self.pageNumber(in: href), let url = resolve(href, pageURL) else { continue }
            numbered.append((num, url))
        }
        if !numbered.isEmpty {
            let maxSeen = numbered.map { $0.0 }.max() ?? 1
            for n in 2...min(maxSeen, limit + 1) {
                if let pick = numbered.first(where: { $0.0 == n })?.1 { out.append(pick) }
            }
        }

        var uniq: [URL] = []
        var seen = Set<URL>()
        for url in out where seen.insert(url).inserted { uniq.append(url) }
        return Array(uniq.prefix(limit))
    }

    private static func pageNumber(in href: String) -> Int? {
        let ns = href as NSString
        guard let match = Self.pageNumberPattern.firstMatch(
            in: href, range: NSRange(location: 0, length: ns.length)), match.numberOfRanges >= 2 else { return nil }
        for index in 1..<match.numberOfRanges where match.range(at: index).location != NSNotFound {
            return Int(ns.substring(with: match.range(at: index)))
        }
        return nil
    }

    private func candidate(url: URL, title: String?, width: Int?, height: Int?) -> Candidate {
        Candidate(url: url, title: clean(title), tags: tags(for: url), category: category(for: url), width: width, height: height)
    }

    private func clean(_ text: String?) -> String? {
        guard var text = text?.removingPercentEncoding else { return nil }
        text = text.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count > 2 else { return nil }
        return String(text.prefix(140))
    }

    private func tags(for url: URL) -> [String] { segments(of: url) }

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
            .replacingOccurrences(of: "\\/", with: "/")
            .trimmingCharacters(in: .whitespaces)
        guard !cleaned.hasPrefix("data:"),
              var url = URL(string: cleaned, relativeTo: pageURL)?.absoluteURL else { return nil }
        guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        comps.fragment = nil
        url = comps.url ?? url
        return isCandidate(url) ? url : nil
    }

    private func isCandidate(_ url: URL) -> Bool {
        guard url.scheme == "https" || url.scheme == "http" else { return false }
        if AdFilter.isAdURL(url) { return false }
        let ext = url.pathExtension.lowercased()
        if Self.textExtensions.contains(ext) { return false }
        // Accept extensionless media/CDN URLs too; the MIME validator decides actual type.
        return true
    }
}
