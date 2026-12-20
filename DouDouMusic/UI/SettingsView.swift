import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var confirmReset: ResetTarget?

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
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(spacing: 16) {
                        qualityCard
                        aboutCard
                        cookieCard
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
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
            Text("优先按所选码率向网易云取直链；取不到时自动降到 128K，再不行就切换酷我音源。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }

    // MARK: - 网易云 Cookie（可选）

    private var cookieCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("网易云登录状态（可选，解锁 VIP 完整播放）")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            TextField("", text: $library.neteaseCookie, prompt: Text("粘贴含 MUSIC_U= 的 Cookie").foregroundStyle(.white.opacity(0.4)))
                .font(.caption)
                .foregroundStyle(.white)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Text("留空则只播放免费曲：VIP 曲会显示试听片段并自动跳到下一首。填了自己账号的 Cookie 后，解析器会带上它请求网易云直链，会员可完整播放 VIP 曲（Cookie 只存在本机）。")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.45))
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
                Text("版本 1.1.0 · iOS 26+ 液态玻璃界面")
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
            Text("搜索、榜单、歌词来自网易云音乐公开接口。播放时优先取网易云直链（免费曲直接可播；VIP 曲只有试听片段，会校验体积后跳过），再尝试酷我音乐匹配。直链带时效，每次播放都会实时解析；App 本身不保存任何媒体文件。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(cornerRadius: 24)
    }
}
