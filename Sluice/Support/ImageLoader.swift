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
        memory.countLimit = 90
        memory.totalCostLimit = 180 * 1024 * 1024
    }

    func image(for url: URL) async -> UIImage? {
        if let cached = memory.object(forKey: url as NSURL) { return cached }
        if let task = inFlight[url] { return await task.value }
        let task = Task<UIImage?, Never> { [disk] in
            let file = disk.appendingPathComponent(url.absoluteString.sha256)
            let data: Data
            if let cached = try? Data(contentsOf: file) {
                data = cached
            } else {
                guard let fetched = try? await ImageLoader.fetch(url) else { return nil }
                try? fetched.write(to: file)
                data = fetched
            }
            return UIImage(data: data)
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
            generator.maximumSize = CGSize(width: 800, height: 800)
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = CMTime(seconds: 1, preferredTimescale: 600)
            guard let cg = try? await generator.image(at: CMTime(seconds: 0.4, preferredTimescale: 600)).image else { return nil }
            return UIImage(cgImage: cg)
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
        var request = URLRequest(url: url, timeoutInterval: 45)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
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
