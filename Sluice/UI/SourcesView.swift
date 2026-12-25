import SwiftUI

struct SourcesView: View {
    @EnvironmentObject private var store: AppStore
    @State private var input = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("paste a url").monoLabel(9)
                    HStack(spacing: 7) {
                        TextField("https://", text: $input)
                            .font(Theme.mono(11)).foregroundStyle(Theme.fg)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .keyboardType(.URL).padding(10)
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
                        Text("one domain at a time · ads filtered")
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
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(store.sources) { source in
                            sourceRow(source)
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Theme.bg)
    }

    private func sourceRow(_ source: Source) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(source.host).font(Theme.mono(12))
                        .foregroundStyle(source.isEnabled ? Theme.fg : Theme.faint)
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
                Button { store.setDepth(source.crawlDepth == 1 ? 2 : 1, for: source.id) } label: {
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
        .padding(.horizontal, 4)
        .card(10)
        .padding(.vertical, 6)
    }
}
