import SwiftUI

// MARK: - 专辑封面

struct ArtworkView: View {
    let url: URL?
    var cornerRadius: CGFloat = 12

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                LinearGradient(
                    colors: [Theme.accent.opacity(0.75), Theme.accent2.opacity(0.55), Theme.accent3.opacity(0.45)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                Image(systemName: "music.note")
                    .font(.system(size: max(14, min(geometry.size.width, geometry.size.height) * 0.34), weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                if let url {
                    AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
                        if case .success(let image) = phase {
                            image.resizable().scaledToFill()
                        }
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}

// MARK: - 区块标题

struct SectionTitle: View {
    let title: String
    var subtitle: String?
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent3)
                    .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 播放中的跳动条

struct PlayingBars: View {
    @State private var animate = false

    var body: some View {
        HStack(alignment: .bottom, spacing: 2.5) {
            ForEach(0..<3, id: \.self) { index in
                Capsule()
                    .fill(Theme.accent3)
                    .frame(width: 3, height: animate ? CGFloat(9 + index * 4) : CGFloat(4 + (2 - index) * 3))
                    .animation(
                        .easeInOut(duration: 0.42 + Double(index) * 0.13).repeatForever(autoreverses: true),
                        value: animate
                    )
            }
        }
        .frame(height: 18, alignment: .bottom)
        .onAppear { animate = true }
    }
}

// MARK: - 歌曲行

struct SongRow: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var downloads: DownloadManager

    let song: Song
    var rank: Int?
    var queue: [Song]?
    var showFavoriteButton: Bool = true
    var onRemove: (() -> Void)?

    private var isCurrent: Bool {
        player.current?.id == song.id
    }

    var body: some View {
        HStack(spacing: 10) {
            if let rank {
                Text("\(rank)")
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(rank <= 3 ? Theme.accent2 : Color.white.opacity(0.4))
                    .frame(width: 26, alignment: .center)
            }
            ArtworkView(url: song.coverURL, cornerRadius: 10)
                .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(song.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCurrent ? Theme.accent3 : Color.white)
                        .lineLimit(1)
                    if song.isVIP {
                        Text("VIP")
                            .font(.system(size: 9, weight: .heavy))
                            .foregroundStyle(Theme.accent2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1.5)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .strokeBorder(Theme.accent2.opacity(0.7), lineWidth: 0.8)
                            )
                    }
                }
                Text("\(song.artist) · \(formatDuration(song.duration))")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if isCurrent && player.isPlaying {
                PlayingBars()
            }
            Button {
                app.songToAddToPlaylist = song
            } label: {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.55))
                    .frame(width: 30, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("添加到歌单")
            DownloadStateIcon(song: song)
            if showFavoriteButton {
                Button {
                    library.toggleFavorite(song)
                } label: {
                    Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(library.isFavorite(song) ? Theme.accent2 : Color.white.opacity(0.4))
                        .frame(width: 30, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture {
            player.play(song, in: queue ?? [song])
        }
        .contextMenu {
            Button {
                downloads.download(song)
            } label: {
                Label("下载 MP3", systemImage: "arrow.down.circle")
            }
            Button {
                library.toggleFavorite(song)
            } label: {
                Label(library.isFavorite(song) ? "取消收藏" : "收藏", systemImage: library.isFavorite(song) ? "heart.slash" : "heart")
            }
            Button {
                app.songToAddToPlaylist = song
            } label: {
                Label("添加到歌单…", systemImage: "text.badge.plus")
            }
            if let onRemove {
                Button(role: .destructive) {
                    onRemove()
                } label: {
                    Label("移除", systemImage: "trash")
                }
            }
        }
    }
}

// MARK: - 下载按钮 / 下载状态图标

struct DownloadStateIcon: View {
    @EnvironmentObject private var downloads: DownloadManager
    let song: Song

    var body: some View {
        Button {
            downloads.download(song)
        } label: {
            Group {
                switch downloads.state(for: song) {
                case .idle:
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.45))
                case .downloading(let progress):
                    ZStack {
                        Circle()
                            .stroke(Color.white.opacity(0.18), lineWidth: 2)
                        Circle()
                            .trim(from: 0, to: max(0.04, CGFloat(progress)))
                            .stroke(Theme.accent3, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                    }
                    .frame(width: 16, height: 16)
                case .done:
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color(red: 0.24, green: 0.86, blue: 0.52))
                case .failed:
                    Image(systemName: "exclamationmark.circle")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent2.opacity(0.8))
                }
            }
            .frame(width: 32, height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("下载 MP3")
    }
}

struct DownloadButton: View {
    @EnvironmentObject private var downloads: DownloadManager
    let song: Song

    var body: some View {
        Button {
            downloads.download(song)
        } label: {
            HStack(spacing: 6) {
                switch downloads.state(for: song) {
                case .idle:
                    Image(systemName: "arrow.down.circle")
                    Text("下载 MP3")
                case .downloading(let progress):
                    ProgressView().controlSize(.mini)
                    Text("下载中 \(Int(progress * 100))%")
                case .done:
                    Image(systemName: "checkmark.circle.fill")
                    Text("已下载")
                case .failed:
                    Image(systemName: "arrow.clockwise.circle")
                    Text("重试")
                }
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, 14)
            .frame(height: 36)
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PressableButtonStyle())
        .glassSurface(cornerRadius: 18)
    }
}

// MARK: - 顶部提示

struct ToastHost: View {
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager

    var body: some View {
        ZStack {
            if let notice = player.notice ?? downloads.notice {
                Text(notice)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassSurface(cornerRadius: 22)
                    .padding(.top, 6)
                    .padding(.horizontal, 24)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: player.notice ?? downloads.notice)
    }
}

// MARK: - 豆豆音乐 Logo 徽标

struct AudioLogoBadge: View {
    var size: CGFloat = 54

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.accent, Theme.accent2, Theme.accent3],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "music.note")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.accent.opacity(0.45), radius: size * 0.2, x: 0, y: size * 0.1)
    }
}

// MARK: - 方形封面容器（给定宽度的正方形）

struct SquareArtwork<Content: View>: View {
    let cornerRadius: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay { content() }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
