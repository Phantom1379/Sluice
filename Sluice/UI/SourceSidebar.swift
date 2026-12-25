import SwiftUI

struct SourceSidebar: View {
    @EnvironmentObject private var store: AppStore
    @Binding var tab: Tab

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                GateMark(size: 15)
                Text("SLUICE").font(Theme.mono(13, .medium)).tracking(2).foregroundStyle(Theme.fg)
            }
            .padding(.horizontal, 14).padding(.vertical, 14)

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Tab.allCases) { entry in
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) { tab = entry }
                        Haptics.tap()
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: entry.symbol)
                                .font(.system(size: 12, weight: tab == entry ? .semibold : .regular))
                                .foregroundStyle(tab == entry ? Theme.accent : Theme.faint)
                            Text(entry.title)
                                .font(Theme.mono(12, tab == entry ? .semibold : .regular))
                                .tracking(0.8)
                                .foregroundStyle(tab == entry ? Theme.accent : Theme.fg)
                            Spacer(minLength: 4)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(tab == entry ? Theme.surface : .clear)
                        .overlay(alignment: .leading) {
                            if tab == entry {
                                Rectangle().fill(Theme.accentGradient).frame(width: 2)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 2)
            .padding(.bottom, 4)

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    Button { store.filterSource = nil } label: {
                        row(title: "all items", detail: "\(store.items.count)", active: store.filterSource == nil)
                    }
                    if !store.sources.isEmpty {
                        Text("sources").monoLabel(9)
                            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 6)
                    }
                    ForEach(store.sources) { source in
                        Button { store.filterSource = source.id } label: {
                            row(title: source.displayLabel, detail: source.status ?? "\(source.itemCount)",
                                active: store.filterSource == source.id, dimmed: !source.isEnabled)
                        }
                    }
                }
                .padding(.bottom, 24)
            }

            Spacer(minLength: 0)

            Button {
                Task { await store.crawlAll() }
            } label: {
                Text(store.isCrawling ? "crawling…" : "crawl all")
                    .font(Theme.mono(10, .medium)).foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity).padding(.vertical, 9)
                    .background(store.isCrawling ? AnyShapeStyle(Theme.faint) : AnyShapeStyle(Theme.accentGradient))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .accentGlow(8)
            }
            .disabled(store.isCrawling)
            .padding(12)
        }
        .background(Theme.bg)
    }

    private func row(title: String, detail: String, active: Bool, dimmed: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(title).font(Theme.mono(11))
                .foregroundStyle(active ? Theme.accent : (dimmed ? Theme.faint : Theme.fg))
                .lineLimit(1)
            Spacer(minLength: 4)
            Text(detail).font(Theme.mono(9)).foregroundStyle(Theme.faint).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(active ? Theme.surface : .clear)
        .overlay(alignment: .leading) {
            if active {
                Rectangle().fill(Theme.accentGradient).frame(width: 2)
            }
        }
        .contentShape(Rectangle())
    }
}

struct GateMark: View {
    var size: CGFloat = 16

    var body: some View {
        HStack(alignment: .bottom, spacing: size * 0.14) {
            bar(size, 0); bar(size, -size * 0.22); bar(size, 0)
        }
        .frame(height: size)
    }

    private func bar(_ size: CGFloat, _ offset: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: size * 0.1)
            .fill(LinearGradient(colors: [Theme.accent, Theme.teal], startPoint: .bottom, endPoint: .top))
            .frame(width: size * 0.2, height: size)
            .offset(y: offset)
    }
}
