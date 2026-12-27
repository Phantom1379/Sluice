import SwiftUI
import AVKit
import Photos
import UIKit
import VLCKit
import UniformTypeIdentifiers

private enum SluiceStyle {
    static let background = Color(uiColor: .systemBackground)
    static let panel = Color(uiColor: .secondarySystemBackground)
    static let muted = Color(uiColor: .secondaryLabel)
    static let accent = Color(red: 0.72, green: 0.94, blue: 0.30)
    static let line = Color(uiColor: .separator).opacity(0.45)
}

struct SluiceRootView: View {
    @EnvironmentObject private var store: SluiceStore
    @State private var address = ""
    @State private var tab = 0
    @State private var showAdultConsent = false
    @State private var showAdd = false
    @State private var showBrowser = false
    @State private var isGrid = false
    @State private var viewportWidth: CGFloat = 390
    @State private var backupDocument = SluiceBackupDocument()
    @State private var showBackupExporter = false
    @State private var showBackupImporter = false
    @State private var showAutomaticBackupFolderPicker = false
    @State private var backupMessage = ""
    @AppStorage("sluice.defaultGrid") private var defaultGrid = false
    @AppStorage("sluice.showWebsiteShortcuts") private var showWebsiteShortcuts = true
    @AppStorage("sluice.compactFeed") private var compactFeed = false
    @AppStorage("sluice.appearance") private var appearance = "dark"
    @State private var isWideLayout = false
    @State private var isInnerPortrait = false

    var body: some View {
        GeometryReader { geometry in
            let width = geometry.size.width
            let outerLayout = width < 540
            let innerPortrait = width >= 540 && width < 760
            let wideLayout = width >= 760
            let fold: CGRect? = {
                if #available(iOS 27.1, *) {
                    return geometry.reservedRegions(kind: .division).first?.frame
                }
                return nil
            }()
            let verticalFold = fold.map { $0.height > $0.width && $0.width > 0 } ?? false
            VStack(spacing: 0) {
                if let fold, verticalFold {
                    // Keep the navigation pane and media canvas on opposite
                    // sides of the active physical hinge.
                    HStack(spacing: 0) {
                        sidebar.frame(width: fold.minX)
                        Color.clear.frame(width: fold.width)
                        VStack(spacing: 0) {
                            header
                            mainContent
                        }
                        .frame(width: max(0, width - fold.maxX))
                        .frame(maxHeight: .infinity)
                    }
                } else if let fold, fold.height > 0 && fold.width >= fold.height {
                    // In the laptop pose, keep the primary content above the
                    // horizontal hinge and move navigation below it.
                    VStack(spacing: 0) {
                        VStack(spacing: 0) {
                            header
                            mainContent
                        }
                        .frame(height: max(0, fold.minY))
                        Color.clear.frame(height: fold.height)
                        bottomBar.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                } else if outerLayout {
                    HStack(spacing: 0) {
                        VStack(spacing: 0) {
                            header
                            mainContent
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        controlRail.frame(width: 64)
                    }
                } else if innerPortrait {
                    VStack(spacing: 0) {
                        header
                        mainContent
                        bottomBar
                    }
                } else {
                    header
                    HStack(spacing: 0) {
                        sidebar.frame(width: min(max(width * 0.21, 180), 240))
                        Rectangle().fill(SluiceStyle.line).frame(width: 1)
                        mainContent
                    }
                }
            }
            .background(SluiceStyle.background.ignoresSafeArea())
            .onAppear {
                let sidebarWidth = min(max(width * 0.21, 180), 240)
                viewportWidth = max(280, width - (verticalFold ? fold!.maxX : (outerLayout ? 64 : (wideLayout ? sidebarWidth : 0))))
                isGrid = defaultGrid
                isWideLayout = wideLayout
                isInnerPortrait = innerPortrait
            }
            .onChange(of: geometry.size.width) { _, newWidth in
                let narrow = newWidth < 540
                let wide = newWidth >= 760
                let sidebarWidth = min(max(newWidth * 0.21, 180), 240)
                let activeFold = fold
                let hasVerticalFold = activeFold.map { $0.height > $0.width && $0.width > 0 } ?? false
                viewportWidth = max(280, newWidth - (hasVerticalFold ? activeFold!.maxX : (narrow ? 64 : (wide ? sidebarWidth : 0))))
                isWideLayout = wide
                isInnerPortrait = newWidth >= 540 && newWidth < 760
            }
            .onChange(of: fold) { _, newFold in
                let isVertical = newFold.map { $0.height > $0.width && $0.width > 0 } ?? false
                let sidebarWidth = min(max(geometry.size.width * 0.21, 180), 240)
                viewportWidth = max(280, geometry.size.width - (isVertical ? (newFold?.maxX ?? 0) : (outerLayout ? 64 : (wideLayout ? sidebarWidth : 0))))
            }
            .onChange(of: defaultGrid) { _, newValue in isGrid = newValue }
            .sheet(item: $store.selectedAsset) { asset in
                MediaDetailView(asset: asset).environmentObject(store)
            }
            .sheet(isPresented: $showAdd) {
                addSheet.presentationDetents([.medium])
            }
            .sheet(isPresented: $showBrowser) {
                SluiceBrowserView().environmentObject(store)
            }
            .alert("Enter the adult area?", isPresented: $showAdultConsent) {
                Button("Cancel", role: .cancel) {}
                Button("I am 18 or older") {
                    store.adultConsent = true
                    store.selectedSpace = .adult
                }
            } message: {
                Text("The 18+ library may contain explicit material. Continue only if you are at least 18.")
            }
        }
        .preferredColorScheme(appearance == "system" ? nil : (appearance == "light" ? .light : .dark))
        .fileExporter(isPresented: $showBackupExporter, document: backupDocument,
                      contentType: .json, defaultFilename: "Sluice-Library-Backup") { result in
            switch result {
            case .success: backupMessage = "Backup exported successfully."
            case .failure(let error): backupMessage = "Backup export failed: \(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $showBackupImporter, allowedContentTypes: [.json],
                      allowsMultipleSelection: false) { result in
            do {
                let url = try result.get().first!
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                try store.restore(from: Data(contentsOf: url))
                backupMessage = store.status
            } catch {
                backupMessage = "Restore failed: \(error.localizedDescription)"
            }
        }
        .fileImporter(isPresented: $showAutomaticBackupFolderPicker, allowedContentTypes: [.folder],
                      allowsMultipleSelection: true) { result in
            do {
                let folders = try result.get()
                try store.setAutomaticBackupFolders(folders)
                backupMessage = store.status
            } catch {
                backupMessage = "Could not enable automatic backup: \(error.localizedDescription)"
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10).fill(SluiceStyle.accent)
                            .frame(width: 30, height: 30)
                        Image(systemName: "drop.fill").font(.system(size: 14, weight: .black))
                            .foregroundStyle(.black)
                    }
                    Text("sluice").font(.system(size: 25, weight: .heavy, design: .rounded))
                        .tracking(-1.2)
                }
                Spacer()
                if isWideLayout {
                    Button { showAdd = true } label: {
                        Image(systemName: "plus.app").font(.system(size: 23, weight: .regular))
                            .foregroundStyle(.primary)
                    }
                    Button { showBrowser = true } label: {
                        Image(systemName: "safari").font(.system(size: 22, weight: .regular))
                            .foregroundStyle(.primary)
                    }
                    Button { tab = 1 } label: {
                        Image(systemName: "heart").font(.system(size: 22, weight: .regular))
                            .foregroundStyle(.primary)
                    }
                    if store.isCrawling {
                        Button { store.stop() } label: {
                            Image(systemName: "stop.circle.fill").font(.system(size: 22))
                                .foregroundStyle(.orange)
                        }
                    }
                }
            }
            // Compact layouts keep collection switching in the side rail.
            if isWideLayout || isInnerPortrait { spacePicker }
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 11)
        .background(SluiceStyle.background)
        .overlay(alignment: .bottom) { Rectangle().fill(SluiceStyle.line).frame(height: 0.5) }
    }

    // On the narrow outer display, navigation and collection controls live in
    // a dedicated black rail so the media canvas can use the remaining width.
    private var controlRail: some View {
        VStack(spacing: 13) {
            Rectangle().fill(SluiceStyle.line).frame(height: 0.5)
            VStack(spacing: 8) {
                spaceButton(.safe, vertical: true)
                spaceButton(.adult, vertical: true)
            }
            Rectangle().fill(SluiceStyle.line).frame(height: 0.5)
            railButton(0, symbol: "house.fill")
            railButton(1, symbol: "heart")
            railButton(2, symbol: "globe")
            Button { showBrowser = true } label: {
                Image(systemName: "safari").font(.system(size: 18, weight: .medium))
                    .foregroundStyle(SluiceStyle.muted).frame(width: 48, height: 46)
            }
            .buttonStyle(.plain)
            railButton(3, symbol: "gearshape")
            Spacer(minLength: 8)
            Button { showAdd = true } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 42, height: 42)
                    .background(SluiceStyle.accent, in: RoundedRectangle(cornerRadius: 14))
            }
            if store.isCrawling {
                Button { store.stop() } label: {
                    Image(systemName: "stop.fill").foregroundStyle(.orange)
                }
            }
            Spacer(minLength: 8)
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .frame(maxHeight: .infinity)
        .background(SluiceStyle.panel)
        .overlay(alignment: .leading) { Rectangle().fill(SluiceStyle.line).frame(width: 0.5) }
    }

    private func railButton(_ index: Int, symbol: String) -> some View {
        Button { tab = index } label: {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(tab == index ? SluiceStyle.accent : SluiceStyle.muted)
                .frame(width: 48, height: 46)
                .background(tab == index ? SluiceStyle.accent.opacity(0.10) : .clear,
                            in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(0..<4) { index in navButton(index, compact: false) }
            Spacer()
            if store.isCrawling { ProgressView().tint(SluiceStyle.accent) }
            Text(store.status).font(.system(size: 10)).foregroundStyle(SluiceStyle.muted)
                .lineLimit(3).padding(10)
        }
        .padding(14)
        .background(SluiceStyle.background)
    }

    private var mainContent: some View {
        VStack(spacing: 0) {
            if tab == 2 {
                sourceList
            } else if tab == 3 {
                settingsView
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        if tab == 0 {
                            if showWebsiteShortcuts && !store.sources.isEmpty { sourceStrip }
                            feedToolbar
                        } else {
                            savedHeading
                        }
                        if isGrid && tab == 0 {
                            mediaGrid
                        } else {
                            mediaFeed
                        }
                    }
                    .padding(.bottom, 20)
                }
                .overlay {
                    if displayedAssets.isEmpty { emptyState }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SluiceStyle.background)
    }

    private var spacePicker: some View {
        HStack(spacing: 5) {
            spaceButton(.safe)
            spaceButton(.adult)
        }
        .padding(4)
        .background(.primary.opacity(0.055), in: Capsule())
    }

    private var sourceStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 17) {
                Button { showAdd = true } label: {
                    VStack(spacing: 7) {
                        ZStack {
                            Circle().strokeBorder(SluiceStyle.accent, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                                .frame(width: 62, height: 62)
                            Image(systemName: "plus").font(.system(size: 22, weight: .medium))
                                .foregroundStyle(SluiceStyle.accent)
                        }
                        Text("Add site").font(.system(size: 10, weight: .medium)).foregroundStyle(.primary.opacity(0.8))
                    }
                }.buttonStyle(.plain)

                ForEach(store.sources.filter { $0.space == store.selectedSpace }) { source in
                    Button { store.startCrawl(source) } label: {
                        VStack(spacing: 7) {
                            ZStack {
                                Circle().stroke(
                                    LinearGradient(colors: [SluiceStyle.accent, Color(red: 0.32, green: 0.72, blue: 0.9), .purple],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                                    lineWidth: 2.5
                                ).frame(width: 66, height: 66)
                                Circle().fill(SluiceStyle.panel).frame(width: 58, height: 58)
                                Text(String((source.url.host ?? "S").prefix(1)).uppercased())
                                    .font(.system(size: 22, weight: .bold, design: .rounded))
                                    .foregroundStyle(SluiceStyle.accent)
                            }
                            Text(source.url.host?.replacingOccurrences(of: "www.", with: "") ?? "Website")
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(.primary.opacity(0.8))
                                .lineLimit(1).frame(width: 76)
                        }
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16).padding(.top, 15).padding(.bottom, 14)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(SluiceStyle.line).frame(height: 0.5) }
    }

    private var feedToolbar: some View {
        HStack(spacing: 8) {
            Button { showBrowser = true } label: {
                Image(systemName: "safari").font(.system(size: 17, weight: .medium)).foregroundStyle(.primary)
                    .frame(width: 40, height: 40).background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 12))
            }
            if isWideLayout {
                HStack(spacing: 4) {
                    spaceButton(.safe)
                    spaceButton(.adult)
                }
                .padding(3)
                .background(.primary.opacity(0.055), in: Capsule())
            }
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(SluiceStyle.muted)
                TextField("Search your library", text: $store.search)
                    .font(.system(size: 13)).textInputAutocapitalization(.never).autocorrectionDisabled()
            }
            .padding(.horizontal, 12).frame(height: 40)
            .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 12))
            Button { isGrid.toggle() } label: {
                Image(systemName: isGrid ? "rectangle.portrait" : "square.grid.2x2")
                    .font(.system(size: 17, weight: .medium)).foregroundStyle(.primary)
                    .frame(width: 40, height: 40)
                    .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
    }

    private var savedHeading: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Your collection").font(.system(size: 23, weight: .bold, design: .rounded))
            Text("The media you’ve kept close.")
                .font(.system(size: 12)).foregroundStyle(SluiceStyle.muted)
        }
        .padding(.horizontal, 17).padding(.top, 20).padding(.bottom, 14)
    }

    private var displayedAssets: [MediaAsset] {
        let assets = tab == 1 ? store.visibleAssets.filter(\.isFavourite) : store.visibleAssets
        return assets
    }

    private var feedMediaHeight: CGFloat {
        let scale = compactFeed ? 0.76 : 1.05
        return min(max(viewportWidth * scale, 250), compactFeed ? 390 : 560)
    }

    private var gridCellHeight: CGFloat {
        min(max(viewportWidth / CGFloat(gridColumnCount) * 1.28, 105), 230)
    }

    private var gridColumnCount: Int {
        max(3, min(6, Int(viewportWidth / 210)))
    }

    private var mediaFeed: some View {
        LazyVStack(spacing: 18) {
            ForEach(displayedAssets) { asset in
                MediaFeedPost(asset: asset, maxMediaHeight: feedMediaHeight)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 3)
    }

    private var mediaGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 3), count: gridColumnCount), spacing: 3) {
            ForEach(displayedAssets) { asset in
                Button { store.selectedAsset = asset } label: {
                    MediaGridCell(asset: asset, height: gridCellHeight)
                }.buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 3)
        .padding(.top, 2)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: tab == 1 ? "heart" : "sparkles")
                .font(.system(size: 35, weight: .light)).foregroundStyle(SluiceStyle.accent)
            Text(tab == 1 ? "Nothing saved yet" : "Your feed starts here")
                .font(.system(size: 19, weight: .semibold, design: .rounded))
            Text(tab == 1 ? "Tap the heart on anything you want to keep." : "Add a website and Sluice will find its images, GIFs and videos.")
                .font(.system(size: 12)).foregroundStyle(SluiceStyle.muted)
                .multilineTextAlignment(.center).frame(maxWidth: 260)
            Button { showAdd = true } label: {
                Text("Add your first site").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.black).padding(.horizontal, 18).padding(.vertical, 11)
                    .background(SluiceStyle.accent, in: Capsule())
            }.padding(.top, 4)
        }
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sourceList: some View {
        List {
            Section {
                ForEach(store.sources.filter { $0.space == store.selectedSpace }) { source in
                    HStack(spacing: 12) {
                        Circle().fill(SluiceStyle.panel).frame(width: 42, height: 42)
                            .overlay(Text(String((source.url.host ?? "S").prefix(1)).uppercased())
                                .font(.system(size: 16, weight: .bold)).foregroundStyle(SluiceStyle.accent))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(source.url.host ?? source.url.absoluteString).font(.system(size: 13, weight: .semibold))
                            Text("\(source.itemCount) items · \(source.url.path.isEmpty ? "Homepage" : source.url.path)")
                                .font(.system(size: 10)).foregroundStyle(SluiceStyle.muted).lineLimit(1)
                        }
                        Spacer()
                        Button { store.startCrawl(source) } label: {
                            Image(systemName: "arrow.clockwise").foregroundStyle(SluiceStyle.accent)
                                .padding(9).background(SluiceStyle.accent.opacity(0.12), in: Circle())
                        }
                        Button(role: .destructive) { store.removeSource(source) } label: {
                            Image(systemName: "trash").foregroundStyle(.secondary)
                        }
                    }
                    .listRowBackground(SluiceStyle.panel)
                }
            } header: {
                Text("YOUR SITES").foregroundStyle(SluiceStyle.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(SluiceStyle.background)
        .overlay(alignment: .topTrailing) {
            Button { showAdd = true } label: {
                Label("Add site", systemImage: "plus").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SluiceStyle.accent).padding()
            }
        }
    }

    private var settingsView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Settings").font(.system(size: 26, weight: .bold, design: .rounded))
                VStack(alignment: .leading, spacing: 14) {
                    Text("PERSONALISATION").font(.system(size: 10, weight: .bold)).foregroundStyle(SluiceStyle.muted)
                    Toggle(isOn: $defaultGrid) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Open in grid view").font(.system(size: 13, weight: .semibold))
                            Text("Use the 3-column grid as your default library layout.")
                                .font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                        }
                    }
                    .tint(SluiceStyle.accent)
                    .onChange(of: defaultGrid) { _, value in isGrid = value }
                    Divider().overlay(SluiceStyle.line)
                    Toggle(isOn: $showWebsiteShortcuts) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Website shortcuts").font(.system(size: 13, weight: .semibold))
                            Text("Show your saved websites above the feed.")
                                .font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                        }
                    }
                    .tint(SluiceStyle.accent)
                    Divider().overlay(SluiceStyle.line)
                    Toggle(isOn: $compactFeed) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Compact feed").font(.system(size: 13, weight: .semibold))
                            Text("Reduce the vertical size of feed media.")
                                .font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                        }
                    }
                    .tint(SluiceStyle.accent)
                    Divider().overlay(SluiceStyle.line)
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Appearance").font(.system(size: 13, weight: .semibold))
                        Picker("Appearance", selection: $appearance) {
                            Text("System").tag("system")
                            Text("Light").tag("light")
                            Text("Dark").tag("dark")
                        }.pickerStyle(.segmented)
                    }
                }
                .padding(15)
                .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 15))

                VStack(alignment: .leading, spacing: 12) {
                    Text("ADULT CONTENT").font(.system(size: 10, weight: .bold)).foregroundStyle(SluiceStyle.muted)
                    HStack(spacing: 12) {
                        Image(systemName: "lock.shield").font(.system(size: 17)).foregroundStyle(SluiceStyle.accent)
                            .frame(width: 40, height: 40).background(SluiceStyle.background, in: RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("18+ access confirmation").font(.system(size: 13, weight: .semibold))
                            Text(store.adultConsent ? "Confirmation currently accepted." : "You will be asked before entering NSFW.")
                                .font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                        }
                        Spacer()
                        Button("Reset") { store.adultConsent = false }
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(SluiceStyle.accent)
                    }
                }
                .padding(15)
                .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 15))

                VStack(alignment: .leading, spacing: 12) {
                    Text("LIBRARY & BACKUP").font(.system(size: 10, weight: .bold)).foregroundStyle(SluiceStyle.muted)
                    HStack {
                        Label("On-device library", systemImage: "internaldrive")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text("\(store.sources.count) sites · \(store.assets.count) items")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(SluiceStyle.accent)
                    }
                    Text("Automatic backups update whenever your library changes. Choose one or more folders in Files, including iCloud Drive, Google Drive or OneDrive. Sluice checks those folders for recovery when local library files are missing.")
                        .font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                    HStack {
                        Label("Automatic cloud destinations", systemImage: "cloud")
                            .font(.system(size: 12, weight: .semibold))
                        Spacer()
                        Text(store.automaticBackupFolderCount == 0 ? "Not configured" : "\(store.automaticBackupFolderCount) folder(s)")
                            .font(.system(size: 10, weight: .medium)).foregroundStyle(SluiceStyle.accent)
                    }
                    Button { showAutomaticBackupFolderPicker = true } label: {
                        Label("Choose cloud backup folders", systemImage: "folder.badge.plus")
                            .font(.system(size: 12, weight: .bold)).frame(maxWidth: .infinity).padding(12)
                            .background(SluiceStyle.accent, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(.black)
                    }
                    HStack(spacing: 9) {
                        Button {
                            do {
                                try store.restoreLatestAutomaticBackup()
                                backupMessage = store.status
                            } catch {
                                backupMessage = "Cloud restore failed: \(error.localizedDescription)"
                            }
                        } label: {
                            Label("Restore latest", systemImage: "arrow.clockwise")
                                .font(.system(size: 12, weight: .bold)).frame(maxWidth: .infinity).padding(12)
                                .background(SluiceStyle.background, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(SluiceStyle.accent)
                        }
                        Button {
                            backupDocument = SluiceBackupDocument(data: store.backupData() ?? Data())
                            showBackupExporter = true
                        } label: {
                            Label("Export file", systemImage: "arrow.up.doc")
                                .font(.system(size: 12, weight: .bold)).frame(maxWidth: .infinity).padding(12)
                                .background(SluiceStyle.background, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(SluiceStyle.accent)
                        }
                    }
                    Button { showBackupImporter = true } label: {
                        Label("Restore from a backup file", systemImage: "doc.badge.arrow.down")
                            .font(.system(size: 12, weight: .bold)).frame(maxWidth: .infinity).padding(12)
                            .background(SluiceStyle.background, in: RoundedRectangle(cornerRadius: 11)).foregroundStyle(SluiceStyle.accent)
                    }
                    if !backupMessage.isEmpty {
                        Text(backupMessage).font(.system(size: 11)).foregroundStyle(SluiceStyle.muted)
                    }
                }
                .padding(15)
                .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 15))

                HStack {
                    Text("Discovery status").font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text(store.status).font(.system(size: 11)).foregroundStyle(SluiceStyle.muted).lineLimit(2)
                }
                .padding(15)
                .background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 15))
            }.padding(18)
        }
    }

    private var addSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Add a website").font(.system(size: 23, weight: .bold, design: .rounded))
                Spacer()
                Button { showAdd = false } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .bold))
                        .foregroundStyle(SluiceStyle.muted).padding(9).background(.primary.opacity(0.08), in: Circle())
                }
            }
            TextField("https://example.com/gallery", text: $address)
                .font(.system(size: 14)).textInputAutocapitalization(.never).autocorrectionDisabled()
                .padding(14).background(SluiceStyle.panel, in: RoundedRectangle(cornerRadius: 13))
            HStack(spacing: 7) {
                Image(systemName: "folder").foregroundStyle(SluiceStyle.accent)
                Text("Adding to the \(store.selectedSpace.title) collection")
                    .font(.system(size: 12)).foregroundStyle(SluiceStyle.muted)
            }
            Button {
                let value = address
                address = ""
                showAdd = false
                store.addSource(value)
            } label: {
                Text("Add site and scan").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.black).frame(maxWidth: .infinity).padding(15)
                    .background(SluiceStyle.accent, in: RoundedRectangle(cornerRadius: 13))
            }
            Spacer()
        }
        .padding(22).padding(.top, 8)
        .background(SluiceStyle.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private var bottomBar: some View {
        HStack(spacing: 0) {
            ForEach(0..<4) { index in navButton(index, compact: true) }
        }
        .padding(.top, 8).padding(.bottom, 4)
        .background(SluiceStyle.background)
        .overlay(alignment: .top) { Rectangle().fill(SluiceStyle.line).frame(height: 0.5) }
    }

    private func navButton(_ index: Int, compact: Bool) -> some View {
        let names = ["Home", "Saved", "Sites", "Settings"]
        let symbols = ["house.fill", "heart", "globe", "person.crop.circle"]
        return Button { tab = index } label: {
            VStack(spacing: 4) {
                Image(systemName: symbols[index]).font(.system(size: compact ? 19 : 17, weight: .medium))
                if compact { Text(names[index]).font(.system(size: 9, weight: .medium)) }
                else { Text(names[index]).font(.system(size: 12, weight: .medium)) }
            }
            .foregroundStyle(tab == index ? SluiceStyle.accent : SluiceStyle.muted)
            .frame(maxWidth: .infinity).padding(.vertical, 10)
            .background(tab == index ? SluiceStyle.accent.opacity(0.07) : .clear,
                        in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain)
    }

    private func spaceButton(_ space: ContentSpace, vertical: Bool = false) -> some View {
        Button {
            if space == .adult && !store.adultConsent { showAdultConsent = true }
            else { store.selectedSpace = space }
        } label: {
            Text(space.title)
                .font(.system(size: vertical ? 11 : 10, weight: .bold))
                .frame(width: vertical ? 42 : nil, height: vertical ? 38 : nil)
                .padding(.horizontal, vertical ? 0 : 12)
                .padding(.vertical, vertical ? 0 : 8)
                .background(store.selectedSpace == space ? SluiceStyle.accent : .clear,
                            in: RoundedRectangle(cornerRadius: vertical ? 12 : 20))
                .foregroundStyle(store.selectedSpace == space ? .black : SluiceStyle.muted)
        }.buttonStyle(.plain)
    }
}

private struct MediaFeedPost: View {
    @EnvironmentObject private var store: SluiceStore
    let asset: MediaAsset
    let maxMediaHeight: CGFloat
    @State private var showDownloadMessage = false

    private var sourceName: String {
        store.sources.first(where: { $0.id == asset.sourceID })?.url.host ?? "Website"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(SluiceStyle.panel).frame(width: 37, height: 37)
                    Text(String(sourceName.prefix(1)).uppercased())
                        .font(.system(size: 14, weight: .bold)).foregroundStyle(SluiceStyle.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(sourceName).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Text(asset.kind.rawValue.uppercased() + " · " + asset.discoveredAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.system(size: 9, weight: .medium)).foregroundStyle(SluiceStyle.muted)
                }
                Spacer()
                Image(systemName: "ellipsis").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(SluiceStyle.muted)
            }
            .padding(.horizontal, 4).padding(.vertical, 10)

            Button { store.selectedAsset = asset } label: {
                ZStack(alignment: .bottomTrailing) {
                    mediaPreview
                        .frame(maxWidth: .infinity).frame(height: maxMediaHeight)
                        .background(SluiceStyle.panel).clipped()
                    if asset.kind == .video {
                        Image(systemName: "play.fill").font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.primary).padding(13).background(.black.opacity(0.55), in: Circle())
                            .padding(14)
                    } else if asset.kind == .gif {
                        Text("GIF").font(.system(size: 9, weight: .heavy)).foregroundStyle(.primary)
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(.black.opacity(0.65), in: Capsule()).padding(12)
                    }
                }
            }
            .buttonStyle(.plain)
            .clipShape(RoundedRectangle(cornerRadius: 5))

            HStack(spacing: 18) {
                Button { store.toggleFavourite(asset) } label: {
                    Image(systemName: asset.isFavourite ? "heart.fill" : "heart")
                        .foregroundStyle(asset.isFavourite ? .pink : .white)
                }
                Button { store.selectedAsset = asset } label: {
                    Image(systemName: "bubble.right").foregroundStyle(.primary)
                }
                ShareLink(item: asset.url) {
                    Image(systemName: "paperplane").foregroundStyle(.primary)
                }
                Spacer()
                Button { store.toggleFavourite(asset) } label: {
                    Image(systemName: asset.isFavourite ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(asset.isFavourite ? SluiceStyle.accent : .white)
                }
            }
            .font(.system(size: 19, weight: .regular))
            .padding(.horizontal, 5).padding(.top, 11).padding(.bottom, 8)

            Text(asset.title).font(.system(size: 12, weight: .medium)).foregroundStyle(.primary.opacity(0.9))
                .lineLimit(2).padding(.horizontal, 5)
            Text(asset.url.host ?? asset.url.absoluteString)
                .font(.system(size: 10)).foregroundStyle(SluiceStyle.muted)
                .lineLimit(1).padding(.horizontal, 5).padding(.top, 4).padding(.bottom, 13)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(SluiceStyle.line).frame(height: 0.5) }
    }

    @ViewBuilder private var mediaPreview: some View {
        if asset.kind == .video {
            ZStack {
                Rectangle().fill(SluiceStyle.panel)
                VStack(spacing: 9) {
                    Image(systemName: "play.rectangle").font(.system(size: 34, weight: .light))
                    Text("VIDEO").font(.system(size: 9, weight: .bold, design: .rounded)).tracking(2)
                }.foregroundStyle(SluiceStyle.muted)
            }
        } else if asset.kind == .gif || ["apng", "webp"].contains(asset.url.pathExtension.lowercased()) {
            AnimatedGIFView(url: asset.url).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if asset.url.pathExtension.lowercased() == "svg" {
            SVGMediaView(url: asset.url).frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            AsyncImage(url: asset.url) { phase in
                if let image = phase.image { image.resizable().scaledToFit() }
                else if phase.error != nil {
                    Image(systemName: "photo").font(.system(size: 30)).foregroundStyle(SluiceStyle.muted)
                } else { ProgressView().tint(SluiceStyle.accent) }
            }
        }
    }
}

private struct MediaGridCell: View {
    let asset: MediaAsset
    let height: CGFloat
    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Group {
                if asset.kind == .gif || ["apng", "webp"].contains(asset.url.pathExtension.lowercased()) {
                    AnimatedGIFView(url: asset.url)
                } else if asset.url.pathExtension.lowercased() == "svg" {
                    SVGMediaView(url: asset.url)
                } else if asset.kind == .video {
                    Rectangle().fill(SluiceStyle.panel)
                        .overlay(Image(systemName: "play.rectangle").font(.system(size: 25)).foregroundStyle(SluiceStyle.muted))
                } else {
                    AsyncImage(url: asset.url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                        else { Rectangle().fill(SluiceStyle.panel).overlay(ProgressView().tint(SluiceStyle.accent)) }
                    }
                }
            }
            .frame(height: height).frame(maxWidth: .infinity).clipped()
            if asset.kind == .video || asset.kind == .gif {
                Image(systemName: asset.kind == .video ? "play.fill" : "livephoto")
                    .font(.system(size: 10, weight: .bold)).foregroundStyle(.primary)
                    .padding(7).background(.black.opacity(0.6), in: Circle()).padding(7)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}

private struct MediaDetailView: View {
    @EnvironmentObject private var store: SluiceStore
    let asset: MediaAsset
    @Environment(\.dismiss) private var dismiss
    @State private var downloadedFile: URL?
    @State private var transferMessage = ""
    @State private var showExternalPlayerSheet = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                if asset.kind == .video {
                    VLCVideoPlayerView(url: asset.url)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.black)
                } else if asset.kind == .gif || ["apng", "webp"].contains(asset.url.pathExtension.lowercased()) {
                    AnimatedGIFView(url: asset.url).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if asset.url.pathExtension.lowercased() == "svg" {
                    SVGMediaView(url: asset.url).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    AsyncImage(url: asset.url) { phase in
                        if let image = phase.image { image.resizable().scaledToFit() }
                        else { ProgressView().tint(SluiceStyle.accent) }
                    }
                }
                if !transferMessage.isEmpty {
                    Text(transferMessage).font(.caption).foregroundStyle(SluiceStyle.muted)
                        .multilineTextAlignment(.center).padding(.horizontal)
                }
                Spacer(minLength: 0)
            }
            .background(.black)
            .sheet(isPresented: $showExternalPlayerSheet) {
                if let downloadedFile {
                    ExternalPlayerShareSheet(fileURL: downloadedFile)
                        .ignoresSafeArea()
                }
            }
            .navigationTitle(asset.title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { store.toggleFavourite(asset) } label: {
                        Image(systemName: asset.isFavourite ? "heart.fill" : "heart")
                    }
                    Button { download() } label: { Image(systemName: "arrow.down.to.line") }
                    Button { openInExternalPlayer() } label: { Image(systemName: "play.rectangle.on.rectangle") }
                        .accessibilityLabel("Open in external player")
                    if let downloadedFile {
                        ShareLink(item: downloadedFile)
                        Button { saveToPhotos(downloadedFile) } label: { Image(systemName: "photo.badge.plus") }
                    }
                }
            }
        }
    }

    // iOS cannot force-launch VLC or assume it is installed. Export the
    // original file through the system share sheet so VLC and other compatible
    // apps can appear as destinations when installed.
    private func openInExternalPlayer() {
        if downloadedFile != nil {
            showExternalPlayerSheet = true
            return
        }
        transferMessage = "Preparing the original file for an external player…"
        Task {
            do {
                let (temporary, _) = try await URLSession.shared.download(from: asset.url)
                let suffix = asset.url.pathExtension.isEmpty ? (asset.kind == .gif ? "gif" : asset.kind == .video ? "mp4" : "jpg") : asset.url.pathExtension
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Sluice-\(UUID().uuidString).\(suffix)")
                try FileManager.default.moveItem(at: temporary, to: destination)
                downloadedFile = destination
                transferMessage = "Choose VLC or another compatible app from the share sheet."
                showExternalPlayerSheet = true
            } catch {
                transferMessage = "Could not prepare the file: \(error.localizedDescription)"
            }
        }
    }

    private func download() {
        Task {
            do {
                let (temporary, _) = try await URLSession.shared.download(from: asset.url)
                let suffix = asset.url.pathExtension.isEmpty ? (asset.kind == .gif ? "gif" : asset.kind == .video ? "mp4" : "jpg") : asset.url.pathExtension
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent("Sluice-\(UUID().uuidString).\(suffix)")
                try FileManager.default.moveItem(at: temporary, to: destination)
                downloadedFile = destination
                transferMessage = "Downloaded. Use Share to export the original file."
            } catch {
                transferMessage = "Download failed: \(error.localizedDescription)"
            }
        }
    }

    private func saveToPhotos(_ file: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { authorization in
            guard authorization == .authorized || authorization == .limited else {
                DispatchQueue.main.async { transferMessage = "Photos access was not granted." }
                return
            }
            PHPhotoLibrary.shared().performChanges {
                if asset.kind == .video {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: file)
                } else {
                    PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: file)
                }
            } completionHandler: { success, error in
                DispatchQueue.main.async {
                    transferMessage = success ? "Saved to Photos." : "Photos save failed: \(error?.localizedDescription ?? "Unknown error")"
                }
            }
        }
    }
}


private struct ExternalPlayerShareSheet: UIViewControllerRepresentable {
    let fileURL: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
