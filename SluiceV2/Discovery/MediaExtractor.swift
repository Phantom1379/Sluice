import Foundation

struct MediaCandidate: Hashable, Sendable {
    let url: URL
    let title: String
}

struct MediaExtractor {
    private let attributeNames = [
        "src", "href", "data-src", "data-original", "data-lazy-src", "data-full",
        "data-large-file", "data-video", "data-mp4", "data-gif", "data-image",
        "data-poster", "poster", "content", "srcset", "data-srcset"
    ]
    private let mediaExtensions: Set<String> = [
        "gif", "apng", "png", "jpg", "jpeg", "jpe", "jfif", "webp", "avif",
        "heic", "heif", "tif", "tiff", "bmp", "svg", "ico", "cur", "jxl", "jp2", "j2k", "jpf", "jpx", "jpm", "mj2", "dng", "cr2", "nef", "arw", "raf", "rw2", "orf", "pef",
        "mp4", "m4v", "mov", "webm", "m3u8", "mpd", "3gp", "3g2", "mpg",
        "mpeg", "mpe", "m2v", "ts", "mts", "m2ts", "avi", "mkv", "ogv", "ogg", "flv", "f4v", "wmv", "asf", "vob", "rm", "rmvb", "divx", "dv", "mxf"
    ]

    func extract(from html: String, pageURL: URL) -> [MediaCandidate] {
        var results: [String: MediaCandidate] = [:]
        let tagPattern = #"<(?:img|video|source|a|meta|image|picture|object|embed)\b[^>]*>"#
        guard let tagRegex = try? NSRegularExpression(pattern: tagPattern, options: [.caseInsensitive]) else { return [] }
        // Sites often serialize URLs in JSON with escaped slashes.
        let normalizedHTML = html
            .replacingOccurrences(of: "\\/", with: "/")
            .replacingOccurrences(of: "\\u0026", with: "&")
            .replacingOccurrences(of: "&amp;", with: "&")
        let ns = normalizedHTML as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        for match in tagRegex.matches(in: normalizedHTML, range: fullRange) {
            let tag = ns.substring(with: match.range)
            let title = capture(#"(?:alt|title|aria-label)\s*=\s*["']([^"']{1,240})["']"#, in: tag) ?? pageURL.host ?? "Media"
            for name in attributeNames {
                let escaped = NSRegularExpression.escapedPattern(for: name)
                let pattern = "\\b" + escaped + #"\s*=\s*["']([^"']{4,5000})["']"#
                guard let value = capture(pattern, in: tag) else { continue }
                let values = name.contains("srcset")
                    ? value.split(separator: ",").compactMap { $0.split(whereSeparator: \.isWhitespace).first.map(String.init) }
                    : [value]
                for raw in values {
                    if let url = resolve(raw, relativeTo: pageURL) {
                        results[url.absoluteString] = MediaCandidate(url: url, title: title)
                    }
                }
            }
        }

        let barePattern = #"(?:(?:https?:)?//[^\s"'<>\\]+|/[^\s"'<>\\]+)"#
        if let regex = try? NSRegularExpression(pattern: barePattern, options: [.caseInsensitive]) {
            for match in regex.matches(in: normalizedHTML, range: fullRange) {
                let raw = ns.substring(with: match.range)
                guard let url = resolve(raw, relativeTo: pageURL), isMediaLike(url) else { continue }
                results[url.absoluteString] = results[url.absoluteString] ?? MediaCandidate(url: url, title: pageURL.host ?? "Media")
            }
        }
        // Original media URLs are frequently embedded in JSON bootstrap data.
        let jsonMediaPattern = #""(?:image|imageUrl|image_url|contentUrl|content_url|videoUrl|video_url|mediaUrl|media_url|fileUrl|file_url|original|originalUrl|large|full)"\s*:\s*"([^"]{6,5000})""#
        if let jsonRegex = try? NSRegularExpression(pattern: jsonMediaPattern, options: [.caseInsensitive]) {
            for match in jsonRegex.matches(in: normalizedHTML, range: fullRange) {
                let raw = ns.substring(with: match.range(at: 1))
                if let url = resolve(raw, relativeTo: pageURL) {
                    results[url.absoluteString] = results[url.absoluteString] ??
                        MediaCandidate(url: url, title: pageURL.host ?? "Media")
                }
            }
        }

        // CSS background-image URLs are used by some gallery tile layouts.
        let cssPattern = #"url\(\s*['"]?([^'")\s]+)['"]?\s*\)"#
        if let cssRegex = try? NSRegularExpression(pattern: cssPattern, options: [.caseInsensitive]) {
            for match in cssRegex.matches(in: normalizedHTML, range: fullRange) {
                let raw = ns.substring(with: match.range(at: 1))
                if let url = resolve(raw, relativeTo: pageURL), isMediaLike(url) {
                    results[url.absoluteString] = results[url.absoluteString] ??
                        MediaCandidate(url: url, title: pageURL.host ?? "Media")
                }
            }
        }
        return Array(results.values)
    }

    func pageLinks(from html: String, pageURL: URL, sameHost host: String) -> [URL] {
        guard let regex = try? NSRegularExpression(pattern: #"<a\b[^>]*href\s*=\s*["']([^"']{1,2000})["']"#, options: [.caseInsensitive]) else { return [] }
        let ns = html as NSString
        let range = NSRange(location: 0, length: ns.length)
        var found = Set<String>()
        return regex.matches(in: html, range: range).compactMap { match in
            let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                  url.host?.lowercased() == host.lowercased(),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  !AdHostFilter.isAdvertisingHost(url), !isMediaLike(url),
                  found.insert(url.absoluteString).inserted else { return nil }
            return url
        }
    }

    private func capture(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              match.numberOfRanges > 1 else { return nil }
        return (text as NSString).substring(with: match.range(at: 1))
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\\/", with: "/")
    }

    private func resolve(_ raw: String, relativeTo page: URL) -> URL? {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "\\/", with: "/")
        guard !clean.isEmpty, !clean.lowercased().hasPrefix("data:"),
              let url = URL(string: clean, relativeTo: page)?.absoluteURL,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              !AdHostFilter.isAdvertisingHost(url) else { return nil }
        return url
    }

    private func isMediaLike(_ url: URL) -> Bool {
        mediaExtensions.contains(url.pathExtension.lowercased())
    }
}
