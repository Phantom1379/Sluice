import SwiftUI

enum DeviceBand: Equatable {
    case outer           // iPhone Duo folded (466 x 678 pt) & standard compact phones
    case splitCompact    // iPhone Duo Split View narrow pane
    case innerPortrait   // iPhone Duo unfolded portrait (~626 pt)
    case innerLandscape  // iPhone Duo unfolded landscape (~890 pt)
    case wide            // iPad / wide desktop windows

    static func band(for width: CGFloat, height: CGFloat) -> DeviceBand {
        if width >= 1024 { return .wide }
        if width >= 760 { return .innerLandscape }
        if width >= 540 { return .innerPortrait }
        if width >= 430 { return width < 480 && height < 720 ? .outer : .splitCompact }
        return .outer
    }
}

struct LayoutMetrics: Equatable {
    var band: DeviceBand
    var columns: Int
    var gutter: CGFloat
    var showsSidebar: Bool
    var detailIsPanel: Bool
    var contentInset: CGFloat
    var isShortViewport: Bool
    var sidebarWidth: CGFloat
    var detailWidth: CGFloat

    init(width: CGFloat, height: CGFloat) {
        band = DeviceBand.band(for: width, height: height)
        isShortViewport = height < 700
        switch band {
        case .outer:
            columns = 2; gutter = 4; showsSidebar = false
            detailIsPanel = false; contentInset = 6
            sidebarWidth = 0; detailWidth = 0
        case .splitCompact:
            columns = 2; gutter = 5; showsSidebar = false
            detailIsPanel = false; contentInset = 6
            sidebarWidth = 0; detailWidth = 0
        case .innerPortrait:
            columns = 3; gutter = 6; showsSidebar = false
            detailIsPanel = false; contentInset = 8
            sidebarWidth = 0; detailWidth = 0
        case .innerLandscape:
            // Keep the unfolded Duo canvas dedicated to browsing. Reserve the
            // sidebar/detail split for genuinely wide iPad and desktop windows.
            columns = 3; gutter = 7; showsSidebar = false
            detailIsPanel = false; contentInset = 10
            sidebarWidth = 0; detailWidth = 0
        case .wide:
            columns = 4; gutter = 8; showsSidebar = true
            detailIsPanel = true; contentInset = 10
            sidebarWidth = 230; detailWidth = 345
        }
    }
}

private struct LayoutMetricsKey: EnvironmentKey {
    static let defaultValue = LayoutMetrics(width: 466, height: 678)
}

extension EnvironmentValues {
    var layout: LayoutMetrics {
        get { self[LayoutMetricsKey.self] }
        set { self[LayoutMetricsKey.self] = newValue }
    }
}
