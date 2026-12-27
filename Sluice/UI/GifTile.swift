import SwiftUI
import UIKit

enum MediaTilePresentation: Equatable {
    case grid, feed, single
}

struct GifTile: View {
    let item: GifItem
    var presentation: MediaTilePresentation = .grid
    @EnvironmentObject private var store: AppStore
    @State private var saved = false
    @State private var appeared = false

    private var stagger: Double {
        let seed = Int(item.urlHash.prefix(4), radix: 16) ?? 0
        return Double(seed % 10) * 0.012
    }

    @ViewBuilder
    var body: some View {
        if presentation == .grid {
            tileContent.aspectRatio(CGFloat(item.aspect), contentMode: .fit)
        } else {
            tileContent
        }
    }

    private var tileContent: some View {
        GeometryReader { geometry in
            ZStack {
                Theme.bgElevated
                MediaThumbnail(item: item) { size in
                    store.updateDimensions(id: item.id, width: Int(size.width), height: Int(size.height))
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()

                if presentation != .grid {
                    LinearGradient(colors: [.clear, .black.opacity(0.16)], startPoint: .center, endPoint: .bottom)
                        .allowsHitTesting(false)
                }

                VStack {
                    HStack {
                        kindBadge
                        Spacer()
                        if item.isFavorite { favoriteBadge }
                    }
                    Spacer()
                    HStack {
                        Spacer()
                        if item.isSaved || saved { savedBadge }
                    }
                }
                .padding(presentation == .grid ? 6 : 12)
            }
            .clipShape(RoundedRectangle(cornerRadius: presentation == .single ? 0 : 13))
            .overlay {
                if presentation == .grid {
                    RoundedRectangle(cornerRadius: 13)
                        .stroke(Theme.line.opacity(0.8), lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                store.selected = item
                Haptics.tap()
            }
            .contextMenu {
                Button {
                    Task {
                        if await store.download(item) != nil {
                            saved = true
                            Haptics.success()
                        }
                    }
                } label: {
                    Label(item.kind.isVideo ? "Save video to Photos" : "Save to Photos",
                          systemImage: "square.and.arrow.down")
                }
                Button {
                    UIPasteboard.general.string = item.remoteURL.absoluteString
                    Haptics.tap()
                } label: {
                    Label("Copy URL", systemImage: "link")
                }
                Button { store.toggleFavorite(item.id); Haptics.tap() } label: {
                    Label(item.isFavorite ? "Unfavourite" : "Favourite", systemImage: "star")
                }
                Button { store.selected = item } label: {
                    Label("Open", systemImage: "arrow.up.left.and.arrow.down.right")
                }
                Button(role: .destructive) {
                    store.deleteItem(item.id)
                    Haptics.tap()
                } label: {
                    Label("Remove", systemImage: "trash")
                }
            }
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1 : 0.985)
            .onAppear {
                withAnimation(.easeOut(duration: 0.22).delay(stagger)) { appeared = true }
            }
        }
    }

    private var kindBadge: some View {
        Image(systemName: item.kind == .video ? "play.fill" : item.kind == .gif ? "livephoto" : "photo")
            .font(.system(size: presentation == .grid ? 9 : 12, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: presentation == .grid ? 23 : 30, height: presentation == .grid ? 23 : 30)
            .background(.black.opacity(0.48), in: Circle())
            .accessibilityLabel(item.kind.tag)
    }

    private var favoriteBadge: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.bg)
            .frame(width: 26, height: 26)
            .background(Theme.accentGradient, in: Circle())
    }

    private var savedBadge: some View {
        Image(systemName: "checkmark")
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(Theme.bg)
            .frame(width: 26, height: 26)
            .background(Theme.accentGradient, in: Circle())
    }
}
