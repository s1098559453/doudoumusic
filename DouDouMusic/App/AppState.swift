import Combine
import Foundation

enum RootTab: Hashable {
    case home
    case charts
    case search
    case library
}

/// 全局 UI 状态 + 持有 LibraryStore / PlayerEngine / DownloadManager
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var selectedTab: RootTab = .home
    @Published var selectedChartID: Int = NetEaseAPI.charts[0].id
    @Published var showNowPlaying = false
    @Published var showSettings = false
    @Published var showQueue = false
    @Published var toast: String?
    @Published var songToAddToPlaylist: Song?

    let library: LibraryStore
    let player: PlayerEngine
    let downloads: DownloadManager

    init() {
        library = LibraryStore()
        player = PlayerEngine()
        downloads = DownloadManager()
    }
}
