import SwiftUI

enum Theme {
    static let bg = Color(red: 0.043, green: 0.043, blue: 0.047)
    static let fg = Color(red: 0.949, green: 0.941, blue: 0.922)
    static let muted = Color(red: 0.529, green: 0.529, blue: 0.553)
    static let faint = Color(red: 0.290, green: 0.290, blue: 0.310)
    static let line = Color(red: 0.118, green: 0.118, blue: 0.125)
    static let surface = Color(red: 0.075, green: 0.075, blue: 0.082)
    static let accent = Color(red: 0.722, green: 0.945, blue: 0.290)

    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

extension View {
    func monoLabel(_ size: CGFloat = 11) -> some View {
        self.font(Theme.mono(size))
            .foregroundStyle(Theme.muted)
            .textCase(.uppercase)
            .tracking(0.8)
    }
}
