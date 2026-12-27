import Foundation

/// The last track shown on the turntable, kept so the screen is not empty
/// while the app reconnects after a full close.
struct SavedTrack: Codable {
    let uri: String
    let name: String
    let artist: String
    let album: String
    let contextTitle: String
    let contextURI: String
    let duration: Double
    let artworkData: Data?
}

enum LastTrackStore {
    private static let key = "spovinyl.lastTrack.v1"

    static func save(_ track: SavedTrack) {
        guard let data = try? JSONEncoder().encode(track) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func load() -> SavedTrack? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedTrack.self, from: data)
    }

    static func clear() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
