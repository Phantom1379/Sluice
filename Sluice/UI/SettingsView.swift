import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirming = false
    @AppStorage("ignoreRobots") private var ignoreRobots = false
    @AppStorage("privacyBlur") private var privacyBlur = true

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("crawl") {
                    stepper("page budget", value: $store.pageBudget, range: 20...600, step: 20)
                    Toggle(isOn: $store.wholeSite) {
                        Text("crawl whole sites").font(Theme.mono(11)).foregroundStyle(Theme.fg)
                    }
                    .tint(Theme.accent)
                    Text("whole-site crawls read the sitemap and follow internal links up to the source depth, within the page budget.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                    Toggle(isOn: $ignoreRobots) {
                        Text("ignore robots.txt").font(Theme.mono(11)).foregroundStyle(Theme.fg)
                    }
                    .tint(Theme.accent)
                    Text("crawls pages the site asks bots to skip. this can get your ip rate-limited.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                    if store.pagesVisited > 0 {
                        Text("pages this run: \(store.pagesVisited) · found: \(store.crawlFoundCount)")
                            .font(Theme.mono(9)).foregroundStyle(Theme.accent)
                    }
                }
                section("privacy") {
                    Toggle(isOn: $privacyBlur) {
                        Text("hide screen in app switcher").font(Theme.mono(11)).foregroundStyle(Theme.fg)
                    }
                    .tint(Theme.accent)
                    Text("covers the display when switching apps or locking your phone.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
                section("storage") {
                    Button { Task { await ImageLoader.shared.clearDisk() } } label: {
                        Text("clear image cache").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                    }
                    Button { confirming = true } label: {
                        Text("delete all sources and items").font(Theme.mono(11)).foregroundStyle(Theme.danger)
                    }
                }
                section("about") {
                    Text("sluice 2.6 · iphone duo edition").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                    Text("gifs, images and video. known ad networks are filtered; media discovery remains broad and deterministic.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
            }
            .padding(16)
        }
        .background(Theme.bg)
        .alert("Delete everything?", isPresented: $confirming) {
            Button("Delete", role: .destructive) { store.wipe() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int = 10) -> some View {
        HStack {
            Text(title).font(Theme.mono(11)).foregroundStyle(Theme.fg)
            Spacer()
            HStack(spacing: 12) {
                Button { value.wrappedValue = max(range.lowerBound, value.wrappedValue - step) } label: {
                    Image(systemName: "minus").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
                Text("\(value.wrappedValue)").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                Button { value.wrappedValue = min(range.upperBound, value.wrappedValue + step) } label: {
                    Image(systemName: "plus").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).monoLabel(9)
            content()
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .card(12)
        }
    }
}
