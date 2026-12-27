import Combine
import Foundation
import SpotifyiOS
import UIKit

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

    @Published private(set) var errorMessage: String?

    private var appRemote: SPTAppRemote?
    private var accessToken: String?
    private var artworkKey = ""

    var isConfigured: Bool { Config.isSpotifyConfigured }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { !trackURI.isEmpty && !trackName.isEmpty }
    var canConnect: Bool { state != .authorizing && state != .connecting && state != .connected }

    // MARK: - Connection

    func connect() {
        guard isConfigured else {
            errorMessage = "Add your Spotify Client ID in Spovinyl/Config.swift (or set the SPOTIFY_CLIENT_ID repository variable), then rebuild."
            return
        }
        errorMessage = nil
        let configuration = SPTConfiguration(clientID: Config.spotifyClientID, redirectURL: Config.redirectURI)
        // A non-nil playURI lets the SDK wake the Spotify app for authorization.
        // An empty string resumes the last song if Spotify is not already playing.
        configuration.playURI = ""
        let remote = SPTAppRemote(configuration: configuration, logLevel: .debug)
        remote.delegate = self
        appRemote = remote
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
        guard let appRemote else { return }
        let parameters = appRemote.authorizationParameters(from: url)
        if let token = parameters?[SPTAppRemoteAccessTokenKey] {
            accessToken = token
            appRemote.connectionParameters.accessToken = token
            state = .connecting
            appRemote.connect()
        } else if let description = parameters?[SPTAppRemoteErrorDescriptionKey] {
            state = .failed(description)
        } else if let description = parameters?[SPTAppRemoteErrorKey] {
            state = .failed(description)
        } else {
            state = .failed("Spotify returned no access token.")
        }
    }

    func reconnectIfPossible() {
        guard let appRemote, let accessToken,
              !appRemote.isConnected,
              state != .authorizing,
              state != .connecting,
              state != .connected else { return }
        appRemote.connectionParameters.accessToken = accessToken
        state = .connecting
        appRemote.connect()
    }

    /// Called when the app returns to the foreground.
    func handleForeground() {
        reconnectIfPossible()
        if state == .connected {
            refreshPlayerState()
        }
    }

    func disconnect() {
        guard state == .connected else { return }
        appRemote?.disconnect()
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
        refreshPlayerState()
    }

    func appRemote(_ appRemote: SPTAppRemote, didFailConnectionAttemptWithError error: Error?) {
        state = .failed(error?.localizedDescription ?? "Connection attempt failed.")
    }

    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        if let error {
            errorMessage = error.localizedDescription
        }
        let now = Date()
        position = livePosition(at: now)
        positionDate = now
        isPaused = true
        state = .disconnected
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
