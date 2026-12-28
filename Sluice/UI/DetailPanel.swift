import SwiftUI
import UIKit

struct DetailPanel: View {
    let item: GifItem
    var isPanel = false

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var exporting = false
    @State private var saved = false
    @State private var downloaded = false
    @State private var copied = false
    @State private var shareURL: URL?
    @State private var muted = true
    @State private var videoFailed = false
    @State private var attempt = 0
    @State private var zoomScale: CGFloat = 1.0

    private var live: GifItem { store.items.first { $0.id == item.id } ?? item }

    private var neighbors: (prev: GifItem?, next: GifItem?) {
        let list = store.visibleItems
        guard let idx = list.firstIndex(where: { $0.id == live.id }) else { return (nil, nil) }
        let prev = idx > 0 ? list[idx - 1] : nil
        let next = idx + 1 < list.count ? list[idx + 1] : nil
        return (prev, next)
    }

    var body: some View {
        VStack(spacing: 0) {
            if isPanel { panelHeader } else { sheetHeader }

            ZStack {
                Color.black
                if live.kind.isVideo {
                    if videoFailed {
                        retryVideo
                    } else {
                        LoopingVideo(url: live.remoteURL, referer: live.pageURL, muted: muted, failed: $videoFailed)
                            .id("\(live.id)-\(attempt)")
                    }
                } else {
                    DetailImage(url: live.remoteURL, referer: live.pageURL)
                        .id(live.id)
                        .scaleEffect(zoomScale)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { val in zoomScale = min(max(val, 1.0), 4.0) }
                                .onEnded { _ in
                                    if zoomScale < 1.1 { withAnimation(.spring()) { zoomScale = 1.0 } }
                                }
                        )
                        .onTapGesture(count: 2) {
                            withAnimation(.spring()) { zoomScale = zoomScale > 1.0 ? 1.0 : 2.2 }
                        }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .onChange(of: live.id) { _, _ in
                zoomScale = 1.0
                saved = false
                downloaded = false
                videoFailed = false
            }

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

    private var navButtons: some View {
        HStack(spacing: 6) {
            Button {
                if let p = neighbors.prev { store.selected = p; Haptics.tap() }
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(neighbors.prev != nil ? Theme.fg : Theme.faint)
                    .frame(width: 26, height: 26)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .disabled(neighbors.prev == nil)

            Button {
                if let n = neighbors.next { store.selected = n; Haptics.tap() }
            } label: {
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(neighbors.next != nil ? Theme.fg : Theme.faint)
                    .frame(width: 26, height: 26)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 5))
            }
            .disabled(neighbors.next == nil)
        }
    }

    private var panelHeader: some View {
        HStack(spacing: 8) {
            GateMark(size: 11)
            Text("detail").monoLabel(10)
            Spacer()
            navButtons
            Button { store.selected = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11)).foregroundStyle(Theme.muted)
                    .frame(width: 26, height: 26)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 9)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: 10) {
            Button {
                store.selected = nil
                dismiss()
            } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.fg)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close media viewer")
            Spacer()
            Text(live.kind.tag).font(Theme.mono(9, .bold)).foregroundStyle(Theme.accent)
            Spacer()
            navButtons
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .frame(minHeight: 56)
    }

    private var metadata: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(live.displayTitle).font(Theme.mono(12, .medium)).foregroundStyle(Theme.fg).lineLimit(2)
                Spacer()
                if let w = live.width, let h = live.height {
                    Text("\(w)×\(h)").font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    pill(live.kind.rawValue, tint: Theme.accent)
                    pill(live.displayCategory, tint: Theme.muted)
                    ForEach(live.tags ?? [], id: \.self) { tag in pill(tag, tint: Theme.faint) }
                }
            }

            HStack(spacing: 6) {
                Button {
                    Task {
                        busy = true
                        if let localFile = await store.exportFile(live) {
                            shareURL = localFile
                            downloaded = true
                            Haptics.success()
                        } else {
                            Haptics.failure()
                        }
                        busy = false
                    }
                } label: {
                    Label(busy ? "Downloading…" : (downloaded ? "Downloaded" : "Download"),
                          systemImage: downloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                        .font(Theme.mono(12, .semibold)).foregroundStyle(Theme.bg)
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Theme.accentGradient).clipShape(RoundedRectangle(cornerRadius: 8))
                        .accentGlow(8)
                }
                .disabled(busy)
                .accessibilityLabel("Download media and open export options")

                if live.kind.isVideo {
                    iconButton(muted ? "speaker.slash" : "speaker.wave.2") { muted.toggle() }
                }
                iconButton(saved || live.isSaved ? "checkmark" : "photo") {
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
                }
                .disabled(busy)
                .accessibilityLabel("Save media to Photos")

                iconButton(copied ? "checkmark" : "link") {
                    UIPasteboard.general.string = live.remoteURL.absoluteString
                    copied = true
                    Haptics.tap()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copied = false }
                }
                iconButton(live.isFavorite ? "star.fill" : "star") {
                    store.toggleFavorite(live.id); Haptics.tap()
                }
                iconButton("trash", tint: Theme.danger) {
                    let next = neighbors.next ?? neighbors.prev
                    store.deleteItem(live.id)
                    store.selected = next
                    if next == nil && !isPanel { dismiss() }
                }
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

    private func iconButton(_ symbol: String, tint: Color = Theme.fg, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Theme.bgElevated)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
        }
    }
}

struct DetailImage: View {
    let url: URL
    var referer: URL? = nil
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
                AnimatedImage(url: url, referer: referer, maxPixel: 1080, contentMode: .scaleAspectFit, phase: $phase, attempt: attempt)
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
