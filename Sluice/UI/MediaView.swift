import SwiftUI
import UIKit
import AVFoundation

enum LoadPhase: Equatable { case loading, ready, failed }

struct MediaThumbnail: View {
    let item: GifItem
    var onSize: ((CGSize) -> Void)? = nil
    @State private var phase: LoadPhase = .loading
    @State private var attempt = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Rectangle().fill(Theme.surface)

                if phase == .failed {
                    failure
                } else if item.kind.isVideo {
                    VideoPoster(url: item.remoteURL, referer: item.pageURL, phase: $phase, attempt: attempt, onSize: onSize)
                } else {
                    AnimatedImage(url: item.remoteURL, referer: item.pageURL, maxPixel: 480, phase: $phase, attempt: attempt, onSize: onSize)
                        .frame(width: geo.size.width, height: geo.size.height)
                }

                if phase == .loading {
                    ProgressView().tint(Theme.faint).scaleEffect(0.6)
                }
            }
        }
    }

    private var failure: some View {
        Button {
            Haptics.tap()
            attempt += 1
            phase = .loading
        } label: {
            VStack(spacing: 4) {
                Image(systemName: "arrow.clockwise").font(.system(size: 12))
                Text("retry").font(Theme.mono(8))
            }
            .foregroundStyle(Theme.faint)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct VideoPoster: View {
    let url: URL
    var referer: URL? = nil
    @Binding var phase: LoadPhase
    var attempt: Int
    var onSize: ((CGSize) -> Void)? = nil
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { geo in
            ZStack {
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
        .task(id: attempt) {
            let target = url
            let result = await ImageLoader.shared.thumbnail(for: target, referer: referer)
            guard target == url else { return }
            image = result
            if let result { onSize?(result.size) }
            phase = result == nil ? .failed : .ready
        }
    }
}

struct LoopingVideo: UIViewRepresentable {
    let url: URL
    var referer: URL? = nil
    var muted = true
    @Binding var playing: Bool
    @Binding var failed: Bool

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        context.coordinator.attach(url: url, referer: referer, muted: muted, playing: playing, to: view, failed: $failed)
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if context.coordinator.url != url {
            context.coordinator.attach(url: url, referer: referer, muted: muted, playing: playing, to: view, failed: $failed)
        }
        context.coordinator.setMuted(muted)
        context.coordinator.setPlaying(playing)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    static func dismantleUIView(_ view: PlayerView, coordinator: Coordinator) { coordinator.stop() }

    final class Coordinator {
        var url: URL?
        private var queue: AVQueuePlayer?
        private var looper: AVPlayerLooper?
        private var observer: NSKeyValueObservation?

        func attach(url: URL, referer: URL?, muted: Bool, playing: Bool, to view: PlayerView, failed: Binding<Bool>) {
            stop()
            self.url = url

            try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback,
                                                             options: [.mixWithOthers])
            try? AVAudioSession.sharedInstance().setActive(true)

            var headers: [String: String] = ["User-Agent": MediaValidator.userAgent]
            if let ref = referer?.absoluteString ?? url.host.map({ "https://\($0)/" }) {
                headers["Referer"] = ref
            }
            let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
            let item = AVPlayerItem(asset: asset)
            let player = AVQueuePlayer()
            player.automaticallyWaitsToMinimizeStalling = false
            player.isMuted = muted
            player.actionAtItemEnd = .advance

            observer = item.observe(\.status, options: [.new, .initial]) { observed, _ in
                if observed.status == .failed {
                    DispatchQueue.main.async { failed.wrappedValue = true }
                }
            }

            looper = AVPlayerLooper(player: player, templateItem: item)
            view.playerLayer.player = player
            queue = player
            if playing { player.play() } else { player.pause() }
        }

        func setMuted(_ muted: Bool) { queue?.isMuted = muted }
        func setPlaying(_ playing: Bool) {
            if playing { queue?.play() } else { queue?.pause() }
        }

        func stop() {
            observer?.invalidate()
            observer = nil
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
