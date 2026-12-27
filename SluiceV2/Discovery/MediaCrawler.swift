import Foundation

struct CrawlUpdate: Sendable {
    let status: String
    let pages: Int
    let found: Int
}

// V2 data-model adapter around the original Sluice crawl strategy:
// sitemap seeding, ranked internal links, pagination, rendered-page fallback,
// and concurrent HTTP validation. No AI classification or semantic filtering.
actor MediaCrawler {
    private let extractor = LegacyHTMLScanner()
    private let validator = MediaValidator()
    private let siteDiscovery = V2SiteDiscovery()
    private let linkExtractor = V2LinkExtractor()

    func crawl(source: MediaSource, pageLimit: Int = 80,
               progress: @Sendable (CrawlUpdate) async -> Void,
               batch: @Sendable ([MediaAsset]) async -> Void) async {
        let start = source.url
        guard let host = start.host else {
            await progress(CrawlUpdate(status: "Invalid website address", pages: 0, found: 0))
            return
        }

        let cap = max(1, min(pageLimit, 250))
        let maxDepth = 5
        var rules = await siteDiscovery.robots(host: host)
        var frontier: [(url: URL, score: Int, depth: Int)] = [(start, 100, 0)]

        await progress(CrawlUpdate(status: "Reading sitemap", pages: 0, found: 0))
        let sitemap = await siteDiscovery.sitemapPages(rules: rules, host: host, limit: min(cap, 200))
        for url in sitemap where rules.allows(url) {
            frontier.append((url, siteDiscovery.score(url), 1))
        }
        await progress(CrawlUpdate(status: "\(sitemap.count) sitemap pages mapped", pages: 0, found: 0))

        var visited = Set<String>()
        var discovered = Set<String>()
        var pageCount = 0
        var seenMotion = false

        while !frontier.isEmpty && pageCount < cap && !Task.isCancelled {
            frontier.sort { $0.score > $1.score }
            let node = frontier.removeFirst()
            guard visited.insert(node.url.absoluteString).inserted,
                  rules.allows(node.url) else { continue }

            pageCount += 1
            await progress(CrawlUpdate(
                status: "Page \(pageCount)/\(cap) · \(discovered.count) media verified",
                pages: pageCount, found: discovered.count
            ))

            guard let rawHTML = await fetchHTML(node.url), !Task.isCancelled else {
                await progress(CrawlUpdate(status: "Could not read page \(pageCount) · trying other pages",
                                           pages: pageCount, found: discovered.count))
                continue
            }

            // Match the original crawler's rendered fallback: render when the
            // static HTML yields very few candidates, or motion media has not
            // appeared on the first few pages. This avoids relying on a shell
            // or placeholder-only server response.
            var html = rawHTML
            var candidates = extractor.candidates(in: rawHTML, pageURL: node.url)
            if (candidates.count < 3 || (!seenMotion && pageCount <= 5)) && !Task.isCancelled {
                await progress(CrawlUpdate(status: "Rendering page \(pageCount)", pages: pageCount,
                                           found: discovered.count))
                let rendered = await RenderedPageHarvester.shared.harvest(node.url)
                if !rendered.isEmpty {
                    html += "\n" + rendered
                    candidates += extractor.candidates(in: rendered, pageURL: node.url)
                }
            }

            var uniqueCandidates: [MediaCandidate] = []
            var pageSeen = Set<String>()
            for candidate in candidates where pageSeen.insert(candidate.url.absoluteString).inserted {
                uniqueCandidates.append(candidate)
            }
            if uniqueCandidates.contains(where: {
                ["gif", "mp4", "mov", "m4v", "webm", "m3u8", "mpd"].contains($0.url.pathExtension.lowercased())
            }) {
                seenMotion = true
            }

            let pending = uniqueCandidates.filter { !discovered.contains($0.url.absoluteString) }.prefix(160)
            var pageFresh: [MediaAsset] = []
            let validator = self.validator
            let batchSize = 6

            for offset in stride(from: 0, to: pending.count, by: batchSize) {
                if Task.isCancelled { break }
                let slice = Array(pending.dropFirst(offset).prefix(batchSize))
                let pageURL = node.url
                let validated = await withTaskGroup(of: (MediaCandidate, MediaKind?).self) { group in
                    for candidate in slice {
                        group.addTask {
                            let kind = await validator.validate(candidate.url, referer: pageURL)
                            return (candidate, kind)
                        }
                    }
                    var output: [(MediaCandidate, MediaKind?)] = []
                    for await result in group { output.append(result) }
                    return output
                }

                for (candidate, kind) in validated {
                    guard let kind else { continue }
                    let key = candidate.url.absoluteString
                    guard discovered.insert(key).inserted else { continue }
                    pageFresh.append(MediaAsset(url: candidate.url, pageURL: node.url, kind: kind,
                                                title: candidate.title, sourceID: source.id))
                }
            }

            if !pageFresh.isEmpty {
                await batch(pageFresh)
                await progress(CrawlUpdate(status: "Page \(pageCount) · \(discovered.count) media verified",
                                           pages: pageCount, found: discovered.count))
            }

            if node.depth < maxDepth && pageCount < cap {
                let links = linkExtractor.internalLinks(in: html, pageURL: node.url, host: host)
                for link in links where !visited.contains(link.absoluteString) {
                    guard frontier.count < cap * 3 else { break }
                    frontier.append((link, siteDiscovery.score(link), node.depth + 1))
                }
            }

            if node.depth == 0 {
                let nextPages = extractor.paginationLinks(in: html, pageURL: node.url, limit: 30)
                for next in nextPages where rules.allows(next) && !visited.contains(next.absoluteString) {
                    frontier.append((next, 50, 1))
                }
            }
        }

        let finalStatus = Task.isCancelled
            ? "Scan stopped · \(discovered.count) media verified"
            : (discovered.isEmpty
                ? "Finished · no verified media found; site kept for retry"
                : "Finished · \(discovered.count) media verified")
        await progress(CrawlUpdate(status: finalStatus, pages: pageCount, found: discovered.count))
    }

    private func fetchHTML(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
                         forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode < 400,
              data.count < 15_000_000 else { return nil }
        let mime = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        guard mime.isEmpty || mime.contains("text/html") || mime.contains("application/xhtml+xml")
                || mime.contains("application/xml") else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
