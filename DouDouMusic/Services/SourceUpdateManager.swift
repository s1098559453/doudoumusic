import Combine
import Foundation

struct SourceEndpointConfig: Codable, Hashable {
    let id: String
    var enabled: Bool?
    var endpoint: String?
}

struct SourceConfigPayload: Codable {
    let version: Int
    let updated: String?
    let message: String?
    let sources: [SourceEndpointConfig]
}

struct SourceHealthStatus: Identifiable, Hashable {
    let id: String
    let name: String
    let ok: Bool
    let detail: String
}

/// 内置音源配置：远程配置存 UserDefaults，内置默认配置兜底
enum SourceConfigStore {
    static let defaultsKey = "doudou.sourceConfigPayload"
    static let lastCheckKey = "doudou.sourceConfigLastCheck"

    static let defaultPayload = SourceConfigPayload(
        version: 2,
        updated: "2026-12-20",
        message: "内置默认配置",
        sources: [
            SourceEndpointConfig(id: "joox", enabled: true, endpoint: "https://music-api.gdstudio.xyz/api.php"),
            SourceEndpointConfig(id: "nxkw", enabled: true, endpoint: "http://music.nxinxz.com/kw.php"),
            SourceEndpointConfig(id: "vkeysqq", enabled: true, endpoint: "https://api.vkeys.cn/v2/music/tencent"),
            SourceEndpointConfig(id: "qq", enabled: true, endpoint: nil),
            SourceEndpointConfig(id: "gd-netease", enabled: true, endpoint: "https://music-api.gdstudio.xyz/api.php"),
            SourceEndpointConfig(id: "js", enabled: true, endpoint: nil),
        ]
    )

    static func load() -> SourceConfigPayload {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let payload = try? JSONDecoder().decode(SourceConfigPayload.self, from: data) {
            return payload
        }
        return defaultPayload
    }

    static func save(_ payload: SourceConfigPayload) {
        if let data = try? JSONEncoder().encode(payload) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    static func isEnabled(_ id: String) -> Bool {
        load().sources.first(where: { $0.id == id })?.enabled ?? true
    }

    static func endpoint(for id: String, fallback: String) -> String {
        if let value = load().sources.first(where: { $0.id == id })?.endpoint, !value.isEmpty {
            return value
        }
        return fallback
    }
}

/// 音源检测与远程配置更新
@MainActor
final class SourceUpdateManager: ObservableObject {
    static let remoteURLs: [String] = [
        "https://raw.githubusercontent.com/s1098559453/doudoumusic-sources/main/music-sources.json",
        "https://cdn.jsdelivr.net/gh/s1098559453/doudoumusic-sources@main/music-sources.json",
    ]

    @Published private(set) var configVersion: Int = 1
    @Published private(set) var configUpdated: String = ""
    @Published private(set) var configMessage: String = ""
    @Published private(set) var updateStatus: String?
    @Published private(set) var isCheckingUpdate = false
    @Published private(set) var isCheckingHealth = false
    @Published private(set) var healthStatuses: [SourceHealthStatus] = []

    init() {
        reloadLocal()
    }

    func reloadLocal() {
        let config = SourceConfigStore.load()
        configVersion = config.version
        configUpdated = config.updated ?? ""
        configMessage = config.message ?? ""
    }

    func autoCheckIfNeeded() async {
        let last = UserDefaults.standard.double(forKey: SourceConfigStore.lastCheckKey)
        if Date().timeIntervalSince1970 - last > 6 * 3600 {
            await checkUpdate(manual: false)
        }
    }

    func checkUpdate(manual: Bool = true) async {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        defer { isCheckingUpdate = false }
        var fetched: SourceConfigPayload?
        for base in Self.remoteURLs {
            guard let url = URL(string: base + "?t=\(Int(Date().timeIntervalSince1970))") else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 15
            request.cachePolicy = .reloadIgnoringLocalCacheData
            request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let payload = try? JSONDecoder().decode(SourceConfigPayload.self, from: data) else { continue }
            fetched = payload
            break
        }
        if let fetched {
            let isNewer = fetched.version > configVersion
            SourceConfigStore.save(fetched)
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: SourceConfigStore.lastCheckKey)
            reloadLocal()
            updateStatus = isNewer ? "音源配置已更新到 v\(fetched.version)" : "音源配置已是最新（v\(fetched.version)）"
        } else if manual {
            updateStatus = "检查失败：网络或更新地址不可用，继续使用本地配置 v\(configVersion)"
        }
    }

    func runHealthCheck(hasScript: Bool, scriptName: String) async {
        guard !isCheckingHealth else { return }
        isCheckingHealth = true
        healthStatuses = await BuiltInMusicSources.checkHealth(hasScript: hasScript, scriptName: scriptName)
        isCheckingHealth = false
    }
}
