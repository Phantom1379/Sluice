import SwiftUI
import Combine

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var sources: [Source] = []
    @Published private(set) var items: [GifItem] = []
    @Published var filterSource: UUID?
    @Published var filterKind: MediaKind? = nil
    @Published var selected: GifItem?
    @Published var feedAnchor: UUID?
    @Published var lastError: String?
    @Published var isCrawling = false
    @Published var batchDownloading = false
    @Published var maxPages = 8
    @Published var globalDepth = 2
    @Published var searchText = ""
    @Published var sort: SortMode = .newest {
        didSet { if sort == .shuffled { reshuffle() } }
    }
    @Published var shuffleSeed: UInt64 = UInt64.random(in: 1...UInt64.max)
    @Published var renderLimit = 200
    @Published var hasOnboarded = false
    @Published var wholeSite = true
    @Published var pageBudget = 120
    @Published var pagesVisited = 0
    @Published var crawlFoundCount = 0
    @Published var useAI = UserDefaults.standard.bool(forKey: "useAI") {
        didSet { UserDefaults.standard.set(useAI, forKey: "useAI") }
    }
    @Published var aiExpanded: [String] = []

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

    func reshuffle() {
        shuffleSeed = UInt64.random(in: 1...UInt64.max)
    }

    func filteredItems(onlyFavorites: Bool) -> [GifItem] {
        var base = onlyFavorites ? items.filter(\.isFavorite) : items
        if let id = filterSource {
            base = base.filter { $0.sourceID == id }
        }
        if let filterKind {
            base = base.filter { $0.kind == filterKind }
        }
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
        case .newest:
            base.sort { $0.discoveredAt > $1.discoveredAt }
        case .oldest:
            base.sort { $0.discoveredAt < $1.discoveredAt }
        case .shuffled:
            let seed = shuffleSeed
            base.sort { deterministicRank($0.urlHash, seed: seed) < deterministicRank($1.urlHash, seed: seed) }
        }
        return Array(base.prefix(renderLimit))
    }

    private func deterministicRank(_ hash: String, seed: UInt64) -> UInt64 {
        let prefix = UInt64(hash.prefix(16), radix: 16) ?? 0
        var x = prefix ^ seed
        x = (x ^ (x >> 30)) &* 0xbf58476d1ce4e5b9
        x = (x ^ (x >> 27)) &* 0x94d049bb133111eb
        return x ^ (x >> 31)
    }

    var visibleItems: [GifItem] { filteredItems(onlyFavorites: false) }
    var favoriteItems: [GifItem] { filteredItems(onlyFavorites: true) }

    func expandSearch() async {
        guard useAI, searchText.count > 2 else {
            aiExpanded = []
            return
        }
        guard await prepareAI() else { return }
        aiExpanded = await AIClassifier.expandQuery(searchText)
    }

    /// Loads the installed model on first use. Returns false if AI is off or unavailable.
    private func prepareAI() async -> Bool {
        guard useAI, let path = ModelStore.installedPath() else { return false }
        do {
            try await AIEngine.shared.load(path: path)
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func completeOnboarding() {
        hasOnboarded = true
        persist()
    }

    func addSource(_ raw: String) async {
        guard let url = URLNormalizer.normalize(raw), let host = url.host else {
            lastError = "That doesn't look like a URL."
            return
        }
        let canonical = URLNormalizer.canonical(url)
        if let existing = sources.first(where: { $0.canonicalKey == canonical }) {
            await crawl(existing.id)
            return
        }
        var source = Source(host: host, startURL: url.absoluteString)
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
        if selected?.sourceID == id { selected = nil }
        persist()
    }

    func deleteItem(_ id: UUID) {
        if let item = items.first(where: { $0.id == id }),
           let sid = item.sourceID,
           let sIdx = sources.firstIndex(where: { $0.id == sid }) {
            sources[sIdx].itemCount = max(0, sources[sIdx].itemCount - 1)
        }
        items.removeAll { $0.id == id }
        if selected?.id == id { selected = nil }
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

    func updateDimensions(id: UUID, width: Int, height: Int) {
        guard width > 0, height > 0,
              let i = items.firstIndex(where: { $0.id == id }),
              items[i].width == nil || items[i].height == nil else { return }
        items[i].width = width
        items[i].height = height
        persist()
    }

    func crawl(_ id: UUID) async {
        guard let i = sources.firstIndex(where: { $0.id == id }) else { return }
        crawlTask?.cancel()
        isCrawling = true
        pagesVisited = 0
        crawlFoundCount = 0
        sources[i].status = "starting"

        let source = sources[i]
        let budget = source.pageBudget ?? pageBudget
        var seenHashes = Set(items.filter { $0.sourceID == id }.map(\.urlHash))
        var addedCount = 0

        let task = Task { [weak self] in
            guard let self else { return }
            let ai = await self.prepareAI()
            let finalItems = await self.engine.crawl(
                source: source,
                budget: budget,
                useAI: ai,
                onProgress: { progress in
                    await MainActor.run {
                        self.setStatus(id, progress.status)
                        self.pagesVisited = progress.pagesVisited
                        self.crawlFoundCount = progress.itemsFound
                    }
                },
                onBatch: { batch in
                    await MainActor.run {
                        let fresh = batch.filter { seenHashes.insert($0.urlHash).inserted }
                        guard !fresh.isEmpty else { return }
                        self.items.append(contentsOf: fresh)
                        addedCount += fresh.count
                        if let idx = self.sources.firstIndex(where: { $0.id == id }) {
                            self.sources[idx].itemCount += fresh.count
                        }
                        self.persist()
                    }
                }
            )
            guard let current = self.sources.firstIndex(where: { $0.id == id }) else {
                self.isCrawling = false
                return
            }
            // Drop any chrome URLs that were streamed early but appeared on >3 pages
            let keptHashes = Set(finalItems.map(\.urlHash))
            let stale = self.items.filter { $0.sourceID == id && !keptHashes.contains($0.urlHash) && seenHashes.contains($0.urlHash) }
            if !stale.isEmpty {
                let staleSet = Set(stale.map(\.id))
                self.items.removeAll { staleSet.contains($0.id) }
            }
            let freshFinal = finalItems.filter { seenHashes.insert($0.urlHash).inserted }
            if !freshFinal.isEmpty {
                self.items.append(contentsOf: freshFinal)
                addedCount += freshFinal.count
            }
            self.sources[current].itemCount = self.items.filter { $0.sourceID == id }.count
            self.sources[current].lastCrawledAt = .now
            self.sources[current].status = Task.isCancelled
                ? "stopped · \(addedCount) kept"
                : (addedCount == 0 ? "0 new — try a gallery url" : "\(addedCount) new")
            self.isCrawling = false
            self.persist()
        }
        crawlTask = task
        await task.value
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
        for source in sources where source.isEnabled {
            if Task.isCancelled { break }
            await crawl(source.id)
        }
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

    func exportFile(_ item: GifItem) async -> URL? {
        let name = "sluice-\(item.urlHash.prefix(12)).\(item.fileExtension)"
        guard let file = await ImageLoader.shared.download(item.remoteURL, suggestedName: name, referer: item.pageURL) else {
            lastError = "Download failed."
            return nil
        }
        return file
    }

    func download(_ item: GifItem) async -> URL? {
        guard let file = await exportFile(item) else { return nil }
        do {
            try await PhotosSaver.save(fileURL: file, kind: item.kind)
            if let i = items.firstIndex(where: { $0.id == item.id }) {
                items[i].isSaved = true
                persist()
            }
            return file
        } catch PhotosSaver.SaveError.denied {
            lastError = "Photos access denied. Enable it in Settings or use Export to Files."
            return file
        } catch {
            lastError = "Could not save to Photos. Try Export to Files instead."
            return file
        }
    }

    func saveAllFavorites() async {
        let unsaved = items.filter { $0.isFavorite && !$0.isSaved }
        guard !unsaved.isEmpty else { return }
        batchDownloading = true
        defer { batchDownloading = false }
        for item in unsaved {
            if Task.isCancelled { break }
            _ = await download(item)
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
        selected = nil
        persist()
        Task { await ImageLoader.shared.clearDisk() }
    }
}
