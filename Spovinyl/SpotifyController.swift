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

    enum RepeatState {
        case off
        case all
        case one
    }

    @Published private(set) var state: ConnectionState = .disconnected
    @Published private(set) var hasSavedToken = false
    @Published private(set) var needsReauthorization = false
    /// True while the old Spotify-app sign-in (or its fallback) is active.
    @Published private(set) var isAppSignIn = false

    // Track info. Text comes unmodified from Spotify.
    @Published private(set) var trackURI = ""
    @Published private(set) var trackName = ""
    @Published private(set) var artistName = ""
    @Published private(set) var albumName = ""
    @Published private(set) var contextTitle = ""
    @Published private(set) var contextURI = ""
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
    @Published private(set) var canToggleShuffle = true
    @Published private(set) var canRepeat = true

    // Liked Songs state, playback options, and account plan info.
    @Published private(set) var isSaved = false
    @Published private(set) var isUpdatingSaved = false
    @Published private(set) var canPlayOnDemand: Bool?
    @Published private(set) var likeNote: String?
    @Published private(set) var isShuffling = false
    @Published private(set) var repeatState: RepeatState = .off

    @Published private(set) var errorMessage: String?

    private var appRemote: SPTAppRemote?
    /// Access token, refresh token, and expiry, saved in the Keychain by `TokenStore`.
    private var tokens: SpotifyTokens?
    private var artworkKey = ""
    private var savedStateFetchedURI = ""
    private var reconnectWorkItem: DispatchWorkItem?
    private var likeNoteWorkItem: DispatchWorkItem?
    private let loginSession = SpotifyLoginSession()
    private var didTryRefresh = false
    private var shouldWakeSpotify = false
    private var didWakeSpotify = false

    override init() {
        super.init()
        restoreLastTrack()
    }

    var isConfigured: Bool { Config.isSpotifyConfigured }
    var isConnected: Bool { state == .connected }
    var hasTrack: Bool { !trackURI.isEmpty && !trackName.isEmpty }
    var canLike: Bool { hasTrack && trackURI.hasPrefix("spotify:track:") }
    var canConnect: Bool { state != .authorizing && state != .connecting && state != .connected }

    // MARK: - Connection

    /// Creates the App Remote once and loads saved tokens from the Keychain.
    @discardableResult
    private func ensureAppRemote() -> SPTAppRemote {
        if let appRemote { return appRemote }
        let configuration = SPTConfiguration(clientID: Config.spotifyClientID, redirectURL: Config.redirectURI)
        // A non-nil playURI lets the SDK wake the Spotify app.
        // An empty string resumes the last song if Spotify is not already playing.
        configuration.playURI = ""
        let remote = SPTAppRemote(configuration: configuration, logLevel: .debug)
        remote.delegate = self
        if tokens == nil {
            tokens = TokenStore.load()
            hasSavedToken = tokens != nil
        }
        remote.connectionParameters.accessToken = tokens?.accessToken
        appRemote = remote
        return remote
    }

    /// Starts the Spotify sign-in page. The app gets a token and a refresh token.
    func connect() {
        guard isConfigured else {
            errorMessage = "Add your Spotify Client ID in Spovinyl/Config.swift (or set the SPOTIFY_CLIENT_ID repository variable), then rebuild."
            return
        }
        errorMessage = nil
        needsReauthorization = false
        isAppSignIn = false
        didTryRefresh = false
        shouldWakeSpotify = false
        didWakeSpotify = false
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        state = .authorizing
        loginSession.start(clientID: Config.spotifyClientID, redirectURI: Config.redirectURI) { [weak self] outcome in
            DispatchQueue.main.async {
                guard let self else { return }
                switch outcome {
                case .success(let code, let verifier):
                    self.exchangeCode(code, verifier: verifier)
                case .cancelled:
                    self.state = .disconnected
                case .failure:
                    // The web page failed or returned an error. Use the Spotify app instead.
                    self.connectWithSpotifyApp()
                }
            }
        }
    }

    /// Old sign-in path: opens the Spotify app for access. Also the fallback when
    /// the web sign-in page fails or the redirect returns an error.
    func connectWithSpotifyApp() {
        guard isConfigured else {
            errorMessage = "Add your Spotify Client ID in Spovinyl/Config.swift (or set the SPOTIFY_CLIENT_ID repository variable), then rebuild."
            return
        }
        errorMessage = nil
        needsReauthorization = false
        didTryRefresh = false
        shouldWakeSpotify = false
        didWakeSpotify = false
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        loginSession.cancel()
        isAppSignIn = true
        state = .authorizing
        let remote = ensureAppRemote()
        remote.authorizeAndPlayURI("") { [weak self] spotifyInstalled in
            if !spotifyInstalled {
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isAppSignIn = false
                    self.state = .failed("The Spotify app is not installed. Install it from the App Store, then connect again.")
                }
            }
        }
    }

    /// Reconnects with the saved token when one exists, or starts sign-in.
    func connectOrReconnect() {
        guard isConfigured else {
            errorMessage = "Add your Spotify Client ID in Spovinyl/Config.swift (or set the SPOTIFY_CLIENT_ID repository variable), then rebuild."
            return
        }
        if tokens == nil {
            tokens = TokenStore.load()
            hasSavedToken = tokens != nil
        }
        if tokens != nil {
            if state == .connected { return }
            reconnectIfPossible()
        } else {
            connect()
        }
    }

    private func exchangeCode(_ code: String, verifier: String) {
        SpotifyAuth.exchange(
            code: code,
            verifier: verifier,
            clientID: Config.spotifyClientID,
            redirectURI: Config.redirectURI
        ) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let newTokens):
                    self.saveTokens(newTokens)
                    self.needsReauthorization = false
                    self.didTryRefresh = false
                    self.shouldWakeSpotify = true
                    self.didWakeSpotify = false
                    self.connectRemote()
                case .failure:
                    // Token exchange failed (for example a redirect mismatch).
                    // Fall back to the Spotify app sign-in.
                    self.connectWithSpotifyApp()
                }
            }
        }
    }

    private func saveTokens(_ newTokens: SpotifyTokens) {
        tokens = newTokens
        TokenStore.save(newTokens)
        hasSavedToken = true
    }

    private func clearSavedTokens() {
        tokens = nil
        TokenStore.clear()
        hasSavedToken = false
        appRemote?.connectionParameters.accessToken = nil
    }

    /// Connects the App Remote with the current access token.
    private func connectRemote() {
        guard isConfigured, let token = tokens?.accessToken else { return }
        let remote = ensureAppRemote()
        if remote.isConnected {
            if state != .connected {
                state = .connected
                refreshPlayerState()
            }
            return
        }
        remote.connectionParameters.accessToken = token
        state = .connecting
        remote.connect()
    }

    private func refreshTokensAndConnect() {
        guard let refreshToken = tokens?.refreshToken else {
            clearSavedTokens()
            needsReauthorization = true
            state = .failed("Spotify access expired.")
            return
        }
        didTryRefresh = true
        state = .connecting
        SpotifyAuth.refresh(refreshToken: refreshToken, clientID: Config.spotifyClientID) { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let newTokens):
                    self.saveTokens(newTokens)
                    self.needsReauthorization = false
                    self.connectRemote()
                case .failure:
                    self.clearSavedTokens()
                    self.needsReauthorization = true
                    self.state = .failed("Spotify access expired.")
                }
            }
        }
    }

    /// Legacy App Remote redirect. Kept in case Spotify returns through spovinyl://callback.
    func handleCallbackURL(_ url: URL) {
        let remote = ensureAppRemote()
        let parameters = remote.authorizationParameters(from: url)
        if let token = parameters?[SPTAppRemoteAccessTokenKey] {
            let existingRefresh = tokens?.refreshToken
            saveTokens(SpotifyTokens(accessToken: token, refreshToken: existingRefresh, expiresAt: nil))
            remote.connectionParameters.accessToken = token
            isAppSignIn = false
            needsReauthorization = false
            shouldWakeSpotify = false
            didWakeSpotify = false
            state = .connecting
            remote.connect()
        } else if let description = parameters?[SPTAppRemoteErrorDescriptionKey] {
            isAppSignIn = false
            state = .failed(description)
        } else if let description = parameters?[SPTAppRemoteErrorKey] {
            isAppSignIn = false
            state = .failed(description)
        } else {
            isAppSignIn = false
            state = .failed("Spotify returned no access token.")
        }
    }

    /// Connects with the saved token. Renews an expired token with the refresh token first.
    func reconnectIfPossible() {
        guard isConfigured else { return }
        if tokens == nil {
            tokens = TokenStore.load()
            hasSavedToken = tokens != nil
        }
        guard let tokens else { return }
        let remote = ensureAppRemote()
        guard !remote.isConnected,
              state != .authorizing,
              state != .connecting,
              state != .connected else { return }
        didTryRefresh = false
        if let expiresAt = tokens.expiresAt, expiresAt.timeIntervalSinceNow <= 60, tokens.refreshToken != nil {
            refreshTokensAndConnect()
            return
        }
        remote.connectionParameters.accessToken = tokens.accessToken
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

    /// Clears the saved tokens and the last song. The Connect button appears again.
    func forgetSavedToken() {
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        likeNoteWorkItem?.cancel()
        likeNoteWorkItem = nil
        loginSession.cancel()
        clearSavedTokens()
        if appRemote?.isConnected == true {
            appRemote?.disconnect()
        }
        appRemote?.connectionParameters.accessToken = nil
        state = .disconnected
        needsReauthorization = false
        isAppSignIn = false
        errorMessage = nil
        canPlayOnDemand = nil
        savedStateFetchedURI = ""
        clearLastTrack()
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

    private func scheduleConnectRetry(after delay: TimeInterval) {
        reconnectWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.reconnectWorkItem = nil
            self?.connectRemote()
        }
        reconnectWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func openSpotifyApp() {
        guard let url = URL(string: "spotify://") else { return }
        DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
    }

    private func isTokenError(_ error: Error?) -> Bool {
        guard let error else { return false }
        let text = error.localizedDescription.lowercased()
        return text.contains("token")
            || text.contains("expired")
            || text.contains("authoriz")
            || text.contains("session")
            || text.contains("login")
            || text.contains("401")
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

    func toggleShuffle() {
        guard state == .connected, hasTrack, canToggleShuffle, let playerAPI = appRemote?.playerAPI else { return }
        let newValue = !isShuffling
        playerAPI.setShuffle(newValue) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                self.isShuffling = newValue
                self.errorMessage = nil
            }
        }
    }

    func cycleRepeat() {
        guard state == .connected, hasTrack, canRepeat, let playerAPI = appRemote?.playerAPI else { return }
        let nextState: RepeatState
        let sdkMode: SPTAppRemotePlaybackOptionsRepeatMode
        switch repeatState {
        case .off:
            nextState = .all
            sdkMode = .context
        case .all:
            nextState = .one
            sdkMode = .track
        case .one:
            nextState = .off
            sdkMode = .off
        }
        playerAPI.setRepeatMode(sdkMode) { [weak self] _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                if let error {
                    self.errorMessage = error.localizedDescription
                    return
                }
                self.repeatState = nextState
                self.errorMessage = nil
            }
        }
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
                    self.showLikeNote(shouldSave ? "Saved to Liked Songs" : "Removed from Liked Songs")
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

    private func showLikeNote(_ text: String) {
        likeNoteWorkItem?.cancel()
        likeNote = text
        let work = DispatchWorkItem { [weak self] in
            self?.likeNote = nil
            self?.likeNoteWorkItem = nil
        }
        likeNoteWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
    }

    /// Checks the saved state for the track with Spotify when a song starts.
    private func fetchSavedState(uri: String) {
        guard state == .connected, let userAPI = appRemote?.userAPI else { return }
        userAPI.fetchLibraryState(forURI: uri) { [weak self] result, _ in
            guard let libraryState = result as? SPTAppRemoteLibraryState else { return }
            DispatchQueue.main.async {
                guard let self, self.trackURI == uri, !self.isUpdatingSaved else { return }
                self.isSaved = libraryState.isAdded
            }
        }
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
            likeNoteWorkItem?.cancel()
            likeNoteWorkItem = nil
            likeNote = nil
        }
        trackURI = track.uri
        trackName = track.name
        artistName = track.artist.name
        albumName = track.album.name
        contextTitle = playerState.contextTitle
        contextURI = playerState.contextURI.absoluteString
        duration = Double(track.duration) / 1000.0
        isPaused = playerState.isPaused
        position = Double(playerState.playbackPosition) / 1000.0
        positionDate = Date()
        let restrictions = playerState.playbackRestrictions
        canSeek = restrictions.canSeek
        canSkipNext = restrictions.canSkipNext
        canSkipPrevious = restrictions.canSkipPrevious
        canToggleShuffle = restrictions.canToggleShuffle
        canRepeat = restrictions.canRepeatContext || restrictions.canRepeatTrack
        let options = playerState.playbackOptions
        isShuffling = options.isShuffling
        switch options.repeatMode {
        case .track:
            repeatState = .one
        case .context:
            repeatState = .all
        default:
            repeatState = .off
        }
        if trackChanged || !isUpdatingSaved {
            isSaved = track.isSaved
        }
        errorMessage = nil
        loadArtwork(for: track)
        if savedStateFetchedURI != track.uri {
            savedStateFetchedURI = track.uri
            fetchSavedState(uri: track.uri)
        }
        if trackChanged {
            persistLastTrack()
        }
    }

    private func loadArtwork(for track: SPTAppRemoteTrack) {
        guard artworkKey != track.uri else { return }
        artworkKey = track.uri
        artwork = nil
        appRemote?.imageAPI?.fetchImage(forItem: track, with: CGSize(width: 600, height: 600)) { [weak self] result, _ in
            guard let image = result as? UIImage else { return }
            DispatchQueue.main.async {
                guard let self else { return }
                self.artwork = image
                self.persistLastTrack()
            }
        }
    }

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
            )
        )
    }

    private func restoreLastTrack() {
        guard let saved = LastTrackStore.load() else { return }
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

    private func clearLastTrack() {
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
        isSaved = false
        isUpdatingSaved = false
        isShuffling = false
        repeatState = .off
        canSeek = true
        canSkipNext = true
        canSkipPrevious = true
        canToggleShuffle = true
        canRepeat = true
        savedStateFetchedURI = ""
        likeNote = nil
        LastTrackStore.clear()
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
        guard tokens != nil else {
            appRemote.disconnect()
            state = .disconnected
            return
        }
        reconnectWorkItem?.cancel()
        reconnectWorkItem = nil
        shouldWakeSpotify = false
        didWakeSpotify = false
        didTryRefresh = false
        isAppSignIn = false
        state = .connected
        needsReauthorization = false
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
        if isTokenError(error) {
            if !didTryRefresh, tokens?.refreshToken != nil {
                refreshTokensAndConnect()
            } else {
                clearSavedTokens()
                needsReauthorization = true
                state = .failed("Spotify access expired.")
            }
            return
        }
        if shouldWakeSpotify && !didWakeSpotify {
            // Spotify must be running for App Remote. Open it once after web sign-in.
            didWakeSpotify = true
            state = .disconnected
            openSpotifyApp()
            scheduleConnectRetry(after: 1.8)
            return
        }
        shouldWakeSpotify = false
        state = .failed(error?.localizedDescription ?? "Could not reach Spotify. Open Spotify once, then tap Reconnect.")
    }

    func appRemote(_ appRemote: SPTAppRemote, didDisconnectWithError error: Error?) {
        let now = Date()
        position = livePosition(at: now)
        positionDate = now
        isPaused = true
        isUpdatingSaved = false
        canPlayOnDemand = nil
        savedStateFetchedURI = ""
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
