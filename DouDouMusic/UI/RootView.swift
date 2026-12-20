import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine

    var body: some View {
        TabView(selection: $app.selectedTab) {
            HomeView()
                .tag(RootTab.home)
                .tabItem { Label("首页", systemImage: "house.fill") }
            ChartsView()
                .tag(RootTab.charts)
                .tabItem { Label("榜单", systemImage: "chart.bar.fill") }
            SearchView()
                .tag(RootTab.search)
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            LibraryView()
                .tag(RootTab.library)
                .tabItem { Label("我的", systemImage: "music.note.list") }
        }
        .tint(.white)
        .overlay(alignment: .top) { ToastHost() }
        .fullScreenCover(isPresented: $app.showNowPlaying) { NowPlayingView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .preferredColorScheme(.dark)
        .onChange(of: player.current?.id) { _, _ in
            if let song = player.current {
                library.recordPlay(song)
            }
        }
    }
}

extension View {
    /// 底部悬浮迷你播放器（无歌曲时自动隐藏）
    @ViewBuilder
    func withMiniPlayer() -> some View {
        self.safeAreaInset(edge: .bottom, spacing: 6) {
            MiniPlayerInset()
        }
    }
}

private struct MiniPlayerInset: View {
    @EnvironmentObject private var player: PlayerEngine

    var body: some View {
        if player.current != nil {
            MiniPlayerBar()
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
