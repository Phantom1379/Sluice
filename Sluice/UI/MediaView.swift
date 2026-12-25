import SwiftUI
import UIKit
import AVFoundation

struct MediaThumbnail: View {
    let item: GifItem

    var body: some View {
        switch item.kind {
        case .video: VideoPoster(url: item.remoteURL)
        default: AnimatedImage(url: item.remoteURL)
        }
    }
}

struct VideoPoster: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle().fill(Theme.surface)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height).clipped()
                }
                Image(systemName: "play.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .shadow(color: .black.opacity(0.6), radius: 3)
            }
        }
        .task(id: url) { image = await ImageLoader.shared.thumbnail(for: url) }
    }
}

struct LoopingVideo: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        context.coordinator.attach(url: url, to: view)
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if context.coordinator.url != url { context.coordinator.attach(url: url, to: view) }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ view: PlayerView, coordinator: Coordinator) { coordinator.stop() }

    final class Coordinator {
        var url: URL?
        private var queue: AVQueuePlayer?
        private var looper: AVPlayerLooper?

        func attach(url: URL, to view: PlayerView) {
            stop()
            self.url = url
            let item = AVPlayerItem(url: url)
            let player = AVQueuePlayer()
            player.actionAtItemEnd = .advance
            looper = AVPlayerLooper(player: player, templateItem: item)
            view.playerLayer.player = player
            queue = player
            player.play()
        }

        func stop() {
            queue?.pause()
            looper?.disableLooping()
            looper = nil
            queue = nil
        }
    }
}

final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }

    override init(frame: CGRect) {
        super.init(frame: frame)
        playerLayer.videoGravity = .resizeAspect
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        playerLayer.videoGravity = .resizeAspect
    }
}
