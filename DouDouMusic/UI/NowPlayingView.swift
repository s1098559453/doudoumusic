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
                    } else if dx < -90, abs(dx) > abs(dy) * 1.5 {
                        player.next()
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
            lyricsPanel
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

    private var currentLyricIndex: Int {
        var result = -1
        for (index, line) in player.lyrics.enumerated() {
            if line.time <= player.currentTime + 0.2 { result = index } else { break }
        }
        return result
    }

    @ViewBuilder
    private var lyricsPanel: some View {
        if player.lyrics.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "text.quote").font(.title).foregroundStyle(.white.opacity(0.35))
                Text("暂无歌词").font(.subheadline).foregroundStyle(.white.opacity(0.5))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 18) {
                        ForEach(Array(player.lyrics.enumerated()), id: \.element.id) { index, line in
                            Text(line.text)
                                .font(.system(size: index == currentLyricIndex ? 21 : 16, weight: index == currentLyricIndex ? .bold : .medium))
                                .foregroundStyle(index == currentLyricIndex ? Color.white : Color.white.opacity(0.42))
                                .multilineTextAlignment(.center)
                                .lineLimit(nil)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .id("lyric-\(line.id)")
                                .scaleEffect(index == currentLyricIndex ? (ambient ? 1.035 : 0.995) : 1.0)
                                .shadow(color: index == currentLyricIndex ? Theme.accent3.opacity(ambient ? 0.5 : 0.14) : .clear, radius: ambient ? 16 : 6)
                                .onTapGesture { player.seek(toTime: line.time) }
                        }
                    }
                    .padding(.vertical, 28)
                    .padding(.horizontal, 24)
                    .frame(maxWidth: .infinity)
                }
                .mask {
                    LinearGradient(
                        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12), .init(color: .black, location: 0.88), .init(color: .clear, location: 1)],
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
            controlButton(icon: "shuffle", active: player.isShuffled) { player.toggleShuffle() }
            controlButton(icon: "backward.fill", size: 25) { player.previous() }
            playButton
            controlButton(icon: "forward.fill", size: 25) { player.next() }
            controlButton(icon: player.repeatMode.symbol, active: player.repeatMode != .off) { player.cycleRepeat() }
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
