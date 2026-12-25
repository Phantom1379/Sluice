import Foundation

actor CrawlEngine {
    private let extractor = HTMLExtractor()
    private let validator = MediaValidator()
    private let discovery = SiteDiscovery()
    private let links = LinkExtractor()
    private var activeHosts = Set<String>()

    func crawl(source: Source, budget: Int, useAI: Bool,
               onEvent: @Sendable (String) async -> Void) async -> [GifItem] {
        guard let start = source.baseURL, !activeHosts.contains(source.host) else { return [] }
        activeHosts.insert(source.host)
        defer { activeHosts.remove(source.host) }

        let wholeSite = source.wholeSite ?? true
        let cap = min(max(budget, 5), 600)

        var frontier: [(url: URL, score: Int, depth: Int)] = [(start, 100, 0)]
        if wholeSite {
            await onEvent("reading sitemap")
            let rules = await discovery.robots(host: source.host)
            let seeds = await discovery.sitemapPages(rules: rules, host: source.host, limit: min(cap, 200))
            for url in seeds {
                frontier.append((url, discovery.score(url), 1))
            }
            await onEvent("\(seeds.count) pages mapped")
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

            pages += 1
            await onEvent("page \(pages)/\(cap) · \(items.count) found")
            try? await Task.sleep(for: .milliseconds(700))

            guard let raw = await fetch(node.url) else { continue }
            let stripped = AdFilter.stripNoise(raw)

            var found = extractor.candidates(in: raw, pageURL: node.url)
            if found.count < 3 || (!seenMotion && pages <= 5), !Task.isCancelled {
                await onEvent("rendering page \(pages)")
                let rendered = await WebKitHarvester.shared.harvest(node.url)
                found += extractor.candidates(in: rendered, pageURL: node.url)
            }
            var seenURL = Set<String>()
            found = found.filter { seenURL.insert(URLNormalizer.canonical($0.url)).inserted }
            if found.contains(where: { HTMLExtractor.motionExtensions.contains($0.url.pathExtension.lowercased()) }) {
                seenMotion = true
            }

            for candidate in found.prefix(140) {
                let key = URLNormalizer.canonical(candidate.url)
                pageCount[key, default: 0] += 1

                if items[key] == nil {
                    let ambiguous = candidate.title == nil || candidate.title!.count < 4
                    var verdict: AIVerdict?
                    if useAI, ambiguous { verdict = await AIClassifier.classify(candidate, pageHost: source.host) }
                    if verdict?.isJunk == true { continue }

                    guard let kind = await validator.validate(candidate.url) else { continue }
                    var item = GifItem(urlHash: key.sha256, remoteURL: candidate.url, kind: kind)
                    item.title = verdict?.title ?? candidate.title
                    item.category = candidate.category
                    item.tags = verdict.map { $0.tags + candidate.tags } ?? candidate.tags
                    item.sourceID = source.id
                    item.sourceHost = source.host
                    items[key] = item
                }
            }

            if wholeSite, node.depth < 5 {
                for link in links.internalLinks(in: stripped, pageURL: node.url, host: source.host)
                where !visited.contains(URLNormalizer.canonical(link)) {
                    guard frontier.count < cap * 3 else { break }
                    frontier.append((link, discovery.score(link), node.depth + 1))
                }
            }
            if node.depth == 0 {
                let next = extractor.pagination(in: stripped, pageURL: node.url,
                                                pattern: source.paginationPattern, limit: 30)
                frontier.append(contentsOf: next.map { ($0, 50, 1) })
            }
        }

        for (key, item) in items {
            if (pageCount[key] ?? 0) <= 3 { results.append(item) }
        }
        await onEvent("\(results.count) kept · \(items.count - results.count) chrome dropped")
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
