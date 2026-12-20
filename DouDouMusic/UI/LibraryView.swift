import SwiftUI

struct LibraryView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine

    @State private var showCreateAlert = false
    @State private var newPlaylistName = ""

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        statsRow
                        favoritesSection
                        playlistsSection
                        recentSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 6)
                    .padding(.bottom, 14)
                }
                .withMiniPlayer()
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .alert("新建歌单", isPresented: $showCreateAlert) {
            TextField("歌单名称", text: $newPlaylistName)
            Button("取消", role: .cancel) { }
            Button("创建") {
                let name = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty {
                    library.createPlaylist(name: name)
                }
                newPlaylistName = ""
            }
        } message: {
            Text("给歌单起个名字，之后可以往里面加歌")
        }
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 14) {
            AudioLogoBadge(size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text("我的音乐")
                    .font(.system(size: 30, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text("收藏、歌单和最近听过的歌 · v1.7.3")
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
            .accessibilityLabel("设置")
        }
    }

    private var statsRow: some View {
        HStack(spacing: 12) {
            statCard(count: library.favorites.count, label: "收藏", symbol: "heart.fill")
            statCard(count: library.playlists.count, label: "歌单", symbol: "square.stack.fill")
            statCard(count: library.recentPlays.count, label: "最近", symbol: "clock.fill")
        }
    }

    private func statCard(count: Int, label: String, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(Theme.accent3)
            Text("\(count)")
                .font(.title2.weight(.heavy))
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.5))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .glassSurface(cornerRadius: 20)
    }

    // MARK: - 我的收藏

    @ViewBuilder
    private var favoritesSection: some View {
        if !library.favorites.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "我的收藏", subtitle: "\(library.favorites.count) 首")
                VStack(spacing: 2) {
                    ForEach(Array(library.favorites.prefix(4))) { song in
                        SongRow(song: song, queue: library.favorites)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
                .glassSurface(cornerRadius: 26)
                if library.favorites.count > 4 {
                    NavigationLink {
                        SongListView(title: "我的收藏", songs: library.favorites)
                    } label: {
                        Text("查看全部 \(library.favorites.count) 首")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.accent3)
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableButtonStyle())
                    .glassSurface(cornerRadius: 21)
                }
            }
        }
    }

    // MARK: - 我的歌单

    private var playlistsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: "我的歌单", subtitle: "\(library.playlists.count) 个歌单")
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 14),
                    GridItem(.flexible(), spacing: 14),
                ],
                spacing: 14
            ) {
                createPlaylistCard
                ForEach(library.playlists) { playlist in
                    NavigationLink {
                        PlaylistDetailView(playlistID: playlist.id)
                    } label: {
                        PlaylistCard(playlist: playlist)
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
        }
    }

    private var createPlaylistCard: some View {
        Button {
            newPlaylistName = ""
            showCreateAlert = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SquareArtwork(cornerRadius: 18) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                        Image(systemName: "plus")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
                Text("新建歌单")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - 最近播放

    @ViewBuilder
    private var recentSection: some View {
        if !library.recentPlays.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionTitle(title: "最近播放", subtitle: "\(library.recentPlays.count) 首")
                VStack(spacing: 2) {
                    ForEach(Array(library.recentPlays.prefix(4))) { song in
                        SongRow(song: song, queue: library.recentPlays)
                    }
                }
                .padding(.vertical, 6)
                .padding(.horizontal, 2)
                .glassSurface(cornerRadius: 26)
                NavigationLink {
                    SongListView(title: "最近播放", songs: library.recentPlays)
                } label: {
                    Text("查看全部 \(library.recentPlays.count) 首")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent3)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
                .glassSurface(cornerRadius: 21)
            }
        }
    }
}

// MARK: - 歌单卡片

struct PlaylistCard: View {
    let playlist: UserPlaylist

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SquareArtwork(cornerRadius: 18) {
                ZStack(alignment: .bottomLeading) {
                    ArtworkView(url: playlist.songs.first?.coverURL, cornerRadius: 18)
                    LinearGradient(
                        colors: [Color.clear, Color.black.opacity(0.55)],
                        startPoint: .center,
                        endPoint: .bottom
                    )
                    HStack(spacing: 4) {
                        Image(systemName: "music.note")
                        Text("\(playlist.songs.count) 首")
                    }
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(10)
                }
            }
            Text(playlist.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
    }
}
