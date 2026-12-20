import Combine
import Foundation

/// 下载管理：解析完整直链 → 下载 MP3 原始流 → 写入用户指定目录（默认 App 文稿/豆豆音乐下载）
/// 说明：直链来自公开接口，返回的就是标准 MP3 流，直接落盘为 .mp3，不做二次转码。
@MainActor
final class DownloadManager: ObservableObject {
    enum DownloadState: Equatable {
        case idle
        case downloading(Double)
        case done(String)
        case failed(String)
    }

    @Published private(set) var states: [String: DownloadState] = [:]
    @Published var notice: String?
    @Published private(set) var folderName: String = "豆豆音乐下载（App 文稿）"

    private let downloadSession: URLSession
    private var running: Set<String> = []
    private var noticeTask: Task<Void, Never>?
    private let bookmarkKey = "doudou.downloadFolderBookmark"
    private let nameKey = "doudou.downloadFolderName"

    init() {
        if let name = UserDefaults.standard.string(forKey: nameKey), !name.isEmpty {
            folderName = name
        }
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 120
        configuration.timeoutIntervalForResource = 600
        downloadSession = URLSession(configuration: configuration)
    }

    func state(for song: Song) -> DownloadState {
        states[song.id] ?? .idle
    }

    // MARK: - 下载目录

    /// 用户在设置里用文件选择器选中的文件夹（安全作用域书签，重启 App 后仍有效）
    func setFolder(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let bookmark = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            folderName = url.lastPathComponent
            UserDefaults.standard.set(folderName, forKey: nameKey)
            post("下载目录已设为：\(folderName)")
        } catch {
            post("无法记住该文件夹，已保持原目录")
        }
    }

    func resetFolder() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        UserDefaults.standard.removeObject(forKey: nameKey)
        folderName = "豆豆音乐下载（App 文稿）"
        post("已恢复默认下载目录")
    }

    private func targetDirectory() -> (url: URL, scoped: Bool) {
        if let data = UserDefaults.standard.data(forKey: bookmarkKey) {
            var isStale = false
            if let url = try? URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &isStale) {
                let scoped = url.startAccessingSecurityScopedResource()
                if scoped || FileManager.default.isWritableFile(atPath: url.path) {
                    return (url, scoped)
                }
                post("之前选的下载目录不可用，已回退到 App 文稿")
            }
        }
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("豆豆音乐下载", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return (dir, false)
    }

    // MARK: - 下载

    func download(_ song: Song) {
        guard !running.contains(song.id) else { return }
        running.insert(song.id)
        states[song.id] = .downloading(0)
        Task { [weak self] in
            guard let self else { return }
            var lastMessage = "下载失败"
            for attempt in 0..<2 {
                do {
                    let stream = try await MusicResolver().resolve(song: song)
                    let total = try await Self.remoteSize(stream.url)
                    if let total, song.duration > 30, Double(total) < song.duration * 8_000 {
                        throw MusicError.noSource
                    }
                    let data = try await self.fetch(url: stream.url, songID: song.id)
                    guard data.count > 8_192 else { throw DownloadError.invalidAudio }
                    let bytes = [UInt8](data.prefix(4))
                    let isID3 = bytes.count >= 3 && bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33
                    let isMPEG = bytes.count >= 2 && bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0
                    let isMP4 = bytes.count >= 4 && bytes[0] == 0x66 && bytes[1] == 0x74 && bytes[2] == 0x79 && bytes[3] == 0x70
                    guard isID3 || isMPEG || isMP4 else { throw DownloadError.invalidAudio }
                    let saved = try self.write(data: data, song: song)
                    self.states[song.id] = .done(saved)
                    self.post("已下载：\(saved)")
                    self.running.remove(song.id)
                    return
                } catch {
                    lastMessage = (error as? LocalizedError)?.errorDescription ?? "下载失败"
                    if attempt == 0 {
                        self.states[song.id] = .downloading(0)
                        try? await Task.sleep(nanoseconds: 600_000_000)
                    }
                }
            }
            self.states[song.id] = .failed(lastMessage)
            self.post("《\(song.title)》\(lastMessage)")
            self.running.remove(song.id)
        }
    }

    private func fetch(url: URL, songID: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        Self.applyMediaHeaders(&request, url: url)
        let (tempURL, response) = try await downloadSession.download(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw DownloadError.http(http.statusCode)
        }
        let data = try Data(contentsOf: tempURL, options: .mappedIfSafe)
        self.states[songID] = .downloading(1)
        return data
    }

    private static func remoteSize(_ url: URL) async throws -> Int64? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        applyMediaHeaders(&request, url: url)
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return nil }
        if let range = http.value(forHTTPHeaderField: "Content-Range"),
           let total = Int64(range.split(separator: "/").last ?? "") {
            return total
        }
        if let length = http.value(forHTTPHeaderField: "Content-Length"), let total = Int64(length) {
            return total
        }
        return nil
    }

    private static func applyMediaHeaders(_ request: inout URLRequest, url: URL) {
        let host = url.host?.lowercased() ?? ""
        if host.contains("joox.com") {
            request.setValue("https://www.joox.com/", forHTTPHeaderField: "Referer")
            request.setValue("https://www.joox.com", forHTTPHeaderField: "Origin")
        } else if host.contains("qqmusic") || host.contains("qq.com") {
            request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        } else if host.contains("126.net") {
            request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        }
    }

    private func write(data: Data, song: Song) throws -> String {
        let (dir, scoped) = targetDirectory()
        defer { if scoped { dir.stopAccessingSecurityScopedResource() } }
        let raw = "\(song.artist) - \(song.title)"
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .replacingOccurrences(of: "\\", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let safe = raw.isEmpty ? "doudou_\(song.sourceId)" : String(raw.prefix(80))
        var target = dir.appendingPathComponent("\(safe).mp3")
        var index = 2
        while FileManager.default.fileExists(atPath: target.path) {
            target = dir.appendingPathComponent("\(safe) (\(index)).mp3")
            index += 1
        }
        try data.write(to: target, options: .atomic)
        return target.lastPathComponent
    }

    private func post(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}

enum DownloadError: LocalizedError {
    case http(Int)
    case invalidAudio

    var errorDescription: String? {
        switch self {
        case .http(let code): return "下载失败（HTTP \(code)）"
        case .invalidAudio: return "下载到的不是有效音频"
        }
    }
}
