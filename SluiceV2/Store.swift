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
    private let recoveryURL: URL

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        fileURL = root.appendingPathComponent("sluice-v2-library.json")
        recoveryURL = root.appendingPathComponent("sluice-v2-library-recovery.json")
        // Prefer the primary database. If it is missing or damaged, recover the
        // last complete automatic snapshot without asking the user to find a file.
        let candidates = [fileURL, recoveryURL]
        for candidate in candidates {
            if let data = try? Data(contentsOf: candidate),
               let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) {
                sources = snapshot.sources
                assets = snapshot.assets
                if candidate == recoveryURL {
                    try? data.write(to: fileURL, options: .atomic)
                    status = "Library recovered from automatic backup"
                }
                break
            }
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

    func backupData() -> Data? {
        try? JSONEncoder().encode(LibrarySnapshot(sources: sources, assets: assets))
    }

    func restore(from data: Data) throws {
        let snapshot = try JSONDecoder().decode(LibrarySnapshot.self, from: data)
        sources = snapshot.sources
        assets = snapshot.assets
        persist()
        status = "Backup restored · \(sources.count) sites · \(assets.count) media items"
    }

    func addSource(_ text: String) {
        let candidate = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalized = candidate.contains("://") ? candidate : "https://" + candidate
        guard let url = URL(string: normalized), let host = url.host,
              ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              host.contains(".") else {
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
        // Cancel the previous scan but keep every source and all discovered
        // assets. The replacement scan starts only after the old task exits.
        task?.cancel()
        let previous = task
        isCrawling = true
        status = "Preparing to scan \(source.url.host ?? source.url.absoluteString)"
        task = Task { [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            await self.crawler.crawl(source: source, pageLimit: 80, progress: { update in
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    self.status = update.status
                }
            }, batch: { batch in
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    let known = Set(self.assets.map(\.id))
                    let additions = batch.filter { !known.contains($0.id) }
                    if !additions.isEmpty {
                        self.assets.append(contentsOf: additions)
                        self.persist()
                    }
                }
            })
            guard !Task.isCancelled else { return }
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
        task = nil
        isCrawling = false
        status = "Stopped · your sites and library are preserved"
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
        guard let data = backupData() else { return }
        // Two independent atomic copies: the primary library and a recovery
        // snapshot. Both update on every change, including each crawl batch.
        try? data.write(to: recoveryURL, options: .atomic)
        try? data.write(to: fileURL, options: .atomic)
    }
}
