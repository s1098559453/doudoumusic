import Foundation

enum HTTPClient {
    /// 移动端 Safari UA：网易云部分接口对桌面 UA 更严格
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    /// 把返回里的 http 链接升级成 https；ATS 虽已放开，但 https 更稳
    static func normalizeURL(_ string: String) -> URL? {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("//") { text = "https:" + text }
        if text.hasPrefix("http://") { text = "https://" + text.dropFirst("http://".count) }
        return URL(string: text)
    }
}

enum MusicError: Error, LocalizedError {
    case network
    case parse
    case noSource

    var errorDescription: String? {
        switch self {
        case .network: return "网络请求失败"
        case .parse: return "数据解析失败"
        case .noSource: return "暂无原版完整音源"
        }
    }
}

/// 截获 302 的 Location，不跟随重定向（用于网易云 outer 接口判断能否播放）
final class RedirectCatcher: NSObject, URLSessionTaskDelegate {
    var location: URL?

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        if let value = response.value(forHTTPHeaderField: "Location") {
            location = URL(string: value)
        }
        completionHandler(nil)
    }
}
