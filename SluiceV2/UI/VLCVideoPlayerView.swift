import SwiftUI
import UIKit
import VLCKit

/// Embedded libVLC playback engine. Streams the original URL without transcoding.
private final class SluiceVLCController: ObservableObject {
    let player = VLCMediaPlayer()
    @Published private(set) var isPlaying = false

    init(url: URL) { player.media = VLCMedia(url: url) }

    func togglePlayback() {
        if isPlaying { player.pause(); isPlaying = false }
        else { player.play(); isPlaying = true }
    }

    func stop() { player.stop(); isPlaying = false }
}

private struct VLCVideoSurface: UIViewRepresentable {
    let player: VLCMediaPlayer

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .black
        player.drawable = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { player.drawable = view }
}

/// In-app video player powered by the VLC multimedia engine.
struct VLCVideoPlayerView: View {
    @StateObject private var controller: SluiceVLCController

    init(url: URL) {
        _controller = StateObject(wrappedValue: SluiceVLCController(url: url))
    }

    var body: some View {
        VStack(spacing: 0) {
            VLCVideoSurface(player: controller.player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.black)
            HStack(spacing: 22) {
                Button { controller.togglePlayback() } label: {
                    Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 19, weight: .semibold))
                        .frame(width: 48, height: 44)
                }.accessibilityLabel(controller.isPlaying ? "Pause video" : "Play video")
                Spacer()
                Text("VLC ENGINE").font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.6).foregroundStyle(.white.opacity(0.55))
                Spacer()
                Button { controller.stop() } label: {
                    Image(systemName: "stop.fill").font(.system(size: 16, weight: .semibold))
                        .frame(width: 44, height: 44)
                }.accessibilityLabel("Stop video")
            }
            .foregroundStyle(.white).padding(.horizontal, 14)
            .background(Color(white: 0.10))
        }
        .onDisappear { controller.stop() }
    }
}
