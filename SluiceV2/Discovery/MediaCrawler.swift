import Foundation

struct CrawlUpdate: Sendable {
    let status: String
    let pages: Int
    let found: Int
}

actor MediaCrawler {
    private let extractor = MediaExtractor()
    private let validator = MediaValidator()

    func crawl(source: MediaSource, pageLimit: Int = 80,
               progress: @Sendable (CrawlUpdate) async -> Void,
               batch: @Sendable ([MediaAsset]) async -> Void) async {
        let start = source.url
        let host = start.host ?? ""
        var queue: [URL] = [start]
        var visited = Set<String>()
        var discovered = Set<String>()
        var pageCount = 0
        let limit = max(1, min(pageLimit, 250))

        while !queue.isEmpty && pageCount < limit && !Task.isCancelled {
            let page = queue.removeFirst()
            guard visited.insert(page.absoluteString).inserted else { continue }
            pageCount += 1
            await progress(CrawlUpdate(status: "Opening \(page.host ?? page.absoluteString) · page \(pageCount)", pages: pageCount, found: discovered.count))

            // Fetch source HTML and a WebKit-rendered DOM for the first pages.
            // A non-empty HTTP response may only be a shell, gate, placeholder
            // thumbnails, or pre-hydration HTML rather than the actual gallery.
            let directHTML = await fetchHTML(page)
            if Task.isCancelled { break }
            let renderedHTML: String
            if pageCount <= 12 && !Task.isCancelled {
                renderedHTML = await RenderedPageHarvester.shared.harvest(page)
            } else {
                renderedHTML = ""
            }
            let html = [directHTML, renderedHTML].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
            guard !html.isEmpty else {
                await progress(CrawlUpdate(status: "Could not read page \(pageCount) · trying linked pages", pages: pageCount, found: discovered.count))
                continue
            }

            let candidates = extractor.extract(from: html, pageURL: page)
            var fresh: [MediaAsset] = []
            var pageSeen = Set<String>()
            for candidate in candidates {
                if Task.isCancelled { break }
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

            if pageCount < limit {
                for link in extractor.pageLinks(from: html, pageURL: page, sameHost: host) {
                    if !visited.contains(link.absoluteString) && queue.count < limit * 2 {
                        queue.append(link)
                    }
                }
            }
            await progress(CrawlUpdate(status: "Scanned \(pageCount) pages · \(discovered.count) media found", pages: pageCount, found: discovered.count))
        }
        let finalStatus = Task.isCancelled ? "Scan stopped · \(discovered.count) media found" : (discovered.isEmpty ? "Finished · no verified media found; site kept for retry" : "Finished · \(discovered.count) media found")
        await progress(CrawlUpdate(status: finalStatus, pages: pageCount, found: discovered.count))
    }

    private func fetchHTML(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 18)
        request.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Mobile Safari/604.1", forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml,*/*;q=0.8", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              data.count < 15_000_000,
              let mime = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? "",
              mime.contains("text/html") || mime.contains("application/xhtml+xml") || mime.isEmpty else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
