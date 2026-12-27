import Foundation
import CryptoKit

extension String {
    var sha256: String {
        SHA256.hash(data: Data(utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum URLNormalizer {
    static func normalize(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var comps = URLComponents(string: text),
              let host = comps.host?.lowercased(), !host.isEmpty else { return nil }
        comps.scheme = "https"
        comps.host = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        comps.fragment = nil
        comps.queryItems = comps.queryItems?.filter { !$0.name.hasPrefix("utm_") }
        if comps.queryItems?.isEmpty == true { comps.queryItems = nil }
        return comps.url
    }

    static func canonical(_ url: URL) -> String {
        // Preserve path case and query parameters: signed CDN URLs are often case-sensitive.
        return url.absoluteString
    }
}
