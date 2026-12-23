import SwiftUI

/// 通用歌曲列表页（收藏 / 最近播放）
struct SongListView: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var library: LibraryStore

    let title: String
    let songs: [Song]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("共 \(songs.count) 首")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.55))
                        Spacer()
                        if let first = songs.first {
                            Button {
                                player.play(first, in: songs)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "play.fill").font(.system(size: 11, weight: .bold))
                                    Text("播放全部")
                                }
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Theme.background)
                                .padding(.horizontal, 12)
                                .frame(height: 32)
                                .background(Color.white, in: Capsule())
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                    }
                    if songs.isEmpty {
                        Text("这里还是空的")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.5))
                            .frame(maxWidth: .infinity)
                            .padding(.top, 60)
                    } else {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                                SongRow(song: song, rank: index + 1, queue: songs)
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
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
    }
}
