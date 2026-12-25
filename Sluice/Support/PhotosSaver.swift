import Photos

enum PhotosSaver {
    enum SaveError: Error { case denied }

    static func save(fileURL: URL, kind: MediaKind) async throws {
        var status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if status == .notDetermined {
            status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        guard status == .authorized || status == .limited else { throw SaveError.denied }
        let resource: PHAssetResourceType = kind.isVideo ? .video : .photo
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            let options = PHAssetResourceCreationOptions()
            options.shouldMoveFile = false
            request.addResource(with: resource, fileURL: fileURL, options: options)
        }
    }
}
