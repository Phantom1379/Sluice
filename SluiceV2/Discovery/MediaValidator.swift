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
        let bytes = [UInt8](data)
        let prefix = Array(bytes.prefix(64))
        if prefix.starts(with: [0x47, 0x49, 0x46, 0x38]) { return .gif }
        if prefix.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) {
            return containsASCII("acTL", in: bytes) ? .gif : .image
        }
        if prefix.starts(with: [0xFF, 0xD8, 0xFF]) { return .image }
        if prefix.count >= 12 && String(bytes: prefix[8..<12], encoding: .ascii) == "WEBP" {
            return containsASCII("ANIM", in: bytes) ? .gif : .image
        }
        if prefix.starts(with: [0x42, 0x4D]) ||
            prefix.starts(with: [0x49, 0x49, 0x2A, 0x00]) ||
            prefix.starts(with: [0x4D, 0x4D, 0x00, 0x2A]) { return .image }
        if prefix.count >= 12 && prefix[4..<12].elementsEqual([0x6A, 0x50, 0x20, 0x20, 0x0D, 0x0A, 0x87, 0x0A]) { return .image }
        if prefix.starts(with: [0xFF, 0x0A]) ||
            (prefix.count >= 12 && prefix[4..<12].elementsEqual([0x4A, 0x58, 0x4C, 0x20, 0x0D, 0x0A, 0x87, 0x0A])) { return .image }
        // AVIF/HEIF and video share ISO-BMFF; inspect the major brand.
        if prefix.count >= 12 && String(bytes: prefix[4..<8], encoding: .ascii) == "ftyp" {
            let brand = String(bytes: prefix[8..<12], encoding: .ascii)?.lowercased() ?? ""
            if ["avif", "avis", "heic", "heix", "hevc", "hevx", "mif1", "msf1"].contains(brand) {
                return brand == "avis" || brand == "msf1" ? .gif : .image
            }
            return .video
        }
        if prefix.count >= 4 && prefix[0] == 0x00 && prefix[1] == 0x00 && prefix[2] == 0x01 && prefix[3] == 0x00 { return .image }
        let text = String(decoding: bytes.prefix(4096), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if text.hasPrefix("<svg") || (text.hasPrefix("<?xml") && text.contains("<svg")) { return .image }
        if text.hasPrefix("#extm3u") || text.contains("<mpd") { return .video }
        return nil
    }

    private func containsASCII(_ needle: String, in bytes: [UInt8]) -> Bool {
        let target = Array(needle.utf8)
        guard bytes.count >= target.count else { return false }
        for index in 0...(bytes.count - target.count) {
            if bytes[index..<(index + target.count)].elementsEqual(target) { return true }
        }
        return false
    }

    private func applyHeaders(to request: inout URLRequest, referer: URL) {
        request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(referer.absoluteString, forHTTPHeaderField: "Referer")
        request.setValue("image/avif,image/webp,image/apng,image/svg+xml,image/*,video/*,application/vnd.apple.mpegurl,application/dash+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
    }
}
