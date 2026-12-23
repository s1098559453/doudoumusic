import Foundation

struct ChartInfo: Identifiable, Hashable {
    let id: Int
    let name: String
    let tagline: String
    let symbol: String
    let colors: [UInt32]
}

struct ChartData {
    let name: String
    let coverURL: URL?
    let summary: String
    let songs: [Song]
}

/// 首页「风格推荐」分类：显示名对应网易云歌单分类名
struct StyleCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let apiCategory: String
}

/// 网易云公开歌单（风格推荐用）
struct NetEasePlaylist: Identifiable, Hashable {
    let id: Int
    let name: String
    let coverURL: URL?
    let playCount: Int
    let trackCount: Int
    let creator: String
}

/// 网易云音乐接口：搜索、榜单、歌词、播放直链
enum NetEaseAPI {
    static let charts: [ChartInfo] = [
        ChartInfo(id: 3778678, name: "热歌榜", tagline: "全站最热单曲", symbol: "flame.fill", colors: [0xFF6B6B, 0xFF9F43]),
        ChartInfo(id: 3779629, name: "新歌榜", tagline: "新鲜出炉的好歌", symbol: "sparkles", colors: [0x6C8CFF, 0x9B6CFF]),
        ChartInfo(id: 19723756, name: "飙升榜", tagline: "热度正在飙升", symbol: "chart.line.uptrend.xyaxis", colors: [0x2ED3B7, 0x3B82F6]),
        ChartInfo(id: 2884035, name: "原创榜", tagline: "独立与原创的力量", symbol: "music.mic", colors: [0xFF6FB5, 0xB36BFF]),
    ]

    /// 首页风格分类（apiCategory 必须与网易云歌单分类名一致：愉快→快乐、DJ→舞曲）
    static let styles: [StyleCategory] = [
        StyleCategory(id: "sad", title: "伤感", apiCategory: "伤感"),
        StyleCategory(id: "happy", title: "愉快", apiCategory: "快乐"),
        StyleCategory(id: "dj", title: "DJ", apiCategory: "舞曲"),
        StyleCategory(id: "rock", title: "摇滚", apiCategory: "摇滚"),
        StyleCategory(id: "folk", title: "民谣", apiCategory: "民谣"),
        StyleCategory(id: "heal", title: "治愈", apiCategory: "治愈"),
        StyleCategory(id: "electronic", title: "电子", apiCategory: "电子"),
        StyleCategory(id: "rap", title: "说唱", apiCategory: "说唱"),
        StyleCategory(id: "light", title: "轻音乐", apiCategory: "轻音乐"),
        StyleCategory(id: "nostalgia", title: "怀旧", apiCategory: "怀旧"),
        StyleCategory(id: "ancient", title: "古风", apiCategory: "古风"),
        StyleCategory(id: "relax", title: "放松", apiCategory: "放松"),
        StyleCategory(id: "sport", title: "运动", apiCategory: "运动"),
        StyleCategory(id: "campus", title: "校园", apiCategory: "校园"),
        StyleCategory(id: "jazz", title: "爵士", apiCategory: "爵士"),
    ]

    /// 按分类取热门歌单列表
    static func stylePlaylists(category: String, limit: Int = 10) async throws -> [NetEasePlaylist] {
        var components = URLComponents(string: "https://music.163.com/api/playlist/list")
        components?.queryItems = [
            URLQueryItem(name: "cat", value: category),
            URLQueryItem(name: "order", value: "hot"),
            URLQueryItem(name: "offset", value: "0"),
            URLQueryItem(name: "total", value: "true"),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        guard let url = components?.url else { return [] }
        let json = try await fetchJSON(baseRequest(url))
        let list = json["playlists"] as? [[String: Any]] ?? []
        return list.compactMap { dict in
            let idNumber = (dict["id"] as? NSNumber)?.intValue
            let idText = dict["id"] as? String
            let playlistID = idNumber ?? Int(idText ?? "") ?? 0
            guard playlistID > 0, let name = dict["name"] as? String else { return nil }
            let cover = HTTPClient.normalizeURL(dict["coverImgUrl"] as? String ?? "")
            let playCount = (dict["playCount"] as? NSNumber)?.intValue ?? 0
            let trackCount = (dict["trackCount"] as? NSNumber)?.intValue ?? 0
            let creator = ((dict["creator"] as? [String: Any])?["nickname"] as? String) ?? "网易云音乐"
            return NetEasePlaylist(id: playlistID, name: name, coverURL: cover, playCount: playCount, trackCount: trackCount, creator: creator)
        }
    }

    // MARK: - 搜索

    static func search(_ keyword: String, limit: Int = 30, offset: Int = 0) async throws -> [Song] {
        var components = URLComponents(string: "https://music.163.com/api/cloudsearch/pc")
        components?.queryItems = [
            URLQueryItem(name: "s", value: keyword),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "offset", value: String(offset)),
        ]
        guard let url = components?.url else { return [] }
        let json = try await fetchJSON(baseRequest(url))
        guard let result = json["result"] as? [String: Any],
              let songs = result["songs"] as? [[String: Any]] else { return [] }
        return songs.compactMap(song(from:))
    }

    // MARK: - 榜单

    static func chart(id: Int, limit: Int = 100) async throws -> ChartData {
        guard let url = URL(string: "https://music.163.com/api/v6/playlist/detail") else { throw MusicError.network }
        var request = baseRequest(url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "id=\(id)&n=\(limit)&s=0".data(using: .utf8)
        let json = try await fetchJSON(request)
        guard let playlist = json["playlist"] as? [String: Any] else { throw MusicError.parse }
        let tracks = playlist["tracks"] as? [[String: Any]] ?? []
        var fullTracks = tracks
        let trackIDs = (playlist["trackIds"] as? [[String: Any]] ?? [])
            .compactMap { ($0["id"] as? NSNumber)?.intValue }
            .prefix(limit)
        if trackIDs.count > tracks.count {
            let detailed = (try? await songDetails(ids: Array(trackIDs))) ?? []
            if !detailed.isEmpty {
                fullTracks = detailed
            }
        }
        return ChartData(
            name: playlist["name"] as? String ?? "",
            coverURL: HTTPClient.normalizeURL(playlist["coverImgUrl"] as? String ?? ""),
            summary: playlist["description"] as? String ?? "",
            songs: fullTracks.prefix(limit).compactMap(song(from:))
        )
    }

    /// 用 trackIds 批量取完整歌曲信息（playlist/detail 默认只返回前 10 首 tracks）
    private static func songDetails(ids: [Int]) async throws -> [[String: Any]] {
        guard !ids.isEmpty else { return [] }
        var components = URLComponents(string: "https://music.163.com/api/song/detail")
        let idsString = "[" + ids.map(String.init).joined(separator: ",") + "]"
        components?.queryItems = [URLQueryItem(name: "ids", value: idsString)]
        guard let url = components?.url else { return [] }
        let json = try await fetchJSON(baseRequest(url))
        return json["songs"] as? [[String: Any]] ?? []
    }

    // MARK: - 歌词

    static func lyric(id: String) async throws -> String {
        guard let url = URL(string: "https://music.163.com/api/song/lyric?id=\(id)&lv=-1&kv=-1&tv=-1") else { return "" }
        let json = try await fetchJSON(baseRequest(url))
        guard let lrc = json["lrc"] as? [String: Any],
              let text = lrc["lyric"] as? String else { return "" }
        return text
    }

    // MARK: - 直链

    /// enhance 接口：免费曲返回 128/320k 直链；VIP 曲返回 null
    static func streamURL(id: String, bitrate: Int) async throws -> URL? {
        guard let url = URL(string: "https://music.163.com/api/song/enhance/player/url") else { return nil }
        var request = baseRequest(url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = "ids=%5B\(id)%5D&br=\(bitrate)".data(using: .utf8)
        let json = try await fetchJSON(request)
        guard let list = json["data"] as? [[String: Any]],
              let first = list.first,
              let urlString = first["url"] as? String,
              !urlString.isEmpty else { return nil }
        return HTTPClient.normalizeURL(urlString)
    }

    /// outer 接口：有效曲目会 302 到 CDN 直链；无效曲目落到 /404
    static func outerURL(id: String) async throws -> URL? {
        guard let url = URL(string: "https://music.163.com/song/media/outer/url?id=\(id).mp3") else { return nil }
        let catcher = RedirectCatcher()
        let session = URLSession(configuration: .ephemeral, delegate: catcher, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        var request = baseRequest(url)
        request.httpMethod = "HEAD"
        _ = try await session.data(for: request)
        guard let raw = catcher.location?.absoluteString, !raw.contains("/404") else { return nil }
        return HTTPClient.normalizeURL(raw)
    }

    // MARK: - 解析

    private static func song(from dict: [String: Any]) -> Song? {
        let idString = (dict["id"] as? NSNumber)?.stringValue ?? (dict["id"] as? String) ?? ""
        guard !idString.isEmpty,
              let title = dict["name"] as? String,
              !title.isEmpty else { return nil }

        let artistDicts = (dict["ar"] as? [[String: Any]]) ?? (dict["artists"] as? [[String: Any]]) ?? []
        let artistNames = artistDicts.compactMap { $0["name"] as? String }
        let albumDict = (dict["al"] as? [String: Any]) ?? (dict["album"] as? [String: Any]) ?? [:]
        let albumName = albumDict["name"] as? String ?? ""
        let picURL = albumDict["picUrl"] as? String ?? ""

        let rawDuration = (dict["dt"] as? NSNumber)?.doubleValue
            ?? (dict["duration"] as? NSNumber)?.doubleValue
            ?? 0
        let fee = (dict["fee"] as? NSNumber)?.intValue ?? 0

        return Song(
            id: "ne-\(idString)",
            source: .netease,
            sourceId: idString,
            title: title,
            artist: artistNames.isEmpty ? "未知歌手" : artistNames.joined(separator: " / "),
            album: albumName,
            coverURL: HTTPClient.normalizeURL(picURL),
            duration: rawDuration / 1000,
            fee: fee
        )
    }

    private static func baseRequest(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        return request
    }

    private static func fetchJSON(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw MusicError.network
        }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw MusicError.parse
        }
        return object
    }
}
