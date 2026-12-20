import Combine
import Foundation

/// 管理用户导入的 .js 音源脚本（存在 App 沙盒 Application Support/DouDouMusic/music-source.js）
@MainActor
final class ImportSourceManager: ObservableObject {
    @Published private(set) var scriptName: String = ""
    @Published var lastError: String?

    private let nameKey = "doudou.importSourceName"

    init() {
        scriptName = UserDefaults.standard.string(forKey: nameKey) ?? ""
    }

    var hasScript: Bool {
        !scriptName.isEmpty && FileManager.default.fileExists(atPath: ImportSourcePaths.scriptURL.path)
    }

    var displayName: String {
        hasScript ? scriptName : "未导入音源脚本"
    }

    func importScript(from url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                lastError = "导入失败：脚本内容为空"
                return
            }
            let target = ImportSourcePaths.scriptURL
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: target, atomically: true, encoding: .utf8)
            scriptName = url.lastPathComponent
            UserDefaults.standard.set(scriptName, forKey: nameKey)
            lastError = nil
        } catch {
            lastError = "导入失败：\(error.localizedDescription)"
        }
    }

    func removeScript() {
        try? FileManager.default.removeItem(at: ImportSourcePaths.scriptURL)
        scriptName = ""
        lastError = nil
        UserDefaults.standard.removeObject(forKey: nameKey)
    }
}
