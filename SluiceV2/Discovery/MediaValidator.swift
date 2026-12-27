import Foundation

struct MediaValidator {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1"

    func validate(_ url: URL, referer: URL) async -> MediaKind? {
        var head = URLRequest(url: url, timeoutInterval: 14)
        head.httpMethod = "HEAD"
        applyHeaders(to: &head, referer: referer)
        if let (_, response) = try? await URLSession.shared.data(for: head),
           let http = response as? HTTPURLResponse,
           (200...299).contains(http.statusCode) {
            if let kind = classify(mime: http.mimeType, url: url) { return kind }
            let mime = (http.mimeType ?? "").lowercased()
            if mime == "text/html" || mime == "application/xhtml+xml" || mime == "application/json" { return nil }
        }
        return await rangeProbe(url, referer: referer)
    }

    private func rangeProbe(_ url: URL, referer: URL) async -> MediaKind? {
        var request = URLRequest(url: url, timeoutInterval: 18)
        request.setValue("bytes=0-8191", forHTTPHeaderField: "Range")
        applyHeaders(to: &request, referer: referer)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode), !data.isEmpty else { return nil }
        if let kind = classify(mime: http.mimeType, url: url) { return kind }
        return classifySignature(data)
    }

    private func classify(mime rawMime: String?, url: URL) -> MediaKind? {
        let mime = (rawMime ?? "").lowercased().split(separator: ";").first.map(String.init) ?? ""
        let ext = url.pathExtension.lowercased()
        if ["text/html", "application/xhtml+xml", "application/json", "text/plain"].contains(mime) { return nil }

        let gifTypes: Set<String> = ["image/gif"]
        let imageMimes: Set<String> = [
            "image/png", "image/jpeg", "image/pjpeg", "image/webp", "image/avif",
            "image/heic", "image/heif", "image/heic-sequence", "image/heif-sequence",
            "image/tiff", "image/bmp", "image/x-ms-bmp", "image/svg+xml",
            "image/x-icon", "image/vnd.microsoft.icon", "image/jxl", "image/jp2"
        ]
        let imageExtensions: Set<String> = [
            "png", "jpg", "jpeg", "jpe", "jfif", "webp", "avif", "heic", "heif",
            "tif", "tiff", "bmp", "svg", "ico", "cur", "jxl", "jp2", "j2k", "jpf", "jpx", "jpm", "mj2", "dng", "cr2", "nef", "arw", "raf", "rw2", "orf", "pef"
        ]
        if gifTypes.contains(mime) || mime == "image/apng" || ext == "gif" || ext == "apng" { return .gif }
        if mime.hasPrefix("image/") || imageMimes.contains(mime) || imageExtensions.contains(ext) { return .image }

        let videoMimes: Set<String> = [
            "video/mp4", "video/quicktime", "video/x-m4v", "video/webm",
            "video/3gpp", "video/3gpp2", "video/mpeg", "video/mp2t",
            "video/x-msvideo", "video/x-matroska", "video/ogg", "video/x-flv", "video/x-ms-wmv", "video/x-ms-asf", "application/vnd.rn-realmedia",
            "application/vnd.apple.mpegurl", "application/x-mpegurl",
            "application/mpegurl", "application/dash+xml"
        ]
        let videoExtensions: Set<String> = [
            "mp4", "m4v", "mov", "webm", "m3u8", "mpd", "3gp", "3g2",
            "mpg", "mpeg", "mpe", "m2v", "ts", "mts", "m2ts", "avi",
            "mkv", "ogv", "ogg"
        ]
        if mime.hasPrefix("video/") || videoMimes.contains(mime) || videoExtensions.contains(ext) ||
            mime.contains("mpegurl") || mime.contains("dash+xml") {
            return .video
        }
        return nil
    }

    private func classifySignature(_ data: Data) -> MediaKind? {
        let b = [UInt8](data.prefix(32))
        if b.starts(with: [0x47, 0x49, 0x46, 0x38]) { return .gif }
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return .image }
        if b.starts(with: [0xFF, 0xD8, 0xFF]) { return .image }
        if b.count >= 12 && String(bytes: b[8..<12], encoding: .ascii) == "WEBP" { return .image }
        if b.count >= 12 && String(bytes: b[4..<8], encoding: .ascii) == "ftyp" { return .video }
        if b.starts(with: [0x42, 0x4D]) || b.starts(with: [0x49, 0x49, 0x2A, 0x00]) ||
            b.starts(with: [0x4D, 0x4D, 0x00, 0x2A]) { return .image }
        if b.count >= 4 && b[0] == 0x00 && b[1] == 0x00 && b[2] == 0x01 && b[3] == 0x00 { return .image }
        return nil
    }

    private func applyHeaders(to request: inout URLRequest, referer: URL) {
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
    }
}
