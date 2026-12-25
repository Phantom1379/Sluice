import SwiftUI
import UIKit

struct AnimatedImage: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.contentMode = .scaleAspectFill
        view.clipsToBounds = true
        view.backgroundColor = UIColor(Theme.surface)
        context.coordinator.url = url
        load(into: view, url: url)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.url = url
            view.image = nil
            load(into: view, url: url)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    private func load(into view: UIImageView, url: URL) {
        Task { @MainActor in
            guard let image = await ImageLoader.shared.image(for: url) else { return }
            view.image = image
            if image.images != nil { view.startAnimating() }
        }
    }

    final class Coordinator { var url: URL? }
}
