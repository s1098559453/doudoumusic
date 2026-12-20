import ActivityKit
import SwiftUI
import WidgetKit

/// 豆豆音乐 · 正在播放实时活动：灵动岛 / 锁屏显示歌曲，点按通过 doudoumusic://nowplaying 跳回 App 播放页
struct NowPlayingLiveActivityWidget: Widget {
    private let deepLink = URL(string: "doudoumusic://nowplaying")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: NowPlayingAttributes.self) { context in
            lockScreenView(context: context)
                .activityBackgroundTint(Color(red: 0.05, green: 0.04, blue: 0.12).opacity(0.92))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(deepLink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    noteIcon(size: 44)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color(red: 0.72, green: 0.55, blue: 1.0))
                        .padding(.trailing, 6)
                }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(context.state.title)
                            .font(.system(size: 14, weight: .semibold))
                            .lineLimit(1)
                        Text(context.state.artist)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 6) {
                        Image(systemName: "music.note")
                        Text("豆豆音乐 · 点按回到播放页")
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.78))
                    .padding(.top, 4)
                }
            } compactLeading: {
                noteIcon(size: 22)
            } compactTrailing: {
                Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(red: 0.72, green: 0.55, blue: 1.0))
            } minimal: {
                noteIcon(size: 22)
            }
            .widgetURL(deepLink)
            .keylineTint(Color(red: 0.72, green: 0.55, blue: 1.0))
        }
    }

    private func lockScreenView(context: ActivityViewContext<NowPlayingAttributes>) -> some View {
        HStack(spacing: 12) {
            noteIcon(size: 54)
            VStack(alignment: .leading, spacing: 3) {
                Text(context.state.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(context.state.artist)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: context.state.isPlaying ? "waveform" : "pause.fill")
                    Text(context.state.isPlaying ? "豆豆音乐 · 正在播放" : "豆豆音乐 · 已暂停")
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color(red: 0.72, green: 0.55, blue: 1.0))
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.4))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private func noteIcon(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.61, green: 0.42, blue: 1.0), Color(red: 1.0, green: 0.44, blue: 0.71)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "music.note")
                .font(.system(size: size * 0.44, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
    }
}
