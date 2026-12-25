import SwiftUI

struct GifTile: View {
    let item: GifItem
    @EnvironmentObject private var store: AppStore
    @State private var saved = false
    @State private var appeared = false

    private var stagger: Double {
        let seed = Int(item.urlHash.prefix(4), radix: 16) ?? 0
        return Double(seed % 10) * 0.02
    }

    var body: some View {
        MediaThumbnail(item: item)
            .aspectRatio(item.aspect, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .bottom) { scrim }
            .overlay(alignment: .topTrailing) { favoriteBadge }
            .overlay(alignment: .bottomTrailing) { savedBadge }
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Theme.line.opacity(0.9), lineWidth: 1)
            )
            .contentShape(Rectangle())
            .onTapGesture { store.selected = item }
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
                Button { store.toggleFavorite(item.id); Haptics.tap() } label: {
                    Label(item.isFavorite ? "Unfavorite" : "Favorite", systemImage: "star")
                }
                Button { store.selected = item } label: {
                    Label("Details", systemImage: "info.circle")
                }
            }
            .opacity(appeared ? 1 : 0)
            .offset(y: appeared ? 0 : 14)
            .onAppear {
                withAnimation(.easeOut(duration: 0.32).delay(stagger)) { appeared = true }
            }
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
