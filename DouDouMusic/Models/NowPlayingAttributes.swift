import Foundation

#if canImport(ActivityKit)
import ActivityKit

/// 灵动岛 / 锁屏实时活动的共享数据模型（App 与 Widget 扩展共用）
/// 注意：ContentState 只放短文本，不能塞图片数据（ActivityKit 对状态体积有限制）
@available(iOS 16.1, *)
struct NowPlayingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var title: String
        var artist: String
        var isPlaying: Bool
    }

    var songID: String
}
#endif
