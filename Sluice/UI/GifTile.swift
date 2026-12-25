import SwiftUI
import UIKit

struct GifTile: View {
    let item: GifItem
    @EnvironmentObject private var store: AppStore
    @State private var saved = false
    @State private var appeared = false

    private var stagger: Double {
        let seed = Int(item.urlHash.prefix(4), radix: 16) ?? 0
        return Double(seed % 10) * 0.015
    }

    var body: some View {
        MediaThumbnail(item: item) { size in
            store.updateDimensions(id: item.id, width: Int(size.width), height: Int(size.height))
        }
        .aspectRatio(item.aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .bottom) { scrim }
        .overlay(alignment: .topLeading) { kindBadge }
        .overlay(alignment: .topTrailing) { favoriteBadge }
        .overlay(alignment: .bottomTrailing) { savedBadge }
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(store.selected?.id == item.id ? Theme.accent : Theme.line.opacity(0.9),
                        lineWidth: store.selected?.id == item.id ? 2 : 1)
        )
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
                Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: "star")
            }
            Button { store.selected = item } label: {
                Label("Details", systemImage: "info.circle")
            }
            Button(role: .destructive) {
                store.deleteItem(item.id)
                Haptics.tap()
            } label: {
                Label("Remove", systemImage: "trash")
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .onAppear {
            withAnimation(.easeOut(duration: 0.25).delay(stagger)) { appeared = true }
        }
    }

    private var kindBadge: some View {
        Text(item.kind.tag)
            .font(Theme.mono(7, .bold))
            .foregroundStyle(item.kind == .image ? Theme.fg : Theme.bg)
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(
                item.kind == .gif ? Theme.accent :
                item.kind == .video ? Theme.teal :
                Color.black.opacity(0.6)
            )
            .clipShape(Capsule())
            .padding(6)
            .allowsHitTesting(false)
    }

    private var scrim: some View {
        VStack {
            Spacer()
            HStack(spacing: 4) {
                Circle().fill(Theme.accent).frame(width: 4, height: 4)
                Text(item.displayCategory)
                    .font(Theme.mono(8))
                    .foregroundStyle(.white.opacity(0.9))
                    .lineLimit(1)
            }
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(.black.opacity(0.5))
            .clipShape(Capsule())
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(
            LinearGradient(colors: [.clear, .black.opacity(0.55)],
                           startPoint: .center, endPoint: .bottom)
        )
        .allowsHitTesting(false)
    }

    private var favoriteBadge: some View {
        Group {
            if item.isFavorite {
                Image(systemName: "star.fill")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.bg)
                    .padding(4)
                    .background(Theme.accentGradient)
                    .clipShape(Circle())
                    .accentGlow(5)
                    .padding(6)
            }
        }
        .allowsHitTesting(false)
    }

    private var savedBadge: some View {
        Group {
            if item.isSaved || saved {
                Image(systemName: "checkmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Theme.bg)
                    .padding(4)
                    .background(Theme.accentGradient)
                    .clipShape(Circle())
                    .accentGlow(5)
                    .padding(6)
            }
        }
        .allowsHitTesting(false)
    }
}
