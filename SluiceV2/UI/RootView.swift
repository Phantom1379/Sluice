import SwiftUI
import AVKit

struct SluiceRootView: View {
    @EnvironmentObject private var store: SluiceStore
    @State private var address = ""
    @State private var tab = 0
    @State private var showAdultConsent = false
    @State private var showAdd = false

    var body: some View {
        GeometryReader { geometry in
            let wide = geometry.size.width >= 720
            VStack(spacing: 0) {
                header
                if wide {
                    HStack(spacing: 0) {
                        sidebar.frame(width: 190)
                        Rectangle().fill(.white.opacity(0.08)).frame(width: 1)
                        content
                    }
                } else {
                    content
                    bottomBar
                }
            }
            .background(Color(red: 0.045, green: 0.05, blue: 0.055))
            .sheet(item: $store.selectedAsset) { asset in
                MediaDetailView(asset: asset)
                    .environmentObject(store)
            }
            .alert("Adult content", isPresented: $showAdultConsent) {
                Button("Cancel", role: .cancel) {}
                Button("I am 18 or older") {
                    store.adultConsent = true
                    store.selectedSpace = .adult
                }
            } message: {
                Text("The NSFW area may contain explicit adult material. Confirm that you are at least 18 and wish to continue.")
            }
            .sheet(isPresented: $showAdd) {
                addSheet
                    .presentationDetents([.medium])
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "water.waves").font(.system(size: 20, weight: .semibold)).foregroundStyle(Color(red: 0.72, green: 0.94, blue: 0.30))
            Text("SLUICE").font(.system(size: 15, weight: .bold, design: .rounded)).tracking(3)
            Spacer()
            Button { showAdd = true } label: {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36)
                    .background(.white.opacity(0.08), in: Circle())
            }
            if store.isCrawling {
                Button("Stop") { store.stop() }.font(.caption.weight(.semibold)).foregroundStyle(.orange)
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(Color.black.opacity(0.25))
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<4) { index in navButton(index, compact: false) }
            Spacer()
            Text(store.status).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary).lineLimit(3)
                .padding(12)
        }
        .padding(12)
    }

    private var content: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                spaceButton(.safe)
                spaceButton(.adult)
                Spacer()
                Text("\(store.visibleAssets.count) ITEMS").font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search titles, URLs…", text: $store.search)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            .padding(12).background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 16)

            if tab == 2 {
                sourceList
            } else if tab == 3 {
                settingsView
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 8)], spacing: 8) {
                        ForEach(tab == 1 ? store.visibleAssets.filter(\.isFavourite) : store.visibleAssets) { asset in
                            Button { store.selectedAsset = asset } label: {
                                MediaTile(asset: asset)
                            }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 12).padding(.bottom, 24)
                }
                .overlay {
                    if store.visibleAssets.isEmpty {
                        ContentUnavailableView("Nothing discovered yet", systemImage: "rectangle.stack",
                                               description: Text("Add a site to scan for images, GIFs and videos."))
                    }
                }
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func spaceButton(_ space: ContentSpace) -> some View {
        Button {
            if space == .adult && !store.adultConsent { showAdultConsent = true }
            else { store.selectedSpace = space }
        } label: {
            Text(space.title).font(.system(size: 11, weight: .bold, design: .rounded))
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(store.selectedSpace == space ? Color(red: 0.72, green: 0.94, blue: 0.30).opacity(0.18) : .white.opacity(0.06), in: Capsule())
                .foregroundStyle(store.selectedSpace == space ? Color(red: 0.72, green: 0.94, blue: 0.30) : .secondary)
        }
    }

    private var sourceList: some View {
        List {
            ForEach(store.sources.filter { $0.space == store.selectedSpace }) { source in
                VStack(alignment: .leading, spacing: 5) {
                    Text(source.url.host ?? source.url.absoluteString).font(.subheadline.weight(.semibold))
                    Text(source.url.path.isEmpty ? "/" : source.url.path).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        Text("\(source.itemCount) items").font(.caption2).foregroundStyle(.secondary)
                        Spacer()
                        Button("Scan") { store.startCrawl(source) }.font(.caption)
                        Button(role: .destructive) { store.removeSource(source) } label: { Image(systemName: "trash") }
                    }
                }.listRowBackground(Color.white.opacity(0.04))
            }
        }.scrollContentBackground(.hidden)
    }

    private var settingsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("LOCAL LIBRARY").font(.caption.weight(.bold)).foregroundStyle(.secondary)
            Text("Your discovery history and favourites are stored on this device. Cloud backup and multi-drive restore are not part of this first V2 build yet.")
                .font(.subheadline).foregroundStyle(.secondary)
            Text(store.status).font(.caption.monospaced()).foregroundStyle(.secondary)
            Spacer()
        }.padding(20)
    }

    private var addSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Add a website").font(.title2.bold())
            TextField("https://example.com/gallery", text: $address)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(13).background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 12))
            Text("The site will be added to the selected \(store.selectedSpace.title) area.")
                .font(.caption).foregroundStyle(.secondary)
            Button {
                let value = address
                address = ""
                showAdd = false
                store.addSource(value)
            } label: {
                Text("Add site and scan").frame(maxWidth: .infinity).padding(14)
                    .background(Color(red: 0.72, green: 0.94, blue: 0.30), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.black).fontWeight(.bold)
            }
            Spacer()
        }.padding(22).background(Color(red: 0.06, green: 0.065, blue: 0.07))
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            ForEach(0..<4) { index in navButton(index, compact: true) }
        }
        .padding(.top, 8).padding(.bottom, 5)
        .background(.ultraThinMaterial)
    }

    private func navButton(_ index: Int, compact: Bool) -> some View {
        let names = ["Browse", "Saved", "Sites", "Settings"]
        let symbols = ["square.grid.2x2", "star", "globe", "slider.horizontal.3"]
        return Button { tab = index } label: {
            VStack(spacing: 5) {
                Image(systemName: symbols[index]).font(.system(size: compact ? 17 : 15))
                if compact { Text(names[index]).font(.system(size: 9, weight: .medium)) }
            }
            .foregroundStyle(tab == index ? Color(red: 0.72, green: 0.94, blue: 0.30) : .secondary)
            .frame(maxWidth: .infinity).padding(.vertical, 8)
        }.buttonStyle(.plain)
    }
}

private struct MediaTile: View {
    let asset: MediaAsset
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ZStack(alignment: .bottomTrailing) {
                AsyncImage(url: asset.kind == .video ? nil : asset.url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() }
                    else { Rectangle().fill(.white.opacity(0.06)).overlay(Image(systemName: "photo").foregroundStyle(.secondary)) }
                }
                .frame(height: 170).clipped().clipShape(RoundedRectangle(cornerRadius: 12))
                Image(systemName: asset.kind == .video ? "play.fill" : asset.kind == .gif ? "livephoto" : "photo")
                    .font(.system(size: 10, weight: .bold)).padding(7)
                    .background(.black.opacity(0.65), in: Circle()).padding(8)
            }
            Text(asset.title).font(.system(size: 11, weight: .medium)).lineLimit(2).foregroundStyle(.white.opacity(0.82))
        }
    }
}

private struct MediaDetailView: View {
    @EnvironmentObject private var store: SluiceStore
    let asset: MediaAsset
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack {
                if asset.kind == .video {
                    VideoPlayer(player: AVPlayer(url: asset.url))
                        .aspectRatio(contentMode: .fit)
                } else {
                    AsyncImage(url: asset.url) { phase in
                        if let image = phase.image { image.resizable().scaledToFit() }
                        else { ProgressView() }
                    }
                }
                Spacer(minLength: 0)
            }
            .background(.black)
            .navigationTitle(asset.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        store.toggleFavourite(asset)
                    } label: { Image(systemName: asset.isFavourite ? "star.fill" : "star") }
                }
                ToolbarItem(placement: .topBarTrailing) { ShareLink(item: asset.url) }
            }
        }
    }
}
