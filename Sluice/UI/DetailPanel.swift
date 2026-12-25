import SwiftUI

struct DetailPanel: View {
    let item: GifItem
    var isPanel = false

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var saved = false
    @State private var shareURL: URL?
    @State private var muted = true
    @State private var videoFailed = false
    @State private var attempt = 0

    private var live: GifItem { store.items.first { $0.id == item.id } ?? item }

    var body: some View {
        VStack(spacing: 0) {
            if isPanel { panelHeader } else { sheetHeader }

            ZStack {
                Color.black
                if live.kind.isVideo {
                    if videoFailed {
                        retryVideo
                    } else {
                        LoopingVideo(url: live.remoteURL, muted: muted, failed: $videoFailed)
                            .id(attempt)
                    }
                } else {
                    DetailImage(url: live.remoteURL)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            metadata
        }
        .background(Theme.bg)
        .sheet(item: Binding(get: { shareURL.map(SharePayload.init) },
                             set: { shareURL = $0?.url })) { payload in
            ShareSheet(url: payload.url)
        }
    }

    private var retryVideo: some View {
        VStack(spacing: 8) {
            Text("video didn't load").font(Theme.mono(11)).foregroundStyle(Theme.muted)
            Button {
                videoFailed = false
                attempt += 1
            } label: {
                Text("retry").font(Theme.mono(11, .medium))
                    .foregroundStyle(Theme.bg)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Theme.accentGradient).clipShape(RoundedRectangle(cornerRadius: 6))
                    .accentGlow(8)
            }
        }
    }

    private var panelHeader: some View {
        HStack(spacing: 8) {
            GateMark(size: 11)
            Text("detail").monoLabel(10)
            Spacer()
            Button { store.selected = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }

    private var sheetHeader: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 13)).foregroundStyle(Theme.fg)
            }
            Spacer()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(live.displayTitle).font(Theme.mono(12)).foregroundStyle(Theme.fg).lineLimit(2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    pill(live.kind.rawValue, tint: Theme.accent)
                    pill(live.displayCategory, tint: Theme.muted)
                    ForEach(live.tags ?? [], id: \.self) { tag in pill(tag, tint: Theme.faint) }
                }
            }

            HStack(spacing: 7) {
                Button {
                    Task {
                        busy = true
                        if await store.download(live) != nil {
                            saved = true
                            Haptics.success()
                        } else {
                            Haptics.failure()
                        }
                        busy = false
                    }
                } label: {
                    Text(busy ? "saving…" : (saved || live.isSaved ? "saved" : "download"))
                        .font(Theme.mono(11, .medium)).foregroundStyle(Theme.bg)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Theme.accentGradient).clipShape(RoundedRectangle(cornerRadius: 6))
                        .accentGlow(8)
                }
                .disabled(busy)

                if live.kind.isVideo {
                    iconButton(muted ? "speaker.slash" : "speaker.wave.2") { muted.toggle() }
                }
                iconButton(live.isFavorite ? "star.fill" : "star") {
                    store.toggleFavorite(live.id); Haptics.tap()
                }
                iconButton("square.and.arrow.up") { shareURL = live.remoteURL }
            }
        }
        .padding(14)
        .background(Theme.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }

    private func pill(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(Theme.mono(9)).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 3).stroke(Theme.line, lineWidth: 1))
    }

    private func iconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Theme.fg)
                .frame(width: 42, height: 38)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
        }
    }
}

struct DetailImage: View {
    let url: URL
    @State private var phase: LoadPhase = .loading
    @State private var attempt = 0

    var body: some View {
        ZStack {
            if phase == .failed {
                VStack(spacing: 8) {
                    Text("image didn't load").font(Theme.mono(11)).foregroundStyle(Theme.muted)
                    Button("retry") { attempt += 1; phase = .loading }
                        .font(Theme.mono(11, .medium)).foregroundStyle(Theme.accent)
                }
            } else {
                AnimatedImage(url: url, phase: $phase, attempt: attempt)
                    .aspectRatio(contentMode: .fit)
            }
            if phase == .loading { ProgressView().tint(Theme.faint) }
        }
    }
}

struct SharePayload: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
