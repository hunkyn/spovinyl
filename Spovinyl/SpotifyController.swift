import Combine
import Foundation
import SpotifyiOS
import UIKit

/// Details for a pinned record, read from the Spotify app.
struct RecordDetails {
    let title: String
    let subtitle: String
    let imageData: Data?
}

/// Wrapper around the Spotify App Remote SDK.
/// Spotify plays the audio; this object sends commands and exposes the player state to SwiftUI.
final class SpotifyController: NSObject, ObservableObject {
    enum ConnectionState: Equatable {
        case disconnected
        case authorizing
        case connecting
        case connected
        case failed(String)

        var label: String {
            switch self {
            case .disconnected:
                return "Not connected"
            case .authorizing:
                return "Waiting for Spotify..."
            case .connecting:
                return "Connecting..."
            case .connected:
                return "Connected"
            case .failed(let message):
                return message
            }
        }
    }

    @Published private(set) var state: ConnectionState = .disconnected

    // Track info. Text comes unmodified from Spotify.
    @Published private(set) var trackURI = ""
    @Published private(set) var trackName = ""
    @Published private(set) var artistName = ""
    @Published private(set) var albumName = ""
    @Published private(set) var contextTitle = ""
    @Published private(set) var duration: Double = 0
    @Published private(set) var artwork: UIImage?

    // Playback state. `position` is the anchor reported by Spotify (or the last seek).
    // Views add elapsed time with `livePosition(at:)` while playing.
    @Published private(set) var position: Double = 0
    @Published private(set) var positionDate = Date()
    @Published private(set) var isPaused = true

    // Playback restrictions from Spotify decide which controls stay enabled.
    @Published private(set) var canSeek = true
    @Published private(set) var canSkipNext = true
    @Published private(set) var canSkipPrevious = true

    // Liked Songs state for the current track, and account plan info.
    @Published private(set) var isSaved = false
    @Published private(set) var isUpdatingSaved = false
    @Published private(set) var canPlayOnDemand: Bool?

    @Published private(set) var errorMessage: String?

    private var appRemote: SPTAppRemote?
    /// Kept in memory and saved in the Keychain by `TokenStore`.
    private var accessToken: String?
    private var artworkKey = ""
    private var reconnectWorkItem: DispatchWorkItem?

    var isConfigured: Bool { Config.isSpotifyConfigured }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { !trackURI.isEmpty && !trackName.isEmpty }
    var canLike: Bool { hasTrack && trackURI.hasPrefix("spotify:track:") }
    var canConnect: Bool { state != .authorizing && state != .connecting && state != .connected }

    // MARK: - Connection

    /// Creates the App Remote once and loads the saved token from the Keychain.
    @discardableResult
    private func ensureAppRemote() -> SPTAppRemote {
        if let appRemote { return appRemote }
        let configuration = SPTConfiguration(clientID: Config.spotifyClientID, redirectURL: Config.redirectURI)
        // A non-nil playURI lets the SDK wake the Spotify app for authorization.
        // An empty string resumes the last song if Spotify is not already playing.
        configuration.playURI = ""
        let remote = SPTAppRemote(configuration: configuration, logLevel: .debug)
        remote.delegate = self
        if accessToken == nil {
            accessToken = TokenStore.load()
        }
        if let accessToken {
            remote.connectionParameters.accessToken = accessToken
        }
        appRemote = remote
        return remote
    }

    func connect() {
        guard isConfigured else {
            errorMessage = "Add your Spotify Client ID in Spovinyl/Config.swift (or set the SPOTIFY_CLIENT_ID repository variable), then rebuild."
            return
        }
        errorMessage = nil
        let remote = ensureAppRemote()
        state = .authorizing
        remote.authorizeAndPlayURI("") { [weak self] spotifyInstalled in
            if !spotifyInstalled {
                DispatchQueue.main.async {
                    self?.state = .failed("The Spotify app is not installed.")
                }
            }
        }
    }

    /// Handles the redirect from the Spotify app (spovinyl://callback?...).
    func handleCallbackURL(_ url: URL) {
        let remote = ensureAppRemote()
        let parameters = remote.authorizationParameters(from: url)
        if let token = parameters?[SPTAppRemoteAccessTokenKey] {
            saveToken(token)
            remote.connectionParameters.accessToken = token
            state = .connecting
            remote.connect()
        } else if let description = parameters?[SPTAppRemoteErrorDescriptionKey] {
            state = .failed(description)
        } else if let description = parameters?[SPTAppRemoteErrorKey] {
            state = .failed(description)
        } else {
            state = .failed("Spotify returned no access token.")
        }
    }

    private func saveToken(_ token: String) {
        accessToken = token
        TokenStore.save(token)
    }

    /// Connects with the saved token. Does nothing when no token is saved.
    func reconnectIfPossible() {
        guard isConfigured else { return }
        if accessToken == nil {
            accessToken = TokenStore.load()
        }
        guard let accessToken else { return }
        let remote = ensureAppRemote()
        guard !remote.isConnected,
              state != .authorizing,
              state != .connecting,
              state != .connected else { return }
        remote.connectionParameters.accessToken = accessToken
        state = .connecting
        remote.connect()
    }

    /// Called when the app launches or returns to the foreground.
    func handleForeground() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        reconnectIfPossible()
        if state == .connected {
            refreshPlayerState()
        }
    }

    func disconnect() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        guard state == .connected else { return }
        appRemote?.disconnect()
    }

    /// Tries one quiet reconnect after an unexpected drop.
    private func scheduleQuietReconnect() {
        guard isConfigured else { return }
        reconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.reconnectWorkItem = nil
            self?.reconnectIfPossible()
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: - Commands

    func togglePlayPause() {
        guard state == .connected, let playerAPI = appRemote?.playerAPI else { return }
        if isPaused {
            playerAPI.resume { [weak self] _, error in
                if let error {
                    self?.report(error)
                    return
                }
                DispatchQueue.main.async {
                    guard let self, self.isPaused else { return }
                    self.positionDate = Date()
                    self.isPaused = false
                    self.errorMessage = nil
                }
            }
        } else {
            playerAPI.pause { [weak self] _, error in
                if let error {
                    self?.report(error)
                    return
                }
                DispatchQueue.main.async {
                    guard let self, !self.isPaused else { return }
                    let now = Date()
                    self.position = self.livePosition(at: now)
                    self.positionDate = now
                    self.isPaused = true
                    self.errorMessage = nil
                }
            }
        }
    }

    func skipToNext() {
        guard state == .connected, canSkipNext, let playerAPI = appRemote?.playerAPI else { return }
        playerAPI.skip(toNext: { [weak self] _, error in
            self?.report(error)
        })
    }

    func skipToPrevious() {
        guard state == .connected, canSkipPrevious, let playerAPI = appRemote?.playerAPI else { return }
        playerAPI.skip(toPrevious: { [weak self] _, error in
            self?.report(error)
        })
    }

    /// Seeks to a position in seconds and moves the clock anchor there at once.
    func seek(to seconds: Double) {
        guard state == .connected, canSeek, let playerAPI = appRemote?.playerAPI else { return }
        let upper = duration > 0 ? duration : max(seconds, 0)
        let clamped = min(max(seconds, 0), upper)
        position = clamped
        positionDate = Date()
        let milliseconds = Int((clamped * 1000).rounded())
        playerAPI.seek(toPosition: milliseconds, callback: { [weak self] _, error in
            self?.report(error)
        })
    }

    /// Plays a Spotify URI (track, album, playlist, artist, show) in the Spotify app.
    func play(uri: String, completion: @escaping (Bool) -> Void) {
        guard state == .connected, let playerAPI = appRemote?.playerAPI else {
            completion(false)
            return
        }
        playerAPI.play(uri, callback: { [weak self] _, error in
            DispatchQueue.main.async {
                if let error {
                    self?.errorMessage = error.localizedDescription
                    completion(false)
                } else {
                    self?.errorMessage = nil
                    self?.position = 0
                    self?.positionDate = Date()
                    self?.isPaused = false
                    completion(true)
                }
            }
        })
    }

    /// Adds or removes the current track from the user's Liked Songs in Spotify.
    func toggleSaved() {
        guard state == .connected,
              canLike,
              !isUpdatingSaved,
              let userAPI = appRemote?.userAPI else { return }
        let uri = trackURI
        let shouldSave = !isSaved
        isUpdatingSaved = true
        let callback: (Any?, Error?) -> Void = { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isUpdatingSaved = false
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                if self.trackURI == uri {
                    self.isSaved = shouldSave
                }
                self.errorMessage = nil
            }
        }
        if shouldSave {
            userAPI.addItemToLibrary(withURI: uri, callback: callback)
        } else {
            userAPI.removeItemFromLibrary(withURI: uri, callback: callback)
        }
    }

    /// Reads the title, subtitle, and cover image for a Spotify URI from the Spotify app.
    func fetchRecordDetails(
        uri: String,
        completion: @escaping (Result<RecordDetails, Error>) -> Void
    ) {
        guard state == .connected, let contentAPI = appRemote?.contentAPI else {
            completion(.failure(Self.detailsError("Connect to Spotify first.")))
            return
        }
        contentAPI.fetchContentItem(forURI: uri) { [weak self] result, error in
            if let error {
                DispatchQueue.main.async { completion(.failure(error)) }
                return
            }
            guard let item = result as? SPTAppRemoteContentItem else {
                DispatchQueue.main.async { completion(.failure(Self.detailsError("Spotify did not return details for this link."))) }
                return
            }
            let title = item.title ?? ""
            let subtitle = item.subtitle ?? ""
            guard let imageAPI = self?.appRemote?.imageAPI else {
                DispatchQueue.main.async {
                    completion(.success(RecordDetails(title: title, subtitle: subtitle, imageData: nil)))
                }
                return
            }
            imageAPI.fetchImage(forItem: item, with: CGSize(width: 400, height: 400)) { imageResult, _ in
                let data = (imageResult as? UIImage)?.pngData()
                DispatchQueue.main.async {
                    completion(.success(RecordDetails(title: title, subtitle: subtitle, imageData: data)))
                }
            }
        }
    }

    private static func detailsError(_ message: String) -> NSError {
        NSError(domain: "Spovinyl", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }

    func dismissError() {
        errorMessage = nil
    }

    // MARK: - Reading state

    /// Interpolated playback position in seconds at a given time.
    func livePosition(at date: Date) -> Double {
        let raw = isPaused ? position : position + date.timeIntervalSince(positionDate)
        let upper = duration > 0 ? duration : Double.greatestFiniteMagnitude
        return min(max(raw, 0), upper)
    }

    func refreshPlayerState() {
        appRemote?.playerAPI?.getPlayerState { [weak self] result, error in
            if let playerState = result as? SPTAppRemotePlayerState {
                DispatchQueue.main.async {
                    self?.apply(playerState)
                }
            } else if let error {
                self?.report(error)
            }
        }
    }

    private func apply(_ playerState: SPTAppRemotePlayerState) {
        let track = playerState.track
        let trackChanged = track.uri != trackURI
        if trackChanged {
            isUpdatingSaved = false
        }
        trackURI = track.uri
        trackName = track.name
        artistName = track.artist.name
        albumName = track.album.name
        contextTitle = playerState.contextTitle
        duration = Double(track.duration) / 1000.0
        isPaused = playerState.isPaused
        position = Double(playerState.playbackPosition) / 1000.0
        positionDate = Date()
        let restrictions = playerState.playbackRestrictions
        canSeek = restrictions.canSeek
        canSkipNext = restrictions.canSkipNext
        canSkipPrevious = restrictions.canSkipPrevious
        if trackChanged || !isUpdatingSaved {
            isSaved = track.isSaved
        }
        errorMessage = nil
        loadArtwork(for: track)
    }

    private func loadArtwork(for track: SPTAppRemoteTrack) {
        guard artworkKey != track.uri else { return }
        artworkKey = track.uri
        artwork = nil
        appRemote?.imageAPI?.fetchImage(forItem: track, with: CGSize(width: 600, height: 600)) { [weak self] result, _ in
            guard let image = result as? UIImage else { return }
            DispatchQueue.main.async {
                self?.artwork = image
            }
        }
    }

    private func report(_ error: Error?) {
        guard let error else { return }
        let message = error.localizedDescription
        DispatchQueue.main.async { [weak self] in
            self?.errorMessage = message
        }
    }
}

// MARK: - SPTAppRemoteDelegate

extension SpotifyController: SPTAppRemoteDelegate {
    func appRemoteDidEstablishConnection(_ appRemote: SPTAppRemote) {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        state = .connected
        errorMessage = nil
        appRemote.playerAPI?.delegate = self
        appRemote.playerAPI?.subscribe(toPlayerState: { [weak self] _, error in
            if let error {
                DispatchQueue.main.async {
                    self?.errorMessage = "Subscribe failed: \(error.localizedDescription)"
                }
            }
        })
        fetchCapabilities()
        refreshPlayerState()
    }

    private func fetchCapabilities() {
        appRemote?.userAPI?.fetchCapabilities(callback: { [weak self] result, _ in
            guard let capabilities = result as? SPTAppRemoteUserCapabilities else { return }
            DispatchQueue.main.async {
                self?.canPlayOnDemand = capabilities.canPlayOnDemand
            }
        })
    }

    func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        state = .failed(error?.localizedDescription ?? "Connection attempt failed.")
    }

    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        let now = Date()
        position = livePosition(at: now)
        positionDate = now
        isPaused = true
        isUpdatingSaved = false
        canPlayOnDemand = nil
        state = .disconnected
        if let error {
            errorMessage = error.localizedDescription
            // Keep the last song on screen and try to reconnect without a prompt.
            scheduleQuietReconnect()
        }
    }
}

// MARK: - SPTAppRemotePlayerStateDelegate

extension SpotifyController: SPTAppRemotePlayerStateDelegate {
    func playerStateDidChange(_ playerState: SPTAppRemotePlayerState) {
        DispatchQueue.main.async {
            self.apply(playerState)
        }
    }
}
