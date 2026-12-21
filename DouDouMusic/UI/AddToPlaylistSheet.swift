import SwiftUI

/// 把任意歌曲添加到自建歌单（可在榜单 / 搜索 / 首页 / 播放页触发）
struct AddToPlaylistSheet: View {
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss

    let song: Song

    @State private var newName = ""
    @State private var addedIDs: Set<UUID> = []
    @State private var errorText: String?

    var body: some View {
        CompatNavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        songSummary
                        newPlaylistRow
                        if let errorText {
                            Text(errorText)
                                .font(.caption)
                                .foregroundStyle(Theme.accent2)
                        }
                        playlistList
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 10)
                    .padding(.bottom, 20)
                }
            }
            .navigationTitle("添加到歌单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                    .font(.body.weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var songSummary: some View {
        HStack(spacing: 12) {
            ArtworkView(url: song.coverURL, cornerRadius: 10)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(song.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(song.artist)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .glassSurface(cornerRadius: 20)
    }

    private var newPlaylistRow: some View {
        HStack(spacing: 8) {
            TextField("", text: $newName, prompt: Text("新建歌单名称").foregroundColor(.white.opacity(0.4)))
                .font(.subheadline)
                .foregroundStyle(.white)
                .autocorrectionDisabled()
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Button("创建并加入") {
                createAndAdd()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.background)
            .padding(.horizontal, 12)
            .frame(height: 42)
            .background(Color.white, in: Capsule())
            .buttonStyle(PressableButtonStyle())
            .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .opacity(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.45 : 1)
        }
    }

    @ViewBuilder
    private var playlistList: some View {
        if library.playlists.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "music.note.list")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.25))
                Text("还没有歌单，先在上面的输入框新建一个")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.55))
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
        } else {
            VStack(spacing: 0) {
                ForEach(library.playlists) { playlist in
                    Button {
                        add(to: playlist)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkView(url: playlist.songs.first?.coverURL, cornerRadius: 8)
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(playlist.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                Text("\(playlist.songs.count) 首")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.5))
                            }
                            Spacer(minLength: 0)
                            if library.contains(song, in: playlist.id) || addedIDs.contains(playlist.id) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.52))
                                Text("已加入")
                                    .font(.caption2)
                                    .foregroundStyle(.white.opacity(0.55))
                            } else {
                                Image(systemName: "plus.circle")
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(Theme.accent3)
                                Text("加入")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Theme.accent3)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if playlist.id != library.playlists.last?.id {
                        Divider().overlay(.white.opacity(0.08))
                    }
                }
            }
            .glassSurface(cornerRadius: 24)
        }
    }

    private func add(to playlist: UserPlaylist) {
        guard !library.contains(song, in: playlist.id) else {
            addedIDs.insert(playlist.id)
            return
        }
        library.add(song, to: playlist.id)
        addedIDs.insert(playlist.id)
    }

    private func createAndAdd() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let id = library.createPlaylist(name: name)
        library.add(song, to: id)
        addedIDs.insert(id)
        newName = ""
    }
}
