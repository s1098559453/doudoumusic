import SwiftUI

struct RootView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var sourceUpdate: SourceUpdateManager

    var body: some View {
        ZStack {
            AppBackground()
            // 分页式 TabView：左右滑动即可在 首页 / 榜单 / 搜索 / 我的 之间切换
            TabView(selection: $app.selectedTab) {
                HomeView().tag(RootTab.home)
                ChartsView().tag(RootTab.charts)
                SearchView().tag(RootTab.search)
                LibraryView().tag(RootTab.library)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .overlay(alignment: .top) { ToastHost() }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                if player.current != nil {
                    MiniPlayerBar()
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                GlassTabBar(selected: $app.selectedTab)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 4)
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: player.current?.id)
        }
        .fullScreenCover(isPresented: $app.showNowPlaying) { NowPlayingView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .sheet(item: $app.songToAddToPlaylist) { song in
            AddToPlaylistSheet(song: song)
                .environmentObject(library)
        }
        .preferredColorScheme(.dark)
        .onOpenURL { url in
            guard url.scheme == "doudoumusic" else { return }
            if url.host == "nowplaying" || url.path == "/nowplaying" {
                app.showNowPlaying = player.current != nil
            }
        }
        .onChange(of: player.current?.id) { _, _ in
            if let song = player.current {
                library.recordPlay(song)
            }
        }
        .task {
            await sourceUpdate.autoCheckIfNeeded()
        }
    }
}

/// 自定义液态玻璃底部导航（配合分页 TabView 实现左右滑动切换）
struct GlassTabBar: View {
    @Binding var selected: RootTab

    private struct TabItem: Identifiable {
        let tab: RootTab
        let title: String
        let icon: String
        var id: RootTab { tab }
    }

    private let items: [TabItem] = [
        TabItem(tab: .home, title: "首页", icon: "house.fill"),
        TabItem(tab: .charts, title: "榜单", icon: "chart.bar.fill"),
        TabItem(tab: .search, title: "搜索", icon: "magnifyingglass"),
        TabItem(tab: .library, title: "我的", icon: "music.note.list"),
    ]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                        selected = item.tab
                    }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.icon)
                            .font(.system(size: 18, weight: .semibold))
                        Text(item.title)
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(selected == item.tab ? Theme.background : Color.white.opacity(0.62))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .background {
                        if selected == item.tab {
                            Capsule().fill(Color.white)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title)
            }
        }
        .padding(5)
        .glassSurface(cornerRadius: 31)
    }
}

extension View {
    /// v1.2 起迷你播放器由 RootView 统一承载（位于自定义底部导航上方，跨页面常驻），
    /// 页面内的调用保留为空操作以兼容旧代码。
    func withMiniPlayer() -> some View {
        self
    }
}
