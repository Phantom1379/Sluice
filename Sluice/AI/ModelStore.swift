import Foundation
import Combine

@MainActor
final class ModelStore: NSObject, ObservableObject {
    @Published var installed: String?
    @Published var progress: Double = 0
    @Published var downloading = false
    @Published var error: String?

    private var task: URLSessionDownloadTask?
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
    private var target: AIModel?

    private var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        installed = AIModel.catalog.first {
            FileManager.default.fileExists(atPath: directory.appendingPathComponent($0.fileName).path)
        }?.id
    }

    func path(for model: AIModel) -> URL {
        directory.appendingPathComponent(model.fileName)
    }

    func download(_ model: AIModel) {
        guard !downloading else { return }
        downloading = true
        error = nil
        progress = 0
        target = model

        var request = URLRequest(url: model.url)
        request.setValue("Sluice/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        task = session.downloadTask(with: request)
        task?.resume()
    }

    func cancel() {
        task?.cancel()
        downloading = false
        progress = 0
    }

    func remove(_ model: AIModel) {
        try? FileManager.default.removeItem(at: path(for: model))
        if installed == model.id { installed = nil }
        Task { await AIEngine.shared.unload() }
    }

    fileprivate func finish(_ location: URL) {
        guard let model = target else { return }
        do {
            let destination = path(for: model)
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: location, to: destination)
            installed = model.id
            progress = 1
        } catch {
            self.error = "Could not save the model."
        }
        downloading = false
        target = nil
    }
}

extension ModelStore: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                               didFinishDownloadingTo location: URL) {
        Task { @MainActor in self.finish(location) }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                               didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                               totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let value = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        Task { @MainActor in self.progress = value }
    }
}
