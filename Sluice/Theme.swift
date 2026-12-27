import SwiftUI

enum Theme {
    static let bg = Color(red: 0.055, green: 0.063, blue: 0.071)
    static let bgElevated = Color(red: 0.078, green: 0.090, blue: 0.102)
    static let fg = Color(red: 0.925, green: 0.941, blue: 0.945)
    static let muted = Color(red: 0.600, green: 0.643, blue: 0.655)
    static let faint = Color(red: 0.365, green: 0.408, blue: 0.424)
    static let line = Color(red: 0.165, green: 0.196, blue: 0.208)
    static let surface = Color(red: 0.086, green: 0.102, blue: 0.114)
    static let accent = Color(red: 0.357, green: 0.780, blue: 0.737)
    static let accentDeep = Color(red: 0.220, green: 0.545, blue: 0.522)
    static let teal = Color(red: 0.467, green: 0.741, blue: 0.725)
    static let danger = Color(red: 0.910, green: 0.420, blue: 0.404)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static var accentGradient: LinearGradient {
        LinearGradient(colors: [accent, teal], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static var edgeGradient: LinearGradient {
        LinearGradient(colors: [line.opacity(0.35), line, line.opacity(0.35)],
                       startPoint: .leading, endPoint: .trailing)
    }
}

extension View {
    func monoLabel(_ size: CGFloat = 11) -> some View {
        self.font(Theme.mono(size, .semibold)).foregroundStyle(Theme.muted)
            .textCase(.uppercase).tracking(0.7)
    }

    func card(_ corner: CGFloat = 12) -> some View {
        background(Theme.surface)
            .overlay(RoundedRectangle(cornerRadius: corner).stroke(Theme.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: corner))
    }

    func accentGlow(_ radius: CGFloat = 10) -> some View {
        shadow(color: Theme.accent.opacity(0.10), radius: min(radius, 4))
    }
}
