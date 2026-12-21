import SwiftUI

@main
struct DouDouMusicApp: App {
    @StateObject private var app = AppState.shared
    @StateObject private var importSource = ImportSourceManager()
    @StateObject private var sourceUpdate = SourceUpdateManager()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(app)
                .environmentObject(app.library)
                .environmentObject(app.player)
                .environmentObject(app.downloads)
                .environmentObject(importSource)
                .environmentObject(sourceUpdate)
                .preferredColorScheme(.dark)
        }
    }
}
