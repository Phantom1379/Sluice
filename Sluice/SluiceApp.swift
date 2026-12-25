import SwiftUI

@main
struct SluiceApp: App {
    @StateObject private var store = AppStore()
    @StateObject private var models = ModelStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environmentObject(models)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
    }
}
