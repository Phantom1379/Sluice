import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case feed, saved, sources, settings
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .feed: "square.grid.2x2"
        case .saved: "star"
        case .sources: "antenna.radiowaves.left.and.right"
        case .settings: "slider.horizontal.3"
        }
    }
    var title: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab: Tab = .feed
    @State private var band: DeviceBand?

    var body: some View {
        GeometryReader { geo in
            let metrics = LayoutMetrics(width: geo.size.width, height: geo.size.height)
            Group {
                if !store.hasOnboarded {
                    OnboardingView()
                } else if metrics.showsSidebar {
                    splitLayout(metrics)
                } else {
                    compactLayout(metrics)
                }
            }
            .environment(\.layout, metrics)
            .onChange(of: metrics.band) { _, newBand in
                guard band != newBand else { return }
                band = newBand
                if !metrics.detailIsPanel, metrics.band == .outer { store.selected = nil }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .alert("Sluice", isPresented: Binding(
            get: { store.lastError != nil },
            set: { if !$0 { store.lastError = nil } }
        )) {
            Button("OK") { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
    }

    private func compactLayout(_ metrics: LayoutMetrics) -> some View {
        VStack(spacing: 0) {
            Group {
                switch tab {
                case .feed: FeedView()
                case .saved: SavedView()
                case .sources: SourcesView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            tabBar(metrics)
        }
        .fullScreenCover(item: $store.selected) { item in DetailPanel(item: item) }
    }

    private func splitLayout(_ metrics: LayoutMetrics) -> some View {
        HStack(spacing: 0) {
            SourceSidebar().frame(width: 210)
            Divider().overlay(Theme.line)
            VStack(spacing: 0) {
                splitHeader
                Group {
                    switch tab {
                    case .feed, .saved: FeedView(onlyFavorites: tab == .saved)
                    case .sources: SourcesView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let item = store.selected {
                Divider().overlay(Theme.line)
                DetailPanel(item: item, isPanel: true)
                    .frame(width: 320)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.16), value: store.selected)
    }

    private var splitHeader: some View {
        HStack(spacing: 16) {
            GateMark(size: 12)
            ForEach([Tab.feed, .saved, .sources, .settings]) { entry in
                Button { tab = entry } label: {
                    Text(entry.title).font(Theme.mono(11)).tracking(1)
                        .foregroundStyle(tab == entry ? Theme.accent : Theme.muted)
                }
            }
            Spacer()
            if store.isCrawling {
                Text("crawling").font(Theme.mono(10)).foregroundStyle(Theme.accent)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }

    private func tabBar(_ metrics: LayoutMetrics) -> some View {
        HStack(spacing: 0) {
            ForEach(Tab.allCases) { entry in
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) { tab = entry }
                    Haptics.tap()
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: entry.symbol)
                            .font(.system(size: 15, weight: tab == entry ? .semibold : .regular))
                            .scaleEffect(tab == entry ? 1.06 : 1)
                        Text(entry.title).font(Theme.mono(9))
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Theme.accentGradient)
                            .frame(width: tab == entry ? 18 : 0, height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tab == entry ? Theme.accent : Theme.faint)
                    .animation(.easeInOut(duration: 0.16), value: tab)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 9)
        .padding(.bottom, metrics.band == .outer ? 6 : 14)
        .background(Theme.bg)
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }
}
