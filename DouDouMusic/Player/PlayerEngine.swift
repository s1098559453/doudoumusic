import AVFoundation
import Combine
import Foundation
import MediaPlayer
import UIKit

enum RepeatMode: String {
    case off
    case all
    case one

    var symbol: String {
        switch self {
        case .off, .all: return "repeat"
        case .one: return "repeat.1"
        }
    }
}

/// AVPlayer 封装：解析直链、播放队列、随机/循环、歌词、锁屏控制、后台播放
@MainActor
final class PlayerEngine: NSObject, ObservableObject {
    @Published private(set) var current: Song?
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoading = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published private(set) var queue: [Song] = []
    @Published private(set) var queueIndex = -1
    @Published private(set) var lyrics: [LyricLine] = []
    @Published var isShuffled = false
    @Published var repeatMode: RepeatMode = .all
    @Published var notice: String?

    var progress: Double {
        guard duration > 0 else { return 0 }
        return max(0, min(1, currentTime / duration))
    }

    private let player = AVPlayer()
    private let resolver = MusicResolver()
    private var timeObserver: Any?
    private var timeControlObservation: NSKeyValueObservation?
    private var itemStatusObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var interruptionObserver: NSObjectProtocol?
    private var activeObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    private var loadTask: Task<Void, Never>?
    private var lyricsTask: Task<Void, Never>?
    private var noticeTask: Task<Void, Never>?
    private var shuffleOrder: [Int] = []
    private var consecutiveFailures = 0
    private var nowPlayingInfo: [String: Any]?
    private var artworkForNowPlaying: MPMediaItemArtwork?
    private var lastNowPlayingTick: TimeInterval?
    private var currentStreamURL: URL?

    override init() {
        super.init()
        configureAudioSession()
        configureRemoteCommands()
        observePlayer()
        UIApplication.shared.beginReceivingRemoteControlEvents()
        activeObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.updateNowPlaying() }
        }
    }

    // MARK: - 对外控制

    func play(_ song: Song, in list: [Song]? = nil) {
        let newQueue: [Song]
        if let list, !list.isEmpty {
            newQueue = list
        } else {
            newQueue = [song]
        }
        queue = newQueue
        queueIndex = newQueue.firstIndex(where: { $0.id == song.id }) ?? 0
        consecutiveFailures = 0
        if isShuffled { rebuildShuffleOrder() }
        loadCurrent(autoPlay: true)
    }

    func togglePlayPause() {
        guard current != nil else { return }
        if player.timeControlStatus == .playing {
            player.pause()
        } else if player.currentItem == nil {
            loadCurrent(autoPlay: true)
        } else {
            beginPlayback()
        }
    }

    func resume() {
        guard current != nil else { return }
        if player.currentItem == nil {
            loadCurrent(autoPlay: true)
        } else {
            beginPlayback()
        }
    }

    /// 每次起播前激活播放音频会话，确保锁屏 / 灵动岛的「系统正在播放」通道处于活跃状态
    private func beginPlayback() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [])
        try? session.setActive(true, options: [])
        player.play()
    }

    func pause() {
        player.pause()
    }

    func next(auto: Bool = false) {
        guard !queue.isEmpty else { return }
        if isShuffled && shuffleOrder.count == queue.count {
            if let position = shuffleOrder.firstIndex(of: queueIndex), position + 1 < shuffleOrder.count {
                queueIndex = shuffleOrder[position + 1]
            } else if repeatMode == .all || auto {
                rebuildShuffleOrder(puttingCurrentFirst: false)
                queueIndex = shuffleOrder.first ?? 0
            } else {
                stopAtEnd()
                return
            }
        } else {
            if queueIndex + 1 < queue.count {
                queueIndex += 1
            } else if repeatMode == .all {
                queueIndex = 0
            } else {
                stopAtEnd()
                return
            }
        }
        loadCurrent(autoPlay: true)
    }

    func previous() {
        guard !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(toTime: 0)
            return
        }
        if isShuffled && shuffleOrder.count == queue.count {
            if let position = shuffleOrder.firstIndex(of: queueIndex), position > 0 {
                queueIndex = shuffleOrder[position - 1]
            } else if repeatMode == .all {
                queueIndex = shuffleOrder.last ?? queueIndex
            } else {
                seek(toTime: 0)
                return
            }
        } else {
            if queueIndex > 0 {
                queueIndex -= 1
            } else if repeatMode == .all {
                queueIndex = queue.count - 1
            } else {
                seek(toTime: 0)
                return
            }
        }
        loadCurrent(autoPlay: true)
    }

    func jump(to index: Int) {
        guard queue.indices.contains(index) else { return }
        queueIndex = index
        if isShuffled { rebuildShuffleOrder() }
        loadCurrent(autoPlay: true)
    }

    func toggleShuffle() {
        isShuffled.toggle()
        if isShuffled { rebuildShuffleOrder() }
    }

    func cycleRepeat() {
        switch repeatMode {
        case .off: repeatMode = .all
        case .all: repeatMode = .one
        case .one: repeatMode = .off
        }
    }

    func seek(to ratio: Double) {
        let total = duration > 0 ? duration : (current?.duration ?? 0)
        guard total > 0 else { return }
        seek(toTime: max(0, min(total, total * ratio)))
    }

    func seek(toTime time: TimeInterval) {
        guard current != nil else { return }
        let clamped = max(0, time)
        player.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = clamped
        updateNowPlaying()
    }

    // MARK: - 加载

    private func loadCurrent(autoPlay: Bool) {
        guard queue.indices.contains(queueIndex) else { return }
        let song = queue[queueIndex]
        loadTask?.cancel()
        lyricsTask?.cancel()
        player.pause()
        player.replaceCurrentItem(with: nil)
        itemStatusObservation?.invalidate()
        itemStatusObservation = nil
        artworkForNowPlaying = nil
        lastNowPlayingTick = nil
        current = song
        isLoading = true
        isPlaying = false
        currentTime = 0
        duration = song.duration
        lyrics = []
        updateNowPlaying()

        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let stream = try await self.resolver.resolve(song: song)
                guard !Task.isCancelled, self.current?.id == song.id else { return }
                self.startPlayback(song: song, stream: stream, autoPlay: autoPlay)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.current?.id == song.id else { return }
                self.handleFailure(song: song)
            }
        }
    }

    private func startPlayback(song: Song, stream: ResolvedStream, autoPlay: Bool) {
        let url = stream.url
        let item = AVPlayerItem(url: url)
        currentStreamURL = url
        item.preferredForwardBufferDuration = 8
        itemStatusObservation?.invalidate()
        itemStatusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            if item.status == .failed {
                Task { @MainActor in self?.handleItemFailure() }
            }
        }
        player.replaceCurrentItem(with: item)
        currentTime = 0
        duration = song.duration
        isLoading = false
        if autoPlay {
            beginPlayback()
            isPlaying = true
        }
        updateNowPlaying()
        // 起播后稍后再声明一次，确保音频会话已激活后再被系统识别为 Now Playing 归属应用
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard let self, self.current?.id == song.id else { return }
            self.updateNowPlaying()
        }
        loadLyrics(for: song)
        // 后台补一个魔数探测：直链若是 11 秒试听片段（酷我 VIP 曲只有 ~181KB），直接报错让播放器跳到下一首
        let streamURL = url
        let songID = song.id
        Task { [weak self] in
            guard let self else { return }
            let isFull = await Self.looksLikeFullTrack(streamURL, expectedDuration: song.duration)
            guard !isFull, self.current?.id == songID else { return }
            self.handleFailure(song: song)
        }
    }

    /// 读取前 1KB 确认是音频流；取到 Content-Range 时再核对体积。判定不了就放行。
    private static func looksLikeFullTrack(_ url: URL, expectedDuration: TimeInterval) async -> Bool {
        guard expectedDuration > 30 else { return true }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10
        request.setValue("bytes=0-1023", forHTTPHeaderField: "Range")
        request.setValue(HTTPClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse else { return true }
        let head = [UInt8](data.prefix(4))
        let isMPEG = head.count >= 2 && head[0] == 0xFF && (head[1] & 0xE0) == 0xE0
        let isID3 = head.count >= 3 && head[0] == 0x49 && head[1] == 0x44 && head[2] == 0x33
        let isFMP4 = head.count >= 4 && head[0] == 0x66 && head[1] == 0x74 && head[2] == 0x79 && head[3] == 0x70
        guard isMPEG || isID3 || isFMP4 else { return true }
        if let range = http.value(forHTTPHeaderField: "Content-Range"),
           let totalPart = range.split(separator: "/").last,
           let total = Double(totalPart) {
            return total >= expectedDuration * 8_000
        }
        return true
    }

    private func handleItemFailure() {
        guard let song = current else { return }
        handleFailure(song: song)
    }

    private func handleFailure(song: Song) {
        guard current?.id == song.id else { return }
        consecutiveFailures += 1
        if queue.count > 1 && consecutiveFailures < queue.count {
            postNotice("《\(song.title)》暂无原版完整音源，自动播放下一首")
            skipToNextAfterFailure()
            return
        }
        isLoading = false
        isPlaying = false
        player.pause()
        updateNowPlaying()
        postNotice("《\(song.title)》暂无原版完整音源，已暂停播放")
        consecutiveFailures = 0
    }

    /// 当前歌曲解析或播放失败时跳到队列下一首（循环回绕，最多尝试完整个队列）
    private func skipToNextAfterFailure() {
        guard queue.count > 1 else { return }
        if isShuffled && shuffleOrder.count == queue.count {
            if let position = shuffleOrder.firstIndex(of: queueIndex), position + 1 < shuffleOrder.count {
                queueIndex = shuffleOrder[position + 1]
            } else {
                rebuildShuffleOrder(puttingCurrentFirst: false)
                queueIndex = shuffleOrder.first ?? 0
            }
        } else {
            queueIndex = (queueIndex + 1) % queue.count
        }
        loadCurrent(autoPlay: true)
    }

    private func stopAtEnd() {
        player.pause()
        player.seek(to: .zero)
        currentTime = 0
        isPlaying = false
        isLoading = false
        updateNowPlaying()
    }

    private func rebuildShuffleOrder(puttingCurrentFirst: Bool = true) {
        var indices = queue.indices.shuffled()
        if puttingCurrentFirst, let position = indices.firstIndex(of: queueIndex) {
            indices.remove(at: position)
            indices.insert(queueIndex, at: 0)
        }
        shuffleOrder = indices
    }

    // MARK: - 歌词

    private func loadLyrics(for song: Song) {
        lyricsTask?.cancel()
        lyricsTask = Task { [weak self] in
            guard let self else { return }
            var lyricID: String?
            if song.source == .netease {
                lyricID = song.sourceId
            } else if let matches = try? await NetEaseAPI.search("\(song.title) \(song.artist)", limit: 1) {
                lyricID = matches.first?.sourceId
            }
            guard let lyricID, let raw = try? await NetEaseAPI.lyric(id: lyricID) else { return }
            let parsed = LyricsParser.parse(raw)
            guard !Task.isCancelled, self.current?.id == song.id else { return }
            self.lyrics = parsed
        }
    }

    // MARK: - 通知与定时观察

    private func observePlayer() {
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let seconds = time.seconds
            Task { @MainActor in self?.handleTick(seconds: seconds) }
        }

        timeControlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] player, _ in
            let status = player.timeControlStatus
            Task { @MainActor in self?.handleTimeControlChange(status) }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let item = note.object as? AVPlayerItem
            Task { @MainActor in self?.handlePlaybackEnded(item: item) }
        }
    }

    private func handleTick(seconds: Double) {
        currentTime = seconds.isFinite ? max(0, seconds) : 0
        if let itemDuration = player.currentItem?.duration.seconds, itemDuration.isFinite, itemDuration > 0 {
            duration = itemDuration
        }
        // 每秒把当前播放进度回写给系统 Now Playing 会话，保持锁屏 / 灵动岛进度准确并持续声明归属应用
        guard isPlaying else { return }
        if let last = lastNowPlayingTick, abs(currentTime - last) < 1 { return }
        lastNowPlayingTick = currentTime
        refreshNowPlayingProgress()
    }

    private func refreshNowPlayingProgress() {
        let center = MPNowPlayingInfoCenter.default()
        guard current != nil, var info = nowPlayingInfo else { return }
        UIApplication.shared.beginReceivingRemoteControlEvents()
        try? AVAudioSession.sharedInstance().setActive(true)
        let total = duration > 0 ? duration : (current?.duration ?? 0)
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = currentTime
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? 1.0 : 0.0
        info[MPMediaItemPropertyPlaybackDuration] = total
        info[MPNowPlayingInfoPropertyCurrentPlaybackDate] = Date()
        nowPlayingInfo = info
        let state: MPNowPlayingPlaybackState = isPlaying ? .playing : .paused
        center.playbackState = state
        center.nowPlayingInfo = info
        center.playbackState = state
    }

    private func handleTimeControlChange(_ status: AVPlayer.TimeControlStatus) {
        switch status {
        case .playing:
            consecutiveFailures = 0
            isPlaying = true
            updateNowPlaying()
        case .paused:
            isPlaying = false
            updateNowPlaying()
        case .waitingToPlayAtSpecifiedRate:
            isPlaying = false
        @unknown default:
            break
        }
    }

    private func handlePlaybackEnded(item: AVPlayerItem?) {
        guard let item, item === player.currentItem else { return }
        if repeatMode == .one {
            player.seek(to: .zero)
            beginPlayback()
            isPlaying = true
            updateNowPlaying()
        } else {
            next(auto: true)
        }
    }

    // MARK: - 音频会话 / 远程控制 / 锁屏信息

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            // 音频会话配置失败不阻塞播放
        }
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: session,
            queue: .main
        ) { [weak self] note in
            guard let info = note.userInfo,
                  let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: rawType) else { return }
            let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions).contains(.shouldResume)
            Task { @MainActor in self?.handleInterruption(type: type, shouldResume: shouldResume) }
        }
    }

    private func handleInterruption(type: AVAudioSession.InterruptionType, shouldResume: Bool) {
        switch type {
        case .began:
            isPlaying = false
        case .ended:
            if shouldResume, current != nil {
                beginPlayback()
            }
        @unknown default:
            break
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        center.togglePlayPauseCommand.isEnabled = true
        center.nextTrackCommand.isEnabled = true
        center.previousTrackCommand.isEnabled = true
        center.changePlaybackPositionCommand.isEnabled = true

        _ = center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        _ = center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        _ = center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        _ = center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.next() }
            return .success
        }
        _ = center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.previous() }
            return .success
        }
        _ = center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let positionEvent = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            let time = positionEvent.positionTime
            Task { @MainActor in self?.seek(toTime: time) }
            return .success
        }
    }

    private func updateNowPlaying() {
        let center = MPNowPlayingInfoCenter.default()
        UIApplication.shared.beginReceivingRemoteControlEvents()
        guard let song = current else {
            artworkForNowPlaying = nil
            nowPlayingInfo = nil
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        let totalDuration = duration > 0 ? duration : song.duration
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.title,
            MPMediaItemPropertyArtist: song.artist,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPMediaItemPropertyPlaybackDuration: totalDuration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
            MPNowPlayingInfoPropertyIsLiveStream: false,
            MPNowPlayingInfoPropertyExternalContentIdentifier: song.id,
            MPNowPlayingInfoPropertyPlaybackQueueIndex: max(queueIndex, 0),
            MPNowPlayingInfoPropertyPlaybackQueueCount: max(queue.count, 1),
        ]
        if let currentStreamURL {
            info[MPNowPlayingInfoPropertyAssetURL] = currentStreamURL
        }
        info[MPNowPlayingInfoPropertyCurrentPlaybackDate] = Date()
        if let artworkForNowPlaying {
            info[MPMediaItemPropertyArtwork] = artworkForNowPlaying
        }
        nowPlayingInfo = info
        let state: MPNowPlayingPlaybackState = isPlaying ? .playing : .paused
        center.playbackState = state
        center.nowPlayingInfo = info
        // 只走系统「正在播放」通道：锁屏卡片 / 灵动岛由系统统一渲染，不再额外挂实时活动
        center.playbackState = state

        guard let coverURL = song.coverURL else { return }
        let songID = song.id
        Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: coverURL),
                  let image = UIImage(data: data) else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            guard let self, self.current?.id == songID else { return }
            self.artworkForNowPlaying = artwork
            var updated = self.nowPlayingInfo ?? info
            updated[MPMediaItemPropertyArtwork] = artwork
            self.nowPlayingInfo = updated
            MPNowPlayingInfoCenter.default().nowPlayingInfo = updated
        }
    }

    // MARK: - Toast

    private func postNotice(_ text: String) {
        notice = text
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            self?.notice = nil
        }
    }
}
