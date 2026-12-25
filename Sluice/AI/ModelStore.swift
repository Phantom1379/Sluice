import Foundation
import Combine

@MainActor
final class ModelStore: NSObject, ObservableObject {
    @Published var installed: String?
    @Published var progress: Double = 0
    @Published var downloadingID: String?
    @Published var queuedIDs: [String] = []
    @Published var error: String?

    private var task: URLSessionDownloadTask?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var target: AIModel?

    nonisolated static func modelsDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var directory: URL { Self.modelsDirectory() }

    override init() {
        super.init()
        installed = AIModel.catalog.first {
            FileManager.default.fileExists(atPath: Self.modelsDirectory().appendingPathComponent($0.fileName).path)
        }?.id
    }

    func path(for model: AIModel) -> URL {
        directory.appendingPathComponent(model.fileName)
    }

    var downloading: Bool { downloadingID != nil }

    func download(_ model: AIModel) {
        guard downloadingID == nil else {
            if model.id != downloadingID, !queuedIDs.contains(model.id) {
                queuedIDs.append(model.id)
            }
            return
        }
        start(model)
    }

    private func start(_ model: AIModel) {
        downloadingID = model.id
        error = nil
        progress = 0
        target = model

        var request = URLRequest(url: model.url)
        request.setValue("Sluice/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        task = session.downloadTask(with: request)
        task?.resume()
    }

    private func startNext() {
        guard downloadingID == nil, !queuedIDs.isEmpty else { return }
        let id = queuedIDs.removeFirst()
        guard let model = AIModel.catalog.first(where: { $0.id == id }) else { return }
        start(model)
    }

    private func fail(_ message: String) {
        error = message
        task?.cancel()
        task = nil
        target = nil
        downloadingID = nil
        progress = 0
        startNext()
    }

    func cancel() {
        task?.cancel()
        task = nil
        target = nil
        downloadingID = nil
        progress = 0
        queuedIDs = []
    }

    func remove(_ model: AIModel) {
        if downloadingID == model.id { cancel() }
        queuedIDs.removeAll { $0 == model.id }
        try? FileManager.default.removeItem(at: path(for: model))
        if installed == model.id { installed = nil }
        Task { await AIEngine.shared.unload() }
    }

    fileprivate func finish(_ staged: URL?, response: URLResponse?) {
        guard let model = target else { return }
        defer { task = nil }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            if let staged { try? FileManager.default.removeItem(at: staged) }
            fail("download failed (HTTP \(http.statusCode)) — the model link is dead or gated")
            return
        }

        guard let staged, FileManager.default.fileExists(atPath: staged.path) else {
            fail("could not save the model — the download did not land")
            return
        }

        let destination = path(for: model)
        do {
            try? FileManager.default.removeItem(at: destination)
            do {
                try FileManager.default.moveItem(at: staged, to: destination)
            } catch {
                // cross-volume fallback: copy then clean up
                try FileManager.default.copyItem(at: staged, to: destination)
                try? FileManager.default.removeItem(at: staged)
            }
            installed = model.id
            progress = 1
        } catch {
            self.error = "could not save the model: \(error.localizedDescription)"
        }
        downloadingID = nil
        target = nil
        startNext()
    }
}

extension ModelStore: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                               didFinishDownloadingTo location: URL) {
        let response = downloadTask.response
        // URLSession deletes `location` the moment this method returns, so the
        // file must be rescued out of the temp dir synchronously, before any
        // MainActor hop. This race was causing "could not save the model".
        let staging = Self.modelsDirectory().appendingPathComponent("staging-\(UUID().uuidString).part")
        var rescued = false
        do {
            try FileManager.default.moveItem(at: location, to: staging)
            rescued = true
        } catch {
            if FileManager.default.fileExists(atPath: location.path) {
                try? FileManager.default.copyItem(at: location, to: staging)
                rescued = FileManager.default.fileExists(atPath: staging.path)
            }
        }
        Task { @MainActor in self.finish(rescued ? staging : nil, response: response) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                               didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                               totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let value = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in self.progress = value }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                               didCompleteWithError error: Error?) {
        guard let error else { return }
        let message = error.localizedDescription
        Task { @MainActor in self.fail("download failed: \(message)") }
    }
}
