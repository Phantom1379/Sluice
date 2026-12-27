import SwiftUI

@main
struct SluiceV2App: App {
    @StateObject private var store = SluiceStore()

    var body: some Scene {
        WindowGroup {
            SluiceRootView()
                .environmentObject(store)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.72, green: 0.94, blue: 0.30))
        }
    }
}
