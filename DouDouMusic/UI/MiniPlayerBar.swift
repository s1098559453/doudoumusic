import SwiftUI

/// 悬浮在页面底部的迷你播放器（位于系统浮动 Tab Bar 上方）
struct MiniPlayerBar: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var player: PlayerEngine

    var body: some View {
        if let song = player.current {
            HStack(spacing: 12) {
                ArtworkView(url: song.coverURL, cornerRadius: 10)
                    .frame(width: 44, height: 44)
                    .shadow(color: .black.opacity(0.3), radius: 6, x: 0, y: 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(song.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(song.artist)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Button {
                    player.togglePlayPause()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableButtonStyle())
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .frame(width: 36, height: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableButtonStyle())
            }
            .padding(.leading, 8)
            .padding(.trailing, 6)
            .padding(.vertical, 7)
            .glassSurface(cornerRadius: 30)
            .overlay(alignment: .bottom) {
                GeometryReader { geometry in
                    Capsule()
                        .fill(Color.white.opacity(0.75))
                        .frame(width: max(0, geometry.size.width * CGFloat(player.progress)), height: 2)
                        .offset(y: 1)
                }
                .frame(height: 2)
                .padding(.horizontal, 26)
                .allowsHitTesting(false)
            }
            .contentShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
            .onTapGesture {
                app.showNowPlaying = true
            }
            .padding(.horizontal, 12)
        }
    }
}
