import SwiftUI

/// 正在播放页：封面/歌词切换、进度拖动、歌词逐行滚动
struct NowPlayingView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager

    @State private var showLyrics = false
    @State private var isScrubbing = false
    @State private var scrubProgress: Double = 0

    var body: some View {
        ZStack {
            NowPlayingBackground(song: player.current)
            GeometryReader { geometry in
                let side = min(geometry.size.width - 48, 340)
                VStack(spacing: 0) {
                    if let song = player.current {
                        topBar(song)
                        Spacer(minLength: 8)
                        if showLyrics {
                            lyricsPanel
                                .frame(height: side + 20)
                        } else {
                            artworkPanel(song, side: side)
                        }
                        Spacer(minLength: 8)
                        progressSection
                        controlsSection
                        bottomRow(song)
                    } else {
                        Spacer()
                        Text("还没有正在播放的歌曲")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                        Spacer()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .padding(.bottom, 8)
            }
        }
        .preferredColorScheme(.dark)
        // 下滑关闭；右滑返回（整页任意位置）。用 .gesture 而非 simultaneous，避免拖动进度条时误触发返回
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if dy > 90, abs(dy) > abs(dx) * 1.2 {
                        app.showNowPlaying = false
                    } else if dx > 90, abs(dx) > abs(dy) * 1.2 {
                        app.showNowPlaying = false
                    }
                }
        )
        // 防止 iOS 27 全屏 sheet 默认上滑手势与顶部栏冲突
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $app.showQueue) {
            QueueView()
                .presentationDetents([.medium, .large])
        }
    }

    // MARK: - 顶栏

    private func topBar(_ song: Song) -> some View {
        ZStack {
            HStack {
                Button {
                    app.showNowPlaying = false
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.14), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1))
                        .contentShape(Circle())
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityLabel("返回")

                Spacer()

                Menu {
                    Button {
                        downloads.download(song)
                    } label: {
                        Label("下载 MP3", systemImage: "arrow.down.circle")
                    }
                    Button {
                        library.toggleFavorite(song)
                    } label: {
                        Label(
                            library.isFavorite(song) ? "取消收藏" : "收藏",
                            systemImage: library.isFavorite(song) ? "heart.slash" : "heart"
                        )
                    }
                    if !library.playlists.isEmpty {
                        Menu {
                            ForEach(library.playlists) { playlist in
                                Button(playlist.name) {
                                    library.add(song, to: playlist.id)
                                }
                            }
                        } label: {
                            Label("加入歌单", systemImage: "text.badge.plus")
                        }
                    }
                    Button {
                        app.showQueue = true
                    } label: {
                        Label("播放队列", systemImage: "list.bullet")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(Color.white.opacity(0.14), in: Circle())
                        .overlay(Circle().strokeBorder(Color.white.opacity(0.30), lineWidth: 1))
                        .contentShape(Circle())
                }
            }

            // 标题永远居中，不再被左右按钮挤偏
            VStack(spacing: 2) {
                Text("正在播放")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .tracking(2)
                Text(song.album.isEmpty ? "豆豆音乐" : song.album)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                    .lineLimit(1)
            }
            .frame(maxWidth: 190)
            .allowsHitTesting(false)
        }
        .frame(height: 46)
    }

    // MARK: - 封面

    private func artworkPanel(_ song: Song, side: CGFloat) -> some View {
        ArtworkView(url: song.coverURL, cornerRadius: 30)
            .frame(width: side, height: side)
            .scaleEffect(player.isPlaying ? 1.0 : 0.9)
            .shadow(color: Color.black.opacity(0.55), radius: 40, x: 0, y: 24)
            .animation(.spring(response: 0.55, dampingFraction: 0.82), value: player.isPlaying)
            .onTapGesture {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                    showLyrics = true
                }
            }
    }

    // MARK: - 歌词

    private var currentLyricIndex: Int {
        var result = -1
        for (index, line) in player.lyrics.enumerated() {
            if line.time <= player.currentTime + 0.2 {
                result = index
            } else {
                break
            }
        }
        return result
    }

    @ViewBuilder
    private var lyricsPanel: some View {
        if player.lyrics.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "text.quote")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.35))
                Text("暂无歌词")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassSurface(cornerRadius: 28)
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        ForEach(Array(player.lyrics.enumerated()), id: \.element.id) { index, line in
                            Text(line.text)
                                .font(.system(size: index == currentLyricIndex ? 23 : 18, weight: index == currentLyricIndex ? .bold : .medium))
                                .foregroundStyle(index == currentLyricIndex ? Color.white : Color.white.opacity(0.42))
                                .multilineTextAlignment(.center)
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .id("lyric-\(line.id)")
                                .onTapGesture {
                                    player.seek(toTime: line.time)
                                }
                        }
                    }
                    .padding(.vertical, 36)
                    .padding(.horizontal, 18)
                    .frame(maxWidth: .infinity)
                }
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.14),
                            .init(color: .black, location: 0.86),
                            .init(color: .clear, location: 1),
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .onChange(of: currentLyricIndex) { _, newValue in
                    guard player.lyrics.indices.contains(newValue) else { return }
                    withAnimation(.easeInOut(duration: 0.4)) {
                        proxy.scrollTo("lyric-\(player.lyrics[newValue].id)", anchor: .center)
                    }
                }
                .onAppear {
                    if player.lyrics.indices.contains(currentLyricIndex) {
                        proxy.scrollTo("lyric-\(player.lyrics[currentLyricIndex].id)", anchor: .center)
                    }
                }
            }
            .glassSurface(cornerRadius: 28)
        }
    }

    // MARK: - 进度条

    private var resolvedProgress: Double {
        isScrubbing ? scrubProgress : player.progress
    }

    private var displayTime: TimeInterval {
        isScrubbing ? scrubProgress * player.duration : player.currentTime
    }

    private var progressSection: some View {
        VStack(spacing: 2) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let progress = CGFloat(max(0, min(1, resolvedProgress)))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.18))
                        .frame(height: 5)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [Theme.accent3, Theme.accent2],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(5, width * progress), height: 5)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 14, height: 14)
                        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
                        .offset(x: max(0, min(width - 14, width * progress - 7)))
                }
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let ratio = value.location.x / max(width, 1)
                            scrubProgress = Double(max(0, min(1, ratio)))
                            isScrubbing = true
                        }
                        .onEnded { value in
                            let ratio = value.location.x / max(width, 1)
                            let clamped = Double(max(0, min(1, ratio)))
                            isScrubbing = false
                            player.seek(to: clamped)
                        }
                )
            }
            .frame(height: 24)

            HStack {
                Text(formatDuration(displayTime))
                Spacer()
                Text(formatDuration(max(0, player.duration - displayTime)))
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.white.opacity(0.58))
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 控制区

    private var controlsSection: some View {
        HStack(spacing: 0) {
            controlButton(icon: "shuffle", active: player.isShuffled) {
                player.toggleShuffle()
            }
            Spacer()
            controlButton(icon: "backward.fill", size: 28) {
                player.previous()
            }
            Spacer()
            playButton
            Spacer()
            controlButton(icon: "forward.fill", size: 28) {
                player.next()
            }
            Spacer()
            controlButton(icon: player.repeatMode.symbol, active: player.repeatMode != .off) {
                player.cycleRepeat()
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 2)
    }

    private func controlButton(
        icon: String,
        size: CGFloat = 20,
        active: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? Theme.accent3 : Color.white.opacity(0.78))
                .frame(width: 46, height: 46)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var playButton: some View {
        Button {
            player.togglePlayPause()
        } label: {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 76, height: 76)
                    .shadow(color: Theme.accent.opacity(0.55), radius: 24, x: 0, y: 10)
                if player.isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(Theme.background)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .heavy))
                        .foregroundStyle(Theme.background)
                        .offset(x: player.isPlaying ? 0 : 3)
                }
            }
            .frame(width: 88, height: 88)
            .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - 底栏

    private func bottomRow(_ song: Song) -> some View {
        HStack {
            Button {
                library.toggleFavorite(song)
            } label: {
                Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(library.isFavorite(song) ? Theme.accent2 : Color.white.opacity(0.72))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())

            Spacer()

            HStack(spacing: 8) {
                Button {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        showLyrics.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showLyrics ? "photo" : "quote.bubble")
                        Text(showLyrics ? "封面" : "歌词")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 16)
                    .frame(height: 36)
                    .contentShape(Capsule())
                }
                .buttonStyle(PressableButtonStyle())
                .glassSurface(cornerRadius: 18)

                DownloadButton(song: song)
            }

            Spacer()

            Button {
                app.showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(.top, 4)
    }
}

/// 全屏播放页背景：封面放大模糊铺满 + 紫粉渐变
struct NowPlayingBackground: View {
    let song: Song?

    var body: some View {
        ZStack {
            Theme.background
            LinearGradient(
                colors: [Theme.accent.opacity(0.5), Theme.accent2.opacity(0.25), Theme.background],
                startPoint: .top,
                endPoint: .bottom
            )
            if let url = song?.coverURL {
                AsyncImage(url: url) { phase in
                    if case .success(let image) = phase {
                        image
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 70, opaque: true)
                            .saturation(1.4)
                            .opacity(0.72)
                    }
                }
            }
            Color.black.opacity(0.3)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: song?.id)
    }
}
