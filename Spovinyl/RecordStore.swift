import Combine
import Foundation

/// A record pinned in the crate. Apple Music and Spotify records share the crate.
/// The title and subtitle come from the active service; the cover image is stored unchanged as PNG data.
struct PinnedRecord: Identifiable, Codable, Equatable {
    let id: UUID
    let uri: String
    let kind: String
    var title: String
    var subtitle: String
    var imageData: Data?
    let addedAt: Date
}

/// Pinned records saved in UserDefaults.
final class RecordStore: ObservableObject {
    @Published private(set) var records: [PinnedRecord] = []

    private let key = "spovinyl.pinnedRecords.v1"
    private let defaults: UserDefaults
    private var artworkObserver: NSObjectProtocol?
    private var backfillingURIs = Set<String>()

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
        artworkObserver = NotificationCenter.default.addObserver(
            forName: .appleArtworkLoaded,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self,
                  let info = note.userInfo,
                  let data = info["data"] as? Data else { return }
            var uris: [String] = []
            if let uri = info["uri"] as? String { uris.append(uri) }
            if let albumURI = info["albumURI"] as? String { uris.append(albumURI) }
            self.setArtwork(data, for: uris)
        }
        for record in records {
            backfillAppleCover(for: record)
        }
    }

    deinit {
        if let artworkObserver {
            NotificationCenter.default.removeObserver(artworkObserver)
        }
    }

    func contains(uri: String) -> Bool {
        records.contains { $0.uri == uri }
    }

    /// Adds a pin. Returns false when the URI is already pinned.
    @discardableResult
    func add(
        uri: String,
        kind: String,
        title: String,
        subtitle: String,
        imageData: Data?
    ) -> Bool {
        guard !contains(uri: uri) else { return false }
        let record = PinnedRecord(
            id: UUID(),
            uri: uri,
            kind: kind,
            title: title,
            subtitle: subtitle,
            imageData: imageData,
            addedAt: Date()
        )
        records.insert(record, at: 0)
        save()
        backfillAppleCover(for: record)
        return true
    }

    func remove(_ record: PinnedRecord) {
        records.removeAll { $0.id == record.id }
        save()
    }

    /// Changes the name shown in the crate. The record URI stays the same.
    func rename(_ record: PinnedRecord, to title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = records.firstIndex(where: { $0.id == record.id }) else { return }
        records[index].title = clean
        save()
    }

    private func load() {
        guard let data = defaults.data(forKey: key) else { return }
        records = (try? JSONDecoder().decode([PinnedRecord].self, from: data)) ?? []
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: key)
    }

    /// Fills a missing cover for an Apple Music album in the crate.
    /// The crate shows the cover of an album pinned from radio.
    private func backfillAppleCover(for record: PinnedRecord) {
        guard record.imageData == nil,
              record.uri.hasPrefix("applemusic:album:"),
              !backfillingURIs.contains(record.uri) else { return }
        backfillingURIs.insert(record.uri)
        AppleArtworkFetcher.albumCover(title: record.title, artist: record.subtitle) { [weak self] data in
            guard let self else { return }
            self.backfillingURIs.remove(record.uri)
            guard let data else { return }
            self.setArtwork(data, for: [record.uri])
        }
    }

    /// Stores a loaded cover on pinned records that match the URI and have no cover.
    private func setArtwork(_ data: Data, for uris: [String]) {
        let targets = Set(uris.filter { !$0.isEmpty })
        guard !targets.isEmpty else { return }
        var changed = false
        for index in records.indices where records[index].imageData == nil && targets.contains(records[index].uri) {
            records[index].imageData = data
            changed = true
        }
        if changed {
            save()
        }
    }
}

/// A parsed Spotify link or URI.
struct ParsedRecordLink {
    let uri: String
    let kind: String
    let fallbackTitle: String
}

/// Turns a pasted Spotify link or URI into a Spotify URI.
enum RecordLink {
    private static let supported: Set<String> = [
        "track", "album", "playlist", "artist", "episode", "show"
    ]

    static func parse(_ input: String) -> ParsedRecordLink? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.lowercased().hasPrefix("spotify:") {
            let parts = text.split(separator: ":", omittingEmptySubsequences: true).map(String.init)
            return parse(parts: parts)
        }

        var candidate = text
        if !candidate.lowercased().hasPrefix("http://") && !candidate.lowercased().hasPrefix("https://") {
            candidate = "https://" + candidate
        }
        guard let url = URL(string: candidate),
              let host = url.host?.lowercased(),
              host == "spotify.com" || host.hasSuffix(".spotify.com") else {
            return nil
        }

        var parts = url.pathComponents.filter { $0 != "/" }
        // Links copied from some regions start with /intl-xx/.
        if let first = parts.first, first.lowercased().hasPrefix("intl-") {
            parts.removeFirst()
        }
        guard parts.count >= 2 else { return nil }
        let type = parts[0].lowercased()

        if type == "user", parts.count >= 4, parts[2].lowercased() == "playlist" {
            let uri = "spotify:user:\(parts[1]):playlist:\(parts[3])"
            return ParsedRecordLink(uri: uri, kind: "playlist", fallbackTitle: fallback(for: "playlist"))
        }
        if type == "user", parts.count >= 4, parts[2].lowercased() == "collection" {
            let uri = "spotify:user:\(parts[1]):collection"
            return ParsedRecordLink(uri: uri, kind: "collection", fallbackTitle: fallback(for: "collection"))
        }
        guard supported.contains(type) else { return nil }
        return ParsedRecordLink(
            uri: "spotify:\(type):\(parts[1])",
            kind: type,
            fallbackTitle: fallback(for: type)
        )
    }

    private static func parse(parts: [String]) -> ParsedRecordLink? {
        guard parts.count >= 3, parts[0].lowercased() == "spotify" else { return nil }
        let second = parts[1].lowercased()

        if second == "user", parts.count >= 5, parts[3].lowercased() == "playlist" {
            let uri = "spotify:user:\(parts[2]):playlist:\(parts[4])"
            return ParsedRecordLink(uri: uri, kind: "playlist", fallbackTitle: fallback(for: "playlist"))
        }
        if second == "user", parts.count >= 4, parts[3].lowercased() == "collection" {
            let uri = "spotify:user:\(parts[2]):collection"
            return ParsedRecordLink(uri: uri, kind: "collection", fallbackTitle: fallback(for: "collection"))
        }
        guard supported.contains(second) else { return nil }
        return ParsedRecordLink(
            uri: "spotify:\(second):\(parts[2])",
            kind: second,
            fallbackTitle: fallback(for: second)
        )
    }

    private static func fallback(for kind: String) -> String {
        "Spotify \(label(forKind: kind).lowercased())"
    }

    static func label(forKind kind: String) -> String {
        switch kind {
        case "track":
            return "Track"
        case "album":
            return "Album"
        case "playlist":
            return "Playlist"
        case "artist":
            return "Artist"
        case "episode":
            return "Episode"
        case "show":
            return "Podcast"
        case "collection":
            return "Liked Songs"
        default:
            return "Record"
        }
    }

    static func symbol(forKind kind: String) -> String {
        switch kind {
        case "track":
            return "music.note"
        case "playlist", "collection":
            return "music.note.list"
        case "artist":
            return "person.fill"
        case "episode", "show":
            return "mic.fill"
        default:
            return "opticaldisc"
        }
    }
}
