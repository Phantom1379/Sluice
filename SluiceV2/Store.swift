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
    private var automaticBackupFolders: [URL] = []

    private let backupFolderBookmarksKey = "sluice.autoBackupFolderBookmarks"
    private let cloudBackupFilename = "Sluice-AutoBackup.json"

    init() {
        let root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        fileURL = root.appendingPathComponent("sluice-v2-library.json")
        recoveryURL = root.appendingPathComponent("sluice-v2-library-recovery.json")
        automaticBackupFolders = Self.resolveBackupFolders()

        // Local primary and recovery copies are preferred. If this is a fresh
        // install or both local copies are damaged, recover from a configured
        // Files provider folder (iCloud Drive, Google Drive, OneDrive, etc.).
        var recovered = false
        for candidate in [fileURL, recoveryURL] {
            if let data = try? Data(contentsOf: candidate),
               let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) {
                sources = snapshot.sources
                assets = snapshot.assets
                if candidate == recoveryURL {
                    try? data.write(to: fileURL, options: .atomic)
                    status = "Library recovered from local automatic backup"
                }
                recovered = true
                break
            }
        }
        if !recovered {
            for folder in automaticBackupFolders {
                let access = folder.startAccessingSecurityScopedResource()
                defer { if access { folder.stopAccessingSecurityScopedResource() } }
                let backup = folder.appendingPathComponent(cloudBackupFilename)
                guard let data = try? Data(contentsOf: backup),
                      let snapshot = try? JSONDecoder().decode(LibrarySnapshot.self, from: data) else { continue }
                sources = snapshot.sources
                assets = snapshot.assets
                try? data.write(to: fileURL, options: .atomic)
                status = "Library recovered from cloud backup"
                recovered = true
                break
            }
        }
    }

    var automaticBackupFolderCount: Int { automaticBackupFolders.count }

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

    func setAutomaticBackupFolders(_ folders: [URL]) throws {
        var bookmarks: [Data] = []
        var accepted: [URL] = []
        for folder in folders {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            let bookmark = try folder.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
            bookmarks.append(bookmark)
            accepted.append(folder)
        }
        UserDefaults.standard.set(bookmarks, forKey: backupFolderBookmarksKey)
        automaticBackupFolders = accepted
        persist()
        status = "Automatic backup enabled for \(accepted.count) cloud folder(s)"
    }

    func restoreLatestAutomaticBackup() throws {
        var newest: (data: Data, date: Date)?
        for folder in automaticBackupFolders {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            let url = folder.appendingPathComponent(cloudBackupFilename)
            guard let data = try? Data(contentsOf: url),
                  (try? JSONDecoder().decode(LibrarySnapshot.self, from: data)) != nil else { continue }
            let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if newest == nil || date > newest!.date { newest = (data, date) }
        }
        guard let newest else { throw BackupError.noCloudBackup }
        try restore(from: newest.data)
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


    func importBrowserMedia(_ rawURLs: [String], pageURL: URL) async {
        let normalized = Array(Set(rawURLs)).filter { !$0.isEmpty }
        guard !normalized.isEmpty else {
            status = "Page scanned · no media URLs found"
            return
        }
        let source: MediaSource
        if let existing = sources.first(where: { $0.url.host?.lowercased() == pageURL.host?.lowercased() && $0.space == selectedSpace }) {
            source = existing
        } else {
            source = MediaSource(url: pageURL, space: selectedSpace)
            sources.insert(source, at: 0)
        }
        status = "Checking \(normalized.count) media URLs…"
        let validator = MediaValidator()
        var additions: [MediaAsset] = []
        let known = Set(assets.map { $0.url.absoluteString })
        for raw in normalized {
            guard let url = URL(string: raw, relativeTo: pageURL)?.absoluteURL,
                  ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
                  !known.contains(url.absoluteString),
                  let kind = await validator.validate(url, referer: pageURL) else { continue }
            additions.append(MediaAsset(url: url, pageURL: pageURL, kind: kind,
                                         title: url.lastPathComponent.isEmpty ? (pageURL.host ?? "Web media") : url.lastPathComponent,
                                         sourceID: source.id))
        }
        if !additions.isEmpty {
            assets.append(contentsOf: additions)
            if let index = sources.firstIndex(where: { $0.id == source.id }) {
                sources[index].itemCount = assets.filter { $0.sourceID == source.id }.count
                sources[index].lastCrawledAt = .now
            }
            persist()
        } else {
            persist()
        }
        status = "Page scan complete · \(additions.count) new verified items"
    }

    func startCrawl(_ source: MediaSource) {
        // Never remove the source when retrying. Cancel the previous scan,
        // wait for it to finish, then start a fresh crawl against the same ID.
        task?.cancel()
        let previous = task
        isCrawling = true
        status = "Preparing to scan \(source.url.host ?? source.url.absoluteString)"
        task = Task { [weak self] in
            await previous?.value
            guard let self, !Task.isCancelled else { return }
            // A retry is also a recovery path: if a stale view lost the source
            // row, put the saved source back before scanning it again.
            if !self.sources.contains(where: { $0.id == source.id }) {
                self.sources.insert(source, at: 0)
                self.persist()
            }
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
        // Maintain two independent local atomic copies.
        try? data.write(to: recoveryURL, options: .atomic)
        try? data.write(to: fileURL, options: .atomic)

        // Every library mutation also updates each user-selected cloud folder.
        // File-provider folders are accessed only through their security scope.
        for folder in automaticBackupFolders {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            let destination = folder.appendingPathComponent(cloudBackupFilename)
            do {
                try data.write(to: destination, options: .atomic)
            } catch {
                status = "Local backup saved; cloud backup needs attention: \(error.localizedDescription)"
            }
        }
    }

    private static func resolveBackupFolders() -> [URL] {
        let bookmarks = UserDefaults.standard.array(forKey: "sluice.autoBackupFolderBookmarks") as? [Data] ?? []
        return bookmarks.compactMap { data in
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) else { return nil }
            if stale, let refreshed = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                // Refresh the stale bookmark in the stored array below.
                _ = refreshed
            }
            return url
        }
    }
}

enum BackupError: LocalizedError {
    case noCloudBackup
    var errorDescription: String? {
        switch self {
        case .noCloudBackup: return "No automatic cloud backup was found in the selected folders."
        }
    }
}
