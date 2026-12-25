import Foundation

struct CrawlProgress: Sendable {
    let status: String
    let pagesVisited: Int
    let itemsFound: Int
}

actor CrawlEngine {
    private let extractor = HTMLExtractor()
    private let validator = MediaValidator()
    private let discovery = SiteDiscovery()
    private let links = LinkExtractor()
    private var activeKeys = Set<String>()

    func crawl(
        source: Source,
        budget: Int,
        useAI: Bool,
        onProgress: @Sendable (CrawlProgress) async -> Void,
        onBatch: @Sendable ([GifItem]) async -> Void
    ) async -> [GifItem] {
        guard let start = source.baseURL, !activeKeys.contains(source.canonicalKey) else { return [] }
        activeKeys.insert(source.canonicalKey)
        defer { activeKeys.remove(source.canonicalKey) }

        let wholeSite = source.wholeSite ?? true
        let maxDepth = min(max(source.crawlDepth, 1), 5)
        let cap = min(max(budget, 5), 600)
        var rules = RobotsRules()

        var frontier: [(url: URL, score: Int, depth: Int)] = [(start, 100, 0)]
        if wholeSite {
            await onProgress(CrawlProgress(status: "reading sitemap", pagesVisited: 0, itemsFound: 0))
            rules = await discovery.robots(host: source.host)
            if UserDefaults.standard.bool(forKey: "ignoreRobots") { rules.disallowed = [] }
            let seeds = await discovery.sitemapPages(rules: rules, host: source.host, limit: min(cap, 200))
            for url in seeds where rules.allows(url) {
                frontier.append((url, discovery.score(url), 1))
            }
            await onProgress(CrawlProgress(status: "\(seeds.count) pages mapped", pagesVisited: 0, itemsFound: 0))
        }

        var results: [GifItem] = []
        var visited = Set<String>()
        var pageCount: [String: Int] = [:]
        var items: [String: GifItem] = [:]
        var pages = 0
        var seenMotion = false

        while !frontier.isEmpty, pages < cap {
            if Task.isCancelled { break }

            frontier.sort { $0.score > $1.score }
            let node = frontier.removeFirst()
            guard visited.insert(URLNormalizer.canonical(node.url)).inserted else { continue }
            guard rules.allows(node.url) else { continue }

            pages += 1
            await onProgress(CrawlProgress(
                status: "page \(pages)/\(cap) · \(items.count) found",
                pagesVisited: pages,
                itemsFound: items.count
            ))
            try? await Task.sleep(for: .milliseconds(350))

            guard let raw = await fetch(node.url) else { continue }
            let stripped = AdFilter.stripNoise(raw)

            var found = extractor.candidates(in: stripped, pageURL: node.url)
            if found.count < 3 || (!seenMotion && pages <= 5), !Task.isCancelled {
                await onProgress(CrawlProgress(
                    status: "rendering page \(pages)",
                    pagesVisited: pages,
                    itemsFound: items.count
                ))
                let rendered = await WebKitHarvester.shared.harvest(node.url)
                found += extractor.candidates(in: AdFilter.stripNoise(rendered), pageURL: node.url)
            }
            var seenURL = Set<String>()
            found = found.filter { seenURL.insert(URLNormalizer.canonical($0.url)).inserted }
            if found.contains(where: { HTMLExtractor.motionExtensions.contains($0.url.pathExtension.lowercased()) }) {
                seenMotion = true
            }

            let pending = found.prefix(160).filter { candidate in
                let key = URLNormalizer.canonical(candidate.url)
                pageCount[key, default: 0] += 1
                return items[key] == nil
            }

            var pageFresh: [GifItem] = []
            let batchSize = 6
            for startIdx in stride(from: 0, to: pending.count, by: batchSize) {
                if Task.isCancelled { break }
                let slice = Array(pending[startIdx..<min(startIdx + batchSize, pending.count)])
                let pageURL = node.url
                let validated = await withTaskGroup(of: (Candidate, MediaKind, AIVerdict?).self) { group in
                    for candidate in slice {
                        group.addTask {
                            let ambiguous = candidate.title == nil || candidate.title!.count < 4
                            var verdict: AIVerdict?
                            if useAI, ambiguous {
                                verdict = await AIClassifier.classify(candidate, pageHost: source.host)
                            }
                            if verdict?.isJunk == true { return (candidate, .image, verdict) }
                            guard let kind = await self.validator.validate(candidate.url, refererURL: pageURL) else {
                                return (candidate, .image, AIVerdict(isJunk: true, title: nil, tags: []))
                            }
                            return (candidate, kind, verdict)
                        }
                    }
                    var out: [(Candidate, MediaKind, AIVerdict?)] = []
                    for await res in group { out.append(res) }
                    return out
                }

                for (candidate, kind, verdict) in validated where verdict?.isJunk != true {
                    let key = URLNormalizer.canonical(candidate.url)
                    var item = GifItem(urlHash: key.sha256, remoteURL: candidate.url, pageURL: node.url, kind: kind)
                    item.width = candidate.width
                    item.height = candidate.height
                    item.title = verdict?.title ?? candidate.title
                    item.category = candidate.category
                    item.tags = verdict.map { $0.tags + candidate.tags } ?? candidate.tags
                    item.sourceID = source.id
                    item.sourceHost = source.host
                    items[key] = item
                    pageFresh.append(item)
                }
            }

            if !pageFresh.isEmpty {
                await onBatch(pageFresh)
                await onProgress(CrawlProgress(
                    status: "page \(pages)/\(cap) · \(items.count) found",
                    pagesVisited: pages,
                    itemsFound: items.count
                ))
            }

            if wholeSite, node.depth < maxDepth {
                for link in links.internalLinks(in: stripped, pageURL: node.url, host: source.host)
                where rules.allows(link) && !visited.contains(URLNormalizer.canonical(link)) {
                    guard frontier.count < cap * 3 else { break }
                    frontier.append((link, discovery.score(link), node.depth + 1))
                }
            }
            if node.depth == 0 {
                let next = extractor.pagination(in: stripped, pageURL: node.url,
                                                pattern: source.paginationPattern, limit: 30)
                frontier.append(contentsOf: next.filter { rules.allows($0) }.map { ($0, 50, 1) })
            }
        }

        for (key, item) in items {
            if (pageCount[key] ?? 0) <= 3 { results.append(item) }
        }
        await onProgress(CrawlProgress(
            status: "\(results.count) kept · \(items.count - results.count) chrome dropped",
            pagesVisited: pages,
            itemsFound: results.count
        ))
        return results
    }

    private func fetch(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://\(url.host ?? "")/", forHTTPHeaderField: "Referer")
        request.setValue("text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8", forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode < 400,
              data.count < 12_000_000 else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
