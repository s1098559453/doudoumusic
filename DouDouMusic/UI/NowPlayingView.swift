import SwiftUI

/// 正在播放页（参考酷狗布局）：
/// 顶部固定导航；中间封面/歌词氛围律动；底部固定进度、时间与控制区。
struct NowPlayingView: View {
    @EnvironmentObject private var app: AppState
    @EnvironmentObject private var library: LibraryStore
    @EnvironmentObject private var player: PlayerEngine
    @EnvironmentObject private var downloads: DownloadManager

    @State private var showLyrics = false
    @State private var showSettings = false
    @State private var addToPlaylistSong: Song?
    @State private var isScrubbing = false
    @State private var scrubProgress: Double = 0
    @State private var ambient = false
    @State private var modeHint: String?
    @State private var hintTask: Task<Void, Never>?

    var body: some View {
        ZStack {
            NowPlayingBackground(song: player.current, ambient: ambient, isPlaying: player.isPlaying)
            if let song = player.current {
                GeometryReader { geometry in
                    contentArea(song)
                        .frame(width: geometry.size.width, height: geometry.size.height)
                }
            } else {
                Text("还没有正在播放的歌曲")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .overlay(alignment: .top) {
            if let modeHint {
                Text(modeHint)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.black.opacity(0.68), in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let song = player.current { topBar(song) }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let song = player.current { bottomPanel(song) }
        }
        .preferredColorScheme(.dark)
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
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $app.showQueue) {
            QueueView().presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(item: $addToPlaylistSong) { song in
            AddToPlaylistSheet(song: song)
        }
        .onAppear {
            updateAmbient(player.isPlaying)
        }
        .onChange(of: player.isPlaying) { _, playing in
            updateAmbient(playing)
        }
    }

    /// 播放中持续呼吸律动；暂停时回落到静止状态
    private func updateAmbient(_ playing: Bool) {
        if playing {
            ambient = false
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                ambient = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.4)) {
                ambient = false
            }
        }
    }

    /// 播放模式切换提示（中文），1.6 秒后自动消失
    private func showModeHint(_ text: String) {
        hintTask?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            modeHint = text
        }
        hintTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled else { return }
            withAnimation(.easeInOut(duration: 0.25)) {
                modeHint = nil
            }
        }
    }

    private func repeatModeTitle(_ mode: RepeatMode) -> String {
        switch mode {
        case .off: return "顺序播放"
        case .all: return "列表循环"
        case .one: return "单曲循环"
        }
    }

    private func topBar(_ song: Song) -> some View {
        ZStack {
            VStack(spacing: 2) {
                Text(song.title.isEmpty ? "豆豆音乐" : song.title)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(song.artist.isEmpty ? "未知歌手" : song.artist)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            .padding(.horizontal, 104)
            .allowsHitTesting(false)

            HStack(spacing: 0) {
                pillButton(icon: "chevron.left", title: "返回", label: "返回") {
                    app.showNowPlaying = false
                }
                Spacer(minLength: 0)
                pillButton(icon: "gearshape", title: "设置", label: "设置") {
                    showSettings = true
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
        .padding(.bottom, 6)
        .background(
            LinearGradient(colors: [Color.black.opacity(0.45), Color.clear], startPoint: .top, endPoint: .bottom)
        )
    }

    private func pillButton(icon: String, title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 14, weight: .bold))
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 11)
            .frame(height: 38)
            .background(Color.white.opacity(0.18), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.38), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(label)
    }

    @ViewBuilder
    private func contentArea(_ song: Song) -> some View {
        if showLyrics {
            NowPlayingLyricsPanel(
                lyrics: player.lyrics,
                currentTime: player.currentTime,
                isPlaying: player.isPlaying
            ) { time in
                player.seek(toTime: time)
            }
        } else {
            artworkPanel(song)
        }
    }

    private func artworkPanel(_ song: Song) -> some View {
        GeometryReader { geometry in
            let side = max(100, min(geometry.size.width - 44, geometry.size.height - 16, 360))
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(ambient ? 0.34 : 0.12))
                        .frame(width: side * 1.14, height: side * 1.14)
                        .blur(radius: 34)
                        .scaleEffect(ambient ? 1.07 : 0.93)
                    Circle()
                        .strokeBorder(
                            LinearGradient(colors: [Theme.accent3.opacity(0.78), Theme.accent2.opacity(0.18)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 1.8
                        )
                        .frame(width: side + 20, height: side + 20)
                        .scaleEffect(ambient ? 1.05 : 0.97)
                        .opacity(ambient ? 0.68 : 0.2)
                    ArtworkView(url: song.coverURL, cornerRadius: 28)
                        .frame(width: side, height: side)
                        .scaleEffect(player.isPlaying ? (ambient ? 1.012 : 0.992) : 0.94)
                        .shadow(color: Theme.accent.opacity(ambient ? 0.55 : 0.26), radius: ambient ? 42 : 24, x: 0, y: 22)
                }
                .onTapGesture {
                    withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) {
                        showLyrics = true
                    }
                }
                .overlay(alignment: .bottom) {
                    Text("轻点封面看歌词")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.black.opacity(0.4), in: Capsule())
                        .padding(.bottom, 12)
                        .allowsHitTesting(false)
                }
                Spacer(minLength: 0)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
    }

    private func bottomPanel(_ song: Song) -> some View {
        VStack(spacing: 10) {
            progressSection
            controlsSection
            bottomRow(song)
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(LinearGradient(colors: [Color.clear, Color.black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
    }

    private var resolvedProgress: Double { isScrubbing ? scrubProgress : player.progress }
    private var displayTime: TimeInterval { isScrubbing ? scrubProgress * player.duration : player.currentTime }

    private var progressSection: some View {
        HStack(spacing: 8) {
            Text(formatDuration(displayTime))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 48, alignment: .leading)
                .minimumScaleFactor(0.7)

            GeometryReader { geometry in
                let width = geometry.size.width
                let progress = CGFloat(max(0, min(1, resolvedProgress)))
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.22)).frame(height: 5)
                    Capsule()
                        .fill(LinearGradient(colors: [Theme.accent3, Theme.accent2], startPoint: .leading, endPoint: .trailing))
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
                            isScrubbing = false
                            player.seek(to: Double(max(0, min(1, ratio))))
                        }
                )
            }
            .frame(height: 22)

            Text(formatDuration(max(0, player.duration)))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 48, alignment: .trailing)
                .minimumScaleFactor(0.7)
        }
        .frame(height: 28)
        .background(Color.black.opacity(0.16), in: Capsule())
    }

    private var controlsSection: some View {
        HStack(spacing: 0) {
            controlButton(icon: "shuffle", active: player.isShuffled) {
                player.toggleShuffle()
                showModeHint(player.isShuffled ? "随机播放：开" : "随机播放：关")
            }
            controlButton(icon: "backward.fill", size: 25) { player.previous() }
            playButton
            controlButton(icon: "forward.fill", size: 25) { player.next() }
            controlButton(icon: player.repeatMode.symbol, active: player.repeatMode != .off) {
                player.cycleRepeat()
                showModeHint(repeatModeTitle(player.repeatMode))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func controlButton(icon: String, size: CGFloat = 20, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(active ? Theme.accent3 : Color.white.opacity(0.85))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private var playButton: some View {
        Button { player.togglePlayPause() } label: {
            ZStack {
                Circle()
                    .fill(Color.white)
                    .frame(width: 66, height: 66)
                    .shadow(color: Theme.accent.opacity(0.55), radius: ambient ? 28 : 20, x: 0, y: 8)
                if player.isLoading {
                    ProgressView().progressViewStyle(.circular).tint(Theme.background)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 26, weight: .heavy))
                        .foregroundStyle(Theme.background)
                        .offset(x: player.isPlaying ? 0 : 3)
                }
            }
            .frame(width: 74, height: 74)
            .contentShape(Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .frame(maxWidth: .infinity)
    }

    private func bottomRow(_ song: Song) -> some View {
        HStack(spacing: 8) {
            Button { library.toggleFavorite(song) } label: {
                Image(systemName: library.isFavorite(song) ? "heart.fill" : "heart")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(library.isFavorite(song) ? Theme.accent2 : Color.white.opacity(0.82))
                    .frame(width: 44, height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel("收藏")

            Button { addToPlaylistSong = song } label: {
                Image(systemName: "text.badge.plus")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(width: 44, height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel("添加到歌单")

            Button {
                withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { showLyrics.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: showLyrics ? "photo" : "quote.bubble")
                    Text(showLyrics ? "封面" : "歌词")
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 13)
                .frame(height: 36)
                .contentShape(Capsule())
            }
            .buttonStyle(PressableButtonStyle())
            .glassSurface(cornerRadius: 18)

            DownloadButton(song: song)

            Button { app.showQueue = true } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.82))
                    .frame(width: 44, height: 42)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableButtonStyle())
            .frame(maxWidth: .infinity)
            .accessibilityLabel("播放队列")
        }
    }
}

struct NowPlayingBackground: View {
    let song: Song?
    var ambient: Bool = false
    var isPlaying: Bool = false

    var body: some View {
        GeometryReader { geometry in
            let w = geometry.size.width
            let h = geometry.size.height
            ZStack {
                Theme.background
                LinearGradient(
                    colors: [Theme.accent.opacity(ambient ? 0.62 : 0.46), Theme.accent2.opacity(ambient ? 0.34 : 0.22), Theme.background],
                    startPoint: .top,
                    endPoint: .bottom
                )
                if let url = song?.coverURL {
                    AsyncImage(url: url) { phase in
                        if case .success(let image) = phase {
                            image
                                .resizable()
                                .scaledToFill()
                                .frame(width: w + 120, height: h + 120)
                                .clipped()
                                .blur(radius: 64, opaque: true)
                                .saturation(ambient ? 1.6 : 1.4)
                                .scaleEffect(ambient ? 1.05 : 1.0)
                                .opacity(ambient ? 0.78 : 0.66)
                        } else {
                            Color.clear
                        }
                    }
                    .frame(width: w, height: h)
                    .clipped()
                }
                Circle()
                    .fill(Theme.accent3.opacity(ambient ? 0.15 : 0.05))
                    .frame(width: min(w, h) * 0.86, height: min(w, h) * 0.86)
                    .blur(radius: 80)
                    .offset(x: ambient ? -90 : -60, y: ambient ? -170 : -120)
                Circle()
                    .fill(Theme.accent2.opacity(ambient ? 0.13 : 0.04))
                    .frame(width: min(w, h) * 0.7, height: min(w, h) * 0.7)
                    .blur(radius: 90)
                    .offset(x: ambient ? 110 : 80, y: ambient ? 190 : 140)
                Color.black.opacity(0.32)
            }
            .frame(width: w, height: h)
            .clipped()
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: song?.id)
    }
}

/// 歌词页独立律动：本地 pulse 状态保证切换到歌词页时也能立即开始呼吸动画
private struct NowPlayingLyricsPanel: View {
    let lyrics: [LyricLine]
    let currentTime: TimeInterval
    let isPlaying: Bool
    let onSeek: (TimeInterval) -> Void

    @State private var pulse = false

    private var currentIndex: Int {
        var result = -1
        for (index, line) in lyrics.enumerated() {
            if line.time <= currentTime + 0.2 { result = index } else { break }
        }
        return result
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(Theme.accent.opacity(pulse ? 0.22 : 0.06))
                .frame(width: 300, height: 300)
                .blur(radius: 70)
                .scaleEffect(pulse ? 1.16 : 0.9)
                .offset(x: pulse ? -46 : -10, y: pulse ? -70 : -20)
            Circle()
                .fill(Theme.accent2.opacity(pulse ? 0.16 : 0.04))
                .frame(width: 260, height: 260)
                .blur(radius: 80)
                .scaleEffect(pulse ? 0.92 : 1.1)
                .offset(x: pulse ? 64 : 20, y: pulse ? 90 : 30)

            if lyrics.isEmpty {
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
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 18) {
                            ForEach(Array(lyrics.enumerated()), id: \.element.id) { index, line in
                                let isCurrent = index == currentIndex
                                Text(line.text)
                                    .font(.system(size: isCurrent ? 21 : 16, weight: isCurrent ? .bold : .medium))
                                    .foregroundStyle(isCurrent ? Color.white : Color.white.opacity(0.42))
                                    .multilineTextAlignment(.center)
                                    .lineLimit(nil)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .center)
                                    .scaleEffect(isCurrent && isPlaying ? (pulse ? 1.06 : 0.98) : 1.0)
                                    .offset(y: isCurrent && isPlaying ? (pulse ? -2 : 2) : 0)
                                    .shadow(
                                        color: isCurrent ? Theme.accent3.opacity(isPlaying ? (pulse ? 0.75 : 0.18) : 0.22) : .clear,
                                        radius: isPlaying ? (pulse ? 20 : 6) : 8
                                    )
                                    .id("lyric-\(line.id)")
                                    .onTapGesture { onSeek(line.time) }
                            }
                        }
                        .padding(.vertical, 28)
                        .padding(.horizontal, 24)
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
                    .onChange(of: currentIndex) { _, newValue in
                        guard lyrics.indices.contains(newValue) else { return }
                        withAnimation(.easeInOut(duration: 0.4)) {
                            proxy.scrollTo("lyric-\(lyrics[newValue].id)", anchor: .center)
                        }
                    }
                    .onAppear {
                        if lyrics.indices.contains(currentIndex) {
                            proxy.scrollTo("lyric-\(lyrics[currentIndex].id)", anchor: .center)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { updatePulse(isPlaying) }
        .onChange(of: isPlaying) { _, playing in updatePulse(playing) }
    }

    private func updatePulse(_ playing: Bool) {
        if playing {
            pulse = false
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        } else {
            withAnimation(.easeInOut(duration: 0.4)) {
                pulse = false
            }
        }
    }
}
