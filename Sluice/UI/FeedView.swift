import SwiftUI

enum FeedPresentation: String, CaseIterable, Identifiable {
    case feed, grid, single
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .feed: "rectangle.portrait"
        case .grid: "square.grid.2x2"
        case .single: "rectangle.portrait.fill"
        }
    }
    var accessibilityName: String {
        switch self {
        case .feed: "Social feed"
        case .grid: "Grid"
        case .single: "Single media"
        }
    }
}

struct FeedView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.layout) private var metrics
    @AppStorage("sluice.feedPresentation") private var presentationRaw = FeedPresentation.feed.rawValue

    var onlyFavorites = false
    @FocusState private var searchFocused: Bool

    private var presentation: FeedPresentation {
        FeedPresentation(rawValue: presentationRaw) ?? .feed
    }

    private var items: [GifItem] {
        store.filteredItems(onlyFavorites: onlyFavorites)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            if items.isEmpty {
                emptyState
            } else {
                mediaBrowser
            }
        }
        .background(Theme.bg)
    }

    @ViewBuilder
    private var mediaBrowser: some View {
        switch presentation {
        case .grid:
            ScrollView {
                MasonryGrid(items: items, columns: metrics.columns, gutter: metrics.gutter) { item in
                    GifTile(item: item, presentation: .grid)
                        .id(item.id)
                        .onAppear { remember(item) }
                }
                .padding(metrics.contentInset)
                loadMore
            }
            .refreshable { await refresh() }

        case .feed:
            GeometryReader { geometry in
                ScrollView {
                    LazyVStack(spacing: 14) {
                        ForEach(items) { item in
                            GifTile(item: item, presentation: .feed)
                                .id(item.id)
                                .frame(height: min(geometry.size.width * 1.08, geometry.size.height * 0.82))
                                .padding(.horizontal, metrics.contentInset)
                                .onAppear { remember(item) }
                        }
                    }
                    .padding(.top, 10)
                    .padding(.bottom, 18)
                    loadMore
                }
                .refreshable { await refresh() }
            }

        case .single:
            GeometryReader { geometry in
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(items) { item in
                            GifTile(item: item, presentation: .single)
                                .id(item.id)
                                .frame(height: geometry.size.height)
                                .onAppear { remember(item) }
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.paging)
                .refreshable { await refresh() }
            }
        }
    }

    private var loadMore: some View {
        Group {
            if items.count >= store.renderLimit {
                Button { store.renderLimit += 200 } label: {
                    Image(systemName: "arrow.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                }
            }
        }
    }

    private func remember(_ item: GifItem) {
        if store.feedAnchor == nil { store.feedAnchor = item.id }
    }

    private func refresh() async {
        if store.sort == .shuffled {
            store.reshuffle()
        } else if let id = store.filterSource {
            await store.crawl(id)
        } else {
            await store.crawlAll()
        }
    }

    private var toolbar: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
                        .foregroundStyle(Theme.faint)
                    TextField("Search media", text: $store.searchText)
                        .font(Theme.mono(11))
                        .foregroundStyle(Theme.fg)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($searchFocused)
                    if !store.searchText.isEmpty {
                        Button { store.searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.faint)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 36)
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(searchFocused ? Theme.accent.opacity(0.55) : Theme.line, lineWidth: 1))

                if onlyFavorites && !items.isEmpty {
                    Button {
                        Task { await store.saveAllFavorites() }
                    } label: {
                        Image(systemName: store.batchDownloading ? "hourglass" : "square.and.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 36, height: 36)
                            .background(Theme.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                    }
                    .disabled(store.batchDownloading)
                    .accessibilityLabel("Save all favourites")
                }

                Menu {
                    ForEach(SortMode.allCases) { mode in
                        Button {
                            if mode == .shuffled && store.sort == .shuffled {
                                store.reshuffle()
                            } else {
                                store.sort = mode
                            }
                        } label: {
                            Label(mode.label, systemImage: store.sort == mode ? "checkmark" : "")
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 36, height: 36)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 9))
                }
                .accessibilityLabel("Sort media")
            }
            .padding(.horizontal, metrics.contentInset)
            .padding(.top, 9)

            HStack(spacing: 0) {
                ForEach(FeedPresentation.allCases) { mode in
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            presentationRaw = mode.rawValue
                        }
                        Haptics.tap()
                    } label: {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 14, weight: presentation == mode ? .semibold : .regular))
                            .foregroundStyle(presentation == mode ? Theme.bg : Theme.muted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 31)
                            .background {
                                if presentation == mode {
                                    RoundedRectangle(cornerRadius: 7).fill(Theme.accentGradient)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(mode.accessibilityName)
                    .accessibilityAddTraits(presentation == mode ? .isSelected : [])
                }
            }
            .padding(3)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
            .padding(.horizontal, metrics.contentInset)

            if store.isCrawling {
                HStack(spacing: 8) {
                    ProgressView(value: Double(min(store.pagesVisited, store.pageBudget)),
                                 total: Double(max(store.pageBudget, 1)))
                        .tint(Theme.accent)
                    Text("\(store.pagesVisited)/\(store.pageBudget) · \(store.crawlFoundCount)")
                        .font(Theme.mono(9)).foregroundStyle(Theme.accent)
                    Button { store.stopCrawl() } label: {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(Theme.bg)
                            .padding(6)
                            .background(Theme.accent)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Stop scanning")
                }
                .padding(.horizontal, metrics.contentInset)
            }

            filterChips
        }
        .padding(.bottom, 8)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("ALL", active: store.filterKind == nil) { store.filterKind = nil }
                ForEach(MediaKind.allCases, id: \.self) { kind in
                    chip(kind.tag, active: store.filterKind == kind) { store.filterKind = kind }
                }
                if !metrics.showsSidebar {
                    Divider().frame(height: 14).overlay(Theme.line)
                    chip("ALL SITES", active: store.filterSource == nil) { store.filterSource = nil }
                    ForEach(store.sources) { source in
                        chip(source.host.uppercased(), active: store.filterSource == source.id) {
                            store.filterSource = source.id
                        }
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
        .buttonStyle(.plain)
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
        if !store.searchText.isEmpty { return "No matches" }
        return onlyFavorites ? "No favourites yet" : "Nothing here yet"
    }

    private var subhead: String {
        if !store.searchText.isEmpty { return "Try a shorter search or clear the field" }
        return onlyFavorites ? "Tap the star on anything worth keeping" : "Add a source, then scan it"
    }
}
