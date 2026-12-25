import Foundation

enum MediaKind: String, Codable, CaseIterable {
    case gif, image, video

    var isVideo: Bool { self == .video }
    var tag: String { rawValue.uppercased() }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "gif", "apng": self = .gif
        case "image", "webp": self = .image
        case "video", "mp4", "webm": self = .video
        default: self = .image
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
}

enum SortMode: String, CaseIterable, Identifiable {
    case newest, oldest, shuffled
    var id: String { rawValue }
    var label: String {
        switch self {
        case .newest: "newest"
        case .oldest: "oldest"
        case .shuffled: "shuffle"
        }
    }
}

struct Source: Codable, Identifiable, Hashable {
    var id = UUID()
    var host: String
    var startURL: String?
    var isEnabled = true
    var crawlDepth = 2
    var paginationPattern: String?
    var lastCrawledAt: Date?
    var itemCount = 0
    var status: String?
    var wholeSite: Bool?
    var pageBudget: Int?
    var createdAt = Date()

    var baseURL: URL? {
        if let startURL, let url = URL(string: startURL) { return url }
        return URL(string: "https://\(host)/")
    }

    var displayLabel: String {
        guard let url = baseURL else { return host }
        let path = url.path
        if path.isEmpty || path == "/" { return host }
        let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
        return host + trimmed
    }

    var canonicalKey: String {
        baseURL.map(URLNormalizer.canonical) ?? host.lowercased()
    }
}

struct GifItem: Codable, Identifiable, Hashable {
    var id = UUID()
    var urlHash: String
    var remoteURL: URL
    var pageURL: URL?
    var kind: MediaKind
    var width: Int?
    var height: Int?
    var title: String?
    var category: String?
    var tags: [String]?
    var sourceID: UUID?
    var sourceHost: String?
    var discoveredAt = Date()
    var isFavorite = false
    var isSaved = false

    var aspect: Double {
        guard let w = width, let h = height, w > 0, h > 0 else { return 1 }
        return min(max(Double(w) / Double(h), 0.55), 1.85)
    }

    var displayTitle: String {
        if let title, !title.isEmpty { return title }
        let name = remoteURL.deletingPathExtension().lastPathComponent
        let cleaned = name.replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? (remoteURL.host ?? "untitled") : cleaned
    }

    var displayCategory: String {
        category ?? sourceHost ?? "unsorted"
    }

    var searchHaystack: String {
        ([displayTitle, displayCategory, sourceHost ?? ""] + (tags ?? []) + [kind.rawValue])
            .joined(separator: " ").lowercased()
    }

    var pathLabel: String {
        let path = remoteURL.path
        guard path.count > 1 else { return remoteURL.host ?? "" }
        return (remoteURL.host ?? "") + path
    }

    var fileExtension: String {
        let ext = remoteURL.pathExtension.lowercased()
        if !ext.isEmpty, ext.count <= 5 { return ext }
        switch kind {
        case .gif: return "gif"
        case .image: return "jpg"
        case .video: return "mp4"
        }
    }
}

struct Snapshot: Codable {
    var sources: [Source] = []
    var items: [GifItem] = []
    var hasOnboarded = false
}
