import Combine
import Foundation
import MediaPlayer
import UIKit

extension Notification.Name {
    /// Posted on the main thread when the cover for the current Apple Music song is loaded.
    static let appleArtworkLoaded = Notification.Name("spovinyl.appleArtworkLoaded")
}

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
    @Published private(set) var albumURI = ""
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

    private var playerStorage: MPMusicPlayerController?
    private var isMonitoring = false
    private var observers: [NSObjectProtocol] = []
    private var artworkKey = ""
    private var artworkFetchKey = ""
    private var artworkStoreID = ""
    private var refreshScheduled = false
    private var pendingForceTrackUpdate = false

    override init() {
        super.init()
        restoreLastTrack()
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    var isConfigured: Bool { true }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { !trackURI.isEmpty && !trackName.isEmpty }

    /// The album of the current song, shaped like a crate record, or nil when unknown.
    /// The artwork PNG is made only when this is called.
    var currentAlbumItem: AppleLibraryItem? {
        guard state == .connected, hasTrack, !albumURI.isEmpty else { return nil }
        if artwork == nil {
            fetchRemoteArtwork(
                for: trackURI,
                storeID: artworkStoreID,
                title: trackName,
                artist: artistName
            )
        }
        let title = cleanText(albumName) ?? cleanText(trackName) ?? "Album"
        return AppleLibraryItem(
            id: albumURI,
            uri: albumURI,
            kind: "album",
            title: title,
            subtitle: cleanText(artistName) ?? "",
            imageData: artwork?.pngData()
        )
    }
    /// The Media Player library cannot add songs to the library. The heart stays off.
    var canLike: Bool { false }
    var canConnect: Bool { state != .authorizing && state != .connected }

    /// The app must carry the Apple Music usage text. Without it the system ends the app.
    private var hasUsageDescription: Bool {
        guard let text = Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") as? String else {
            return false
        }
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// The system Music player is made only after library access is allowed.
    private func systemPlayer() -> MPMusicPlayerController {
        if let playerStorage { return playerStorage }
        Diagnostics.step("create player")
        let created = MPMusicPlayerController.systemMusicPlayer
        playerStorage = created
        return created
    }

    // MARK: - Connection

    /// Asks for Apple Music library access if needed, then connects to the Music app.
    func connect() {
        guard state != .authorizing else { return }
        errorMessage = nil
        Diagnostics.step("connect start")
        guard hasUsageDescription else {
            Diagnostics.step("connect missing usage text")
            state = .failed("This build is missing the Apple Music usage text. Install the newest IPA from GitHub.")
            return
        }
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized:
            becomeConnected()
        case .notDetermined:
            state = .authorizing
            Diagnostics.step("ask library access")
            Task { @MainActor [weak self] in
                let status = await MPMediaLibrary.requestAuthorization()
                guard let self else { return }
                switch status {
                case .authorized:
                    Diagnostics.step("library access allowed")
                    self.becomeConnected()
                case .denied, .restricted:
                    Diagnostics.step("library access denied")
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
        Diagnostics.step("connected")
        // Wait for SwiftUI to finish its update, then start listening to the Music app.
        // Do not read the now-playing item here. On some iOS versions that read can
        // wait with no limit when the Music app is not active. The state is read when
        // the Music app reports a change, when the user returns to Spovinyl, or on Refresh.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            self.startMonitoring()
        }
    }

    /// Called when the app returns to the foreground. It never connects by itself.
    func handleForeground() {
        guard state == .connected else { return }
        Diagnostics.step("apple foreground")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            self.startMonitoring()
            self.applyPlayerState(forceTrackUpdate: false)
        }
    }

    /// Stops watching the Music app while the screen is away.
    /// The connection stays open, so it can refresh when the user comes back.
    func handleBackground() {
        stopMonitoring()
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

    /// Reads the Music app state now. The user starts this with the Refresh button.
    func refresh() {
        guard state == .connected else { return }
        errorMessage = nil
        Diagnostics.step("apple refresh")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            self.startMonitoring()
            self.applyPlayerState(forceTrackUpdate: true)
        }
    }

    // MARK: - Monitoring

    private func startMonitoring() {
        guard state == .connected else { return }
        let player = systemPlayer()
        if !isMonitoring {
            Diagnostics.step("start monitoring")
            player.beginGeneratingPlaybackNotifications()
            let center = NotificationCenter.default
            // Only the now-playing item notification is used. The playback-state
            // notification fires during play/pause, and reading the player at that
            // moment can stop the app. Play and pause update the screen by themselves.
            observers.append(
                center.addObserver(
                    forName: .MPMusicPlayerControllerNowPlayingItemDidChange,
                    object: player,
                    queue: .main
                ) { [weak self] _ in
                    self?.scheduleRefresh(forceTrackUpdate: true)
                }
            )
            isMonitoring = true
            Diagnostics.step("monitoring")
        }
    }

    private func stopMonitoring() {
        guard isMonitoring else { return }
        let center = NotificationCenter.default
        for observer in observers {
            center.removeObserver(observer)
        }
        observers.removeAll()
        playerStorage?.endGeneratingPlaybackNotifications()
        isMonitoring = false
        Diagnostics.step("stop monitoring")
    }

    /// Reads the Music app state after a short wait, so the Music app has
    /// finished its change. Several notifications share one read.
    private func scheduleRefresh(forceTrackUpdate: Bool, delay: TimeInterval = 0.5) {
        guard state == .connected else { return }
        pendingForceTrackUpdate = pendingForceTrackUpdate || forceTrackUpdate
        guard !refreshScheduled else { return }
        refreshScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self else { return }
            self.refreshScheduled = false
            let force = self.pendingForceTrackUpdate
            self.pendingForceTrackUpdate = false
            self.applyPlayerState(forceTrackUpdate: force)
        }
    }

    /// Copies the Music app state into the published values.
    /// Text and artwork come unmodified from the user's music library.
    private func applyPlayerState(forceTrackUpdate: Bool = false) {
        guard state == .connected else { return }
        guard MPMediaLibrary.authorizationStatus() == .authorized else {
            stopMonitoring()
            state = .failed("Allow Spovinyl to use Apple Music in Settings > Privacy & Security > Media & Apple Music.")
            return
        }
        Diagnostics.step("read state")
        let player = systemPlayer()
        let now = Date()
        Diagnostics.step("read item")
        guard let item = player.nowPlayingItem else {
            Diagnostics.step("no item")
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
            let itemDuration = item.playbackDuration
            duration = itemDuration.isFinite && itemDuration > 0 ? itemDuration : 0
            let albumID = item.albumPersistentID
            albumURI = albumID != 0 ? "applemusic:album:\(albumID)" : ""
            reconcileContext(for: item)
            if artworkKey != uri {
                artworkKey = ""
                artwork = nil
                artworkFetchKey = ""
            }
        } else if !duration.isFinite || duration <= 0 {
            let itemDuration = item.playbackDuration
            duration = itemDuration.isFinite && itemDuration > 0 ? itemDuration : 0
        }
        if artwork == nil {
            readArtwork(for: item, uri: uri, force: forceTrackUpdate)
        }
        if changed {
            Diagnostics.step("save last track")
            persistLastTrack()
        }

        Diagnostics.step("read playback")
        let playing = player.playbackState == .playing
        isPaused = !playing
        let playbackTime = player.currentPlaybackTime
        position = playbackTime.isFinite ? max(playbackTime, 0) : 0
        positionDate = now
        Diagnostics.step("read modes")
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
        Diagnostics.step("state read ok")
    }

    /// Keeps the crate "now playing" marker correct when the album changes.
    /// When no pinned playlist is playing, follow the current album.
    private func reconcileContext(for item: MPMediaItem) {
        if contextURI.hasPrefix("applemusic:album:") {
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
        if contextURI.isEmpty, !albumURI.isEmpty {
            contextURI = albumURI
            contextTitle = cleanText(item.albumTitle) ?? ""
        }
    }

    /// Loads the cover for the current song. Media Player can return no artwork
    /// for songs streamed from Apple Music, such as radio. In that case, look up
    /// the same song in the Apple catalog and download its cover.
    private func readArtwork(for item: MPMediaItem, uri: String, force: Bool) {
        if force {
            artworkFetchKey = ""
        }
        if artworkKey != uri {
            artwork = nil
        }
        artworkStoreID = item.playbackStoreID
        if let image = item.artwork?.image(at: CGSize(width: 600, height: 600)) {
            artwork = image
            artworkKey = uri
            Diagnostics.step("artwork local")
            persistLastTrack()
            postArtworkLoaded()
            return
        }
        fetchRemoteArtwork(
            for: uri,
            storeID: item.playbackStoreID,
            title: item.title ?? trackName,
            artist: item.artist ?? artistName
        )
    }

    private func fetchRemoteArtwork(for uri: String, storeID: String, title: String, artist: String) {
        guard artworkFetchKey != uri else { return }
        artworkFetchKey = uri
        Diagnostics.step("fetch artwork")
        AppleArtworkFetcher.songCover(storeID: storeID, title: title, artist: artist) { [weak self] data in
            guard let self,
                  self.trackURI == uri,
                  self.artwork == nil,
                  let data,
                  let image = UIImage(data: data) else { return }
            self.artwork = image
            self.artworkKey = uri
            Diagnostics.step("artwork remote")
            self.persistLastTrack()
            self.postArtworkLoaded()
        }
    }

    private func postArtworkLoaded() {
        guard let data = artwork?.pngData() else { return }
        var info: [String: Any] = ["uri": trackURI, "data": data]
        if !albumURI.isEmpty {
            info["albumURI"] = albumURI
        }
        NotificationCenter.default.post(name: .appleArtworkLoaded, object: nil, userInfo: info)
    }

    // MARK: - Commands

    /// Sends a command to the Music app after the button update has finished.
    private func performCommand(_ name: String, _ action: @escaping (MPMusicPlayerController) -> Void) {
        guard state == .connected else { return }
        let player = systemPlayer()
        Diagnostics.step("cmd \(name)")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            action(player)
            Diagnostics.step("cmd done")
        }
    }

    func togglePlayPause() {
        Diagnostics.step("toggle tap")
        guard state == .connected, hasTrack else { return }
        let shouldPlay = isPaused
        let player = systemPlayer()
        Diagnostics.step(shouldPlay ? "schedule play" : "schedule pause")
        // Change the screen and send the command after the tap has finished.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            let now = Date()
            if shouldPlay {
                self.positionDate = now
                self.isPaused = false
            } else {
                self.position = self.livePosition(at: now)
                self.positionDate = now
                self.isPaused = true
            }
            self.errorMessage = nil
            Diagnostics.step(shouldPlay ? "send play" : "send pause")
            if shouldPlay {
                player.play()
            } else {
                player.pause()
            }
            Diagnostics.step("cmd done")
        }
    }

    func skipToNext() {
        guard state == .connected, canSkipNext, hasTrack else { return }
        performCommand("next") { $0.skipToNextItem() }
    }

    func skipToPrevious() {
        guard state == .connected, canSkipPrevious, hasTrack else { return }
        performCommand("previous") { $0.skipToPreviousItem() }
    }

    func seek(to seconds: Double) {
        guard state == .connected, canSeek, hasTrack else { return }
        let upper = duration > 0 ? duration : max(seconds, 0)
        let clamped = min(max(seconds, 0), upper)
        position = clamped
        positionDate = Date()
        performCommand("seek") { $0.currentPlaybackTime = clamped }
    }

    func toggleShuffle() {
        guard state == .connected, hasTrack else { return }
        let newValue = !isShuffling
        isShuffling = newValue
        performCommand("shuffle") { $0.shuffleMode = newValue ? .songs : .off }
    }

    func cycleRepeat() {
        guard state == .connected, hasTrack else { return }
        let next: PlayerRepeatState
        switch repeatState {
        case .off:
            next = .all
        case .all:
            next = .one
        case .one:
            next = .off
        }
        repeatState = next
        performCommand("repeat") { player in
            switch next {
            case .off:
                player.repeatMode = MPMusicRepeatMode.none
            case .all:
                player.repeatMode = MPMusicRepeatMode.all
            case .one:
                player.repeatMode = MPMusicRepeatMode.one
            }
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
        position = 0
        positionDate = Date()
        isPaused = false
        let player = systemPlayer()
        Diagnostics.step("cmd play record")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.state == .connected else { return }
            player.setQueue(with: collection)
            player.play()
            Diagnostics.step("cmd done")
            self.scheduleRefresh(forceTrackUpdate: true, delay: 0.8)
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
        let anchor = position.isFinite ? max(position, 0) : 0
        let elapsed = isPaused ? 0 : max(date.timeIntervalSince(positionDate), 0)
        let raw = anchor + elapsed
        let upper = duration.isFinite && duration > 0 ? duration : Double.greatestFiniteMagnitude
        let clamped = min(max(raw, 0), upper)
        return clamped.isFinite ? clamped : 0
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
        duration = saved.duration.isFinite && saved.duration > 0 ? saved.duration : 0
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
        albumURI = ""
        duration = 0
        artwork = nil
        artworkKey = ""
        artworkFetchKey = ""
        artworkStoreID = ""
        position = 0
        positionDate = Date()
        isPaused = true
        isShuffling = false
        repeatState = .off
        LastTrackStore.clear(key: LastTrackStore.appleKey)
    }
}
