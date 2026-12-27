import Foundation

// Compatibility scanner ported from the original Sluice HTMLExtractor.
// It deliberately discovers extensionless and signed CDN URLs from any HTML
// attribute, not just URLs with familiar media suffixes. HTTP validation is
// the authority on whether a candidate is actually media.
struct LegacyHTMLScanner {
    private static let attributePattern = try! NSRegularExpression(
        pattern: #"(?:src|href|data-src|data-original|data-gif|data-full|data-mp4|data-video|data-hi-res-src|data-lazy-src|data-poster|poster)\s*=\s*["']([^"']{4,5000})["']"#,
        options: [.caseInsensitive])
    private static let srcsetPattern = try! NSRegularExpression(
        pattern: #"(?:srcset|data-srcset)\s*=\s*["']([^"']{4,10000})["']"#,
        options: [.caseInsensitive])
    private static let metaPattern = try! NSRegularExpression(
        pattern: #"<meta[^>]+(?:property|name)\s*=\s*["'](?:og:image|og:video|og:video:secure_url|twitter:image|twitter:player:stream)["'][^>]+content\s*=\s*["']([^"']{4,5000})["']"#,
        options: [.caseInsensitive])
    private static let sourcePattern = try! NSRegularExpression(
        pattern: #"<(?:source|video)\b[^>]+src\s*=\s*["']([^"']{4,5000})["']"#,
        options: [.caseInsensitive])
    private static let cssPattern = try! NSRegularExpression(
        pattern: #"url\(\s*["']?([^"')]{4,5000}?)['"]?\s*\)"#,
        options: [.caseInsensitive])
    private static let barePattern = try! NSRegularExpression(
        pattern: #"((?:https?:)?//[^\\s"'<>]+\\.(?:mp4|m4v|mov|webm|m3u8|mpd|3gp|3g2|mpg|mpeg|m2v|ts|mts|m2ts|avi|mkv|ogv|ogg|flv|f4v|wmv|asf|vob|rm|rmvb|divx|dv|mxf|gif|apng|png|jpe?g|jfif|webp|avif|heic|heif|tiff?|bmp|svg|ico|cur|jxl|jp2|j2k|dng|cr2|nef|arw|raf|rw2|orf|pef)(?:\\?[^\\s"'<>]*)?)"#,
        options: [.caseInsensitive])
    private static let jsonPattern = try! NSRegularExpression(
        pattern: #""(?:image|imageUrl|image_url|contentUrl|content_url|videoUrl|video_url|mediaUrl|media_url|fileUrl|file_url|original|originalUrl|large|full)"\s*:\s*"([^"]{4,5000})""#,
        options: [.caseInsensitive])
    private static let textExtensions: Set<String> = [
        "txt", "pdf", "json", "xml", "css", "js", "html", "htm", "rss"
    ]

    func candidates(in html: String, pageURL: URL) -> [MediaCandidate] {
        let normalized = html
            .replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "\\u0026", with: "&")
            .replacingOccurrences(of: "&amp;", with: "&")
        let ns = normalized as NSString
        let range = NSRange(location: 0, length: ns.length)
        var found: [String: MediaCandidate] = [:]

        // Original behaviour: scan URL-bearing attributes across the entire
        // document, including attributes in unusual/custom elements.
        for regex in [Self.attributePattern, Self.metaPattern, Self.sourcePattern, Self.cssPattern, Self.barePattern, Self.jsonPattern] {
            for match in regex.matches(in: normalized, range: range) where match.numberOfRanges > 1 {
                let raw = ns.substring(with: match.range(at: 1))
                if let url = resolve(raw, relativeTo: pageURL) {
                    found[url.absoluteString] = found[url.absoluteString] ??
                        MediaCandidate(url: url, title: pageURL.host ?? "Media")
                }
            }
        }

        // Keep every srcset candidate, not only the first or highest-density one.
        for match in Self.srcsetPattern.matches(in: normalized, range: range) where match.numberOfRanges > 1 {
            let value = ns.substring(with: match.range(at: 1))
            for entry in value.split(separator: ",") {
                guard let raw = entry.trimmingCharacters(in: .whitespacesAndNewlines)
                    .split(whereSeparator: \.isWhitespace).first,
                      let url = resolve(String(raw), relativeTo: pageURL) else { continue }
                found[url.absoluteString] = found[url.absoluteString] ??
                    MediaCandidate(url: url, title: pageURL.host ?? "Media")
            }
        }
        return Array(found.values)
    }

    func paginationLinks(in html: String, pageURL: URL, limit: Int = 30) -> [URL] {
        let normalized = html.replacingOccurrences(of: "&amp;", with: "&")
        let ns = normalized as NSString
        let range = NSRange(location: 0, length: ns.length)
        let nextPattern = #"<(?:link|a)\b[^>]*rel\s*=\s*["']next["'][^>]*href\s*=\s*["']([^"']{1,2000})["']"#
        let anchorPattern = #"<a\b[^>]*href\s*=\s*["']([^"']{1,2000})["']"#
        let pagePattern = #"[?&](?:page|p)=(\d{1,4})(?:[&]|$)|/page/(\d{1,4})(?:[/?]|$)"#
        var output: [URL] = []
        var seen = Set<String>()

        if let regex = try? NSRegularExpression(pattern: nextPattern, options: [.caseInsensitive]) {
            for match in regex.matches(in: normalized, range: range) where match.numberOfRanges > 1 {
                let raw = ns.substring(with: match.range(at: 1))
                if let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                   url.host?.lowercased() == pageURL.host?.lowercased(),
                   isPage(url), seen.insert(url.absoluteString).inserted {
                    output.append(url)
                }
            }
        }

        if let anchors = try? NSRegularExpression(pattern: anchorPattern, options: [.caseInsensitive]),
           let pageNumbers = try? NSRegularExpression(pattern: pagePattern, options: [.caseInsensitive]) {
            var numbered: [(Int, URL)] = []
            for match in anchors.matches(in: normalized, range: range) where match.numberOfRanges > 1 {
                let raw = ns.substring(with: match.range(at: 1))
                let rawNS = raw as NSString
                guard let numberMatch = pageNumbers.firstMatch(in: raw, range: NSRange(location: 0, length: rawNS.length)),
                      let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                      url.host?.lowercased() == pageURL.host?.lowercased(), isPage(url) else { continue }
                var pageNumber: Int?
                for index in 1..<numberMatch.numberOfRanges where numberMatch.range(at: index).location != NSNotFound {
                    pageNumber = Int(rawNS.substring(with: numberMatch.range(at: index)))
                    break
                }
                if let pageNumber { numbered.append((pageNumber, url)) }
            }
            let maxSeen = numbered.map(\.0).max() ?? 1
            if maxSeen >= 2 {
                for number in 2...min(maxSeen, limit + 1) {
                    if let url = numbered.first(where: { $0.0 == number })?.1,
                       seen.insert(url.absoluteString).inserted {
                        output.append(url)
                    }
                }
            }
        }
        return Array(output.prefix(limit))
    }

    private func isPage(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "php", "asp", "aspx"].contains(ext)
    }

    private func resolve(_ raw: String, relativeTo page: URL) -> URL? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\\/", with: "/")
        guard !cleaned.isEmpty, !cleaned.lowercased().hasPrefix("data:"),
              let url = URL(string: cleaned, relativeTo: page)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              !AdHostFilter.isAdvertisingHost(url),
              !Self.textExtensions.contains(url.pathExtension.lowercased()) else { return nil }
        return url
    }
}
