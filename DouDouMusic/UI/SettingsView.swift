import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager
    @EnvironmentObject private var importSource: ImportSourceManager
    @EnvironmentObject private var sourceUpdate: SourceUpdateManager
    @Environment(\.dismiss) private var dismiss

    @State private var confirmReset: ResetTarget?
    @State private var showFolderPicker = false
    @State private var showSourcePicker = false

    private enum ResetTarget: String, Identifiable {
        case favorites
        case recent
        case history

        var id: String { rawValue }

        var title: String {
            switch self {
            case .favorites: return "清空我的收藏？"
            case .recent: return "清空最近播放？"
            case .history: return "清空搜索历史？"
            }
        }

        var message: String {
            switch self {
            case .favorites: return "收藏列表会被清空，此操作不可撤销"
            case .recent: return "最近播放记录会被清空，此操作不可撤销"
            case .history: return "搜索历史会被清空，此操作不可撤销"
            }
        }
    }

    var body: some View {
        CompatNavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        qualityCard
                        aboutCard
                        builtInSourcesCard
                        downloadCard
                        importCard
                        vipCard
                        dataCard
                        sourceCard
                        footerText
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                        .font(.body.weight(.semibold))
                }
            }
        }
        .preferredColorScheme(.dark)
        .confirmationDialog(
            confirmReset?.title ?? "",
            isPresented: Binding(
                get: { confirmReset != nil },
                set: { if !$0 { confirmReset = nil } }
            ),
            titleVisibility: .visible,
            presenting: confirmReset
        ) { target in
            Button("清空", role: .destructive) {
                perform(target)
            }
            Button("取消", role: .cancel) { }
        } message: { target in
            Text(target.message)
        }
        .sheet(isPresented: $showFolderPicker) {
            FolderPicker { url in
                downloads.setFolder(url)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showSourcePicker) {
            SourceFilePicker { url in
                importSource.importScript(from: url)
                showSourcePicker = false
            }
            .ignoresSafeArea()
        }
        .task {
            await sourceUpdate.autoCheckIfNeeded()
            await sourceUpdate.runHealthCheck(hasScript: importSource.hasScript, scriptName: importSource.scriptName)
        }
    }

    // MARK: - 音质

    private var qualityCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("播放音质")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Picker("播放音质", selection: $library.quality) {
                ForEach(AudioQuality.allCases) { quality in
                    Text(quality.title).tag(quality)
                }
            }
            .pickerStyle(.segmented)
            Text("优先按所选码率向网易云取原版直链；取不到时自动降到 128K，再尝试酷我同歌手原版与导入的 .js 音源。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 内置播放音源

    private var builtInSourcesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .foregroundStyle(Theme.accent3)
                Text("内置播放音源")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("配置 v\(sourceUpdate.configVersion)")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.white.opacity(0.45))
            }
            ForEach(Array(BuiltInMusicSources.all.enumerated()), id: \.element.id) { index, source in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(index + 1)")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.background)
                        .frame(width: 18, height: 18)
                        .background(Color.white, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(source.name)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.white)
                            if let status = sourceUpdate.healthStatuses.first(where: { $0.id == source.id }) {
                                Circle()
                                    .fill(status.ok ? Color(red: 0.24, green: 0.86, blue: 0.52) : Theme.accent2)
                                    .frame(width: 6, height: 6)
                            }
                        }
                        Text(healthDetail(for: source))
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }
            }
            HStack(spacing: 10) {
                Button {
                    Task {
                        await sourceUpdate.runHealthCheck(hasScript: importSource.hasScript, scriptName: importSource.scriptName)
                    }
                } label: {
                    HStack(spacing: 5) {
                        if sourceUpdate.isCheckingHealth {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "waveform.path.ecg")
                        }
                        Text(sourceUpdate.isCheckingHealth ? "检测中…" : "检测音源")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(sourceUpdate.isCheckingHealth)

                Button {
                    Task { await sourceUpdate.checkUpdate(manual: true) }
                } label: {
                    HStack(spacing: 5) {
                        if sourceUpdate.isCheckingUpdate {
                            ProgressView().controlSize(.mini).tint(.white)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                        }
                        Text(sourceUpdate.isCheckingUpdate ? "检查中…" : "检查音源更新")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .frame(height: 36)
                    .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .disabled(sourceUpdate.isCheckingUpdate)
            }
            if let updateStatus = sourceUpdate.updateStatus {
                Text(updateStatus)
                    .font(.caption2)
                    .foregroundStyle(Theme.accent3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !sourceUpdate.configUpdated.isEmpty {
                Text("配置更新时间：\(sourceUpdate.configUpdated) · \(sourceUpdate.configMessage)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.4))
            }
            Text("搜索、榜单、歌词等主界面信息仍来自网易云；播放与下载直链只走上面的内置音源，不再直接走网易云 / 酷我播放解析。依次尝试直到拿到原版完整音源，全部失败就暂停。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    private func healthDetail(for source: BuiltInSourceInfo) -> String {
        if let status = sourceUpdate.healthStatuses.first(where: { $0.id == source.id }) {
            return status.detail
        }
        return source.detail
    }

    // MARK: - 下载（iPhone 自带文件 App）

    private var downloadCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundStyle(Theme.accent3)
                Text("下载目录（MP3）")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
            }
            Text(downloads.folderName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.accent3)
                .lineLimit(1)
            HStack(spacing: 10) {
                Button {
                    showFolderPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "folder")
                        Text("从文件 App 选择目录")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                Button {
                    downloads.resetFolder()
                } label: {
                    Text("恢复默认")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.horizontal, 12)
                        .frame(height: 38)
                        .background(Color.white.opacity(0.07), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
            }
            Text("默认存到「文件」App → 我的 iPhone → 豆豆音乐 → 豆豆音乐下载；也可以选 iCloud 云盘或「我的 iPhone」里的任意文件夹。下载得到标准 MP3，用系统音乐/播放器都能放。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 导入 JS 音源

    private var importCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "doc.badge.plus")
                    .foregroundStyle(Theme.accent3)
                Text("导入音源（.js 原版解析）")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer()
            }
            Text(importSource.displayName)
                .font(.footnote.weight(.medium))
                .foregroundStyle(importSource.hasScript ? Theme.accent3 : Color.white.opacity(0.55))
                .lineLimit(1)
            HStack(spacing: 10) {
                Button {
                    showSourcePicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.arrow.down")
                        Text("导入 .js 音源")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(height: 38)
                    .background(Color.white.opacity(0.10), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                if importSource.hasScript {
                    Button {
                        importSource.removeScript()
                    } label: {
                        Text("移除音源")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.7))
                            .padding(.horizontal, 12)
                            .frame(height: 38)
                            .background(Color.white.opacity(0.07), in: Capsule())
                    }
                    .buttonStyle(PressableButtonStyle())
                }
            }
            if let lastError = importSource.lastError {
                Text(lastError)
                    .font(.caption)
                    .foregroundStyle(Theme.accent2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("脚本在 App 内用 JavaScriptCore 执行，在网易云 / 酷我拿不到原版时兜底。写法一：定义 resolve(song) 并返回原版音频 URL 字符串或 {url:\"\"}；写法二：兼容 LX 风格 lx.on('request', ...)，返回 Promise 或字符串。可用 httpGet(url, headers)、httpPost(url, body, headers) 同步发请求。song 字段：id、source、sourceId、title、artist、album、duration、fee、isVIP。返回的直链会做完整时长校验，只接受原版完整音源。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 原版音源说明

    private var vipCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Theme.accent2)
                Text("原版播放规则")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
            }
            Text("1. 免费曲：网易云直接给完整直链，正常播放。\n2. VIP 曲：只接受原版完整直链。网易云官方直链 → 酷我同一歌手的原版 → 导入的 .js 音源；歌手不一致的翻唱 / 平替直接排除，试听片段按体积校验丢弃。\n3. 所有渠道都拿不到原版完整音源时，播放器停在当前歌曲并暂停，不会自动切歌，也不会播放翻唱版。\n4. 下载与播放走同一条解析链，只下载原版完整曲目。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 关于

    private var aboutCard: some View {
        HStack(spacing: 14) {
            AudioLogoBadge(size: 56)
            VStack(alignment: .leading, spacing: 3) {
                Text("豆豆音乐")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("作者：曹逗逗")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent2)
                Text("版本 1.8.1 · iOS 26+ 液态玻璃界面")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.5))
                Text("网易云曲库 · 酷我兜底 · 免费听歌")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
        }
        .padding(16)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 数据清理

    private var dataCard: some View {
        VStack(spacing: 0) {
            resetRow(title: "清空搜索历史", subtitle: "\(library.searchHistory.count) 条") {
                confirmReset = .history
            }
            Divider().overlay(.white.opacity(0.08))
            resetRow(title: "清空最近播放", subtitle: "\(library.recentPlays.count) 首") {
                confirmReset = .recent
            }
            Divider().overlay(.white.opacity(0.08))
            resetRow(title: "清空我的收藏", subtitle: "\(library.favorites.count) 首") {
                confirmReset = .favorites
            }
        }
        .glassSurface(cornerRadius: 24)
    }

    private func resetRow(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.3))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func perform(_ target: ResetTarget) {
        switch target {
        case .favorites: library.clearFavorites()
        case .recent: library.clearRecent()
        case .history: library.clearSearchHistory()
        }
    }

    // MARK: - 页脚署名

    private var footerText: some View {
        VStack(spacing: 4) {
            Text("豆豆音乐 · 作者：曹逗逗")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.5))
            Text("© 2026 曹逗逗 · 保留所有权利")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.32))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: - 音源说明

    private var sourceCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("音源说明")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
            Text("搜索、榜单、歌词来自网易云音乐公开接口。播放与下载只接受原版：网易云直链 → 酷我同歌手原版 → 导入的 .js 音源；每条直链都做体积校验，试听片段不会进入播放队列或下载目录。找不到原版时暂停在当前歌曲。直链带时效，每次播放实时解析。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }
}

/// 用系统「文件」App 选一个文件夹（UIDocumentPickerViewController，支持安全作用域书签）
struct FolderPicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.folder], asCopy: false)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}

/// 用系统「文件」App 选择一个 .js 音源脚本
struct SourceFilePicker: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let jsType = UTType(filenameExtension: "js") ?? .plainText
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [jsType, .plainText, .data], asCopy: true)
        picker.delegate = context.coordinator
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        return picker
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }

        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
    }
}
