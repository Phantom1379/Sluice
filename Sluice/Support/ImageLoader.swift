import UIKit
import AVFoundation

actor ImageLoader {
    static let shared = ImageLoader()

    private var memory = NSCache<NSURL, UIImage>()
    private let disk: URL
    private var inFlight = [URL: Task<UIImage?, Never>]()

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        disk = base.appendingPathComponent("Media", isDirectory: true)
        try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        memory.countLimit = 120
        memory.totalCostLimit = 200 * 1024 * 1024
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = memory.object(forKey: url as NSURL) { return cached }
        if let task = inFlight[url] { return await task.value }

        let task = Task<UIImage?, Never> { [disk] in
            let file = disk.appendingPathComponent(url.absoluteString.sha256)
            var data: Data?
            if let cached = try? Data(contentsOf: file) { data = cached }
            if data == nil {
                data = try? await ImageLoader.fetch(url)
                if let data { try? data.write(to: file) }
            }
            guard let data, let image = UIImage(data: data) else { return nil }
            return image
        }

        inFlight[url] = task
        let image = await task.value
        inFlight[url] = nil
        if let image { memory.setObject(image, forKey: url as NSURL, cost: image.byteCost) }
        return image
    }

    func thumbnail(for url: URL) async -> UIImage? {
        let holder = URL(string: url.absoluteString + "#thumb")!
        if let cached = memory.object(forKey: holder as NSURL) { return cached }
        if let task = inFlight[holder] { return await task.value }

        let task = Task<UIImage?, Never> {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 900, height: 900)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
            if let cg = try? await generator.image(at: CMTime(seconds: 0.3, preferredTimescale: 600)).image {
                return UIImage(cgImage: cg)
            }
            return await self.image(for: url)
        }

        inFlight[holder] = task
        let image = await task.value
        inFlight[holder] = nil
        if let image { memory.setObject(image, forKey: holder as NSURL, cost: image.byteCost) }
        return image
    }

    func download(_ url: URL, suggestedName: String) async -> URL? {
        guard let data = try? await ImageLoader.fetch(url) else { return nil }
        let target = FileManager.default.temporaryDirectory.appendingPathComponent(suggestedName)
        try? FileManager.default.removeItem(at: target)
        guard (try? data.write(to: target)) != nil else { return nil }
        return target
    }

    func clearDisk() {
        try? FileManager.default.removeItem(at: disk)
        try? FileManager.default.createDirectory(at: disk, withIntermediateDirectories: true)
        memory.removeAllObjects()
    }

    private static func fetch(_ url: URL) async throws -> Data {
        if let data = try? await fetch(url, referer: true) { return data }
        return try await fetch(url, referer: false)
    }

    private static func fetch(_ url: URL, referer: Bool) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("image/avif,image/webp,image/gif,image/*,video/*;q=0.9,*/*;q=0.5",
                         forHTTPHeaderField: "Accept")
        if referer { request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer") }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200, !data.isEmpty else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

private extension UIImage {
    var byteCost: Int {
        guard let cg = cgImage else { return 1 }
        return cg.bytesPerRow * cg.height
    }
}
