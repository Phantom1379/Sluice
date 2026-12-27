import Foundation

struct CrawlUpdate: Sendable {
    let status: String
    let pages: Int
    let found: Int
}

actor MediaCrawler {
    private let extractor = MediaExtractor()
    private let validator = MediaValidator()
    private var active = Set<String>()

    func crawl(source: MediaSource, pageLimit: Int = 80,
               progress: @Sendable (CrawlUpdate) async -> Void,
               batch: @Sendable ([MediaAsset]) async -> Void) async {
        let start = source.url
        let key = start.absoluteString
        guard active.insert(key).inserted else { return }
        defer { active.remove(key) }

        let host = start.host ?? ""
        var queue: [URL] = [start]
        var visited = Set<String>()
        var discovered = Set<String>()
        var pageCount = 0

        while !queue.isEmpty && pageCount < max(1, min(pageLimit, 250)) && !Task.isCancelled {
            let page = queue.removeFirst()
            guard visited.insert(page.absoluteString).inserted else { continue }
            pageCount += 1
            await progress(CrawlUpdate(status: "Scanning \(pageCount) · \(discovered.count) found", pages: pageCount, found: discovered.count))

            guard let html = await fetchHTML(page) else { continue }
            var candidates = extractor.extract(from: html, pageURL: page)
            if pageCount <= 8 && !Task.isCancelled {
                let rendered = await RenderedPageHarvester.shared.harvest(page)
                candidates += extractor.extract(from: rendered, pageURL: page)
            }

            var fresh: [MediaAsset] = []
            var pageSeen = Set<String>()
            for candidate in candidates {
                let exact = candidate.url.absoluteString
                guard pageSeen.insert(exact).inserted, discovered.insert(exact).inserted else { continue }
                guard let kind = await validator.validate(candidate.url, referer: page) else {
                    discovered.remove(exact)
                    continue
                }
                fresh.append(MediaAsset(url: candidate.url, pageURL: page, kind: kind,
                                        title: candidate.title, sourceID: source.id))
            }
            if !fresh.isEmpty { await batch(fresh) }

            if pageCount < pageLimit {
                for link in extractor.pageLinks(from: html, pageURL: page, sameHost: host) {
                    if !visited.contains(link.absoluteString) && queue.count < pageLimit * 2 {
                        queue.append(link)
                    }
                }
            }
        }
        await progress(CrawlUpdate(status: "Finished · \(discovered.count) media URLs checked", pages: pageCount, found: discovered.count))
    }

    private func fetchHTML(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 22)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              data.count < 15_000_000 else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
