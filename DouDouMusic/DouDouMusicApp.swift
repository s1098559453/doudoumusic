import SwiftUI

@main
struct DouDouMusicApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.library)
                .environmentObject(app.player)
                .environmentObject(app.downloads)
                .preferredColorScheme(.dark)
        }
    }
}
