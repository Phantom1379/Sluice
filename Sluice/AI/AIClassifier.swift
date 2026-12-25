import Foundation

struct AIVerdict {
    let isJunk: Bool
    let title: String?
    let tags: [String]
}

enum AIClassifier {
    private static let system = """
    You label media found while crawling web pages. Reply with one JSON object and nothing else.
    """

    static func classify(_ candidate: Candidate, pageHost: String) async -> AIVerdict? {
        guard await AIEngine.shared.isReady else { return nil }

        let user = """
        URL: \(candidate.url.lastPathComponent)
        Path: \(candidate.url.path)
        Alt: \(candidate.title ?? "none")
        Site: \(pageHost)

        Is this real content or page junk? Junk means: advert, banner, logo, avatar, icon, sprite, \
        tracking pixel, social button, UI chrome.
        Reply exactly: {"role":"content" or "junk","title":"3 to 6 word title","tags":["3 lowercase tags"]}
        """

        let raw = await AIEngine.shared.generate(system: system, user: user, maxTokens: 140)
        return parse(raw)
    }

    static func expandQuery(_ query: String) async -> [String] {
        guard await AIEngine.shared.isReady else { return [] }
        let raw = await AIEngine.shared.generate(
            system: "Expand search terms. Reply with a JSON array of 4 related single words and nothing else.",
            user: "query: \(query)",
            maxTokens: 60
        )
        let cleaned = strip(raw)
        guard let data = cleaned.data(using: .utf8),
              let list = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return list.map { $0.lowercased() }.filter { $0.count > 2 && $0.count < 20 }.prefix(4).map { $0 }
    }

    private static func parse(_ raw: String) -> AIVerdict? {
        let cleaned = strip(raw)
        guard let data = cleaned.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let role = (object["role"] as? String)?.lowercased() ?? "content"
        let title = (object["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let tags = (object["tags"] as? [String]) ?? []

        let goodTitle = (title?.isEmpty == false && title!.count > 2 && title!.count < 80) ? title : nil
        let goodTags = tags.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && $0.count < 24 }

        return AIVerdict(isJunk: role == "junk", title: goodTitle, tags: Array(goodTags.prefix(4)))
    }

    private static func strip(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
            text = String(text[start...end])
        }
        if let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]") {
            text = String(text[start...end])
        }
        return text
    }
}
