import Foundation

/// 解析结果：`alternativeLabel` 非 nil 表示当前直链是「免 VIP 替代版」（同名翻唱/其他歌手的完整可播版本）
struct ResolvedStream {
    let url: URL
    let alternativeLabel: String?
}

/// 把 Song 解析成可播放直链。优先级：
/// 1) 网易云 enhance（带登录 Cookie 时可出 VIP 完整直链；未登录时 VIP 曲返回 null）
/// 2) 网易云 outer 302
/// 3) 酷我匹配原版 + antiserver（VIP 曲只有 ~11 秒试听片段，体积校验后丢弃）
/// 4) 免 VIP 替代版：同名翻唱 / 其他歌手的完整可播版本（酷我搜索按标题匹配 + 时长打分）
actor MusicResolver {
    private var cache: [String: (stream: ResolvedStream, fetchedAt: Date)] = [:]
    private let cacheLifetime: TimeInterval = 8 * 60

    func resolve(song: Song) async throws -> ResolvedStream {
        if let hit = cache[song.id], Date().timeIntervalSince(hit.fetchedAt) < cacheLifetime {
            return hit.stream
        }
        let stream: ResolvedStream?
        switch song.source {
        case .netease:
            stream = await resolveNetEase(song)
        case .kuwo:
            stream = await resolveKuwo(song)
        }
        guard let stream else { throw MusicError.noSource }
        cache[song.id] = (stream, Date())
        return stream
    }

    private func resolveNetEase(_ song: Song) async -> ResolvedStream? {
        let preferred = AudioQuality.current.bitrate
        // 网易云官方直链：先按所选码率，再降到 128K
        for bitrate in ([preferred, 128000] as [Int]).uniqued() {
            if let url = try? await NetEaseAPI.streamURL(id: song.sourceId, bitrate: bitrate),
               await isLikelyFullLength(url, expectedDuration: song.duration) {
                return ResolvedStream(url: url, alternativeLabel: nil)
            }
        }
        if let url = try? await NetEaseAPI.outerURL(id: song.sourceId),
           await isLikelyFullLength(url, expectedDuration: song.duration) {
            return ResolvedStream(url: url, alternativeLabel: nil)
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid, expectedDuration: song.duration) {
            return ResolvedStream(url: url, alternativeLabel: nil)
        }
        return await resolveAlternative(song)
    }

    private func resolveKuwo(_ song: Song) async -> ResolvedStream? {
        if let url = try? await KuwoAPI.streamURL(rid: song.sourceId, expectedDuration: song.duration) {
            return ResolvedStream(url: url, alternativeLabel: nil)
        }
        if let rid = try? await KuwoAPI.bestMatch(title: song.title, artist: song.artist, duration: song.duration),
           let url = try? await KuwoAPI.streamURL(rid: rid, expectedDuration: song.duration) {
            return ResolvedStream(url: url, alternativeLabel: nil)
        }
        return await resolveAlternative(song)
    }

    /// 免 VIP 替代版：找同名、时长接近、非伴奏/非片段/非改编的完整可播版本（通常是翻唱）
    private func resolveAlternative(_ song: Song) async -> ResolvedStream? {
        let alternatives = (try? await KuwoAPI.alternativeMatches(title: song.title, duration: song.duration)) ?? []
        var tried = 0
        for alternative in alternatives {
            if tried >= 5 { break }
            tried += 1
            let expected = alternative.duration > 30 ? alternative.duration : song.duration
            if let url = try? await KuwoAPI.streamURL(rid: alternative.rid, expectedDuration: expected) {
                return ResolvedStream(url: url, alternativeLabel: "\(alternative.title) · \(alternative.artist)")
            }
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
