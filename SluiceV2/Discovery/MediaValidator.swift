import Foundation

struct MediaValidator {
    func validate(_ url: URL, referer: URL) async -> MediaKind? {
        var head = URLRequest(url: url, timeoutInterval: 14)
        head.httpMethod = "HEAD"
        applyHeaders(to: &head, referer: referer)
        if let (_, response) = try? await URLSession.shared.data(for: head),
           let http = response as? HTTPURLResponse,
           (200...299).contains(http.statusCode) {
            if let kind = classify(mime: http.mimeType, url: url) { return kind }
            let mime = (http.mimeType ?? "").lowercased()
            if mime == "text/html" || mime == "application/xhtml+xml" { return nil }
        }
        return await rangeProbe(url, referer: referer)
    }

    private func rangeProbe(_ url: URL, referer: URL) async -> MediaKind? {
        var request = URLRequest(url: url, timeoutInterval: 18)
        request.setValue("bytes=0-4095", forHTTPHeaderField: "Range")
        applyHeaders(to: &request, referer: referer)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode), !data.isEmpty else { return nil }
        if let kind = classify(mime: http.mimeType, url: url) { return kind }
        if data.starts(with: [0x47, 0x49, 0x46, 0x38]) { return .gif }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) || data.starts(with: [0xFF, 0xD8, 0xFF]) ||
            (data.count >= 12 && String(data: data[8..<12], encoding: .ascii) == "WEBP") { return .image }
        if data.count >= 12 && String(data: data[4..<8], encoding: .ascii) == "ftyp" { return .video }
        return nil
    }

    private func classify(mime rawMime: String?, url: URL) -> MediaKind? {
        let mime = (rawMime ?? "").lowercased()
        let ext = url.pathExtension.lowercased()
        if mime == "text/html" || mime == "application/xhtml+xml" || mime == "application/json" { return nil }
        if mime == "image/gif" || ext == "gif" || ext == "apng" { return .gif }
        if mime.hasPrefix("image/") || ["png", "jpg", "jpeg", "webp", "avif", "heic", "heif"].contains(ext) {
            return .image
        }
        if mime.hasPrefix("video/") || ["mp4", "m4v", "mov", "webm", "m3u8", "mpd"].contains(ext) ||
            mime.contains("mpegurl") || mime.contains("dash+xml") {
            return .video
        }
        return nil
    }

    private func applyHeaders(to request: inout URLRequest, referer: URL) {
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1",
                         forHTTPHeaderField: "User-Agent")
        request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
    }
}
