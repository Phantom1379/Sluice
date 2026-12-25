import SwiftUI
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var sources: [Source] = []
    @Published private(set) var items: [GifItem] = []
    @Published var filterSource: UUID?
    @Published var selected: GifItem?
    @Published var feedAnchor: UUID?
    @Published var lastError: String?
    @Published var isCrawling = false
    @Published var maxPages = 8
    @Published var globalDepth = 1
    @Published var searchText = ""
    @Published var sort: SortMode = .newest
    @Published var renderLimit = 200
    @Published var hasOnboarded = false
    @Published var wholeSite = true
    @Published var pageBudget = 120
    @Published var pagesVisited = 0
    @Published var useAI = false
    @Published var aiExpanded: [String] = []
    var aiReady = false

    private let engine = CrawlEngine()
    private let fileURL: URL
    private var pendingSave: Task<Void, Never>?
    private var crawlTask: Task<Void, Never>?

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        fileURL = base.appendingPathComponent("store.json")
        load()
    }

    var visibleItems: [GifItem] {
        var base = filterSource.map { id in items.filter { $0.sourceID == id } } ?? items
        let tokens = searchText.lowercased()
            .split(separator: " ").map(String.init).filter { !$0.isEmpty }
        if !tokens.isEmpty {
            base = base.filter { item in
                let haystack = item.searchHaystack
                if tokens.allSatisfy({ haystack.contains($0) }) { return true }
                return aiExpanded.contains { haystack.contains($0) }
            }
        }
        switch sort {
        case .newest: base.sort { $0.discoveredAt > $1.discoveredAt }
        case .oldest: base.sort { $0.discoveredAt < $1.discoveredAt }
        case .shuffled: base.shuffle()
        }
        return Array(base.prefix(renderLimit))
    }

    func expandSearch() async {
        guard useAI, searchText.count > 2 else {
            aiExpanded = []
            return
        }
        aiExpanded = await AIClassifier.expandQuery(searchText)
    }

    func prepareAI(modelPath: String?) async {
        guard let modelPath, useAI else { return }
        try? await AIEngine.shared.load(path: modelPath)
    }

    func completeOnboarding() {
        hasOnboarded = true
        persist()
    }

    var favoriteItems: [GifItem] {
        items.filter(\.isFavorite).sorted { $0.discoveredAt > $1.discoveredAt }
    }

    func addSource(_ raw: String) async {
        guard let url = URLNormalizer.normalize(raw), let host = url.host else {
            lastError = "That doesn't look like a URL."
            return
        }
        guard !sources.contains(where: { $0.host == host }) else {
            lastError = "\(host) is already added."
            return
        }
        var source = Source(host: host)
        source.crawlDepth = globalDepth
        source.wholeSite = wholeSite
        source.pageBudget = pageBudget
        sources.insert(source, at: 0)
        persist()
        await crawl(source.id)
    }

    func removeSource(_ id: UUID) {
        sources.removeAll { $0.id == id }
        items.removeAll { $0.sourceID == id }
        if filterSource == id { filterSource = nil }
        persist()
    }

    func toggleSource(_ id: UUID) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[i].isEnabled.toggle()
        persist()
    }

    func setDepth(_ depth: Int, for id: UUID) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[i].crawlDepth = depth
        persist()
    }

    func crawl(_ id: UUID) async {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        crawlTask?.cancel()
        isCrawling = true
        pagesVisited = 0
        sources[i].status = "starting"
        defer { isCrawling = false }

        let source = sources[i]
        let budget = source.pageBudget ?? pageBudget
        let found = await engine.crawl(source: source, budget: budget, useAI: useAI && aiReady) { [weak self] message in
            await MainActor.run {
                self?.setStatus(id, message)
                self?.pagesVisited += 1
            }
        }

        guard let current = sources.firstIndex(where: { $0.id == id }) else { return }
        let existing = Set(items.filter { $0.sourceID == id }.map(\.urlHash))
        let fresh = found.filter { !existing.contains($0.urlHash) }
        items.append(contentsOf: fresh)
        sources[current].itemCount += fresh.count
        sources[current].lastCrawledAt = .now
        sources[current].status = fresh.isEmpty ? "0 kept — try a gallery url" : "\(fresh.count) new"
        persist()
    }

    func stopCrawl() {
        crawlTask?.cancel()
        isCrawling = false
    }

    func setWholeSite(_ on: Bool, for id: UUID) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[i].wholeSite = on
        persist()
    }

    func crawlAll() async {
        for source in sources where source.isEnabled { await crawl(source.id) }
    }

    private func setStatus(_ id: UUID, _ text: String) {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        sources[i].status = text
    }

    func toggleFavorite(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].isFavorite.toggle()
        persist()
    }

    func download(_ item: GifItem) async -> URL? {
        let name = "sluice-\(item.urlHash.prefix(12)).\(item.fileExtension)"
        guard let file = await ImageLoader.shared.download(item.remoteURL, suggestedName: name) else {
            lastError = "Download failed."
            return nil
        }
        do {
            try await PhotosSaver.save(fileURL: file, kind: item.kind)
            if let i = items.firstIndex(where: { $0.id == item.id }) {
                items[i].isSaved = true
                persist()
            }
            return file
        } catch PhotosSaver.SaveError.denied {
            lastError = "Photos access denied. Enable it in Settings."
            return file
        } catch {
            lastError = "Could not save to Photos."
            return file
        }
    }

    func persist() {
        pendingSave?.cancel()
        let snapshot = Snapshot(sources: sources, items: items, hasOnboarded: hasOnboarded)
        let url = fileURL
        pendingSave = Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
              let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) else { return }
        sources = snapshot.sources
        items = snapshot.items
        hasOnboarded = snapshot.hasOnboarded
    }

    func wipe() {
        sources = []
        items = []
        persist()
        Task { await ImageLoader.shared.clearDisk() }
    }
}
