import ActivityKit
import Foundation

/// 管理「正在播放」实时活动：灵动岛 / 锁屏上的豆豆音乐卡片，点按通过 doudoumusic://nowplaying 跳回 App
@MainActor
final class LiveActivityController {
    static let shared = LiveActivityController()

    private var activity: Activity<NowPlayingAttributes>?

    private init() {}

    func sync(song: Song?, isPlaying: Bool, artworkData: Data? = nil) {
        guard let song else {
            end()
            return
        }
        let state = NowPlayingAttributes.ContentState(
            title: song.title,
            artist: song.artist,
            isPlaying: isPlaying
        )
        if let activity {
            let content = ActivityContent(state: state, staleDate: nil)
            Task { await activity.update(content) }
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = NowPlayingAttributes(songID: song.id)
        do {
            let content = ActivityContent(state: state, staleDate: nil)
            activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
        } catch {
            // 系统不允许实时活动时静默跳过，不影响播放
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }
}
