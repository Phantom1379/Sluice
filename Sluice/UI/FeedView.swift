import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.layout) private var metrics

    var onlyFavorites = false

    private var items: [GifItem] {
        onlyFavorites ? store.favoriteItems : store.visibleItems
    }

    var body: some View {
        VStack(spacing: 0) {
            if metrics.band == .outer { filterChips }

            if items.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        MasonryGrid(items: items, columns: metrics.columns, gutter: metrics.gutter) { item in
                            GifTile(item: item)
                                .onTapGesture { store.selected = item }
                                .onAppear { if store.feedAnchor == nil { store.feedAnchor = item.id } }
                        }
                        .padding(metrics.contentInset)
                    }
                    .onChange(of: metrics.band) { _, _ in
                        guard let anchor = store.feedAnchor else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                            proxy.scrollTo(anchor, anchor: .top)
                        }
                    }
                }
            }
        }
        .background(Theme.bg)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("ALL", active: store.filterSource == nil) { store.filterSource = nil }
                ForEach(store.sources) { source in
                    chip(source.host.uppercased(), active: store.filterSource == source.id) {
                        store.filterSource = source.id
                    }
                }
            }
            .padding(.horizontal, metrics.contentInset).padding(.vertical, 8)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.line).frame(height: 1) }
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.mono(9))
                .foregroundStyle(active ? Theme.bg : Theme.muted)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(active ? Theme.accent : .clear)
                .clipShape(Capsule())
                .overlay(Capsule().stroke(active ? .clear : Theme.line, lineWidth: 1))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            GateMark(size: 34)
            Text(onlyFavorites ? "no favorites yet" : "nothing here yet")
                .font(Theme.mono(12)).foregroundStyle(Theme.fg)
            Text(onlyFavorites ? "tap the star on anything worth keeping" : "add a source, then crawl it")
                .font(Theme.mono(10)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity).padding(28)
    }
}
