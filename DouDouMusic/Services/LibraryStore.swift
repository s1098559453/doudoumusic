import Combine
import Foundation

enum AudioQuality: String, Codable, CaseIterable, Identifiable {
    case standard
    case high

    static let defaultsKey = "doudou.quality"

    var id: String { rawValue }
    var title: String { self == .high ? "高品 320K" : "标准 128K" }
    var bitrate: Int { self == .high ? 320000 : 128000 }

    static var current: AudioQuality {
        guard let raw = UserDefaults.standard.string(forKey: defaultsKey),
              let quality = AudioQuality(rawValue: raw) else { return .high }
        return quality
    }
}

/// 收藏 / 歌单 / 最近播放 / 搜索历史的本地持久化
@MainActor
final class LibraryStore: ObservableObject {
    @Published var favorites: [Song] = [] { didSet { save() } }
    @Published var playlists: [UserPlaylist] = [] { didSet { save() } }
    @Published var recentPlays: [Song] = [] { didSet { save() } }
    @Published var searchHistory: [String] = [] { didSet { save() } }
    @Published var quality: AudioQuality = .high {
        didSet { UserDefaults.standard.set(quality.rawValue, forKey: AudioQuality.defaultsKey) }
    }
    @Published var neteaseCookie: String = "" {
        didSet { UserDefaults.standard.set(neteaseCookie, forKey: "doudou.neteaseCookie") }
    }

    private var loading = false

    init() {
        quality = AudioQuality.current
        neteaseCookie = UserDefaults.standard.string(forKey: "doudou.neteaseCookie") ?? ""
        load()
    }

    // MARK: - 持久化

    private static var folderURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("DouDouMusic", isDirectory: true)
    }

    private static var fileURL: URL {
        folderURL.appendingPathComponent("library.json")
    }

    private func load() {
        loading = true
        defer { loading = false }
        guard let data = try? Data(contentsOf: Self.fileURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(LibraryPayload.self, from: data) else { return }
        favorites = payload.favorites
        playlists = payload.playlists
        recentPlays = payload.recentPlays
        searchHistory = payload.searchHistory
    }

    private func save() {
        guard !loading else { return }
        let payload = LibraryPayload(
            favorites: favorites,
            playlists: playlists,
            recentPlays: recentPlays,
            searchHistory: searchHistory
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return }
        try? FileManager.default.createDirectory(at: Self.folderURL, withIntermediateDirectories: true)
        try? data.write(to: Self.fileURL, options: .atomic)
    }

    // MARK: - 收藏

    func isFavorite(_ song: Song) -> Bool {
        favorites.contains { $0.id == song.id }
    }

    func toggleFavorite(_ song: Song) {
        if let index = favorites.firstIndex(where: { $0.id == song.id }) {
            favorites.remove(at: index)
        } else {
            favorites.insert(song, at: 0)
        }
    }

    func clearFavorites() {
        favorites = []
    }

    // MARK: - 最近播放

    func recordPlay(_ song: Song) {
        recentPlays.removeAll { $0.id == song.id }
        recentPlays.insert(song, at: 0)
        if recentPlays.count > 100 {
            recentPlays = Array(recentPlays.prefix(100))
        }
    }

    func clearRecent() {
        recentPlays = []
    }

    // MARK: - 搜索历史

    func addSearchHistory(_ term: String) {
        let value = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        searchHistory.removeAll { $0 == value }
        searchHistory.insert(value, at: 0)
        if searchHistory.count > 12 {
            searchHistory = Array(searchHistory.prefix(12))
        }
    }

    func clearSearchHistory() {
        searchHistory = []
    }

    // MARK: - 歌单

    @discardableResult
    func createPlaylist(name: String) -> UUID {
        let playlist = UserPlaylist(id: UUID(), name: name, songs: [], createdAt: Date())
        playlists.insert(playlist, at: 0)
        return playlist.id
    }

    func contains(_ song: Song, in playlistID: UUID) -> Bool {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return false }
        return playlists[index].songs.contains { $0.id == song.id }
    }

    func add(_ song: Song, to playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }),
              !contains(song, in: playlistID) else { return }
        playlists[index].songs.append(song)
    }

    func remove(_ song: Song, from playlistID: UUID) {
        guard let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].songs.removeAll { $0.id == song.id }
    }

    func rename(_ playlistID: UUID, to name: String) {
        let value = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              let index = playlists.firstIndex(where: { $0.id == playlistID }) else { return }
        playlists[index].name = value
    }

    func delete(_ playlistID: UUID) {
        playlists.removeAll { $0.id == playlistID }
    }
}
