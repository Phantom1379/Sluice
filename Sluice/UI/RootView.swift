import SwiftUI

enum Tab: String, CaseIterable, Identifiable {
    case feed, saved, sources, settings
    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .feed: "square.grid.2x2"
        case .saved: "star.fill"
        case .sources: "antenna.radiowaves.left.and.right"
        case .settings: "slider.horizontal.3"
        }
    }
    var title: String { rawValue }
}

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("privacyBlur") private var privacyBlur = true
    @State private var tab: Tab = .feed

    var body: some View {
        ZStack {
            GeometryReader { geo in
                let metrics = LayoutMetrics(width: geo.size.width, height: geo.size.height)
                Group {
                    if !store.hasOnboarded {
                        OnboardingView()
                    } else if metrics.showsSidebar {
                        splitLayout(metrics)
                    } else if metrics.detailIsPanel {
                        innerPortraitLayout(metrics)
                    } else {
                        compactLayout(metrics)
                    }
                }
                .environment(\.layout, metrics)
            }
            .background(Theme.bg.ignoresSafeArea())

            if privacyBlur && scenePhase != .active {
                ZStack {
                    Theme.bg.ignoresSafeArea()
                    VStack(spacing: 12) {
                        GateMark(size: 38)
                        Text("SLUICE").font(Theme.mono(14, .medium)).tracking(4).foregroundStyle(Theme.muted)
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: scenePhase)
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
        .fullScreenCover(item: $store.selected) { item in
            DetailPanel(item: item)
        }
    }

    private func innerPortraitLayout(_ metrics: LayoutMetrics) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Group {
                    switch tab {
                    case .feed: FeedView()
                    case .saved: SavedView()
                    case .sources: SourcesView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let item = store.selected {
                    Divider().overlay(Theme.line)
                    DetailPanel(item: item, isPanel: true)
                        .frame(width: metrics.detailWidth)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            tabBar(metrics)
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: store.selected?.id)
    }

    private func splitLayout(_ metrics: LayoutMetrics) -> some View {
        HStack(spacing: 0) {
            SourceSidebar().frame(width: metrics.sidebarWidth)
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
                    .frame(width: metrics.detailWidth)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: store.selected?.id)
    }

    private var splitHeader: some View {
        HStack(spacing: 16) {
            GateMark(size: 13)
            ForEach(Tab.allCases) { entry in
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) { tab = entry }
                    Haptics.tap()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: entry.symbol).font(.system(size: 10))
                        Text(entry.title).font(Theme.mono(11, tab == entry ? .semibold : .regular)).tracking(0.8)
                    }
                    .foregroundStyle(tab == entry ? Theme.accent : Theme.muted)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(tab == entry ? Theme.accent.opacity(0.12) : .clear)
                    .clipShape(Capsule())
                }
            }
            Spacer()
            if store.isCrawling {
                Button { store.stopCrawl() } label: {
                    HStack(spacing: 5) {
                        ProgressView().scaleEffect(0.55).tint(Theme.accent)
                        Text("stop · p\(store.pagesVisited)").font(Theme.mono(10)).foregroundStyle(Theme.accent)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Theme.accent.opacity(0.12))
                    .clipShape(Capsule())
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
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
                    VStack(spacing: metrics.isShortViewport ? 2 : 3) {
                        Image(systemName: entry.symbol)
                            .font(.system(size: metrics.isShortViewport ? 14 : 15,
                                          weight: tab == entry ? .semibold : .regular))
                        Text(entry.title).font(Theme.mono(9))
                        RoundedRectangle(cornerRadius: 1)
                            .fill(Theme.accentGradient)
                            .frame(width: tab == entry ? 18 : 0, height: 2)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(tab == entry ? Theme.accent : Theme.faint)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, metrics.isShortViewport ? 6 : 9)
        .padding(.bottom, metrics.isShortViewport ? 5 : 12)
        .background(.ultraThinMaterial.opacity(0.9))
        .background(Theme.bg.opacity(0.85))
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.edgeGradient).frame(height: 1)
        }
    }
}
