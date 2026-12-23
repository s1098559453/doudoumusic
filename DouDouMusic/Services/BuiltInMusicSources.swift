import Foundation

struct BuiltInSourceInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
}

/// 内置播放音源：主界面信息仍来自网易云，播放直链只走这里的内置音源（不再直接走网易云 / 酷我官方解析）
/// 并发竞速：JOOX（GD音乐台）/ 落月API QQ / QQ音乐内置 / GD音乐台网易云，最后用户导入 .js 兜底
enum BuiltInMusicSources {
    static let all: [BuiltInSourceInfo] = [
        BuiltInSourceInfo(id: "joox", name: "JOOX（GD音乐台）", detail: "按歌名+歌手搜索原版，320K 优先"),
        BuiltInSourceInfo(id: "nxkw", name: "酷我（星海接口）", detail: "酷我原版直链，不依赖 GD 音乐台"),
        BuiltInSourceInfo(id: "vkeysqq", name: "QQ音乐（落月API）", detail: "直链接口，约 0.3 秒返回；试听自动丢弃"),
        BuiltInSourceInfo(id: "qq", name: "QQ音乐（内置）", detail: "QQ 搜索 + vkey 直链，原版匹配"),
        BuiltInSourceInfo(id: "gd-netease", name: "GD音乐台（网易云曲库）", detail: "GD 音乐台聚合接口，原版直链"),
        BuiltInSourceInfo(id: "js", name: "导入的 JS 音源", detail: "设置里导入 .js，最后兜底"),
    ]

    static func resolve(song: Song) async -> URL? {
        // 并发竞速：JOOX / QQ / GD 网易云同时请求，哪个先返回可用的完整原版就用哪个，减少等待
        let raced = await withTaskGroup(of: URL?.self) { group -> URL? in
            if SourceConfigStore.isEnabled("joox") {
                group.addTask {
                    guard let url = await Self.resolveGDStudioJOOX(song: song) else { return nil }
                    return await Self.isFullLength(url, expectedDuration: song.duration) ? url : nil
                }
            }
            if SourceConfigStore.isEnabled("qq") {
                group.addTask {
                    guard let url = await Self.resolveQQMusic(song: song) else { return nil }
                    return await Self.isFullLength(url, expectedDuration: song.duration) ? url : nil
                }
            }
            if SourceConfigStore.isEnabled("vkeysqq") {
                group.addTask {
                    guard let url = await Self.resolveVkeysQQ(song: song) else { return nil }
                    return await Self.isFullLength(url, expectedDuration: song.duration) ? url : nil
                }
            }
            if SourceConfigStore.isEnabled("nxkw") {
                group.addTask {
                    guard let url = await Self.resolveNXKuwo(song: song) else { return nil }
                    return await Self.isFullLength(url, expectedDuration: song.duration) ? url : nil
                }
            }
            if SourceConfigStore.isEnabled("gd-netease") {
                group.addTask {
                    guard let url = await Self.resolveGDStudioNetease(song: song) else { return nil }
                    return await Self.isFullLength(url, expectedDuration: song.duration) ? url : nil
                }
            }
            for await result in group {
                if let result {
                    group.cancelAll()
                    return result
                }
            }
            return nil
        }
        if let raced { return raced }

        // 最后兜底：用户导入的 JS 音源
        if SourceConfigStore.isEnabled("js"),
           let url = await JSImportEngine.shared.resolve(song: song),
           await isFullLength(url, expectedDuration: song.duration) {
            return url
        }
        return nil
    }

    // MARK: - GDStudio (JOOX / netease)

    private static func gdRequest(endpoint: String, _ params: [String: String], attempts: Int = 2) async -> Data? {
        var components = URLComponents(string: endpoint)
        components?.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        guard let url = components?.url else { return nil }
        for attempt in 0..<attempts {
            if Task.isCancelled { return nil }
            var request = URLRequest(url: url)
            request.timeoutInterval = 6
            request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
            request.setValue("https://music.gdstudio.xyz/", forHTTPHeaderField: "Referer")
            if let (data, response) = try? await URLSession.shared.data(for: request),
               let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                return data
            }
            if attempt < attempts - 1 {
                try? await Task.sleep(nanoseconds: 250_000_000)
            }
        }
        return nil
    }

    private static let jooxCacheLock = NSLock()
    private static var jooxIDCache: [String: String] = [:]
    private static let jooxCacheDefaultsKey = "doudou.jooxIDCache"

    private static func jooxCacheKey(_ song: Song) -> String {
        normalize("\(song.title)|\(primaryArtist(song.artist))")
    }

    private static func loadJOOXCacheLocked() {
        if jooxIDCache.isEmpty, let stored = UserDefaults.standard.dictionary(forKey: jooxCacheDefaultsKey) as? [String: String] {
            jooxIDCache = stored
        }
    }

    private static func cachedJOOXID(_ key: String) -> String? {
        jooxCacheLock.lock()
        defer { jooxCacheLock.unlock() }
        loadJOOXCacheLocked()
        return jooxIDCache[key]
    }

    private static func storeJOOXID(_ id: String, for key: String) {
        jooxCacheLock.lock()
        loadJOOXCacheLocked()
        jooxIDCache[key] = id
        UserDefaults.standard.set(jooxIDCache, forKey: jooxCacheDefaultsKey)
        jooxCacheLock.unlock()
    }

    private static func removeJOOXID(_ key: String) {
        jooxCacheLock.lock()
        loadJOOXCacheLocked()
        jooxIDCache.removeValue(forKey: key)
        UserDefaults.standard.set(jooxIDCache, forKey: jooxCacheDefaultsKey)
        jooxCacheLock.unlock()
    }

    private static func fetchJOOXURL(id: String, endpoint: String) async -> URL? {
        for br in ["320", "128"] {
            if Task.isCancelled { return nil }
            guard let data = await gdRequest(endpoint: endpoint, ["types": "url", "source": "joox", "id": id, "br": br]),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let urlString = json["url"] as? String, !urlString.isEmpty,
                  let url = HTTPClient.normalizeURL(urlString) else { continue }
            return url
        }
        return nil
    }

    private static func resolveGDStudioJOOX(song: Song) async -> URL? {
        let query = "\(song.title) \(primaryArtist(song.artist))".trimmingCharacters(in: .whitespacesAndNewlines)
        let endpoint = SourceConfigStore.endpoint(for: "joox", fallback: "https://music-api.gdstudio.xyz/api.php")
        guard !query.isEmpty else { return nil }
        let key = jooxCacheKey(song)
        if let cachedID = cachedJOOXID(key) {
            if let url = await fetchJOOXURL(id: cachedID, endpoint: endpoint) { return url }
            removeJOOXID(key)
        }

        guard let searchData = await gdRequest(endpoint: endpoint, ["types": "search", "source": "joox", "name": query, "count": "10", "pages": "1"]),
              let results = try? JSONSerialization.jsonObject(with: searchData) as? [[String: Any]],
              !results.isEmpty else { return nil }

        let targetTitle = normalize(song.title)
        let targetArtist = normalize(primaryArtist(song.artist))
        let variantWords = ["伴奏", "ktv", "纯音乐", "铃声", "翻唱", "cover", "dj", "remix", "现场", "live", "片段", "试听", "女声版", "男声版", "加速", "降调", "钢琴", "吉他"]
        var best: (score: Int, id: String)?
        for item in results {
            guard let id = item["id"] as? String, !id.isEmpty,
                  let name = item["name"] as? String else { continue }
            let candidateTitle = normalize(name)
            guard candidateTitle == targetTitle || candidateTitle.contains(targetTitle) || targetTitle.contains(candidateTitle) else { continue }
            let artists = (item["artist"] as? [String]) ?? ((item["artist"] as? [Any])?.compactMap { $0 as? String } ?? [])
            let candidateArtist = normalize(artists.joined(separator: "/"))
            if !targetArtist.isEmpty {
                let artistOK = candidateArtist.contains(targetArtist) || targetArtist.contains(candidateArtist)
                guard artistOK else { continue }
            }
            let lower = "\(name) \(item["album"] as? String ?? "")".lowercased()
            if variantWords.contains(where: { lower.contains($0) && !song.title.lowercased().contains($0) }) { continue }
            var score = candidateTitle == targetTitle ? 100 : 60
            if !targetArtist.isEmpty { score += 50 }
            if let album = item["album"] as? String, !album.isEmpty, normalize(album) == normalize(song.album) { score += 10 }
            if let best, best.score >= score { continue }
            best = (score, id)
        }
        guard let best else { return nil }
        storeJOOXID(best.id, for: key)
        return await fetchJOOXURL(id: best.id, endpoint: endpoint)
    }

    private static func resolveGDStudioNetease(song: Song) async -> URL? {
        guard song.source == .netease, !song.sourceId.isEmpty else { return nil }
        let endpoint = SourceConfigStore.endpoint(for: "gd-netease", fallback: "https://music-api.gdstudio.xyz/api.php")
        for br in ["320", "128"] {
            if Task.isCancelled { return nil }
            guard let data = await gdRequest(endpoint: endpoint, ["types": "url", "source": "netease", "id": song.sourceId, "br": br]),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let urlString = json["url"] as? String, !urlString.isEmpty,
                  let url = HTTPClient.normalizeURL(urlString) else { continue }
            return url
        }
        return nil
    }

    // MARK: - QQ Music

    private static func resolveQQMusic(song: Song) async -> URL? {
        let query = "\(song.title) \(primaryArtist(song.artist))".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        var components = URLComponents(string: "https://c.y.qq.com/soso/fcgi-bin/client_search_cp")
        components?.queryItems = [
            URLQueryItem(name: "w", value: query),
            URLQueryItem(name: "p", value: "1"),
            URLQueryItem(name: "n", value: "10"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "new_json", value: "1"),
            URLQueryItem(name: "cr", value: "1"),
            URLQueryItem(name: "aggr", value: "1"),
            URLQueryItem(name: "lossless", value: "0"),
            URLQueryItem(name: "flag_qc", value: "0"),
            URLQueryItem(name: "platform", value: "yqq.json"),
            URLQueryItem(name: "needNewCode", value: "0"),
        ]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://y.qq.com/portal/search.html", forHTTPHeaderField: "Referer")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let songDict = dataDict["song"] as? [String: Any],
              let list = songDict["list"] as? [[String: Any]], !list.isEmpty else { return nil }

        let targetTitle = normalize(song.title)
        let targetArtist = normalize(primaryArtist(song.artist))
        let variantWords = ["伴奏", "ktv", "纯音乐", "铃声", "翻唱", "cover", "dj", "remix", "现场", "live", "片段", "试听", "女声版", "男声版", "加速", "降调", "钢琴", "吉他"]
        var candidates: [(score: Int, mid: String, interval: Double)] = []
        for item in list {
            let mid = (item["mid"] as? String) ?? (item["songmid"] as? String) ?? ""
            let name = (item["name"] as? String) ?? (item["songname"] as? String) ?? ""
            guard !mid.isEmpty, !name.isEmpty else { continue }
            let candidateTitle = normalize(name)
            guard candidateTitle == targetTitle || candidateTitle.contains(targetTitle) || targetTitle.contains(candidateTitle) else { continue }
            let singers = (item["singer"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String }.joined(separator: "/")
            let candidateArtist = normalize(singers)
            if !targetArtist.isEmpty {
                guard candidateArtist.contains(targetArtist) || targetArtist.contains(candidateArtist) else { continue }
            }
            let album = (item["albumname"] as? String) ?? ""
            let lower = "\(name) \(album)".lowercased()
            if variantWords.contains(where: { lower.contains($0) && !song.title.lowercased().contains($0) }) { continue }
            var score = candidateTitle == targetTitle ? 100 : 60
            if !targetArtist.isEmpty { score += 50 }
            let interval = (item["interval"] as? NSNumber)?.doubleValue ?? 0
            if song.duration > 0, interval > 0 {
                let diff = abs(interval - song.duration)
                if diff <= 4 { score += 30 } else if diff <= 12 { score += 10 }
            }
            candidates.append((score, mid, interval))
        }
        candidates.sort { $0.score > $1.score }
        for candidate in candidates.prefix(2) {
            if Task.isCancelled { return nil }
            let payload: [String: Any] = [
                "req_0": [
                    "module": "vkey.GetVkeyServer",
                    "method": "CgiGetVkey",
                    "param": [
                        "guid": "10000",
                        "songmid": [candidate.mid],
                        "songtype": [0],
                        "uin": "0",
                        "loginflag": 1,
                        "platform": "20",
                    ],
                ],
                "comm": ["uin": 0, "format": "json", "ct": 24, "cv": 0],
            ]
            guard let payloadData = try? JSONSerialization.data(withJSONObject: payload),
                  let payloadString = String(data: payloadData, encoding: .utf8),
                  let encoded = payloadString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                  let vkeyURL = URL(string: "https://u.y.qq.com/cgi-bin/musicu.fcg?data=\(encoded)") else { continue }
            var vkeyRequest = URLRequest(url: vkeyURL)
            vkeyRequest.timeoutInterval = 15
            vkeyRequest.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
            vkeyRequest.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
            guard let (vData, _) = try? await URLSession.shared.data(for: vkeyRequest),
                  let vJson = try? JSONSerialization.jsonObject(with: vData) as? [String: Any],
                  let req0 = vJson["req_0"] as? [String: Any],
                  let vDataDict = req0["data"] as? [String: Any],
                  let infos = vDataDict["midurlinfo"] as? [[String: Any]],
                  let first = infos.first,
                  let purl = first["purl"] as? String, !purl.isEmpty else { continue }
            let sip = ((vDataDict["sip"] as? [String])?.first) ?? "https://ws.stream.qqmusic.qq.com/"
            var full = purl.hasPrefix("http") ? purl : sip + purl
            if full.hasPrefix("http://") { full = "https://" + full.dropFirst("http://".count) }
            if let url = HTTPClient.normalizeURL(full) { return url }
        }
        return nil
    }

    // MARK: - 落月 API（QQ 音乐快速直链）

    private static func resolveNXKuwo(song: Song) async -> URL? {
        let keyword = "\(song.title) \(primaryArtist(song.artist))".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return nil }
        let endpoint = SourceConfigStore.endpoint(for: "nxkw", fallback: "http://music.nxinxz.com/kw.php")
        let candidates = (try? await KuwoAPI.search(keyword, limit: 12)) ?? []
        let targetTitle = normalize(song.title)
        let targetArtist = normalize(primaryArtist(song.artist))
        let variantWords = ["伴奏", "ktv", "纯音乐", "铃声", "翻唱", "cover", "dj", "remix", "现场", "live", "片段", "试听", "女声版", "男声版", "加速", "降调", "钢琴", "吉他"]
        var best: (score: Int, rid: String)?
        for candidate in candidates {
            let candidateTitle = normalize(candidate.title)
            guard candidateTitle == targetTitle || candidateTitle.contains(targetTitle) || targetTitle.contains(candidateTitle) else { continue }
            if !targetArtist.isEmpty {
                let candidateArtist = normalize(primaryArtist(candidate.artist))
                guard candidateArtist.contains(targetArtist) || targetArtist.contains(candidateArtist) else { continue }
            }
            let lower = "\(candidate.title) \(candidate.album)".lowercased()
            if variantWords.contains(where: { lower.contains($0) && !song.title.lowercased().contains($0) }) { continue }
            var score = candidateTitle == targetTitle ? 100 : 60
            if !targetArtist.isEmpty { score += 50 }
            if song.duration > 0, candidate.duration > 0 {
                let diff = abs(candidate.duration - song.duration)
                if diff <= 4 { score += 30 } else if diff <= 12 { score += 10 }
            }
            if let best, best.score >= score { continue }
            best = (score, candidate.rid)
        }
        guard let best else { return nil }

        for level in ["higher", "standard", "exhigh", "lossless"] {
            if Task.isCancelled { return nil }
            var components = URLComponents(string: endpoint)
            components?.queryItems = [
                URLQueryItem(name: "id", value: best.rid),
                URLQueryItem(name: "level", value: level),
                URLQueryItem(name: "type", value: "mp3"),
            ]
            guard let url = components?.url else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 10
            request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
            request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
            guard let (_, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse,
                  (200...299).contains(http.statusCode) else { continue }
            var total: Int64?
            if let range = http.value(forHTTPHeaderField: "Content-Range") {
                total = Int64(range.split(separator: "/").last ?? "")
            } else if let length = http.value(forHTTPHeaderField: "Content-Length") {
                total = Int64(length)
            }
            if let total, song.duration > 30, Double(total) < song.duration * 8_000 { continue }
            let finalURL = http.url ?? url
            if let normalized = HTTPClient.normalizeURL(finalURL.absoluteString) {
                return normalized
            }
            return finalURL
        }
        return nil
    }

    private static func resolveVkeysQQ(song: Song) async -> URL? {
        let query = "\(song.title) \(primaryArtist(song.artist))".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        let endpoint = SourceConfigStore.endpoint(for: "vkeysqq", fallback: "https://api.vkeys.cn/v2/music/tencent")
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "word", value: query),
            URLQueryItem(name: "choose", value: "1"),
            URLQueryItem(name: "quality", value: "8"),
        ]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let code = (json["code"] as? NSNumber)?.intValue, code != 200 { return nil }
        var item: [String: Any]?
        if let list = json["data"] as? [[String: Any]] {
            item = list.first
        } else if let dict = json["data"] as? [String: Any] {
            item = dict
        }
        guard let item else { return nil }
        let quality = (item["quality"] as? String) ?? ""
        if quality.contains("试听") { return nil }
        let returnedSong = (item["song"] as? String) ?? ""
        let returnedSinger = (item["singer"] as? String) ?? ""
        let targetTitle = normalize(song.title)
        let targetArtist = normalize(primaryArtist(song.artist))
        let candidateTitle = normalize(returnedSong)
        guard candidateTitle == targetTitle || candidateTitle.contains(targetTitle) || targetTitle.contains(candidateTitle) else { return nil }
        if !targetArtist.isEmpty {
            let candidateArtist = normalize(returnedSinger)
            guard candidateArtist.contains(targetArtist) || targetArtist.contains(candidateArtist) else { return nil }
        }
        guard let urlString = item["url"] as? String, !urlString.isEmpty, !urlString.contains("/RS02") else { return nil }
        return HTTPClient.normalizeURL(urlString)
    }

    // MARK: - Helpers

    static func checkHealth(hasScript: Bool, scriptName: String) async -> [SourceHealthStatus] {
        var statuses: [SourceHealthStatus] = []

        // JOOX（GD 音乐台）
        if !SourceConfigStore.isEnabled("joox") {
            statuses.append(SourceHealthStatus(id: "joox", name: "JOOX（GD音乐台）", ok: false, detail: "已在远程配置中禁用"))
        } else {
            let start = Date()
            let endpoint = SourceConfigStore.endpoint(for: "joox", fallback: "https://music-api.gdstudio.xyz/api.php")
            let ok = await probeGD(endpoint: endpoint, source: "joox", query: "晴天 周杰伦")
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            statuses.append(SourceHealthStatus(id: "joox", name: "JOOX（GD音乐台）", ok: ok, detail: ok ? "正常 · \(ms) ms" : "异常（接口无响应或返回空）"))
        }

        // QQ 音乐
        if !SourceConfigStore.isEnabled("qq") {
            statuses.append(SourceHealthStatus(id: "qq", name: "QQ音乐（内置）", ok: false, detail: "已在远程配置中禁用"))
        } else {
            let start = Date()
            let ok = await probeQQ()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            statuses.append(SourceHealthStatus(id: "qq", name: "QQ音乐（内置）", ok: ok, detail: ok ? "正常 · \(ms) ms" : "异常（搜索接口无响应）"))
        }

        // QQ 音乐（落月 API）
        if !SourceConfigStore.isEnabled("vkeysqq") {
            statuses.append(SourceHealthStatus(id: "vkeysqq", name: "QQ音乐（落月API）", ok: false, detail: "已在远程配置中禁用"))
        } else {
            let start = Date()
            let ok = await probeVkeysQQ()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            statuses.append(SourceHealthStatus(id: "vkeysqq", name: "QQ音乐（落月API）", ok: ok, detail: ok ? "正常 · \(ms) ms" : "异常（接口无响应）"))
        }

        // 酷我（星海接口）
        if !SourceConfigStore.isEnabled("nxkw") {
            statuses.append(SourceHealthStatus(id: "nxkw", name: "酷我（星海接口）", ok: false, detail: "已在远程配置中禁用"))
        } else {
            let start = Date()
            let ok = await probeNXKuwo()
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            statuses.append(SourceHealthStatus(id: "nxkw", name: "酷我（星海接口）", ok: ok, detail: ok ? "正常 · \(ms) ms" : "异常（接口无响应或返回过短）"))
        }

        // GD 音乐台 · 网易云曲库
        if !SourceConfigStore.isEnabled("gd-netease") {
            statuses.append(SourceHealthStatus(id: "gd-netease", name: "GD音乐台（网易云曲库）", ok: false, detail: "已在远程配置中禁用"))
        } else {
            let start = Date()
            let endpoint = SourceConfigStore.endpoint(for: "gd-netease", fallback: "https://music-api.gdstudio.xyz/api.php")
            let ok = await probeGD(endpoint: endpoint, source: "netease", query: "晴天")
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            statuses.append(SourceHealthStatus(id: "gd-netease", name: "GD音乐台（网易云曲库）", ok: ok, detail: ok ? "正常 · \(ms) ms" : "异常（接口无响应或返回空）"))
        }

        // 导入的 JS 音源
        if !SourceConfigStore.isEnabled("js") {
            statuses.append(SourceHealthStatus(id: "js", name: "导入的 JS 音源", ok: false, detail: "已在远程配置中禁用"))
        } else {
            statuses.append(SourceHealthStatus(id: "js", name: "导入的 JS 音源", ok: hasScript, detail: hasScript ? "已导入：\(scriptName)" : "未导入（可选）"))
        }
        return statuses
    }

    private static func probeGD(endpoint: String, source: String, query: String) async -> Bool {
        guard let data = await gdRequest(endpoint: endpoint, ["types": "search", "source": source, "name": query, "count": "1", "pages": "1"], attempts: 2),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return false }
        return !list.isEmpty
    }

    private static func probeQQ() async -> Bool {
        var components = URLComponents(string: "https://c.y.qq.com/soso/fcgi-bin/client_search_cp")
        components?.queryItems = [
            URLQueryItem(name: "w", value: "晴天 周杰伦"),
            URLQueryItem(name: "p", value: "1"),
            URLQueryItem(name: "n", value: "1"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "new_json", value: "1"),
            URLQueryItem(name: "cr", value: "1"),
            URLQueryItem(name: "aggr", value: "1"),
            URLQueryItem(name: "platform", value: "yqq.json"),
            URLQueryItem(name: "needNewCode", value: "0"),
        ]
        guard let url = components?.url else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://y.qq.com/portal/search.html", forHTTPHeaderField: "Referer")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let dataDict = json["data"] as? [String: Any],
              let songDict = dataDict["song"] as? [String: Any],
              let list = songDict["list"] as? [[String: Any]] else { return false }
        return !list.isEmpty
    }

    private static func probeVkeysQQ() async -> Bool {
        let endpoint = SourceConfigStore.endpoint(for: "vkeysqq", fallback: "https://api.vkeys.cn/v2/music/tencent")
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "word", value: "晴天 周杰伦"),
            URLQueryItem(name: "choose", value: "1"),
            URLQueryItem(name: "quality", value: "8"),
        ]
        guard let url = components?.url else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return (json["code"] as? NSNumber)?.intValue == 200 && json["data"] != nil
    }

    private static func probeNXKuwo() async -> Bool {
        let endpoint = SourceConfigStore.endpoint(for: "nxkw", fallback: "http://music.nxinxz.com/kw.php")
        var components = URLComponents(string: endpoint)
        components?.queryItems = [
            URLQueryItem(name: "id", value: "228908"),
            URLQueryItem(name: "level", value: "higher"),
            URLQueryItem(name: "type", value: "mp3"),
        ]
        guard let url = components?.url else { return false }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200...299).contains(http.statusCode) else { return false }
        if let range = http.value(forHTTPHeaderField: "Content-Range"),
           let total = Int64(range.split(separator: "/").last ?? "") {
            return total > 1_000_000
        }
        return true
    }

    private static func primaryArtist(_ artist: String) -> String {
        let separators: [Character] = ["/", "&", "、", ",", "，"]
        let first = artist.split(whereSeparator: { separators.contains($0) }).first.map(String.init) ?? artist
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalize(_ text: String) -> String {
        let simplified = text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
        return String(simplified.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    private static func isFullLength(_ url: URL, expectedDuration: TimeInterval) async -> Bool {
        guard expectedDuration > 30 else { return true }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 8
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return true }
        var total: Int64?
        if let range = http.value(forHTTPHeaderField: "Content-Range") {
            total = Int64(range.split(separator: "/").last ?? "")
        } else if let length = http.value(forHTTPHeaderField: "Content-Length") {
            total = Int64(length)
        }
        guard let total else { return true }
        return Double(total) >= expectedDuration * 8_000
    }
}
