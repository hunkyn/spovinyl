import Foundation

/// The music service that plays audio. Spovinyl controls one service at a time.
enum MusicSource: String, Codable, CaseIterable, Identifiable {
    case appleMusic = "apple"
    case spotify = "spotify"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .appleMusic:
            return "Apple Music"
        case .spotify:
            return "Spotify"
        }
    }

    var detail: String {
        switch self {
        case .appleMusic:
            return "Plays from your Apple Music library in the Music app. No sign-in is needed in Spovinyl."
        case .spotify:
            return "Plays from Spotify in the Spotify app with your Spotify account."
        }
    }
}

/// Shared connection state for the music services.
enum PlayerConnectionState: Equatable {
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
            return "Waiting for access..."
        case .connecting:
            return "Connecting..."
        case .connected:
            return "Connected"
        case .failed(let message):
            return message
        }
    }
}

/// Shared repeat state for the transport controls.
enum PlayerRepeatState {
    case off
    case all
    case one
}
