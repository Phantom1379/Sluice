import Foundation

struct V2RobotsRules {
    var disallowed: [String] = []
    var sitemaps: [URL] = []

    func allows(_ url: URL) -> Bool {
        let path = url.path.isEmpty ? "/" : url.path
        return !disallowed.contains { path.hasPrefix($0) }
    }
}

struct V2SiteDiscovery {
    private static let locationPattern = try! NSRegularExpression(
        pattern: #"<loc>\s*([^<\s]{4,2000})\s*</loc>"#,
        options: [.caseInsensitive])

    func robots(host: String) async -> V2RobotsRules {
        var rules = V2RobotsRules()
        guard let url = URL(string: "https://\(host)/robots.txt"),
              let text = await get(url), !text.lowercased().contains("<html") else { return rules }
        var applies = false
        for raw in text.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            let lower = line.lowercased()
            if lower.hasPrefix("user-agent:") {
                let agent = lower.replacingOccurrences(of: "user-agent:", with: "")
                    .trimmingCharacters(in: .whitespaces)
                applies = agent == "*" || agent.contains("sluice")
            } else if applies && lower.hasPrefix("disallow:") {
                let path = line.replacingOccurrences(of: "disallow:", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespaces)
                if !path.isEmpty && path != "/" { rules.disallowed.append(path) }
            } else if lower.hasPrefix("sitemap:") {
                let rawURL = line.replacingOccurrences(of: "sitemap:", with: "", options: .caseInsensitive)
                    .trimmingCharacters(in: .whitespaces)
                if let sitemap = URL(string: rawURL) { rules.sitemaps.append(sitemap) }
            }
        }
        return rules
    }

    func sitemapPages(rules: V2RobotsRules, host: String, limit: Int) async -> [URL] {
        var seeds = rules.sitemaps
        if seeds.isEmpty, let fallback = URL(string: "https://\(host)/sitemap.xml") { seeds = [fallback] }
        var pages: [URL] = []
        var seen = Set<String>()
        for seed in seeds.prefix(4) where pages.count < limit && seen.insert(seed.absoluteString).inserted {
            guard let xml = await get(seed) else { continue }
            if xml.lowercased().contains("<sitemapindex") {
                for raw in locations(in: xml) {
                    guard let child = URL(string: raw), child.host?.lowercased() == host.lowercased(),
                          seen.insert(child.absoluteString).inserted,
                          let childXML = await get(child) else { continue }
                    pages.append(contentsOf: pageLocations(in: childXML, host: host))
                    if pages.count >= limit { break }
                }
            } else {
                pages.append(contentsOf: pageLocations(in: xml, host: host))
            }
        }
        return Array(pages.prefix(limit))
    }

    func score(_ url: URL) -> Int {
        let path = url.path.lowercased()
        let positive = ["gallery", "galleries", "album", "albums", "sets", "archive", "tag", "tags",
                        "category", "media", "photo", "photos", "gif", "gifs", "video", "videos",
                        "clips", "posts", "pics", "image", "models", "channels", "trending",
                        "popular", "top", "latest", "hd", "page"]
        let negative = ["login", "signup", "register", "account", "cart", "checkout", "privacy",
                        "terms", "dmca", "2257", "contact", "about", "faq", "wp-admin", "logout",
                        "support", "help", "tos"]
        return positive.reduce(0) { $0 + (path.contains($1) ? 3 : 0) }
            - negative.reduce(0) { $0 + (path.contains($1) ? 5 : 0) }
            - (url.path.split(separator: "/").count > 5 ? 2 : 0)
            - (url.query == nil ? 0 : 1)
    }

    private func locations(in xml: String) -> [String] {
        let ns = xml as NSString
        return Self.locationPattern.matches(in: xml, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&") }
    }

    private func pageLocations(in xml: String, host: String) -> [URL] {
        locations(in: xml).compactMap { raw in
            guard let url = URL(string: raw),
                  let foundHost = url.host?.lowercased(),
                  (foundHost == host.lowercased() || foundHost.hasSuffix("." + host.lowercased())),
                  isPage(url) else { return nil }
            return url
        }
    }

    private func isPage(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "php", "asp", "aspx"].contains(ext)
    }

    private func get(_ url: URL) async -> String? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue(MediaValidator.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/plain,application/xml,text/xml,*/*", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200, data.count < 4_000_000 else { return nil }
        return String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
    }
}

struct V2LinkExtractor {
    private static let anchorPattern = try! NSRegularExpression(
        pattern: #"<a\b[^>]+href\s*=\s*["']([^"'#]{1,2000})["']"#,
        options: [.caseInsensitive])

    func internalLinks(in html: String, pageURL: URL, host: String) -> [URL] {
        let ns = html as NSString
        let matches = Self.anchorPattern.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var found: [String: URL] = [:]
        for match in matches where match.numberOfRanges > 1 {
            let raw = ns.substring(with: match.range(at: 1)).replacingOccurrences(of: "&amp;", with: "&")
            guard let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                  let candidateHost = url.host?.lowercased(),
                  candidateHost == host.lowercased() || candidateHost == "www." + host.lowercased(),
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  !AdHostFilter.isAdvertisingHost(url), isPageLike(url) else { continue }
            var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
            components?.fragment = nil
            guard let clean = components?.url else { continue }
            found[clean.absoluteString] = clean
        }
        return Array(found.values)
    }

    private func isPageLike(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty || ["html", "htm", "php", "asp", "aspx"].contains(ext)
    }
}
