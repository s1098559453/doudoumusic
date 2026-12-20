import Foundation

struct KuwoCandidate {
    let rid: String
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
}

/// 酷我音乐接口：作为网易云不可播时的兜底音源
enum KuwoAPI {
    // MARK: - 搜索

    static func search(_ keyword: String, limit: Int = 20) async throws -> [KuwoCandidate] {
        var components = URLComponents(string: "https://search.kuwo.cn/r.s")
        components?.queryItems = [
            URLQueryItem(name: "all", value: keyword),
            URLQueryItem(name: "ft", value: "music"),
            URLQueryItem(name: "itemset", value: "web_2013"),
            URLQueryItem(name: "client", value: "kt"),
            URLQueryItem(name: "pn", value: "0"),
            URLQueryItem(name: "rn", value: String(limit)),
            URLQueryItem(name: "rformat", value: "json"),
            URLQueryItem(name: "encoding", value: "utf8"),
            URLQueryItem(name: "strategy", value: "2012"),
            URLQueryItem(name: "ver", value: "mbox"),
            URLQueryItem(name: "vipver", value: "1"),
            URLQueryItem(name: "show_copyright_off", value: "1"),
            URLQueryItem(name: "isbang", value: "1"),
            URLQueryItem(name: "pcjson", value: "1"),
        ]
        guard let url = components?.url else { return [] }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.kuwo.cn/", forHTTPHeaderField: "Referer")
        let (data, _) = try await URLSession.shared.data(for: request)

        var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        if root == nil, let text = String(data: data, encoding: .utf8) {
            // 酷我偶尔返回单引号伪 JSON，替换后重试
            let fixed = text.replacingOccurrences(of: "'", with: "\"")
            if let fixedData = fixed.data(using: .utf8) {
                root = (try? JSONSerialization.jsonObject(with: fixedData)) as? [String: Any]
            }
        }
        guard let list = root?["abslist"] as? [[String: Any]] else { return [] }

        return list.compactMap { item in
            let rid = stringValue(item["MUSICRID"]).replacingOccurrences(of: "MUSIC_", with: "")
            let title = htmlDecode(stringValue(item["SONGNAME"]))
            let artist = htmlDecode(stringValue(item["ARTIST"]).replacingOccurrences(of: "\\u0026", with: " & "))
            let album = htmlDecode(stringValue(item["ALBUM"]))
            let duration = doubleValue(item["DURATION"])
            guard !rid.isEmpty, !title.isEmpty else { return nil }
            return KuwoCandidate(rid: rid, title: title, artist: artist, album: album, duration: duration)
        }
    }

    // MARK: - 匹配

    /// 用歌名 + 歌手在酷我找最接近的一版，排除伴奏 / KTV / DJ 等变体
    static func bestMatch(title: String, artist: String, duration: TimeInterval) async throws -> String? {
        let keyword = "\(title) \(primaryArtist(artist))".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return nil }
        let candidates = try await search(keyword, limit: 20)
        let targetTitle = normalize(title)
        let targetArtist = normalize(primaryArtist(artist))

        var bestScore = 50
        var bestRID: String?

        for candidate in candidates {
            let candidateTitle = normalize(candidate.title)
            var score = 0
            if candidateTitle == targetTitle {
                score += 100
            } else if candidateTitle.contains(targetTitle) || targetTitle.contains(candidateTitle) {
                score += 60
            } else {
                continue
            }

            let candidateArtist = normalize(candidate.artist)
            if !targetArtist.isEmpty {
                if candidateArtist.contains(targetArtist) {
                    score += 50
                } else {
                    let candidatePrimary = normalize(primaryArtist(candidate.artist))
                    if !candidatePrimary.isEmpty && targetArtist.contains(candidatePrimary) {
                        score += 30
                    }
                }
            }

            let variantWords = [
                "伴奏", "ktv", "纯音乐", "铃声", "翻唱", "dj", "现场", "live", "片段", "试听",
                "女声版", "男声版", "加速版", "降调版", "remix", "钢琴版", "吉他版", "0.8x", "1.2x",
            ]
            let candidateLower = (candidate.title + " " + candidate.album).lowercased()
            let originalLower = (title + " " + artist).lowercased()
            for word in variantWords where candidateLower.contains(word) && !originalLower.contains(word) {
                score -= 90
            }

            if duration > 0, candidate.duration > 0 {
                let diff = abs(candidate.duration - duration)
                if diff <= 4 {
                    score += 20
                } else if diff <= 12 {
                    score += 8
                } else if diff > 60 {
                    score -= 20
                }
            }

            if score > bestScore {
                bestScore = score
                bestRID = candidate.rid
            }
        }
        return bestRID
    }

    struct KuwoAlternative {
        let rid: String
        let title: String
        let artist: String
        let duration: TimeInterval
    }

    /// 免 VIP 替代版：按歌名搜酷我，挑同名的完整版本（翻唱 / 其他歌手），排除伴奏、片段、DJ、铃声等变体
    static func alternativeMatches(title: String, duration: TimeInterval) async throws -> [KuwoAlternative] {
        let keyword = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }
        let candidates = try await search(keyword, limit: 25)
        let targetTitle = normalize(title)
        let variantWords = [
            "伴奏", "ktv", "纯音乐", "铃声", "dj", "片段", "试听", "加速", "降调", "remix",
            "钢琴", "吉他", "0.8x", "1.2x", "串烧", "清唱", "和声", "现场", "live", "翻唱",
        ]
        var scored: [(score: Int, item: KuwoAlternative)] = []
        for candidate in candidates {
            let candidateTitle = normalize(candidate.title)
            guard candidateTitle == targetTitle || candidateTitle.contains(targetTitle) else { continue }
            let lower = (candidate.title + " " + candidate.album).lowercased()
            if variantWords.contains(where: { lower.contains($0) }) { continue }
            guard candidate.duration > 60 else { continue }
            var score = candidateTitle == targetTitle ? 100 : 70
            if duration > 0, candidate.duration > 0 {
                let diff = abs(candidate.duration - duration)
                if diff <= 6 {
                    score += 40
                } else if diff <= 15 {
                    score += 20
                } else if diff <= 30 {
                    score += 8
                } else if diff > 60 {
                    score -= 30
                }
            }
            scored.append((score, KuwoAlternative(rid: candidate.rid, title: candidate.title, artist: candidate.artist, duration: candidate.duration)))
        }
        return scored.sorted { $0.score > $1.score }.map { $0.item }
    }

    // MARK: - 直链

    /// 取直链并校验是否完整音源。酷我对 VIP 曲只返回 ~11 秒的试听片段（约 181KB），
    /// 用 Range 探测文件总大小，低于时长合理下限（≈64kbps）就判为试听片段并丢弃。
    static func streamURL(rid: String, expectedDuration: TimeInterval = 0) async throws -> URL? {
        let endpoints = [
            "https://antiserver.kuwo.cn/anti.s?type=convert_url3&format=mp3&response=url&rid=MUSIC_\(rid)",
            "https://antiserver.kuwo.cn/anti.s?type=convert_url&format=mp3&response=url&rid=MUSIC_\(rid)",
        ]
        for endpoint in endpoints {
            guard let url = URL(string: endpoint) else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
            request.setValue("https://www.kuwo.cn/", forHTTPHeaderField: "Referer")
            guard let (data, _) = try? await URLSession.shared.data(for: request) else { continue }
            let text = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            var resolved: URL?
            if text.hasPrefix("{"),
               let object = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any],
               let urlString = object["url"] as? String,
               !urlString.isEmpty {
                resolved = HTTPClient.normalizeURL(urlString)
            } else if text.hasPrefix("http") {
                resolved = HTTPClient.normalizeURL(text)
            }
            guard let stream = resolved else { continue }
            if expectedDuration > 0, let total = try? await remoteByteSize(stream) {
                let minimumBytes = expectedDuration * 8_000 // 64kbps 下限；试听片段(约 11 秒)远低于此
                if Double(total) < minimumBytes { continue }
            }
            return stream
        }
        return nil
    }

    /// 用 Range: bytes=0-0 探测远端文件总大小（Content-Range: bytes 0-0/12345）
    private static func remoteByteSize(_ url: URL) async throws -> Int64? {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 12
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

    // MARK: - 工具

    private static func primaryArtist(_ artist: String) -> String {
        let first = artist.components(separatedBy: "/").first ?? artist
        return first.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalize(_ text: String) -> String {
        let lowered = text.lowercased()
        let filtered = lowered.unicodeScalars.filter { scalar in
            !CharacterSet.whitespacesAndNewlines.contains(scalar) && !CharacterSet.punctuationCharacters.contains(scalar)
        }
        return String(String.UnicodeScalarView(filtered))
    }

    private static func stringValue(_ any: Any?) -> String {
        if let text = any as? String { return text }
        if let number = any as? NSNumber { return number.stringValue }
        return ""
    }

    private static func doubleValue(_ any: Any?) -> Double {
        if let number = any as? NSNumber { return number.doubleValue }
        if let text = any as? String { return Double(text) ?? 0 }
        return 0
    }

    private static func htmlDecode(_ text: String) -> String {
        text.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
