import SwiftUI

/// 首页「风格推荐」点开的网易云公开歌单详情
struct NetEasePlaylistView: View {
    @EnvironmentObject private var player: PlayerEngine

    let playlist: NetEasePlaylist

    @State private var chart: ChartData?
    @State private var isLoading = true
    @State private var errorText: String?

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if isLoading && chart == nil {
                        ProgressView()
                            .tint(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 50)
                    } else if let errorText, chart == nil {
                        VStack(spacing: 10) {
                            Text(errorText)
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.6))
                            Button("重新加载") {
                                Task { await load() }
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.accent3)
                            .buttonStyle(.plain)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    } else if let chart {
                        if chart.songs.isEmpty {
                            Text("这个歌单暂时没有可播放歌曲")
                                .font(.footnote)
                                .foregroundStyle(.white.opacity(0.55))
                                .frame(maxWidth: .infinity)
                                .padding(.top, 40)
                        } else {
                            playAllButton(chart)
                            VStack(spacing: 2) {
                                ForEach(Array(chart.songs.enumerated()), id: \.element.id) { index, song in
                                    SongRow(song: song, rank: index + 1, queue: chart.songs)
                                }
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 2)
                            .glassSurface(cornerRadius: 26)
                        }
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 14)
            }
        }
        .navigationTitle("风格歌单")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .preferredColorScheme(.dark)
        .task { await load() }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 16) {
            ArtworkView(url: playlist.coverURL, cornerRadius: 20)
                .frame(width: 110, height: 110)
                .shadow(color: .black.opacity(0.4), radius: 18, x: 0, y: 10)
            VStack(alignment: .leading, spacing: 5) {
                Text(playlist.name)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(3)
                Text(playlist.creator)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                Text("\(playlist.trackCount) 首 · 播放 \(playCountText(playlist.playCount))")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.48))
            }
            Spacer(minLength: 0)
        }
    }

    private func playAllButton(_ chart: ChartData) -> some View {
        Button {
            if let first = chart.songs.first {
                player.play(first, in: chart.songs)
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

    private func playCountText(_ count: Int) -> String {
        if count >= 100_000_000 { return String(format: "%.1f亿", Double(count) / 100_000_000) }
        if count >= 10_000 { return String(format: "%.1f万", Double(count) / 10_000) }
        return "\(count)"
    }

    @MainActor
    private func load() async {
        isLoading = true
        errorText = nil
        do {
            let data = try await NetEaseAPI.chart(id: playlist.id, limit: 50)
            chart = data
        } catch {
            if chart == nil {
                errorText = "歌单加载失败，检查网络后重试"
            }
        }
        isLoading = false
    }
}
