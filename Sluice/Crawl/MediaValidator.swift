import Foundation

struct MediaValidator {
    struct Rule {
        let kind: MediaKind
        let minBytes: Int64
        let maxBytes: Int64
    }

    static let rules: [String: Rule] = [
        "image/gif": Rule(kind: .gif, minBytes: 8_000, maxBytes: 40_000_000),
        "image/apng": Rule(kind: .gif, minBytes: 8_000, maxBytes: 40_000_000),
        "image/webp": Rule(kind: .image, minBytes: 12_000, maxBytes: 30_000_000),
        "image/png": Rule(kind: .image, minBytes: 12_000, maxBytes: 30_000_000),
        "image/jpeg": Rule(kind: .image, minBytes: 15_000, maxBytes: 30_000_000),
        "image/avif": Rule(kind: .image, minBytes: 12_000, maxBytes: 30_000_000),
        "image/heic": Rule(kind: .image, minBytes: 15_000, maxBytes: 30_000_000),
        "video/mp4": Rule(kind: .video, minBytes: 40_000, maxBytes: 140_000_000),
        "video/webm": Rule(kind: .video, minBytes: 40_000, maxBytes: 140_000_000),
        "video/quicktime": Rule(kind: .video, minBytes: 40_000, maxBytes: 140_000_000),
        "video/x-m4v": Rule(kind: .video, minBytes: 40_000, maxBytes: 140_000_000)
    ]

    func validate(_ url: URL) async -> MediaKind? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer")
        request.setValue("image/avif,image/webp,image/gif,image/*,video/*;q=0.9,*/*;q=0.5",
                         forHTTPHeaderField: "Accept")
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              http.statusCode == 200,
              let mime = http.mimeType?.lowercased(),
              let rule = Self.rules[mime] else { return nil }
        let size = http.expectedContentLength
        if size > 0, size < rule.minBytes { return nil }
        if size > rule.maxBytes { return nil }
        if rule.kind == .video, size <= 0 {
            guard HTMLExtractor.videoExtensions.contains(url.pathExtension.lowercased()) else { return nil }
        }
        return rule.kind
    }

    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"
}
