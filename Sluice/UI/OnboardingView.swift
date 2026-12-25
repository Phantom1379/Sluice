import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @State private var appeared = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer()

            GateMark(size: 46)
                .padding(30)
                .background(
                    RadialGradient(colors: [Theme.accent.opacity(0.22), .clear],
                                   center: .center, startRadius: 0, endRadius: 110)
                )
                .padding(.bottom, 4)

            Text("SLUICE").font(Theme.mono(26, .medium)).tracking(5).foregroundStyle(Theme.fg)
            Text("run the web through a gate,\nkeep what's worth keeping.")
                .font(Theme.mono(12)).foregroundStyle(Theme.muted)
                .padding(.top, 12)

            VStack(alignment: .leading, spacing: 14) {
                point("paste any url", "crawls galleries and sites for gifs, images and video")
                point("zero censorship", "ads and chrome are filtered out — media stays untouched")
                point("iphone duo ready", "adaptive outer & inner screens with seamless fold continuity")
                point("keep it private", "save to photos or export to files, 100% on-device")
            }
            .padding(.top, 34)

            Spacer()

            Button {
                Haptics.success()
                store.completeOnboarding()
            } label: {
                Text("start")
                    .font(Theme.mono(13, .medium)).foregroundStyle(Theme.bg)
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Theme.accentGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .accentGlow(12)
            }
        }
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 12)
        .padding(28)
        .background(
            ZStack {
                Theme.bg.ignoresSafeArea()
                RadialGradient(colors: [Theme.accent.opacity(0.10), .clear],
                               center: .top, startRadius: 0, endRadius: 700).ignoresSafeArea()
            }
        )
        .onAppear { withAnimation(.easeOut(duration: 0.5)) { appeared = true } }
    }

    private func point(_ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle().fill(Theme.accentGradient).frame(width: 2, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.mono(11, .medium)).foregroundStyle(Theme.fg)
                Text(detail).font(Theme.mono(10)).foregroundStyle(Theme.muted)
            }
        }
    }
}
