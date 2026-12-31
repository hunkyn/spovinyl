import Combine
import Foundation
import UIKit

/// The music source selected by the user. Spovinyl talks to Spotify or Apple Music.
final class PlaybackModel: ObservableObject {
    let spotify: SpotifyController
    let appleMusic: AppleMusicController

    @Published private(set) var source: MusicSource
    @Published private(set) var localError: String?

    private var cancellables = Set<AnyCancellable>()
    private let defaults: UserDefaults
    private let sourceKey = "spovinyl.source.v1"

    init(
        spotify: SpotifyController = SpotifyController(),
        appleMusic: AppleMusicController = AppleMusicController(),
        defaults: UserDefaults = .standard
    ) {
        self.spotify = spotify
        self.appleMusic = appleMusic
        self.defaults = defaults
        if let raw = defaults.string(forKey: sourceKey), let saved = MusicSource(rawValue: raw) {
            self.source = saved
        } else {
            // Apple Music is the default source. It needs no sign-in or developer key.
            self.source = .appleMusic
        }
        spotify.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        appleMusic.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
    }

    var isAppleMusic: Bool { source == .appleMusic }
    var isSpotify: Bool { source == .spotify }
    var sourceName: String { source.name }

    // MARK: - State from the active source

    var state: PlayerConnectionState { isAppleMusic ? appleMusic.state : spotify.state }
    var hasSavedToken: Bool { isAppleMusic ? false : spotify.hasSavedToken }
    var needsReauthorization: Bool { isAppleMusic ? false : spotify.needsReauthorization }
    var isAppSignIn: Bool { isAppleMusic ? false : spotify.isAppSignIn }

    var trackURI: String { isAppleMusic ? appleMusic.trackURI : spotify.trackURI }
    var trackName: String { isAppleMusic ? appleMusic.trackName : spotify.trackName }
    var artistName: String { isAppleMusic ? appleMusic.artistName : spotify.artistName }
    var albumName: String { isAppleMusic ? appleMusic.albumName : spotify.albumName }
    var contextTitle: String { isAppleMusic ? appleMusic.contextTitle : spotify.contextTitle }
    var contextURI: String { isAppleMusic ? appleMusic.contextURI : spotify.contextURI }
    var albumURI: String { isAppleMusic ? appleMusic.albumURI : "" }
    var duration: Double { isAppleMusic ? appleMusic.duration : spotify.duration }
    var artwork: UIImage? { isAppleMusic ? appleMusic.artwork : spotify.artwork }

    var position: Double { isAppleMusic ? appleMusic.position : spotify.position }
    var positionDate: Date { isAppleMusic ? appleMusic.positionDate : spotify.positionDate }
    var isPaused: Bool { isAppleMusic ? appleMusic.isPaused : spotify.isPaused }

    var canSeek: Bool { isAppleMusic ? appleMusic.canSeek : spotify.canSeek }
    var canSkipNext: Bool { isAppleMusic ? appleMusic.canSkipNext : spotify.canSkipNext }
    var canSkipPrevious: Bool { isAppleMusic ? appleMusic.canSkipPrevious : spotify.canSkipPrevious }
    var canToggleShuffle: Bool { isAppleMusic ? appleMusic.canToggleShuffle : spotify.canToggleShuffle }
    var canRepeat: Bool { isAppleMusic ? appleMusic.canRepeat : spotify.canRepeat }

    var isSaved: Bool { isAppleMusic ? appleMusic.isSaved : spotify.isSaved }
    var isUpdatingSaved: Bool { isAppleMusic ? appleMusic.isUpdatingSaved : spotify.isUpdatingSaved }
    var canPlayOnDemand: Bool? { isAppleMusic ? nil : spotify.canPlayOnDemand }
    var likeNote: String? { isAppleMusic ? nil : spotify.likeNote }
    var isShuffling: Bool { isAppleMusic ? appleMusic.isShuffling : spotify.isShuffling }
    var repeatState: PlayerRepeatState { isAppleMusic ? appleMusic.repeatState : spotify.repeatState }

    var errorMessage: String? {
        if let localError { return localError }
        return isAppleMusic ? appleMusic.errorMessage : spotify.errorMessage
    }

    var isConfigured: Bool { isAppleMusic ? true : spotify.isConfigured }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { isAppleMusic ? appleMusic.hasTrack : spotify.hasTrack }
    var canLike: Bool { isAppleMusic ? false : spotify.canLike }
    var canConnect: Bool { state != .authorizing && state != .connecting && state != .connected }

    // MARK: - Source selection

    func setSource(_ newSource: MusicSource) {
        guard newSource != source else { return }
        // The source picker calls this while SwiftUI updates the view.
        // Change the source on the next run loop.
        DispatchQueue.main.async { [weak self] in
            guard let self, newSource != self.source else { return }
            self.applySource(newSource)
        }
    }

    private func applySource(_ newSource: MusicSource) {
        localError = nil
        switch source {
        case .appleMusic:
            appleMusic.disconnect()
        case .spotify:
            spotify.disconnect()
        }
        source = newSource
        defaults.set(newSource.rawValue, forKey: sourceKey)
        // Do not auto-connect here. The connect button starts the new service
        // after the screen has settled, so the source switch stays safe.
    }

    // MARK: - Connection

    func connect() {
        localError = nil
        if isAppleMusic {
            appleMusic.connect()
        } else {
            spotify.connect()
        }
    }

    func connectOrReconnect() {
        localError = nil
        if isAppleMusic {
            appleMusic.connectOrReconnect()
        } else {
            spotify.connectOrReconnect()
        }
    }

    func connectWithSpotifyApp() {
        guard isSpotify else { return }
        localError = nil
        spotify.connectWithSpotifyApp()
    }

    func handleForeground() {
        switch source {
        case .appleMusic:
            spotify.disconnect()
            appleMusic.handleForeground()
        case .spotify:
            appleMusic.disconnect()
            spotify.handleForeground()
        }
    }

    func handleBackground() {
        spotify.disconnect()
        // Apple Music keeps its connection while the app is away, so it can
        // refresh as soon as the user returns from the Music app.
        appleMusic.handleBackground()
    }

    func handleCallbackURL(_ url: URL) {
        spotify.handleCallbackURL(url)
    }

    func forgetSavedToken() {
        guard isSpotify else { return }
        localError = nil
        spotify.forgetSavedToken()
    }

    // MARK: - Commands

    func togglePlayPause() {
        Diagnostics.step("toggle open")
        localError = nil
        if isAppleMusic {
            appleMusic.togglePlayPause()
        } else {
            spotify.togglePlayPause()
        }
    }

    func skipToNext() {
        localError = nil
        if isAppleMusic {
            appleMusic.skipToNext()
        } else {
            spotify.skipToNext()
        }
    }

    func skipToPrevious() {
        localError = nil
        if isAppleMusic {
            appleMusic.skipToPrevious()
        } else {
            spotify.skipToPrevious()
        }
    }

    func seek(to seconds: Double) {
        localError = nil
        if isAppleMusic {
            appleMusic.seek(to: seconds)
        } else {
            spotify.seek(to: seconds)
        }
    }

    func toggleShuffle() {
        localError = nil
        if isAppleMusic {
            appleMusic.toggleShuffle()
        } else {
            spotify.toggleShuffle()
        }
    }

    func cycleRepeat() {
        localError = nil
        if isAppleMusic {
            appleMusic.cycleRepeat()
        } else {
            spotify.cycleRepeat()
        }
    }

    func toggleSaved() {
        localError = nil
        if isAppleMusic {
            appleMusic.toggleSaved()
        } else {
            spotify.toggleSaved()
        }
    }

    func dismissError() {
        localError = nil
        if isAppleMusic {
            appleMusic.dismissError()
        } else {
            spotify.dismissError()
        }
    }

    /// The current Apple Music album as a crate record, or nil when not available.
    func currentAppleAlbumItem() -> AppleLibraryItem? {
        guard isAppleMusic else { return nil }
        return appleMusic.currentAlbumItem
    }

    /// Reads the Music app state now (Apple Music only).
    func refreshNowPlaying() {
        guard isAppleMusic else { return }
        localError = nil
        appleMusic.refresh()
    }

    func livePosition(at date: Date) -> Double {
        if isAppleMusic {
            return appleMusic.livePosition(at: date)
        }
        return spotify.livePosition(at: date)
    }

    /// Plays a pinned record on the active source. The record URI tells the service.
    func play(uri: String, completion: @escaping (Bool) -> Void) {
        localError = nil
        let wantsApple = uri.hasPrefix("applemusic:")
        guard wantsApple == isAppleMusic else {
            localError = wantsApple
                ? "Switch to Apple Music in Settings to play this record."
                : "Switch to Spotify in Settings to play this record."
            completion(false)
            return
        }
        if isAppleMusic {
            appleMusic.play(uri: uri, completion: completion)
        } else {
            spotify.play(uri: uri, completion: completion)
        }
    }

    /// Reads title, subtitle, and cover for a Spotify link.
    func fetchRecordDetails(
        uri: String,
        completion: @escaping (Result<RecordDetails, Error>) -> Void
    ) {
        spotify.fetchRecordDetails(uri: uri, completion: completion)
    }
}
