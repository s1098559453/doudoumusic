import SwiftUI

/// 正在播放页（参考酷狗播放页布局）：
/// 顶栏 返回 / 歌名+歌手 / 设置；中间封面或歌词；进度条带时间；控制区；底栏 收藏 / 歌词 / 下载 / 队列
struct NowPlayingView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager

    @State private var showLyrics = false
    @State private var showSettings = false
    @State private var isScrubbing = false
    @State private var scrubProgress: Double = 0

    var body: some View {
        ZStack {
            NowPlayingBackground(song: player.current)
            GeometryReader { geometry in
                VStack(spacing: 0) {
                    if let song = player.current {
                        topBar(song)
                            .padding(.top, 4)
                        contentArea(song)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .padding(.vertical, 8)
                        progressSection
                            .padding(.bottom, 4)
                        controlsSection
                            .padding(.bottom, 6)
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
                .padding(.bottom, 10)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            }
        }
        .preferredColorScheme(.dark)
        // 右滑返回、下滑关闭；左滑切下一首（酷狗式手势）
        .gesture(
            DragGesture(minimumDistance: 30)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if dy > 90, abs(dy) > abs(dx) * 1.2 {
                        app.showNowPlaying = false
                    } else if dx > 90, abs(dx) > abs(dy) * 1.2 {
                        app.showNowPlaying = false
                    } else if dx < -90, abs(dx) > abs(dy) * 1.5 {
                        player.next()
                    }
                }
        )
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $app.showQueue) {
            QueueView()
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // MARK: - 顶栏

    private func topBar(_ song: Song) -> some View {
        HStack(spacing: 12) {
            circleButton(icon: "chevron.left", label: "返回") {
                app.showNowPlaying = false
            }

            Spacer(minLength: 8)

            VStack(spacing: 3) {
                Text(song.title.isEmpty ? "豆豆音乐" : song.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(song.artist.isEmpty ? "未知歌手" : song.artist)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)

            Spacer(minLength: 8)

            circleButton(icon: "gearshape", label: "设置") {
                showSettings = true
            }
        }
        .frame(height: 46)
    }

    private func circleButton(icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.16), in: Circle())
                .overlay(Circle().strokeBorder(Color.white.opacity(0.32), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
        .frame(width: 44, height: 44)
    }

    // MARK: - 内容区（封面 / 歌词）

    @ViewBuilder
    private func contentArea(_ song: Song) -> some View {
        if showLyrics {
            lyricsPanel
        } else {
            artworkPanel(song)
        }
    }

    private func artworkPanel(_ song: Song) -> some View {
        GeometryReader { geometry in
            let side = max(120, min(geometry.size.width - 16, geometry.size.height - 8, 360))
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ArtworkView(url: song.coverURL, cornerRadius: 28)
                    .frame(width: side, height: side)
                    .scaleEffect(player.isPlaying ? 1.0 : 0.94)
                    .shadow(color: Color.black.opacity(0.55), radius: 36, x: 0, y: 22)
                    .animation(.spring(response: 0.55, dampingFraction: 0.82), value: player.isPlaying)
                    .onTapGesture {
                        withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                            showLyrics = true
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Text("轻点封面看歌词")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(Color.black.opacity(0.35), in: Capsule())
                            .padding(.bottom, 12)
                            .allowsHitTesting(false)
                    }
                Spacer(minLength: 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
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
        } else {
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        ForEach(Array(player.lyrics.enumerated()), id: \.element.id) { index, line in
                            Text(line.text)
                                .font(.system(size: index == currentLyricIndex ? 22 : 17, weight: index == currentLyricIndex ? .bold : .medium))
                                .foregroundStyle(index == currentLyricIndex ? Color.white : Color.white.opacity(0.40))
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
                    .padding(.vertical, 30)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity)
                }
                .mask {
                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black, location: 0.12),
                            .init(color: .black, location: 0.88),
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
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 进度条（带时间）

    private var resolvedProgress: Double {
        isScrubbing ? scrubProgress : player.progress
    }

    private var displayTime: TimeInterval {
        isScrubbing ? scrubProgress * player.duration : player.currentTime
    }

    private var progressSection: some View {
        VStack(spacing: 4) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let progress = CGFloat(max(0, min(1, resolvedProgress)))
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.20))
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
                        .frame(width: 13, height: 13)
                        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
                        .offset(x: max(0, min(width - 13, width * progress - 6.5)))
                }
                .frame(height: 22)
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
            .frame(height: 22)

            HStack {
                Text(formatDuration(displayTime))
                Spacer()
                Text(formatDuration(max(0, player.duration)))
            }
            .font(.system(size: 11, weight: .medium).monospacedDigit())
            .foregroundStyle(.white.opacity(0.62))
            .padding(.horizontal, 2)
        }
    }

    // MARK: - 控制区

    private var controlsSection: some View {
        HStack(spacing: 0) {
            controlButton(icon: "shuffle", active: player.isShuffled) {
                player.toggleShuffle()
            }
            Spacer(minLength: 0)
            controlButton(icon: "backward.fill", size: 27) {
                player.previous()
            }
            Spacer(minLength: 0)
            playButton
            Spacer(minLength: 0)
            controlButton(icon: "forward.fill", size: 27) {
                player.next()
            }
            Spacer(minLength: 0)
            controlButton(icon: player.repeatMode.symbol, active: player.repeatMode != .off) {
                player.cycleRepeat()
            }
        }
        .frame(maxWidth: .infinity)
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
                .foregroundStyle(active ? Theme.accent3 : Color.white.opacity(0.82))
                .frame(width: 44, height: 44)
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
                    .frame(width: 70, height: 70)
                    .shadow(color: Theme.accent.opacity(0.55), radius: 22, x: 0, y: 9)
                if player.isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(Theme.background)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundStyle(Theme.background)
                        .offset(x: player.isPlaying ? 0 : 3)
                }
            }
            .frame(width: 78, height: 78)
            .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
    }

    // MARK: - 底栏

    private func bottomRow(_ song: Song) -> some View {
        HStack(spacing: 8) {
            Button {
                library.toggleFavorite(song)
            } label: {
                Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(library.isFavorite(song) ? Theme.accent2 : Color.white.opacity(0.78))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("收藏")

            Spacer(minLength: 0)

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
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 14)
                .frame(height: 36)
                .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .glassSurface(cornerRadius: 18)

            Spacer(minLength: 0)

            DownloadButton(song: song)

            Spacer(minLength: 0)

            Button {
                app.showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .accessibilityLabel("播放队列")
        }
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
