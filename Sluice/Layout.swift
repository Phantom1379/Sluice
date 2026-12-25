import SwiftUI

enum DeviceBand: Equatable {
    case outer, half, innerPortrait, inner, wide

    static func band(for width: CGFloat, height: CGFloat) -> DeviceBand {
        if width >= 760 { return .wide }
        if width >= 520 { return height > width ? .innerPortrait : .inner }
        if width >= 430 { return .half }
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

    init(width: CGFloat, height: CGFloat) {
        band = DeviceBand.band(for: width, height: height)
        switch band {
        case .outer:
            columns = 2; gutter = 3; showsSidebar = false
            detailIsPanel = false; contentInset = 3
        case .half:
            columns = 3; gutter = 4; showsSidebar = false
            detailIsPanel = false; contentInset = 5
        case .innerPortrait:
            columns = 4; gutter = 5; showsSidebar = false
            detailIsPanel = false; contentInset = 7
        case .inner:
            columns = 3; gutter = 5; showsSidebar = true
            detailIsPanel = true; contentInset = 5
        case .wide:
            columns = 4; gutter = 6; showsSidebar = true
            detailIsPanel = true; contentInset = 8
        }
    }
}

private struct LayoutMetricsKey: EnvironmentKey {
    static let defaultValue = LayoutMetrics(width: 390, height: 844)
}

extension EnvironmentValues {
    var layout: LayoutMetrics {
        get { self[LayoutMetricsKey.self] }
        set { self[LayoutMetricsKey.self] = newValue }
    }
}
