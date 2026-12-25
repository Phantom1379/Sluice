import SwiftUI

struct GifTile: View {
    let item: GifItem
    @EnvironmentObject private var store: AppStore
    @State private var saved = false

    var body: some View {
        GeometryReader { geo in
            MediaThumbnail(item: item)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    if item.isSaved || saved {
                        Image(systemName: "checkmark")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.bg)
                            .padding(3)
                            .background(Theme.accent)
                            .clipShape(Circle())
                            .padding(5)
                    }
                }
        }
        .aspectRatio(item.aspect, contentMode: .fit)
        .background(Theme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 4))
        .contentShape(Rectangle())
        .contextMenu {
            Button {
                Task { if await store.download(item) != nil { saved = true } }
            } label: {
                Label(item.kind.isVideo ? "Save video to Photos" : "Save to Photos",
                      systemImage: "square.and.arrow.down")
            }
            Button { store.toggleFavorite(item.id) } label: {
                Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: "star")
            }
            if let host = item.sourceHost, let url = URL(string: "https://\(host)") {
                Link(destination: url) { Label(host, systemImage: "safari") }
            }
        }
    }
}
