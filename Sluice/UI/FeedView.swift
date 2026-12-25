import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.layout) private var metrics

    var onlyFavorites = false
    @FocusState private var searchFocused: Bool

    private var items: [GifItem] {
        onlyFavorites ? store.favoriteItems : store.visibleItems
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar

            if items.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        MasonryGrid(items: items, columns: metrics.columns, gutter: metrics.gutter) { item in
                            GifTile(item: item)
                                .onAppear { if store.feedAnchor == nil { store.feedAnchor = item.id } }
                        }
                        .padding(metrics.contentInset)

                        if items.count >= store.renderLimit {
                            Button {
                                store.renderLimit += 200
                            } label: {
                                Text("load more").font(Theme.mono(11))
                                    .foregroundStyle(Theme.accent)
                                    .frame(maxWidth: .infinity).padding(.vertical, 16)
                            }
                        }
                    }
                    .refreshable {
                        if let id = store.filterSource {
                            await store.crawl(id)
                        } else {
                            await store.crawlAll()
                        }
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

    private var toolbar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10))
                        .foregroundStyle(Theme.faint)
                    TextField("search title or category", text: $store.searchText)
                        .font(Theme.mono(11)).foregroundStyle(Theme.fg)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .onSubmit { Task { await store.expandSearch() } }
                        .focused($searchFocused)
                    if !store.searchText.isEmpty {
                        Button { store.searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 11))
                                .foregroundStyle(Theme.faint)
                        }
                    }
                }
                .padding(.horizontal, 9).padding(.vertical, 7)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(searchFocused ? Theme.accent.opacity(0.55) : Theme.line, lineWidth: 1))

                Menu {
                    ForEach(SortMode.allCases) { mode in
                        Button { store.sort = mode } label: {
                            Label(mode.label, systemImage: store.sort == mode ? "checkmark" : "")
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 11))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 32, height: 32)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))
                }
            }
            .padding(.horizontal, metrics.contentInset)
            .padding(.top, 8)

            if metrics.band == .outer { filterChips }
        }
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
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
            .padding(.horizontal, metrics.contentInset)
        }
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.mono(9))
                .foregroundStyle(active ? Theme.bg : Theme.muted)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(active ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.clear))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(active ? .clear : Theme.line, lineWidth: 1))
        }
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Spacer()
            GateMark(size: 34)
            Text(headline).font(Theme.mono(12)).foregroundStyle(Theme.fg)
            Text(subhead).font(Theme.mono(10)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity).padding(28)
    }

    private var headline: String {
        if !store.searchText.isEmpty { return "no matches" }
        return onlyFavorites ? "no favorites yet" : "nothing here yet"
    }

    private var subhead: String {
        if !store.searchText.isEmpty { return "try a shorter word or clear the search" }
        return onlyFavorites ? "tap the star on anything worth keeping" : "add a source, then crawl it"
    }
}
