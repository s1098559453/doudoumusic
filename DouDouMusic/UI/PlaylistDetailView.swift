import SwiftUI

struct PlaylistDetailView: View {
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine
    @Environment(\.dismiss) private var dismiss

    let playlistID: UUID

    @State private var showRename = false
    @State private var renameText = ""
    @State private var showDeleteConfirm = false

    private var playlist: UserPlaylist? {
        library.playlists.first(where: { $0.id == playlistID })
    }

    var body: some View {
        ZStack {
            AppBackground()
            if let playlist {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        header(playlist)
                        if playlist.songs.isEmpty {
                            emptyState
                        } else {
                            actionRow(playlist)
                            VStack(spacing: 2) {
                                ForEach(Array(playlist.songs.enumerated()), id: \.element.id) { index, song in
                                    SongRow(song: song, rank: index + 1, queue: playlist.songs, onRemove: {
                                        library.remove(song, from: playlistID)
                                    })
                                }
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 2)
                            .glassSurface(cornerRadius: 26)
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 14)
                }
                .withMiniPlayer()
            } else {
                Text("歌单不存在")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .navigationTitle(playlist?.name ?? "歌单")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button {
                        renameText = playlist?.name ?? ""
                        showRename = true
                    } label: {
                        Label("重命名", systemImage: "pencil")
                    }
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除歌单", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .alert("重命名歌单", isPresented: $showRename) {
            TextField("歌单名称", text: $renameText)
            Button("取消", role: .cancel) { }
            Button("保存") {
                library.rename(playlistID, to: renameText)
            }
        }
        .confirmationDialog("删除这个歌单？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                library.delete(playlistID)
                dismiss()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("歌单里的歌曲不会从收藏中删除")
        }
    }

    private func header(_ playlist: UserPlaylist) -> some View {
        HStack(alignment: .bottom, spacing: 16) {
            ArtworkView(url: playlist.songs.first?.coverURL, cornerRadius: 20)
                .frame(width: 110, height: 110)
                .shadow(color: .black.opacity(0.4), radius: 18, x: 0, y: 10)
            VStack(alignment: .leading, spacing: 5) {
                Text(playlist.name)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Text("\(playlist.songs.count) 首歌曲")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
            Spacer(minLength: 0)
        }
    }

    private func actionRow(_ playlist: UserPlaylist) -> some View {
        Button {
            if let first = playlist.songs.first {
                player.play(first, in: playlist.songs)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "play.fill").font(.system(size: 13, weight: .bold))
                Text("播放全部").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.background)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(Color.white, in: Capsule())
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "music.note.list")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(.white.opacity(0.25))
            Text("歌单还是空的")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
            Text("去搜索页或榜单长按歌曲 → 加入歌单")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.4))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
    }
}
