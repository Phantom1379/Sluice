import Foundation

struct MediaValidator {
    struct Rule {
        let kind: MediaKind
        let minBytes: Int64
        let maxBytes: Int64
    }

    static let rules: [String: Rule] = [
        "image/gif": Rule(kind: .gif, minBytes: 1, maxBytes: 250_000_000),
        "image/apng": Rule(kind: .gif, minBytes: 1, maxBytes: 250_000_000),
        "image/webp": Rule(kind: .image, minBytes: 1, maxBytes: 250_000_000),
        "image/png": Rule(kind: .image, minBytes: 1, maxBytes: 250_000_000),
        "image/jpeg": Rule(kind: .image, minBytes: 1, maxBytes: 250_000_000),
        "image/avif": Rule(kind: .image, minBytes: 1, maxBytes: 250_000_000),
        "image/heic": Rule(kind: .image, minBytes: 1, maxBytes: 250_000_000),
        "video/mp4": Rule(kind: .video, minBytes: 1, maxBytes: 250_000_000),
        "video/quicktime": Rule(kind: .video, minBytes: 1, maxBytes: 250_000_000),
        "video/x-m4v": Rule(kind: .video, minBytes: 1, maxBytes: 250_000_000),
        "application/vnd.apple.mpegurl": Rule(kind: .video, minBytes: 1, maxBytes: 25_000_000),
        "application/x-mpegurl": Rule(kind: .video, minBytes: 1, maxBytes: 25_000_000),
        "audio/mpegurl": Rule(kind: .video, minBytes: 1, maxBytes: 25_000_000)
    ]

    func validate(_ url: URL, refererURL: URL? = nil) async -> MediaKind? {
        if let refererURL, let kind = await probe(url, referer: refererURL.absoluteString) { return kind }
        if let host = url.host, let kind = await probe(url, referer: "https://\(host)/") { return kind }
        return await probe(url, referer: nil)
    }

    private func probe(_ url: URL, referer: String?) async -> MediaKind? {
        if let kind = await request(url, referer: referer, head: true) { return kind }
        return await request(url, referer: referer, head: false)
    }

    private func request(_ url: URL, referer: String?, head: Bool) async -> MediaKind? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = head ? "HEAD" : "GET"
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("image/avif,image/webp,image/gif,image/*,video/*;q=0.9,*/*;q=0.5",
                         forHTTPHeaderField: "Accept")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }
        if !head { request.setValue("bytes=0-1023", forHTTPHeaderField: "Range") }

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200 || http.statusCode == 206,
              let mime = http.mimeType?.lowercased() else { return nil }

        let rule: Rule
        if let matched = Self.rules[mime] {
            rule = matched
        } else if mime == "application/octet-stream" || mime == "binary/octet-stream",
                  let inferred = inferRule(from: url, data: data) {
            rule = inferred
        } else {
            return nil
        }

        let size = http.expectedContentLength
        if size > 0, size < rule.minBytes { return nil }
        if size > rule.maxBytes { return nil }
        if rule.kind == .video, size <= 0,
           !HTMLExtractor.videoExtensions.contains(url.pathExtension.lowercased()) { return nil }
        if !head, data.isEmpty { return nil }
        return rule.kind
    }

    private func inferRule(from url: URL, data: Data) -> Rule? {
        let bytes = Array(data.prefix(16))
        if bytes.starts(with: Array("GIF87a".utf8)) || bytes.starts(with: Array("GIF89a".utf8)) {
            return Self.rules["image/gif"]
        }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return Self.rules["image/png"]
        }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) {
            return Self.rules["image/jpeg"]
        }
        if bytes.count >= 12, String(bytes: bytes[8..<12], encoding: .ascii) == "WEBP" {
            return Self.rules["image/webp"]
        }
        if bytes.count >= 12, String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            if brand.hasPrefix("qt") { return Self.rules["video/quicktime"] }
            if brand.hasPrefix("avif") { return Self.rules["image/avif"] }
            if brand.hasPrefix("heic") || brand.hasPrefix("heix") { return Self.rules["image/heic"] }
            return Self.rules["video/mp4"]
        }

        // Fall back to a known extension only after checking the response bytes.
        let ext = url.pathExtension.lowercased()
        if HTMLExtractor.gifExtensions.contains(ext) { return Self.rules["image/gif"] }
        if ext == "m3u8" { return Self.rules["application/vnd.apple.mpegurl"] }
        if HTMLExtractor.videoExtensions.contains(ext) { return Self.rules["video/mp4"] }
        if HTMLExtractor.imageExtensions.contains(ext) { return Self.rules["image/jpeg"] }
        return nil
    }

    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
}