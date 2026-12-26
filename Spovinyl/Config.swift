import Foundation

/// Values from the Spotify developer dashboard (https://developer.spotify.com/dashboard).
enum Config {
    /// Client ID of the "Spovinyl" Spotify app. Not a secret.
    /// The placeholder is replaced in CI when the repository variable SPOTIFY_CLIENT_ID is set.
    static let spotifyClientID = "a314a0d53c8246df9faf82e2b9a0bd24"

    /// Must match the redirect URI registered in the Spotify dashboard.
    static let redirectURI = URL(string: "spovinyl://callback")!

    /// Must match the bundle ID registered in the Spotify dashboard.
    static let bundleID = "com.spovinyl.app"

    static var isSpotifyConfigured: Bool {
        !spotifyClientID.isEmpty && spotifyClientID != "YOUR_SPOTIFY_CLIENT_ID"
    }
}
