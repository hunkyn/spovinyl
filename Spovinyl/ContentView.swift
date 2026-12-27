import SwiftUI

/// Milestone 1: the turntable screen.
struct ContentView: View {
    @EnvironmentObject private var spotify: SpotifyController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Non-nil while the user drags the record or the scrubber (0...1).
    @State private var scrubFraction: Double?

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width >= 760 && geo.size.width > geo.size.height * 1.15
            ZStack {
                RoomBackground()
                TimelineView(
                    .animation(
                        minimumInterval: reduceMotion ? 0.25 : 1.0 / 30.0,
                        paused: spotify.isPaused
                    )
                ) { context in
                    let live = spotify.livePosition(at: context.date)
                    let shown = displaySeconds(live: live)
                    let fraction = displayFraction(live: live)
                    if isLandscape {
                        landscape(shown: shown, fraction: fraction)
                    } else {
                        portrait(width: geo.size.width, shown: shown, fraction: fraction)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .onChange(of: spotify.trackURI) { _, _ in
            scrubFraction = nil
        }
        .onChange(of: spotify.isConnected) { _, connected in
            if !connected {
                scrubFraction = nil
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Layouts

    private func landscape(shown: Double, fraction: Double) -> some View {
        HStack(alignment: .center, spacing: 28) {
            deck(shown: shown)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            sidebar(shown: shown, fraction: fraction)
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }

    private func sidebar(shown: Double, fraction: Double) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 16) {
                header
                SleeveView(artwork: spotify.artwork, title: spotify.trackName, artist: spotify.artistName)
                    .frame(maxWidth: 280)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trackText
                if spotify.isConnected {
                    controls(shown: shown, fraction: fraction)
                } else {
                    connectPanel
                }
                errorBanner
                footer
            }
            .padding(.vertical, 6)
        }
        .frame(width: 340)
    }

    private func portrait(width: CGFloat, shown: Double, fraction: Double) -> some View {
        let sleeveSize = min(150, max(96, width * 0.28))
        return ScrollView(showsIndicators: false) {
            VStack(spacing: 18) {
                header
                deck(shown: shown)
                    .frame(maxWidth: 620)
                HStack(alignment: .top, spacing: 16) {
                    SleeveView(artwork: spotify.artwork, title: spotify.trackName, artist: spotify.artistName)
                        .frame(width: sleeveSize, height: sleeveSize)
                    trackText
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: 620)
                if spotify.isConnected {
                    controls(shown: shown, fraction: fraction)
                        .frame(maxWidth: 620)
                } else {
                    connectPanel
                        .frame(maxWidth: 620)
                }
                errorBanner
                    .frame(maxWidth: 620)
                footer
                    .frame(maxWidth: 620)
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 26)
            .frame(maxWidth: 660)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Pieces

    private func deck(shown: Double) -> some View {
        TurntableDeck(
            title: spotify.trackName,
            artist: spotify.artistName,
            position: shown,
            duration: spotify.duration,
            isPlaying: !spotify.isPaused && spotify.isConnected && spotify.hasTrack,
            hasTrack: spotify.hasTrack,
            isScrubbing: scrubFraction != nil,
            reduceMotion: reduceMotion,
            onScrubChange: { value in
                guard spotify.canSeek, spotify.hasTrack, spotify.duration > 0 else { return }
                scrubFraction = min(max(value, 0), 1)
            },
            onScrubEnd: { value in
                endScrub(at: value)
            }
        )
        .aspectRatio(1.22, contentMode: .fit)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func controls(shown: Double, fraction: Double) -> some View {
        ControlBar(
            isPaused: spotify.isPaused,
            hasTrack: spotify.hasTrack,
            canSeek: spotify.canSeek && spotify.hasTrack && spotify.duration > 0,
            canSkipNext: spotify.canSkipNext,
            canSkipPrevious: spotify.canSkipPrevious,
            duration: spotify.duration,
            position: shown,
            fraction: fraction,
            onScrubBegin: { beginScrub(at: fraction) },
            onScrubChange: { value in
                guard spotify.canSeek, spotify.hasTrack, spotify.duration > 0 else { return }
                scrubFraction = min(max(value, 0), 1)
            },
            onScrubEnd: { endScrub() },
            onTogglePlayPause: { spotify.togglePlayPause() },
            onPrevious: { spotify.skipToPrevious() },
            onNext: { spotify.skipToNext() }
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 8, height: 8)
                Text("SPOVINYL")
                    .font(.caption.weight(.bold))
                    .tracking(3.5)
                    .foregroundStyle(Theme.cream.opacity(0.8))
            }
            Spacer(minLength: 8)
            statusPill
        }
    }

    private var statusPill: some View {
        HStack(spacing: 6) {
            if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.cream)
            } else {
                Circle()
                    .fill(spotify.isConnected ? Theme.accent : (isFailed ? Theme.error : Theme.cream.opacity(0.4)))
                    .frame(width: 7, height: 7)
            }
            Text(statusText)
                .font(.caption2.weight(.medium))
                .foregroundStyle(Theme.cream.opacity(0.8))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.panel))
        .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Spotify status: \(spotify.state.label)")
    }

    private var trackText: some View {
        VStack(alignment: .leading, spacing: 4) {
            if spotify.hasTrack {
                Text(spotify.trackName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                Text(spotify.artistName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.cream.opacity(0.86))
                    .lineLimit(1)
                Text(spotify.albumName)
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .lineLimit(1)
                if !spotify.contextTitle.isEmpty {
                    Text("From \(spotify.contextTitle)")
                        .font(.caption)
                        .foregroundStyle(Theme.creamDim)
                        .lineLimit(1)
                }
            } else if spotify.isConnected {
                Text("Nothing playing")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Start a song in Spotify. The turntable follows whatever Spotify plays.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Your turntable")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Connect to Spotify to spin your records.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
            }
        }
    }

    @ViewBuilder
    private var connectPanel: some View {
        if !spotify.isConfigured {
            VStack(alignment: .leading, spacing: 8) {
                Text("Spotify Client ID is not set")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Set the SPOTIFY_CLIENT_ID repository variable or edit Spovinyl/Config.swift, then rebuild.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
        } else {
            VStack(alignment: .leading, spacing: 12) {
                connectMessage
                Button {
                    spotify.connect()
                } label: {
                    HStack(spacing: 8) {
                        if isBusy {
                            ProgressView()
                                .controlSize(.small)
                                .tint(Theme.ink)
                        }
                        Text(connectTitle)
                            .font(.headline)
                            .foregroundStyle(Theme.ink)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Theme.accent, Theme.accentDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                }
                .buttonStyle(.plain)
                .disabled(!spotify.canConnect)
                .opacity(spotify.canConnect ? 1 : 0.6)
                .accessibilityLabel(connectTitle)
            }
        }
    }

    @ViewBuilder
    private var connectMessage: some View {
        if case .failed(let message) = spotify.state {
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.error)
                .fixedSize(horizontal: false, vertical: true)
        } else if isBusy {
            Text("Switch to the Spotify app and allow access. You return to Spovinyl automatically.")
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text("Open Spotify, then connect so the turntable can follow and control playback.")
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = spotify.errorMessage, spotify.isConnected {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.error)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.cream.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    spotify.dismissError()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.creamDim)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss error")
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(Theme.error.opacity(0.12)))
            .overlay(
                RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.error.opacity(0.3), lineWidth: 1)
            )
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Text("Playback by Spotify")
                .font(.caption2)
                .foregroundStyle(Theme.creamDim)
            Spacer(minLength: 0)
            Link(destination: URL(string: "https://open.spotify.com")!) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.right.square")
                    Text("OPEN SPOTIFY")
                        .tracking(1)
                }
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.accent.opacity(0.12)))
            }
            .accessibilityLabel("Open Spotify")
        }
    }

    // MARK: - State helpers

    private var isBusy: Bool {
        spotify.state == .authorizing || spotify.state == .connecting
    }

    private var isFailed: Bool {
        if case .failed = spotify.state { return true }
        return false
    }

    private var statusText: String {
        switch spotify.state {
        case .disconnected:
            return "Not connected"
        case .authorizing:
            return "Check Spotify"
        case .connecting:
            return "Connecting"
        case .connected:
            return "Connected"
        case .failed:
            return "Connection failed"
        }
    }

    private var connectTitle: String {
        switch spotify.state {
        case .authorizing:
            return "Waiting for Spotify..."
        case .connecting:
            return "Connecting..."
        case .failed:
            return "Try again"
        default:
            return "Connect to Spotify"
        }
    }

    private func displaySeconds(live: Double) -> Double {
        if let scrubFraction {
            return scrubFraction * spotify.duration
        }
        return live
    }

    private func displayFraction(live: Double) -> Double {
        if let scrubFraction { return scrubFraction }
        guard spotify.duration > 0 else { return 0 }
        return min(max(live / spotify.duration, 0), 1)
    }

    private func beginScrub(at fraction: Double) {
        guard spotify.hasTrack, spotify.duration > 0, spotify.canSeek else { return }
        scrubFraction = min(max(fraction, 0), 1)
    }

    private func endScrub(at fraction: Double? = nil) {
        guard let current = fraction ?? scrubFraction else { return }
        let clamped = min(max(current, 0), 1)
        scrubFraction = nil
        guard spotify.hasTrack, spotify.duration > 0, spotify.canSeek else { return }
        spotify.seek(to: clamped * spotify.duration)
    }
}
