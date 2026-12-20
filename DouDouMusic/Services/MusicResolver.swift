import Foundation

/// 解析结果：只接受原版完整直链
struct ResolvedStream {
    let url: URL
}

/// 把 Song 解析成可播放的原版直链：只走内置音乐源（JOOX / QQ / GD 音乐台 / 导入 JS），
/// 不再直接调用网易云或酷我的播放解析。主界面信息仍然是网易云。
/// 任何一步都只接受原版；找不到原版就抛错，由播放器暂停，不播放翻唱 / 试听片段。
actor MusicResolver {
    private var cache: [String: (stream: ResolvedStream, fetchedAt: Date)] = [:]
    private let cacheLifetime: TimeInterval = 8 * 60

    func resolve(song: Song) async throws -> ResolvedStream {
        if let hit = cache[song.id], Date().timeIntervalSince(hit.fetchedAt) < cacheLifetime {
            return hit.stream
        }
        guard let stream = await resolveOriginal(song) else { throw MusicError.noSource }
        cache[song.id] = (stream, Date())
        return stream
    }

    private func resolveOriginal(_ song: Song) async -> ResolvedStream? {
        if let url = await BuiltInMusicSources.resolve(song: song) {
            return ResolvedStream(url: url)
        }
        return nil
    }
}
