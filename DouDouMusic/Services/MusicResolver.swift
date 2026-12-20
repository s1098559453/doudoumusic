import Foundation

/// 把 Song 解析成可播放直链。网易云优先，失败后自动用酷我匹配同一首歌。
actor MusicResolver {
    private var cache: [String: (url: URL, fetchedAt: Date)] = [:]
    private let cacheLifetime: TimeInterval = 8 * 60

    func resolve(song: Song) async throws -> URL {
        if let hit = cache[song.id], Date().timeIntervalSince(hit.fetchedAt) < cacheLifetime {
            return hit.url
        }
        let url: URL?
        switch song.source {
        case .netease:
            url = await resolveNetEase(song)
        case .kuwo:
            url = await resolveKuwo(song)
        }
        guard let url else { throw MusicError.noSource }
        cache[song.id] = (url, Date())
        return url
    }

    private func resolveNetEase(_ song: Song) async -> URL? {
        let preferred = AudioQuality.current.bitrate
        if let url = try? await NetEaseAPI.streamURL(id: song.sourceId, bitrate: preferred) {
            return url
        }
        if preferred != 128000, let url = try? await NetEaseAPI.streamURL(id: song.sourceId, bitrate: 128000) {
            return url
        }
        if let url = try? await NetEaseAPI.outerURL(id: song.sourceId) {
            return url
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid) {
            return url
        }
        return nil
    }

    private func resolveKuwo(_ song: Song) async -> URL? {
        if let url = try? await KuwoAPI.streamURL(rid: song.sourceId) {
            return url
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid) {
            return url
        }
        return nil
    }
}
