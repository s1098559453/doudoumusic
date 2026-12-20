import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine

    @State private var hotSongs: [Song] = []
    @State private var isLoading = false
    @State private var errorText: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    searchEntry
                    chartShortcuts
                    hotSection
                    if !library.recentPlays.isEmpty {
                        recentSection
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 14)
            }
            .refreshable { await loadHot() }
            .withMiniPlayer()
        }
        .task {
            if hotSongs.isEmpty { await loadHot() }
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("豆豆音乐")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, Theme.accent2.opacity(0.95)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                Text("每一首喜欢的歌，都在这里")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.52))
            }
            Spacer()
            Button {
                app.showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(PressableButtonStyle())
            .glassSurface(cornerRadius: 22)
        }
    }

    // MARK: - 搜索入口

    private var searchEntry: some View {
        Button {
            app.selectedTab = .search
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                Text("搜索歌曲、歌手、专辑")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.45))
                Spacer()
                Image(systemName: "waveform")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent3.opacity(0.85))
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .glassSurface(cornerRadius: 25)
    }

    // MARK: - 榜单入口卡片

    private var chartShortcuts: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "排行榜", subtitle: "实时更新 · 网易云榜单")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(NetEaseAPI.charts) { chart in
                        Button {
                            app.selectedChartID = chart.id
                            app.selectedTab = .charts
                        } label: {
                            VStack(alignment: .leading, spacing: 12) {
                                Image(systemName: chart.symbol)
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 42, height: 42)
                                    .background(
                                        LinearGradient(
                                            colors: chart.colors.map { Color(hex: $0) },
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        in: Circle()
                                    )
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(chart.name)
                                        .font(.headline)
                                        .foregroundStyle(.white)
                                    Text(chart.tagline)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.52))
                                        .lineLimit(1)
                                }
                            }
                            .padding(14)
                            .frame(width: 142, alignment: .leading)
                            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        }
                        .buttonStyle(PressableButtonStyle())
                        .glassSurface(cornerRadius: 24)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - 热歌推荐

    @ViewBuilder
    private var hotSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "热歌推荐", subtitle: "热歌榜 Top 12 · 点封面直接播放")
            if isLoading && hotSongs.isEmpty {
                HStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.white.opacity(0.06))
                            .frame(width: 136, height: 136)
                    }
                }
            } else if let errorText, hotSongs.isEmpty {
                VStack(spacing: 10) {
                    Text(errorText)
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                    Button("重新加载") {
                        Task { await loadHot() }
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent3)
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(Array(hotSongs.enumerated()), id: \.element.id) { index, song in
                            hotCard(song: song, rank: index + 1)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func hotCard(song: Song, rank: Int) -> some View {
        Button {
            player.play(song, in: hotSongs)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .topLeading) {
                    ArtworkView(url: song.coverURL, cornerRadius: 18)
                        .frame(width: 136, height: 136)
                        .shadow(color: .black.opacity(0.35), radius: 14, x: 0, y: 8)
                    Text("\(rank)")
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(.black.opacity(0.42), in: Capsule())
                        .padding(8)
                }
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(player.current?.id == song.id ? Theme.accent3 : Color.white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.52))
                    .lineLimit(1)
            }
            .frame(width: 136, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - 最近播放

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "最近播放", subtitle: "接着上次的听", actionTitle: "查看全部", action: {
                app.selectedTab = .library
            })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(Array(library.recentPlays.prefix(12))) { song in
                        Button {
                            player.play(song, in: Array(library.recentPlays.prefix(30)))
                        } label: {
                            HStack(spacing: 10) {
                                ArtworkView(url: song.coverURL, cornerRadius: 10)
                                    .frame(width: 40, height: 40)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title)
                                        .font(.footnote.weight(.semibold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Text(song.artist)
                                        .font(.caption2)
                                        .foregroundStyle(.white.opacity(0.5))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .frame(width: 190, alignment: .leading)
                            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(PressableButtonStyle())
                        .glassSurface(cornerRadius: 18)
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    // MARK: - 数据

    @MainActor
    private func loadHot() async {
        if isLoading { return }
        isLoading = true
        errorText = nil
        do {
            let data = try await NetEaseAPI.chart(id: 3778678, limit: 12)
            hotSongs = data.songs
        } catch {
            if hotSongs.isEmpty {
                errorText = "热歌榜加载失败，检查网络后重试"
            }
        }
        isLoading = false
    }
}
