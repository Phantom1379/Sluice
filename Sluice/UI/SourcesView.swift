import SwiftUI
import UIKit

struct SourcesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var input = ""

    private let depthCycle = [1, 2, 3, 5]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("paste a site or gallery url").monoLabel(9)
                    HStack(spacing: 7) {
                        HStack(spacing: 4) {
                            TextField("https://", text: $input)
                                .font(Theme.mono(11)).foregroundStyle(Theme.fg)
                                .textInputAutocapitalization(.never).autocorrectionDisabled()
                                .keyboardType(.URL)
                            Button {
                                if let str = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines),
                                   !str.isEmpty {
                                    input = str
                                    Haptics.tap()
                                }
                            } label: {
                                Image(systemName: "doc.on.clipboard")
                                    .font(.system(size: 11)).foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(10)
                        .background(Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line, lineWidth: 1))

                        Button {
                            let value = input
                            input = ""
                            Task { await store.addSource(value) }
                        } label: {
                            Text("crawl").font(Theme.mono(11, .medium)).foregroundStyle(Theme.bg)
                                .padding(.horizontal, 16).padding(.vertical, 11)
                                .background(Theme.accentGradient).clipShape(RoundedRectangle(cornerRadius: 6))
                                .accentGlow(8)
                        }
                        .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    HStack(spacing: 10) {
                        Text("gallery paths preserved · ads filtered · uncensored")
                            .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                        if store.isCrawling {
                            Button { store.stopCrawl() } label: {
                                Text("stop").font(Theme.mono(9, .medium))
                                    .foregroundStyle(Theme.bg)
                                    .padding(.horizontal, 8).padding(.vertical, 3)
                                    .background(Theme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            }
                        }
                    }
                }

                if store.sources.isEmpty {
                    Text("no sources yet").font(Theme.mono(11))
                        .foregroundStyle(Theme.muted).padding(.vertical, 24)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(store.sources) { source in
                            sourceRow(source)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.bg)
    }

    private func nextDepth(after current: Int) -> Int {
        guard let idx = depthCycle.firstIndex(of: current) else { return 2 }
        return depthCycle[(idx + 1) % depthCycle.count]
    }

    private func sourceRow(_ source: Source) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.displayLabel).font(Theme.mono(12))
                        .foregroundStyle(source.isEnabled ? Theme.fg : Theme.faint)
                        .lineLimit(1)
                    Text("\(source.itemCount) items"
                         + (source.lastCrawledAt.map { " · " + $0.formatted(.relative(presentation: .numeric)) } ?? ""))
                        .font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
                Spacer()
                Toggle("", isOn: Binding(get: { source.isEnabled },
                                         set: { _ in store.toggleSource(source.id) }))
                    .labelsHidden().tint(Theme.accent)
            }
            if let status = source.status {
                Text(status).font(Theme.mono(9)).foregroundStyle(Theme.accent)
            }
            HStack(spacing: 8) {
                Button { Task { await store.crawl(source.id) } } label: {
                    Text("crawl").font(Theme.mono(9)).foregroundStyle(Theme.accent)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.line, lineWidth: 1))
                }
                Button { store.setDepth(nextDepth(after: source.crawlDepth), for: source.id) } label: {
                    Text("depth \(source.crawlDepth)").font(Theme.mono(9)).foregroundStyle(Theme.muted)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.line, lineWidth: 1))
                }
                Button { store.setWholeSite(!(source.wholeSite ?? true), for: source.id) } label: {
                    Text((source.wholeSite ?? true) ? "whole site" : "page only")
                        .font(Theme.mono(9))
                        .foregroundStyle((source.wholeSite ?? true) ? Theme.bg : Theme.muted)
                        .padding(.horizontal, 9).padding(.vertical, 5)
                        .background((source.wholeSite ?? true) ? Theme.accent : .clear)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.line, lineWidth: 1))
                }
                Spacer()
                Button { store.removeSource(source.id) } label: {
                    Text("remove").font(Theme.mono(9)).foregroundStyle(Theme.faint)
                }
            }
        }
        .padding(12)
        .card(10)
    }
}
