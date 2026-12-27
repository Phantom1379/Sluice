import Foundation

enum MediaKind: String, Codable, CaseIterable {
    case image, gif, video
}

enum ContentSpace: String, Codable, CaseIterable, Identifiable {
    case safe, adult
    var id: String { rawValue }
    var title: String { self == .safe ? "SFW" : "NSFW" }
}

struct MediaSource: Codable, Identifiable, Hashable {
    var id = UUID()
    var url: URL
    var space: ContentSpace
    var addedAt = Date()
    var lastCrawledAt: Date?
    var itemCount = 0
}

struct MediaAsset: Codable, Identifiable, Hashable {
    var id: String { url.absoluteString }
    var url: URL
    var pageURL: URL
    var kind: MediaKind
    var title: String
    var sourceID: UUID
    var discoveredAt = Date()
    var isFavourite = false
}

struct LibrarySnapshot: Codable {
    var sources: [MediaSource] = []
    var assets: [MediaAsset] = []
}
