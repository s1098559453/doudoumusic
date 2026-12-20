import Foundation

/// 把 Song 解析成可播放直链。优先级：
/// 1) 网易云 enhance（带登录 Cookie 时可出 VIP 完整直链；未登录时 VIP 曲会判为试听片段丢弃）
/// 2) 网易云 outer 302
/// 3) 酷我匹配 + antiserver（VIP 曲只有 ~11 秒试听片段，校验文件体积后丢弃）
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
        // 网易云官方直链：先按所选码率，再降到 128K
        for bitrate in ([preferred, 128000] as [Int]).uniqued() {
            if let url = try? await NetEaseAPI.streamURL(id: song.sourceId, bitrate: bitrate),
               await isLikelyFullLength(url, expectedDuration: song.duration) {
                return url
            }
        }
        if let url = try? await NetEaseAPI.outerURL(id: song.sourceId),
           await isLikelyFullLength(url, expectedDuration: song.duration) {
            return url
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid, expectedDuration: song.duration) {
            return url
        }
        return nil
    }

    private func resolveKuwo(_ song: Song) async -> URL? {
        if let url = try? await KuwoAPI.streamURL(rid: song.sourceId, expectedDuration: song.duration) {
            return url
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid, expectedDuration: song.duration) {
            return url
        }
        return nil
    }

    /// 直链是否达到完整曲目应有的体积（至少 64kbps × 时长）。
    /// 没有时长信息或探测失败时放行，避免误伤。
    private func isLikelyFullLength(_ url: URL, expectedDuration: TimeInterval) async -> Bool {
        guard expectedDuration > 30 else { return true }
        guard let total = await remoteByteSize(url) else { return true }
        return Double(total) >= expectedDuration * 8_000
    }

    private func remoteByteSize(_ url: URL) async -> Int64? {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return nil }
        if let range = http.value(forHTTPHeaderField: "Content-Range"),
           let totalPart = range.split(separator: "/").last,
           let total = Int64(totalPart) {
            return total
        }
        if let length = http.value(forHTTPHeaderField: "Content-Length"), let total = Int64(length) {
            return total
        }
        return nil
    }
}

private extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
