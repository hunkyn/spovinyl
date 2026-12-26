import SwiftUI

/// Milestone 0 screen: proves the Spotify connection on the real device.
/// The turntable UI comes in the next milestone.
struct ContentView: View {
    @EnvironmentObject private var spotify: SpotifyController

    private let accent = Color(red: 0.12, green: 0.73, blue: 0.33)

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.08, blue: 0.08)
                .ignoresSafeArea()
            ScrollView {
                VStack(spacing: 20) {
                    header
                    statusBadge
                    artworkView
                    trackInfo
                    controls
                    messageArea
                }
                .padding(32)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        VStack(spacing: 4) {
            Text("Spovinyl")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
            Text("Spotify connection test")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
            Text("Open Spotify on this device or another device and play a song. It shows up here.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
    }

    private var statusBadge: some View {
        Text(spotify.state.label)
            .font(.footnote.weight(.medium))
            .foregroundStyle(spotify.isConnected ? accent : .white.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(Color.white.opacity(0.08))
            )
    }

    private var artworkView: some View {
        Group {
            if let image = spotify.artwork {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 240, maxHeight: 240)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.white.opacity(0.08))
                    .frame(width: 240, height: 240)
                    .overlay(
                        Text("Album art")
                            .font(.footnote)
                            .foregroundStyle(.white.opacity(0.4))
                    )
            }
        }
    }

    private var trackInfo: some View {
        VStack(spacing: 6) {
            Text(spotify.hasTrack ? spotify.trackName : "Nothing playing")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
            if spotify.hasTrack {
                Text(spotify.artistName)
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
                Text(spotify.albumName)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
                if !spotify.contextTitle.isEmpty {
                    Text("From: \(spotify.contextTitle)")
                        .font(.footnote)
                        .foregroundStyle(.white.opacity(0.6))
                }
                Text("\(format(spotify.position)) / \(format(spotify.duration))")
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 14) {
            if spotify.isConnected {
                Button {
                    spotify.togglePlayPause()
                } label: {
                    Label(
                        spotify.isPaused ? "Play" : "Pause",
                        systemImage: spotify.isPaused ? "play.fill" : "pause.fill"
                    )
                    .font(.title3.weight(.semibold))
                    .padding(.horizontal, 28)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(!spotify.hasTrack)

                Button("Disconnect") {
                    spotify.disconnect()
                }
                .buttonStyle(.bordered)
                .tint(.white.opacity(0.8))
            } else {
                Button {
                    spotify.connect()
                } label: {
                    Text(connectButtonTitle)
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 28)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                .disabled(!spotify.canConnect)
            }
        }
    }

    private var connectButtonTitle: String {
        switch spotify.state {
        case .authorizing:
            return "Waiting for Spotify..."
        case .connecting:
            return "Connecting..."
        default:
            return "Connect to Spotify"
        }
    }

    @ViewBuilder
    private var messageArea: some View {
        if let message = spotify.errorMessage {
            Text(message)
                .font(.footnote)
                .foregroundStyle(Color(red: 1.0, green: 0.45, blue: 0.4))
                .multilineTextAlignment(.center)
        }
        if !spotify.isConfigured {
            VStack(alignment: .leading, spacing: 6) {
                Text("Spotify Client ID is not set")
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("1. Create an app at developer.spotify.com/dashboard.")
                Text("2. Use the redirect URI spovinyl://callback and bundle ID \(Config.bundleID).")
                Text("3. Put the Client ID in Spovinyl/Config.swift, or set the SPOTIFY_CLIENT_ID repository variable.")
            }
            .font(.footnote)
            .foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06))
            )
        }
    }

    private func format(_ milliseconds: Int) -> String {
        let seconds = max(milliseconds, 0) / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
