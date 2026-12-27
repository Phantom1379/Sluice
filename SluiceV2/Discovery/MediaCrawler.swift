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

        // PieFed community URLs must be scanned as a community feed, not as
        // an entire domain. The generic sitemap crawler otherwise mixes in
        // unrelated site-wide media.
        if let community = pieFedCommunitySlug(from: start) {
            await crawlPieFedCommunity(source: source, slug: community, progress: progress, batch: batch)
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


    private func pieFedCommunitySlug(from url: URL) -> String? {
        let parts = url.path.split(separator: "/").map(String.init)
        guard parts.count >= 2, parts[0].lowercased() == "c" else { return nil }
        let slug = parts[1].split(separator: "@").first.map(String.init) ?? ""
        guard !slug.isEmpty else { return nil }
        return slug
    }

    private func crawlPieFedCommunity(
        source: MediaSource,
        slug: String,
        progress: @Sendable (CrawlUpdate) async -> Void,
        batch: @Sendable ([MediaAsset]) async -> Void
    ) async {
        let host = source.url.host ?? ""
        await progress(CrawlUpdate(status: "Reading \(slug) community posts", pages: 0, found: 0))

        // PieFed exposes its post feed through /api/alpha/post/list. Try the
        // fully-qualified community name first, then the local slug for
        // instances that accept that shorter form.
        var postViews: [[String: Any]] = []
        var selectedCommunityName = "\(slug)@\(host)"
        for communityName in [selectedCommunityName, slug] {
            if let firstPage = await fetchPieFedPosts(host: host, communityName: communityName, page: 1) {
                postViews = firstPage
                selectedCommunityName = communityName
                if !postViews.isEmpty { break }
            }
        }

        var pageCount = 0
        var candidates: [MediaCandidate] = []
        var candidateKeys = Set<String>()
        if !postViews.isEmpty {
            for page in 1...5 {
                let views: [[String: Any]]
                if page == 1 {
                    views = postViews
                } else if let next = await fetchPieFedPosts(host: host, communityName: selectedCommunityName, page: page) {
                    views = next
                } else {
                    break
                }
                if views.isEmpty { break }
                pageCount += 1
                for view in views {
                    let post = (view["post"] as? [String: Any])
                        ?? (view["post_view"] as? [String: Any])
                        ?? view
                    let rawTitle = (post["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                    let title = rawTitle.isEmpty ? slug : rawTitle
                    let extracted = pieFedMediaCandidates(from: post, title: title, pageURL: source.url)
                    for item in extracted where candidateKeys.insert(item.url.absoluteString).inserted {
                        candidates.append(item)
                    }
                }
                await progress(CrawlUpdate(status: "Community page \(page) · \(candidates.count) media links found",
                                           pages: pageCount, found: 0))
                if views.count < 50 { break }
            }
        }

        // If this PieFed instance does not expose the API anonymously, render
        // only the requested community page. Never fall back to the whole
        // domain sitemap for a /c/... source.
        if candidates.isEmpty {
            await progress(CrawlUpdate(status: "Loading community page content", pages: 0, found: 0))
            let html = await fetchHTML(source.url) ?? ""
            let rendered = await RenderedPageHarvester.shared.harvest(source.url)
            let combined = html + "\n" + rendered
            let pageCandidates = extractor.candidates(in: combined, pageURL: source.url)
            for item in pageCandidates where candidateKeys.insert(item.url.absoluteString).inserted {
                candidates.append(item)
            }
            pageCount = 1
        }

        await progress(CrawlUpdate(status: "Checking \(candidates.count) community media links",
                                   pages: pageCount, found: 0))
        var discovered = Set<String>()
        let pending = Array(candidates.prefix(250))
        let batchSize = 6
        for offset in stride(from: 0, to: pending.count, by: batchSize) {
            if Task.isCancelled { break }
            let slice = Array(pending.dropFirst(offset).prefix(batchSize))
            let validator = self.validator
            let validated = await withTaskGroup(of: (MediaCandidate, MediaKind?).self) { group in
                for candidate in slice {
                    group.addTask {
                        let kind = await validator.validate(candidate.url, referer: source.url)
                        return (candidate, kind)
                    }
                }
                var output: [(MediaCandidate, MediaKind?)] = []
                for await result in group { output.append(result) }
                return output
            }
            var fresh: [MediaAsset] = []
            for (candidate, kind) in validated {
                guard let kind, discovered.insert(candidate.url.absoluteString).inserted else { continue }
                fresh.append(MediaAsset(url: candidate.url, pageURL: source.url, kind: kind,
                                        title: candidate.title, sourceID: source.id))
            }
            if !fresh.isEmpty {
                await batch(fresh)
                await progress(CrawlUpdate(status: "Community media verified · \(discovered.count)",
                                           pages: pageCount, found: discovered.count))
            }
        }
        let status = Task.isCancelled
            ? "Community scan stopped · \(discovered.count) media verified"
            : (discovered.isEmpty
                ? "Community scan finished · no post media verified"
                : "Community scan finished · \(discovered.count) post media verified")
        await progress(CrawlUpdate(status: status, pages: pageCount, found: discovered.count))
    }

    private func fetchPieFedPosts(host: String, communityName: String, page: Int) async -> [[String: Any]]? {
        guard var components = URLComponents(string: "https://\(host)/api/alpha/post/list") else { return nil }
        components.queryItems = [
            URLQueryItem(name: "community_name", value: communityName),
            URLQueryItem(name: "limit", value: "50"),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "sort", value: "New")
        ]
        guard let url = components.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://\(host)/", forHTTPHeaderField: "Referer")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let posts = json["posts"] as? [[String: Any]] else { return nil }
        return posts
    }

    private func pieFedMediaCandidates(from post: [String: Any], title: String, pageURL: URL) -> [MediaCandidate] {
        let mediaKeys: Set<String> = [
            "url", "thumbnail_url", "image", "image_url", "content_url", "video_url",
            "media_url", "file_url", "embed_url", "source_url", "poster", "src"
        ]
        let ignoredKeys: Set<String> = ["creator", "community", "counts", "creator_banned_from_community"]
        var found: [String: MediaCandidate] = [:]

        func addURL(_ raw: String) {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: value, relativeTo: pageURL)?.absoluteURL,
                  ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { return }
            found[url.absoluteString] = found[url.absoluteString]
                ?? MediaCandidate(url: url, title: title)
        }

        func walk(_ value: Any, key: String = "") {
            if let dictionary = value as? [String: Any] {
                for (childKey, child) in dictionary {
                    let normalizedKey = childKey.lowercased()
                    if ignoredKeys.contains(normalizedKey) { continue }
                    if mediaKeys.contains(normalizedKey), let string = child as? String {
                        addURL(string)
                    } else if ["body", "content", "description"].contains(normalizedKey),
                              let text = child as? String {
                        for candidate in extractor.candidates(in: text, pageURL: pageURL) {
                            found[candidate.url.absoluteString] = MediaCandidate(url: candidate.url, title: title)
                        }
                        let markdownImage = #"!?\[[^\]]*\]\((https?://[^)\s]+|/[^)\s]+)"#
                        if let regex = try? NSRegularExpression(pattern: markdownImage, options: [.caseInsensitive]) {
                            let ns = text as NSString
                            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
                                where match.numberOfRanges > 1 {
                                addURL(ns.substring(with: match.range(at: 1)))
                            }
                        }
                    } else {
                        walk(child, key: normalizedKey)
                    }
                }
            } else if let array = value as? [Any] {
                for child in array { walk(child, key: key) }
            }
        }
        walk(post)
        return Array(found.values)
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
