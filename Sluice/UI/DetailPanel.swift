import SwiftUI

struct DetailPanel: View {
    let item: GifItem
    var isPanel = false

    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var busy = false
    @State private var saved = false
    @State private var shareURL: URL?

    private var live: GifItem { store.items.first { $0.id == item.id } ?? item }

    var body: some View {
        VStack(spacing: 0) {
            if isPanel { panelHeader } else { sheetHeader }
            ZStack {
                Color.black
                if live.kind.isVideo {
                    LoopingVideo(url: live.remoteURL)
                } else {
                    AnimatedImage(url: live.remoteURL).aspectRatio(contentMode: .fit)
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

    private var panelHeader: some View {
        HStack(spacing: 8) {
            Text("detail").monoLabel(10)
            Spacer()
            Button { store.selected = nil } label: {
                Image(systemName: "xmark").font(.system(size: 11)).foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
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
            Text(live.pathLabel).font(Theme.mono(11)).foregroundStyle(Theme.fg).lineLimit(2)
            Text(describe).font(Theme.mono(9)).foregroundStyle(Theme.muted)
            HStack(spacing: 7) {
                Button {
                    Task {
                        busy = true
                        if await store.download(live) != nil { saved = true }
                        busy = false
                    }
                } label: {
                    Text(busy ? "saving…" : (saved || live.isSaved ? "saved" : "download"))
                        .font(Theme.mono(11, .medium)).foregroundStyle(Theme.bg)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Theme.accent).clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .disabled(busy)
                iconButton(live.isFavorite ? "star.fill" : "star") { store.toggleFavorite(live.id) }
                iconButton("square.and.arrow.up") { shareURL = live.remoteURL }
            }
        }
        .padding(14)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private var describe: String {
        var parts: [String] = [live.kind.rawValue]
        if let w = live.width, let h = live.height { parts.insert("\(w) × \(h)", at: 0) }
        return parts.joined(separator: " · ")
    }

    private func iconButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Theme.fg)
                .frame(width: 42, height: 38)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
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
