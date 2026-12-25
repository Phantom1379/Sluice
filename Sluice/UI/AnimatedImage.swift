import SwiftUI
import UIKit

final class AnimatingImageView: UIImageView {
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { resume() }
    }

    override var image: UIImage? {
        didSet { resume() }
    }

    private func resume() {
        guard let frames = image?.images, !frames.isEmpty else { return }
        animationRepeatCount = 0
        guard window != nil else { return }
        if !isAnimating { startAnimating() }
    }
}

struct AnimatedImage: UIViewRepresentable {
    let url: URL
    var referer: URL? = nil
    var maxPixel: Int = 480
    var contentMode: UIView.ContentMode = .scaleAspectFill
    @Binding var phase: LoadPhase
    var attempt: Int
    var onSize: ((CGSize) -> Void)? = nil

    func makeUIView(context: Context) -> AnimatingImageView {
        let view = AnimatingImageView()
        view.contentMode = contentMode
        view.clipsToBounds = true
        view.backgroundColor = UIColor(Theme.surface)
        load(into: view, coordinator: context.coordinator)
        return view
    }

    func updateUIView(_ view: AnimatingImageView, context: Context) {
        view.contentMode = contentMode
        guard context.coordinator.loaded != url || context.coordinator.attempt != attempt else { return }
        load(into: view, coordinator: context.coordinator)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func load(into view: AnimatingImageView, coordinator: Coordinator) {
        coordinator.loaded = url
        coordinator.attempt = attempt
        let target = url
        let ref = referer
        let limit = maxPixel

        Task { @MainActor in
            let image = await ImageLoader.shared.image(for: target, referer: ref, maxPixel: limit)
            guard coordinator.loaded == target, coordinator.attempt == attempt else { return }
            if let image {
                view.image = image
                onSize?(image.size)
                phase = .ready
            } else {
                phase = .failed
            }
        }
    }

    final class Coordinator {
        var loaded: URL?
        var attempt = 0
    }
}
