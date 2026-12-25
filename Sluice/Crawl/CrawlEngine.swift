import Foundation

actor CrawlEngine {
    private let extractor = HTMLExtractor()
    private let validator = MediaValidator()
    private var activeHosts = Set<String>()

    func crawl(source: Source, maxPages: Int = 8,
               onEvent: @Sendable (String) async -> Void) async -> [GifItem] {
        guard let start = source.baseURL, !activeHosts.contains(source.host) else { return [] }
        activeHosts.insert(source.host)
        defer { activeHosts.remove(source.host) }

        var results: [GifItem] = []
        var seen = Set<String>()
        var queue: [(URL, Int)] = [(start, 0)]
        var pages = 0

        while !queue.isEmpty, pages < maxPages {
            let (pageURL, depth) = queue.removeFirst()
            pages += 1
            await onEvent("crawling \(pageURL.path.prefix(40))")
            try? await Task.sleep(for: .seconds(1))

            guard let html = await fetch(pageURL) else { continue }
            var found = extractor.candidates(in: html, pageURL: pageURL)

            if found.count < 3 {
                await onEvent("rendering javascript")
                let rendered = await WebKitHarvester.shared.harvest(pageURL)
                found = extractor.candidates(in: rendered, pageURL: pageURL)
            }

            for url in found.prefix(120) {
                let hash = URLNormalizer.canonical(url).sha256
                guard seen.insert(hash).inserted else { continue }
                guard let kind = await validator.validate(url) else { continue }
                var item = GifItem(urlHash: hash, remoteURL: url, kind: kind)
                item.sourceID = source.id
                item.sourceHost = source.host
                results.append(item)
            }

            if depth < source.crawlDepth {
                queue.append(contentsOf: extractor
                    .pagination(in: html, pageURL: pageURL, pattern: source.paginationPattern, limit: 4)
                    .map { ($0, depth + 1) })
            }
            await onEvent("\(results.count) found")
        }
        return results
    }

    private func fetch(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode < 400,
              data.count < 12_000_000 else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
