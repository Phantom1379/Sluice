import SwiftUI

@MainActor
final class SluiceStore: ObservableObject {
    @Published private(set) var sources: [MediaSource] = []
    @Published private(set) var assets: [MediaAsset] = []
    @Published var search = ""
    @Published var selectedSpace: ContentSpace = .safe
    @Published var selectedAsset: MediaAsset?
    @Published var status = "Ready"
    @Published var isCrawling = false
    @Published var adultConsent = false

    private let crawler = MediaCrawler()
    private var task: Task<Void, Never>?
    private let fileURL: URL

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        fileURL = root.appendingPathComponent("sluice-v2-library.json")
        if let data = try? Data(contentsOf: fileURL),
           let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) {
            sources = snapshot.sources
            assets = snapshot.assets
        }
    }

    var visibleAssets: [MediaAsset] {
        assets.filter { asset in
            guard let source = sources.first(where: { $0.id == asset.sourceID }),
                  source.space == selectedSpace else { return false }
            return search.isEmpty || asset.title.localizedCaseInsensitiveContains(search) ||
                asset.url.absoluteString.localizedCaseInsensitiveContains(search)
        }.sorted { $0.discoveredAt > $1.discoveredAt }
    }

    func addSource(_ text: String) {
        let candidate = text.contains("://") ? text : "https://" + text
        guard let url = URL(string: candidate), let host = url.host,
              ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
            status = "Enter a valid website URL"
            return
        }
        guard !sources.contains(where: { $0.url.absoluteString == url.absoluteString && $0.space == selectedSpace }) else {
            status = "Site already added"
            return
        }
        let source = MediaSource(url: url, space: selectedSpace)
        sources.insert(source, at: 0)
        persist()
        startCrawl(source)
    }

    func startCrawl(_ source: MediaSource) {
        task?.cancel()
        isCrawling = true
        status = "Starting discovery"
        task = Task {
            await crawler.crawl(source: source, pageLimit: 80, progress: { update in
                await MainActor.run { self.status = update.status }
            }, batch: { batch in
                await MainActor.run {
                    let known = Set(self.assets.map(\.id))
                    self.assets.append(contentsOf: batch.filter { !known.contains($0.id) })
                    self.persist()
                }
            })
            self.isCrawling = false
            if let index = self.sources.firstIndex(where: { $0.id == source.id }) {
                self.sources[index].lastCrawledAt = .now
                self.sources[index].itemCount = self.assets.filter { $0.sourceID == source.id }.count
            }
            self.persist()
        }
    }

    func stop() {
        task?.cancel()
        isCrawling = false
        status = "Stopped"
    }

    func toggleFavourite(_ asset: MediaAsset) {
        guard let index = assets.firstIndex(where: { $0.id == asset.id }) else { return }
        assets[index].isFavourite.toggle()
        persist()
    }

    func removeSource(_ source: MediaSource) {
        sources.removeAll { $0.id == source.id }
        assets.removeAll { $0.sourceID == source.id }
        persist()
    }

    private func persist() {
        let snapshot = LibrarySnapshot(sources: sources, assets: assets)
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }
}
