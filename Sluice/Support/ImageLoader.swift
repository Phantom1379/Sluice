import UIKit
import AVFoundation
import ImageIO

actor ImageLoader {
    static let shared = ImageLoader()

    private var memory = NSCache<NSString, UIImage>()
    private let disk: URL
    private var inFlight = [String: Task<UIImage?, Never>]()

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        disk = base.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        memory.countLimit = 140
        memory.totalCostLimit = 220 * 1024 * 1024
    }

    func image(for url: URL, referer: URL? = nil, maxPixel: Int = 480) async -> UIImage? {
        let cacheKey = "\(url.absoluteString)#\(maxPixel)"
        if let cached = memory.object(forKey: cacheKey as NSString) { return cached }
        if let task = inFlight[cacheKey] { return await task.value }

        let task = Task<UIImage?, Never> { [disk] in
            let file = disk.appendingPathComponent(url.absoluteString.sha256)
            var data: Data?
            if let cached = try? Data(contentsOf: file) { data = cached }
            if data == nil {
                data = try? await ImageLoader.fetch(url, referer: referer)
                if let data { try? data.write(to: file) }
            }
            guard let data, let image = ImageLoader.decode(data, maxPixel: maxPixel) else { return nil }
            return image
        }

        inFlight[cacheKey] = task
        let image = await task.value
        inFlight[cacheKey] = nil
        if let image { memory.setObject(image, forKey: cacheKey as NSString, cost: image.byteCost) }
        return image
    }

    func thumbnail(for url: URL, referer: URL? = nil) async -> UIImage? {
        let cacheKey = "\(url.absoluteString)#thumb"
        if let cached = memory.object(forKey: cacheKey as NSString) { return cached }
        if let task = inFlight[cacheKey] { return await task.value }

        let task = Task<UIImage?, Never> {
            var headers: [String: String] = ["User-Agent": MediaValidator.userAgent]
            if let ref = referer?.absoluteString ?? url.host.map({ "https://\($0)/" }) {
                headers["Referer"] = ref
            }
            let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 900, height: 900)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
            if let cg = try? await generator.image(at: CMTime(seconds: 0.3, preferredTimescale: 600)).image {
                return UIImage(cgImage: cg)
            }
            return await self.image(for: url, referer: referer, maxPixel: 480)
        }

        inFlight[cacheKey] = task
        let image = await task.value
        inFlight[cacheKey] = nil
        if let image { memory.setObject(image, forKey: cacheKey as NSString, cost: image.byteCost) }
        return image
    }

    func download(_ url: URL, suggestedName: String, referer: URL? = nil) async -> URL? {
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(suggestedName)
        try? FileManager.default.removeItem(at: target)

        if let referer, let file = await streamDownload(url, to: target, referer: referer.absoluteString) { return file }
        if let host = url.host, let file = await streamDownload(url, to: target, referer: "https://\(host)/") { return file }
        return await streamDownload(url, to: target, referer: nil)
    }

    private func streamDownload(_ url: URL, to target: URL, referer: String?) async -> URL? {
        var request = URLRequest(url: url, timeoutInterval: 90)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        if let referer { request.setValue(referer, forHTTPHeaderField: "Referer") }

        guard let (tempURL, response) = try? await URLSession.shared.download(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            return nil
        }
        do {
            try FileManager.default.moveItem(at: tempURL, to: target)
            return target
        } catch {
            try? FileManager.default.copyItem(at: tempURL, to: target)
            try? FileManager.default.removeItem(at: tempURL)
            return FileManager.default.fileExists(atPath: target.path) ? target : nil
        }
    }

    func clearDisk() {
        try? FileManager.default.removeItem(at: disk)
        try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        memory.removeAllObjects()
    }

    /// Decodes animated GIF, animated WebP, and APNG frames via ImageIO; downsamples static images.
    private static func decode(_ data: Data, maxPixel: Int) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let total = CGImageSourceGetCount(source)
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                       kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: maxPixel] as CFDictionary

        guard total > 1 else {
            if let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options) {
                return UIImage(cgImage: cg)
            }
            return UIImage(data: data)
        }

        let step = max(1, total / 80)
        var frames: [UIImage] = []
        var duration = 0.0
        for index in 0..<total {
            let delay = frameDelay(source: source, index: index)
            duration += delay
            if index % step == 0, let cg = CGImageSourceCreateThumbnailAtIndex(source, index, options) {
                frames.append(UIImage(cgImage: cg))
            }
        }
        guard !frames.isEmpty else { return UIImage(data: data) }
        return UIImage.animatedImage(with: frames, duration: max(duration, 0.2))
    }

    private static func frameDelay(source: CGImageSource, index: Int) -> Double {
        let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        if let gif = props?[kCGImagePropertyGIFDictionary] as? [CFString: Any] {
            let d = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
            return d > 0.011 ? d : 0.1
        }
        if let webp = props?[kCGImagePropertyWebPDictionary] as? [CFString: Any] {
            let d = (webp[kCGImagePropertyWebPUnclampedDelayTime] as? Double)
                ?? (webp[kCGImagePropertyWebPDelayTime] as? Double) ?? 0.1
            return d > 0.011 ? d : 0.1
        }
        if let png = props?[kCGImagePropertyPNGDictionary] as? [CFString: Any] {
            let d = (png[kCGImagePropertyAPNGUnclampedDelayTime] as? Double)
                ?? (png[kCGImagePropertyAPNGDelayTime] as? Double) ?? 0.1
            return d > 0.011 ? d : 0.1
        }
        return 0.1
    }

    private static func fetch(_ url: URL, referer: URL?) async throws -> Data {
        if let referer, let data = try? await fetch(url, refererHeader: referer.absoluteString) { return data }
        if let host = url.host, let data = try? await fetch(url, refererHeader: "https://\(host)/") { return data }
        return try await fetch(url, refererHeader: nil)
    }

    private static func fetch(_ url: URL, refererHeader: String?) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("image/avif,image/webp,image/gif,image/*,video/*;q=0.9,*/*;q=0.5",
                         forHTTPHeaderField: "Accept")
        if let refererHeader { request.setValue(refererHeader, forHTTPHeaderField: "Referer") }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

private extension UIImage {
    var byteCost: Int {
        guard let cg = images?.first?.cgImage ?? cgImage else { return 1 }
        return cg.bytesPerRow * cg.height * max(1, images?.count ?? 1)
    }
}
