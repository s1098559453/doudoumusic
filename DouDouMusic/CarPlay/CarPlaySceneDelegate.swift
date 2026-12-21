import CarPlay
import UIKit

/// CarPlay 车载场景：使用系统 CarPlay 模板展示收藏 / 最近播放 / 我的歌单，点歌后进入系统 Now Playing 页面
@MainActor
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    private var interfaceController: CPInterfaceController?

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        interfaceController.setRootTemplate(makeRootTemplate(), animated: true, completion: nil)
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        self.interfaceController = nil
    }

    private func makeRootTemplate() -> CPListTemplate {
        let state = AppState.shared
        let player = state.player
        let library = state.library
        var sections: [CPListSection] = []

        // 顶部：正在播放 / 打开播放页
        let nowTitle: String
        let nowDetail: String
        if let current = player.current {
            nowTitle = "正在播放：\(current.title)"
            nowDetail = current.artist
        } else {
            nowTitle = "打开播放页"
            nowDetail = "从下方列表选择歌曲"
        }
        let nowItem = CPListItem(text: nowTitle, detailText: nowDetail)
        nowItem.handler = { [weak self] _, completion in
            Task { @MainActor in self?.showNowPlaying() }
            completion()
        }
        sections.append(CPListSection(items: [nowItem]))

        // 我的收藏
        let favorites = Array(library.favorites.prefix(20))
        if !favorites.isEmpty {
            let items = favorites.map { song in
                let item = CPListItem(text: song.title, detailText: song.artist)
                item.handler = { [weak self] _, completion in
                    Task { @MainActor in
                        AppState.shared.player.play(song, in: favorites)
                        self?.showNowPlaying()
                    }
                    completion()
                }
                return item
            }
            sections.append(CPListSection(items: items, header: "我的收藏", sectionIndexTitle: nil))
        }

        // 最近播放
        let recent = Array(library.recentPlays.prefix(20))
        if !recent.isEmpty {
            let items = recent.map { song in
                let item = CPListItem(text: song.title, detailText: song.artist)
                item.handler = { [weak self] _, completion in
                    Task { @MainActor in
                        AppState.shared.player.play(song, in: recent)
                        self?.showNowPlaying()
                    }
                    completion()
                }
                return item
            }
            sections.append(CPListSection(items: items, header: "最近播放", sectionIndexTitle: nil))
        }

        // 我的歌单
        if !library.playlists.isEmpty {
            let items = library.playlists.prefix(12).map { playlist -> CPListItem in
                let item = CPListItem(text: playlist.name, detailText: "\(playlist.songs.count) 首")
                item.handler = { [weak self] _, completion in
                    Task { @MainActor in self?.pushPlaylist(playlist) }
                    completion()
                }
                return item
            }
            sections.append(CPListSection(items: items, header: "我的歌单", sectionIndexTitle: nil))
        }

        if sections.count == 1 {
            let hint = CPListItem(text: "还没有收藏或最近播放", detailText: "在手机上收藏歌曲后这里会出现")
            sections.append(CPListSection(items: [hint]))
        }

        return CPListTemplate(title: "豆豆音乐", sections: sections)
    }

    private func pushPlaylist(_ playlist: UserPlaylist) {
        guard let interfaceController else { return }
        if playlist.songs.isEmpty {
            let empty = CPListTemplate(
                title: playlist.name,
                sections: [CPListSection(items: [CPListItem(text: "歌单还是空的", detailText: nil)])]
            )
            interfaceController.pushTemplate(empty, animated: true, completion: nil)
            return
        }
        let items = playlist.songs.prefix(50).map { song in
            let item = CPListItem(text: song.title, detailText: song.artist)
            item.handler = { [weak self] _, completion in
                Task { @MainActor in
                    AppState.shared.player.play(song, in: playlist.songs)
                    self?.showNowPlaying()
                }
                completion()
            }
            return item
        }
        let template = CPListTemplate(title: playlist.name, sections: [CPListSection(items: items)])
        interfaceController.pushTemplate(template, animated: true, completion: nil)
    }

    private func showNowPlaying() {
        guard let interfaceController else { return }
        interfaceController.pushTemplate(CPNowPlayingTemplate.shared, animated: true, completion: nil)
    }
}
