import Combine
import Foundation
import MediaPlayer
import UIKit

/// An album or playlist from the user's Apple Music library that can be pinned in the crate.
struct AppleLibraryItem: Identifiable, Equatable {
    let id: String
    let uri: String
    let kind: String
    let title: String
    let subtitle: String
    let imageData: Data?
}

struct AppleLibraryContents {
    let playlists: [AppleLibraryItem]
    let albums: [AppleLibraryItem]

    var isEmpty: Bool { playlists.isEmpty && albums.isEmpty }
}

/// Reads albums and playlists from the user's Apple Music library.
/// This uses the Media Player library, so no Apple Developer key is needed.
enum AppleLibrary {
    static func load() -> AppleLibraryContents {
        var playlists: [AppleLibraryItem] = []
        if let collections = MPMediaQuery.playlists().collections {
            for case let playlist as MPMediaPlaylist in collections {
                let songs = playlist.items
                guard !songs.isEmpty else { continue }
                let title = cleanText(playlist.name) ?? "Playlist"
                let uri = "applemusic:playlist:\(playlist.persistentID)"
                let subtitle = songs.count == 1 ? "1 song" : "\(songs.count) songs"
                playlists.append(
                    AppleLibraryItem(
                        id: uri,
                        uri: uri,
                        kind: "playlist",
                        title: title,
                        subtitle: subtitle,
                        imageData: artworkData(for: songs.first?.artwork)
                    )
                )
            }
        }

        var albums: [AppleLibraryItem] = []
        if let collections = MPMediaQuery.albums().collections {
            for collection in collections {
                guard let item = collection.representativeItem else { continue }
                let title = cleanText(item.albumTitle) ?? cleanText(item.title) ?? "Album"
                let subtitle = cleanText(item.albumArtist) ?? cleanText(item.artist) ?? ""
                let uri = "applemusic:album:\(item.albumPersistentID)"
                albums.append(
                    AppleLibraryItem(
                        id: uri,
                        uri: uri,
                        kind: "album",
                        title: title,
                        subtitle: subtitle,
                        imageData: artworkData(for: item.artwork)
                    )
                )
            }
        }

        let sortedPlaylists = playlists.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
        let sortedAlbums = albums.sorted {
            $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
        return AppleLibraryContents(playlists: sortedPlaylists, albums: sortedAlbums)
    }
}

private func cleanText(_ value: String?) -> String? {
    guard let value else { return nil }
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? nil : trimmed
}

private func artworkData(for artwork: MPMediaItemArtwork?, size: CGFloat = 400) -> Data? {
    guard let artwork else { return nil }
    guard let image = artwork.image(at: CGSize(width: size, height: size)) else { return nil }
    return image.pngData()
}

/// Controls the system Music app with the Media Player library.
/// Audio plays in the official Music app; this object sends commands and shows the state.
/// No Apple Developer key or sign-in is needed for music already in the user's library.
final class AppleMusicController: NSObject, ObservableObject {
    @Published private(set) var state: PlayerConnectionState = .disconnected
    @Published private(set) var trackURI = ""
    @Published private(set) var trackName = ""
    @Published private(set) var artistName = ""
    @Published private(set) var albumName = ""
    @Published private(set) var contextTitle = ""
    @Published private(set) var contextURI = ""
    @Published private(set) var duration: Double = 0
    @Published private(set) var artwork: UIImage?

    @Published private(set) var position: Double = 0
    @Published private(set) var positionDate = Date()
    @Published private(set) var isPaused = true

    @Published private(set) var canSeek = true
    @Published private(set) var canSkipNext = true
    @Published private(set) var canSkipPrevious = true
    @Published private(set) var canToggleShuffle = true
    @Published private(set) var canRepeat = true

    @Published private(set) var isShuffling = false
    @Published private(set) var repeatState: PlayerRepeatState = .off

    @Published private(set) var errorMessage: String?

    var hasSavedToken: Bool { false }
    var needsReauthorization: Bool { false }
    var isAppSignIn: Bool { false }
    var isSaved: Bool { false }
    var isUpdatingSaved: Bool { false }
    var canPlayOnDemand: Bool? { nil }
    var likeNote: String? { nil }

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var isMonitoring = false
    private var observers: [NSObjectProtocol] = []
    private var refreshTimer: Timer?
    private var artworkKey = ""

    override init() {
        super.init()
        restoreLastTrack()
    }

    deinit {
        refreshTimer?.invalidate()
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isConfigured: Bool { true }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { !trackURI.isEmpty && !trackName.isEmpty }
    /// The Media Player library cannot add songs to the library. The heart stays off.
    var canLike: Bool { false }
    var canConnect: Bool { state != .authorizing && state != .connected }

    // MARK: - Connection

    /// Asks for Apple Music library access if needed, then connects to the Music app.
    func connect() {
        guard state != .authorizing else { return }
        errorMessage = nil
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized:
            becomeConnected()
        case .notDetermined:
            state = .authorizing
            Task { @MainActor [weak self] in
                let status = await MPMediaLibrary.requestAuthorization()
                guard let self else { return }
                switch status {
                case .authorized:
                    self.becomeConnected()
                case .denied, .restricted:
                    self.state = .failed("Allow Spovinyl to use Apple Music in Settings > Privacy & Security > Media & Apple Music.")
                default:
                    self.state = .failed("Apple Music access was not allowed.")
                }
            }
        case .denied, .restricted:
            state = .failed("Allow Spovinyl to use Apple Music in Settings > Privacy & Security > Media & Apple Music.")
        @unknown default:
            state = .failed("Apple Music access is not available on this device.")
        }
    }

    func connectOrReconnect() {
        guard state != .connected else { return }
        connect()
    }

    private func becomeConnected() {
        errorMessage = nil
        state = .connected
        // Read the Music app state after SwiftUI has finished its update.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            self.startMonitoring()
            self.applyPlayerState(forceTrackUpdate: true)
        }
    }

    /// Called on launch and when the app returns to the foreground.
    func handleForeground() {
        guard MPMediaLibrary.authorizationStatus() == .authorized else { return }
        if state != .connected {
            becomeConnected()
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.state == .connected else { return }
                self.startMonitoring()
                self.applyPlayerState(forceTrackUpdate: false)
            }
        }
    }

    /// Stops watching the Music app. Music keeps playing in the Music app.
    func disconnect() {
        stopMonitoring()
        if state == .connected {
            state = .disconnected
        }
    }

    func forgetSavedToken() {
        stopMonitoring()
        state = .disconnected
        clearCurrentTrack()
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        if !isMonitoring {
            player.beginGeneratingPlaybackNotifications()
            let center = NotificationCenter.default
            observers.append(
                center.addObserver(
                    forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
                    object: player,
                    queue: .main
                ) { [weak self] _ in
                    self?.applyPlayerState(forceTrackUpdate: true)
                }
            )
            observers.append(
                center.addObserver(
                    forName: .MPMusicPlayerControllerPlaybackStateDidChange,
                    object: player,
                    queue: .main
                ) { [weak self] _ in
                    self?.applyPlayerState(forceTrackUpdate: false)
                }
            )
            isMonitoring = true
        }

        refreshTimer?.invalidate()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.applyPlayerState(forceTrackUpdate: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    private func stopMonitoring() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        guard isMonitoring else { return }
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers.removeAll()
        player.endGeneratingPlaybackNotifications()
        isMonitoring = false
    }

    /// Copies the Music app state into the published values.
    /// Text and artwork come unmodified from the user's music library.
    private func applyPlayerState(forceTrackUpdate: Bool = false) {
        guard state == .connected else { return }
        let now = Date()
        guard let item = player.nowPlayingItem else {
            if !trackURI.isEmpty {
                clearCurrentTrack()
            }
            return
        }

        let uri = "applemusic:track:\(item.persistentID)"
        let changed = forceTrackUpdate || uri != trackURI
        if changed {
            trackURI = uri
            trackName = item.title ?? ""
            artistName = item.artist ?? ""
            albumName = item.albumTitle ?? ""
            duration = item.playbackDuration
            reconcileContext(for: item)
            if artworkKey != uri {
                artworkKey = uri
                artwork = item.artwork?.image(at: CGSize(width: 600, height: 600))
            }
            persistLastTrack()
        } else if duration <= 0 {
            duration = item.playbackDuration
        }

        let playing = player.playbackState == .playing
        isPaused = !playing
        position = player.currentPlaybackTime
        positionDate = now
        isShuffling = player.shuffleMode == .songs || player.shuffleMode == .albums
        switch player.repeatMode {
        case .one:
            repeatState = .one
        case .all:
            repeatState = .all
        default:
            repeatState = .off
        }
        canSeek = true
        canSkipNext = true
        canSkipPrevious = true
        canToggleShuffle = true
        canRepeat = true
        if playing {
            errorMessage = nil
        }
    }

    /// Keeps the crate "now playing" marker correct when the album changes.
    private func reconcileContext(for item: MPMediaItem) {
        if contextURI.hasPrefix("applemusic:album:") {
            let albumURI = "applemusic:album:\(item.albumPersistentID)"
            if contextURI != albumURI {
                contextURI = ""
                contextTitle = ""
            }
        } else if contextURI.hasPrefix("applemusic:track:") {
            if contextURI != trackURI {
                contextURI = ""
                contextTitle = ""
            }
        }
    }

    // MARK: - Commands

    func togglePlayPause() {
        guard state == .connected, hasTrack else { return }
        if isPaused {
            player.play()
            positionDate = Date()
            isPaused = false
        } else {
            let now = Date()
            position = livePosition(at: now)
            positionDate = now
            player.pause()
            isPaused = true
        }
        errorMessage = nil
    }

    func skipToNext() {
        guard state == .connected, canSkipNext, hasTrack else { return }
        player.skipToNextItem()
    }

    func skipToPrevious() {
        guard state == .connected, canSkipPrevious, hasTrack else { return }
        player.skipToPreviousItem()
    }

    func seek(to seconds: Double) {
        guard state == .connected, canSeek, hasTrack else { return }
        let upper = duration > 0 ? duration : max(seconds, 0)
        let clamped = min(max(seconds, 0), upper)
        player.currentPlaybackTime = clamped
        position = clamped
        positionDate = Date()
    }

    func toggleShuffle() {
        guard state == .connected, hasTrack else { return }
        let newValue = !isShuffling
        player.shuffleMode = newValue ? .songs : .off
        isShuffling = newValue
    }

    func cycleRepeat() {
        guard state == .connected, hasTrack else { return }
        switch repeatState {
        case .off:
            player.repeatMode = MPMusicRepeatMode.all
            repeatState = .all
        case .all:
            player.repeatMode = MPMusicRepeatMode.one
            repeatState = .one
        case .one:
            player.repeatMode = MPMusicRepeatMode.none
            repeatState = .off
        }
    }

    /// Apple's library access here is read-only, so the like button is disabled.
    func toggleSaved() {}

    /// Plays an Apple Music library record in the Music app.
    /// URIs look like `applemusic:album:<id>`, `applemusic:playlist:<id>`, or `applemusic:track:<id>`.
    func play(uri: String, completion: @escaping (Bool) -> Void) {
        guard state == .connected else {
            completion(false)
            return
        }
        guard let request = Self.parseURI(uri) else {
            errorMessage = "This record link is not valid for Apple Music."
            completion(false)
            return
        }
        guard let collection = findCollection(for: request) else {
            errorMessage = "This record is not in your Apple Music library anymore."
            completion(false)
            return
        }

        let title: String
        switch request.kind {
        case "album":
            title = cleanText(collection.representativeItem?.albumTitle)
                ?? cleanText(collection.representativeItem?.title)
                ?? ""
        case "playlist":
            title = cleanText((collection as? MPMediaPlaylist)?.name) ?? ""
        default:
            title = cleanText(collection.representativeItem?.title) ?? ""
        }

        errorMessage = nil
        contextURI = uri
        contextTitle = title
        player.setQueue(with: collection)
        player.play()
        position = 0
        positionDate = Date()
        isPaused = false

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.applyPlayerState(forceTrackUpdate: true)
        }
        completion(true)
    }

    private struct RecordRequest {
        let kind: String
        let id: UInt64
    }

    private static func parseURI(_ uri: String) -> RecordRequest? {
        let parts = uri.split(separator: ":").map(String.init)
        guard parts.count == 3, parts[0] == "applemusic" else { return nil }
        guard let id = UInt64(parts[2]) else { return nil }
        let kind = parts[1]
        guard kind == "album" || kind == "playlist" || kind == "track" else { return nil }
        return RecordRequest(kind: kind, id: id)
    }

    private func findCollection(for request: RecordRequest) -> MPMediaItemCollection? {
        let value = NSNumber(value: request.id)
        switch request.kind {
        case "album":
            let query = MPMediaQuery.albums()
            query.addFilterPredicate(
                MPMediaPropertyPredicate(value: value, forProperty: MPMediaItemPropertyAlbumPersistentID)
            )
            if let first = query.collections?.first { return first }
            let all = MPMediaQuery.albums().collections ?? []
            return all.first { $0.representativeItem?.albumPersistentID == request.id }
        case "playlist":
            let query = MPMediaQuery.playlists()
            query.addFilterPredicate(
                MPMediaPropertyPredicate(value: value, forProperty: MPMediaPlaylistPropertyPersistentID)
            )
            if let first = query.collections?.first { return first }
            let all = MPMediaQuery.playlists().collections ?? []
            return all.first { ($0 as? MPMediaPlaylist)?.persistentID == request.id }
        case "track":
            let query = MPMediaQuery.songs()
            query.addFilterPredicate(
                MPMediaPropertyPredicate(value: value, forProperty: MPMediaItemPropertyPersistentID)
            )
            guard let item = query.items?.first else { return nil }
            return MPMediaItemCollection(items: [item])
        default:
            return nil
        }
    }

    // MARK: - Reading state

    func livePosition(at date: Date) -> Double {
        let raw = isPaused ? position : position + date.timeIntervalSince(positionDate)
        let upper = duration > 0 ? duration : Double.greatestFiniteMagnitude
        return min(max(raw, 0), upper)
    }

    // MARK: - Last track

    private func persistLastTrack() {
        guard !trackURI.isEmpty, !trackName.isEmpty else { return }
        LastTrackStore.save(
            SavedTrack(
                uri: trackURI,
                name: trackName,
                artist: artistName,
                album: albumName,
                contextTitle: contextTitle,
                contextURI: contextURI,
                duration: duration,
                artworkData: artwork?.pngData()
            ),
            key: LastTrackStore.appleKey
        )
    }

    private func restoreLastTrack() {
        guard let saved = LastTrackStore.load(key: LastTrackStore.appleKey) else { return }
        trackURI = saved.uri
        trackName = saved.name
        artistName = saved.artist
        albumName = saved.album
        contextTitle = saved.contextTitle
        contextURI = saved.contextURI
        duration = saved.duration
        if let data = saved.artworkData, let image = UIImage(data: data) {
            artwork = image
            artworkKey = saved.uri
        }
        isPaused = true
        position = 0
        positionDate = Date()
    }

    private func clearCurrentTrack() {
        trackURI = ""
        trackName = ""
        artistName = ""
        albumName = ""
        contextTitle = ""
        contextURI = ""
        duration = 0
        artwork = nil
        artworkKey = ""
        position = 0
        positionDate = Date()
        isPaused = true
        isShuffling = false
        repeatState = .off
        LastTrackStore.clear(key: LastTrackStore.appleKey)
    }
}
