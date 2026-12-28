import SwiftUI

enum DeviceBand: Equatable {
    case outer           // Folded / compact viewport
    case splitCompact    // Narrow split window
    case innerPortrait   // Unfolded portrait viewport
    case innerLandscape  // Unfolded wide viewport
    case wide            // Large iPad / wide window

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
            // Folded screen: keep the feed simple, thumb-friendly and uncluttered.
            columns = 2; gutter = 7; showsSidebar = false
            detailIsPanel = false; contentInset = 10
            sidebarWidth = 0; detailWidth = 0
        case .splitCompact:
            columns = 2; gutter = 7; showsSidebar = false
            detailIsPanel = false; contentInset = 10
            sidebarWidth = 0; detailWidth = 0
        case .innerPortrait:
            // Use the full inner display in portrait; a sidebar would waste
            // nearly a third of the available width on a foldable phone.
            columns = width >= 640 ? 4 : 3
            gutter = 9; showsSidebar = false
            detailIsPanel = false; contentInset = 14
            sidebarWidth = 0; detailWidth = 0
        case .innerLandscape:
            // Reserve a useful content column when the optional detail inspector is open.
            columns = 4; gutter = 10; showsSidebar = true
            detailIsPanel = true; contentInset = 14
            sidebarWidth = 180; detailWidth = 285
        case .wide:
            columns = 4; gutter = 12; showsSidebar = true
            detailIsPanel = true; contentInset = 18
            sidebarWidth = 210; detailWidth = 320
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
