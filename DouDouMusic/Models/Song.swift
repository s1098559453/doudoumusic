import Foundation

/// 一首歌。网易云与酷我两条音源共用同一模型，`source` 决定解析路径。
struct Song: Identifiable, Codable, Hashable {
    enum Source: String, Codable {
        case netease
        case kuwo
    }

    let id: String
    let source: Source
    let sourceId: String
    let title: String
    let artist: String
    let album: String
    let coverURL: URL?
    let duration: TimeInterval
    let fee: Int

    /// 网易云 fee：0 免费 / 1 VIP / 4 付费专辑 / 8 免费低音质
    var isVIP: Bool { fee == 1 || fee == 4 }
}
