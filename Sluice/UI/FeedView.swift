import SwiftUI

struct FeedView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.layout) private var metrics
    @AppStorage("feedPresentation") private var feedPresentation = "grid"
    var onlyFavorites = false
    @FocusState private var searchFocused: Bool
    private var items: [GifItem] { store.filteredItems(onlyFavorites: onlyFavorites) }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if items.isEmpty {
                emptyState
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        if feedPresentation == "feed" {
                            LazyVStack(spacing: 16) {
                                ForEach(items) { item in
                                    StreamMediaCard(item: item)
                                        .id(item.id)
                                        .onAppear { if store.feedAnchor == nil { store.feedAnchor = item.id } }
                                }
                            }
                            .padding(.horizontal, metrics.contentInset)
                            .padding(.vertical, 12)
                        } else {
                            MasonryGrid(items: items, columns: metrics.columns, gutter: metrics.gutter) { item in
                                GifTile(item: item)
                                    .id(item.id)
                                    .onAppear { if store.feedAnchor == nil { store.feedAnchor = item.id } }
                            }
                            .padding(metrics.contentInset)
                        }
                        if items.count >= store.renderLimit {
                            Button { store.renderLimit += 200 } label: {
                                Text("Load more").font(Theme.mono(12, .medium))
                                    .foregroundStyle(Theme.accent)
                                    .frame(maxWidth: .infinity).padding(.vertical, 18)
                            }
                        }
                    }
                    .refreshable {
                        if store.sort == .shuffled { store.reshuffle() }
                        else if let id = store.filterSource { await store.crawl(id) }
                        else { await store.crawlAll() }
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
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 13)).foregroundStyle(Theme.faint)
                    TextField("Search media", text: $store.searchText)
                        .font(Theme.mono(14)).foregroundStyle(Theme.fg)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                        .focused($searchFocused)
                    if !store.searchText.isEmpty {
                        Button { store.searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 13)).foregroundStyle(Theme.faint)
                        }
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(searchFocused ? Theme.accent.opacity(0.55) : Theme.line, lineWidth: 1))

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        feedPresentation = feedPresentation == "grid" ? "feed" : "grid"
                    }
                    Haptics.tap()
                } label: {
                    Image(systemName: feedPresentation == "grid" ? "rectangle.stack" : "square.grid.2x2")
                        .font(.system(size: 15, weight: .medium)).foregroundStyle(Theme.fg)
                        .frame(width: 40, height: 40).background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
                }
                .accessibilityLabel(feedPresentation == "grid" ? "Switch to feed view" : "Switch to grid view")

                if onlyFavorites && !items.isEmpty {
                    Button { Task { await store.saveAllFavorites() } } label: {
                        Image(systemName: "square.and.arrow.down").font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.fg).frame(width: 40, height: 40)
                            .background(Theme.surface).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(store.batchDownloading)
                    .accessibilityLabel("Save all favourites")
                }

                Menu {
                    ForEach(SortMode.allCases) { mode in
                        Button {
                            if mode == .shuffled && store.sort == .shuffled { store.reshuffle() }
                            else { store.sort = mode }
                        } label: {
                            Label(mode.label.capitalized, systemImage: store.sort == mode ? "checkmark" : "")
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Theme.fg).frame(width: 40, height: 40)
                        .background(Theme.surface).clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
                }
                .accessibilityLabel("Sort media")
            }
            .padding(.horizontal, metrics.contentInset).padding(.top, 10)

            if store.isCrawling {
                HStack(spacing: 8) {
                    ProgressView(value: Double(min(store.pagesVisited, store.pageBudget)),
                                 total: Double(max(store.pageBudget, 1))).tint(Theme.accent)
                    Text("Page \(store.pagesVisited)/\(store.pageBudget) · \(store.crawlFoundCount) found")
                        .font(Theme.mono(11)).foregroundStyle(Theme.muted)
                    Button("Stop") { store.stopCrawl() }
                        .font(Theme.mono(11, .semibold)).foregroundStyle(Theme.bg)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.accent).clipShape(Capsule())
                }
                .padding(.horizontal, metrics.contentInset)
            }
            filterChips
        }
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) { Rectangle().fill(Theme.edgeGradient).frame(height: 1) }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("All", active: store.filterKind == nil) { store.filterKind = nil }
                ForEach(MediaKind.allCases, id: \.self) { kind in
                    chip(kind.tag, active: store.filterKind == kind) { store.filterKind = kind }
                }
                if !metrics.showsSidebar {
                    Divider().frame(height: 16).overlay(Theme.line)
                    chip("All sites", active: store.filterSource == nil) { store.filterSource = nil }
                    ForEach(store.sources) { source in
                        chip(source.host, active: store.filterSource == source.id) { store.filterSource = source.id }
                    }
                }
            }
            .padding(.horizontal, metrics.contentInset)
        }
    }

    private func chip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(Theme.mono(11, .medium))
                .foregroundStyle(active ? Theme.bg : Theme.muted)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(active ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Color.clear))
                .clipShape(Capsule())
                .overlay(Capsule().stroke(active ? .clear : Theme.line, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            GateMark(size: 38)
            Text(headline).font(Theme.mono(17, .semibold)).foregroundStyle(Theme.fg)
            Text(subhead).font(Theme.mono(13)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity).padding(28)
    }

    private var headline: String {
        if !store.searchText.isEmpty { return "No matches" }
        return onlyFavorites ? "No favourites yet" : "Nothing here yet"
    }

    private var subhead: String {
        if !store.searchText.isEmpty { return "Try a shorter word or clear the search" }
        return onlyFavorites ? "Tap the star on anything worth keeping" : "Add a source, then crawl it"
    }
}

private struct StreamMediaCard: View {
    let item: GifItem
    @EnvironmentObject private var store: AppStore

    var body: some View {
        GeometryReader { geo in
            MediaThumbnail(item: item)
                .frame(width: geo.size.width, height: geo.size.height)
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: item.kind == .video ? "play.fill" : item.kind == .gif ? "repeat" : "photo")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .padding(9).background(.black.opacity(0.45), in: Circle()).padding(10)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottomTrailing) {
                    if item.isFavorite {
                        Image(systemName: "star.fill").font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white).padding(9)
                            .background(.black.opacity(0.45), in: Circle()).padding(10)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture { store.selected = item; Haptics.tap() }
                .contextMenu {
                    Button { store.toggleFavorite(item.id) } label: {
                        Label(item.isFavorite ? "Remove favourite" : "Favourite", systemImage: "star")
                    }
                    Button { store.selected = item } label: { Label("Details", systemImage: "info.circle") }
                }
        }
        .frame(height: min(max(320 / max(item.aspect, 0.55), 220), 520))
    }
}
