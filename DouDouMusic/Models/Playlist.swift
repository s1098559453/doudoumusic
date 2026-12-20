import Foundation

struct UserPlaylist: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var songs: [Song]
    var createdAt: Date
}

struct LibraryPayload: Codable {
    var favorites: [Song] = []
    var playlists: [UserPlaylist] = []
    var recentPlays: [Song] = []
    var searchHistory: [String] = []
}
