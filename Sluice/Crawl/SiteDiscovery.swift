import Foundation

struct RobotsRules {
    var disallowed: [String] = []
    var sitemaps: [URL] = []

    func allows(_ url: URL) -> Bool {
        let path = url.path.isEmpty ? "/" : url.path
        return !disallowed.contains { path.hasPrefix($0) }
    }
}

struct SiteDiscovery {
    private static let locRegex = try! NSRegularExpression(pattern: #"<loc>\s*([^<\s]{4,600})\s*</loc>"#,
                                                           options: [.caseInsensitive])

    func robots(host: String) async -> RobotsRules {
        var rules = RobotsRules()
        guard let url = URL(string: "https://\(host)/robots.txt"),
              let text = await get(url), !text.contains("<html") else { return rules }

        var applies = false
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            if lower.hasPrefix("user-agent:") {
                let agent = lower.replacingOccurrences(of: "user-agent:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                applies = agent == "*" || agent.contains("mozilla") || agent.contains("sluice")
            } else if applies, lower.hasPrefix("disallow:") {
                let path = line.replacingOccurrences(of: "disallow:", with: "",
                                                     options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespaces)
                if !path.isEmpty, path != "/" { rules.disallowed.append(path) }
            } else if lower.hasPrefix("sitemap:") {
                let raw = line.replacingOccurrences(of: "sitemap:", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespaces)
                if let url = URL(string: raw) { rules.sitemaps.append(url) }
            }
        }
        return rules
    }

    func sitemapPages(rules: RobotsRules, host: String, limit: Int) async -> [URL] {
        var seeds = rules.sitemaps
        if seeds.isEmpty, let fallback = URL(string: "https://\(host)/sitemap.xml") {
            seeds = [fallback]
        }

        var pages: [URL] = []
        var seenMaps = Set<URL>()

        for seed in seeds.prefix(4) {
            guard pages.count < limit, seenMaps.insert(seed).inserted else { continue }
            guard let xml = await get(seed) else { continue }

            if xml.lowercased().contains("<sitemapindex") {
                for match in Self.locRegex.matches(in: xml, range: NSRange(location: 0, length: (xml as NSString).length)) {
                    let raw = (xml as NSString).substring(with: match.range(at: 1))
                    guard let child = URL(string: raw), child.host == seed.host,
                          seenMaps.insert(child).inserted else { continue }
                    guard let childXML = await get(child) else { continue }
                    pages.append(contentsOf: locs(in: childXML, host: host))
                    if pages.count >= limit { break }
                }
            } else {
                pages.append(contentsOf: locs(in: xml, host: host))
            }
        }
        return Array(pages.prefix(limit))
    }

    private func locs(in xml: String, host: String) -> [URL] {
        Self.locRegex.matches(in: xml, range: NSRange(location: 0, length: (xml as NSString).length))
            .compactMap { match in
                let raw = (xml as NSString).substring(with: match.range(at: 1))
                    .replacingOccurrences(of: "&amp;", with: "&")
                guard let url = URL(string: raw), url.host?.hasSuffix(host) == true else { return nil }
                return isPage(url) ? url : nil
            }
    }

    func isPage(_ url: URL) -> Bool {
        if AdFilter.isAdURL(url) { return false }
        let ext = url.pathExtension.lowercased()
        if ext.isEmpty { return true }
        return ["html", "htm", "php", "asp", "aspx"].contains(ext)
    }

    func score(_ url: URL) -> Int {
        let path = url.path.lowercased()
        var score = 0
        for token in ["gallery", "galleries", "album", "albums", "sets", "archive", "tag", "tags",
                      "category", "media", "photo", "photos", "gif", "gifs", "video", "videos",
                      "clips", "posts", "pics", "image", "models", "channels", "trending",
                      "popular", "top", "latest", "hd", "page"] {
            if path.contains(token) { score += 3 }
        }
        for token in ["login", "signup", "register", "account", "cart", "checkout",
                      "privacy", "terms", "dmca", "2257", "contact", "about", "faq",
                      "wp-admin", "logout", "support", "help", "tos"] {
            if path.contains(token) { score -= 5 }
        }
        if path.split(separator: "/").count > 5 { score -= 2 }
        if url.query != nil { score -= 1 }
        return score
    }

    private func get(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/plain,application/xml,text/xml,*/*", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              data.count < 4_000_000 else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}
