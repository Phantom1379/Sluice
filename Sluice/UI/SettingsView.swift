import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var confirming = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                section("crawl") {
                    stepper("pages per run", value: $store.maxPages, range: 1...30)
                    stepper("default depth", value: $store.globalDepth, range: 1...3)
                    Text("depth 2 follows links one level deeper. slower, more results.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
                section("storage") {
                    Button { Task { await ImageLoader.shared.clearDisk() } } label: {
                        Text("clear image cache").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                    }
                    Button { confirming = true } label: {
                        Text("delete all sources and items").font(Theme.mono(11)).foregroundStyle(Theme.fg)
                    }
                }
                section("about") {
                    Text("sluice 1.0").font(Theme.mono(10)).foregroundStyle(Theme.muted)
                    Text("gifs, images and video. text and page chrome are filtered out.")
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                    Text("~70% of sites crawl on-device. challenge pages and login walls need a proxy.")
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

    private func stepper(_ title: String, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        HStack {
            Text(title).font(Theme.mono(11)).foregroundStyle(Theme.fg)
            Spacer()
            HStack(spacing: 12) {
                Button { if value.wrappedValue > range.lowerBound { value.wrappedValue -= 1 } } label: {
                    Image(systemName: "minus").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
                Text("\(value.wrappedValue)").font(Theme.mono(11)).foregroundStyle(Theme.accent)
                Button { if value.wrappedValue < range.upperBound { value.wrappedValue += 1 } } label: {
                    Image(systemName: "plus").font(.system(size: 10)).foregroundStyle(Theme.muted)
                }
            }
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).monoLabel(9)
            content()
        }
    }
}
