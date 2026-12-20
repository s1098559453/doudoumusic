import Foundation

/// 解析结果：只接受原版完整直链
struct ResolvedStream {
    let url: URL
}

/// 把 Song 解析成可播放的原版直链。优先级：
/// 1) 网易云官方直链（免费曲可出；VIP 曲未登录时返回空）
/// 2) 网易云 outer 302
/// 3) 酷我同一歌手的原版匹配 + antiserver（体积校验，试听片段丢弃）
/// 4) 用户导入的 .js 音源（resolve(song) 或 LX 风格脚本）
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
        if let url = await resolveBuiltIn(song) {
            return ResolvedStream(url: url)
        }
        // 内置音源拿不到原版时，尝试用户导入的 JS 音源
        if let jsURL = await JSImportEngine.shared.resolve(song: song),
           await isLikelyFullLength(jsURL, expectedDuration: song.duration) {
            return ResolvedStream(url: jsURL)
        }
        return nil
    }

    private func resolveBuiltIn(_ song: Song) async -> URL? {
        switch song.source {
        case .netease:
            return await resolveNetEase(song)
        case .kuwo:
            return await resolveKuwo(song)
        }
    }

    private func resolveNetEase(_ song: Song) async -> URL? {
        let preferred = AudioQuality.current.bitrate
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
