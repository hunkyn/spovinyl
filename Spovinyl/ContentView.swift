import SwiftUI

/// Milestone 1: the turntable screen.
/// The vinyl is the focus. Song details are plain text under the deck (no card),
/// and the transport controls sit at the bottom of the screen.
struct ContentView: View {
    @EnvironmentObject private var player: PlaybackModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Non-nil while the user drags the record or the scrubber (0...1).
    @State private var scrubFraction: Double?
    @State private var showCrate = false
    @State private var showSettings = false

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width >= 760 && geo.size.width > geo.size.height * 1.15
            ZStack {
                RoomBackground()
                TimelineView(
                    .animation(
                        minimumInterval: reduceMotion ? 0.25 : 1.0 / 60.0,
                        paused: player.isPaused
                    )
                ) { context in
                    let live = player.livePosition(at: context.date)
                    let shown = displaySeconds(live: live)
                    let fraction = displayFraction(live: live)
                    if isLandscape {
                        landscape(shown: shown, fraction: fraction, height: geo.size.height)
                    } else {
                        portrait(shown: shown, fraction: fraction)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay(alignment: .top) {
            if let note = player.likeNote {
                Text(note)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.55)))
                    .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                    .padding(.top, 54)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityLabel(note)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: player.likeNote)
        .onChange(of: player.trackURI) { _, _ in
            scrubFraction = nil
        }
        .onChange(of: player.isConnected) { _, connected in
            if !connected {
                scrubFraction = nil
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showCrate) {
            CrateView()
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
    }

    // MARK: - Layouts

    private func landscape(shown: Double, fraction: Double, height: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 28) {
            deck(shown: shown)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if height < 520 {
                ScrollView(showsIndicators: false) {
                    sidebar(shown: shown, fraction: fraction, pinned: false)
                }
                .frame(width: 340)
            } else {
                sidebar(shown: shown, fraction: fraction, pinned: true)
                    .frame(width: 340)
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 22)
    }

    private func sidebar(shown: Double, fraction: Double, pinned: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if pinned {
                Spacer(minLength: 6)
            }
            trackText(centered: false)
            errorBanner
            playbackSection(shown: shown, fraction: fraction)
        }
        .padding(.vertical, 6)
    }

    private func portrait(shown: Double, fraction: Double) -> some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 20)
                .padding(.top, 8)
            deck(shown: shown)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            VStack(spacing: 10) {
                trackText(centered: true)
                errorBanner
                playbackSection(shown: shown, fraction: fraction)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: 760)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Pieces

    private func deck(shown: Double) -> some View {
        TurntableDeck(
            artwork: player.artwork,
            title: player.trackName,
            artist: player.artistName,
            position: shown,
            isPlaying: !player.isPaused && player.isConnected && player.hasTrack,
            hasTrack: player.hasTrack,
            reduceMotion: reduceMotion,
            onScrubChange: { value in
                guard player.canSeek, player.hasTrack, player.duration > 0 else { return }
                scrubFraction = min(max(value, 0), 1)
            },
            onScrubEnd: { value in
                endScrub(at: value)
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Shows the controls when connected. If a song was on screen, a quiet
    /// reconnect note takes the place of the controls while the service reconnects.
    @ViewBuilder
    private func playbackSection(shown: Double, fraction: Double) -> some View {
        if player.isConnected {
            controls(shown: shown, fraction: fraction)
        } else if player.hasTrack {
            quietReconnect
        } else {
            connectPanel
        }
    }

    private var quietReconnect: some View {
        Group {
            if isBusy {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.cream)
                    Text(busyWaitText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Theme.creamDim)
                }
            } else {
                HStack(spacing: 10) {
                    Text("\(player.sourceName) is offline")
                        .font(.footnote)
                        .foregroundStyle(Theme.creamDim)
                    Button {
                        player.connectOrReconnect()
                    } label: {
                        Text("Reconnect")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(
                                Capsule().fill(
                                    LinearGradient(
                                        colors: [Theme.accent, Theme.accentDeep],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(!player.canConnect)
                    .opacity(player.canConnect ? 1 : 0.6)
                    .accessibilityLabel("Reconnect to \(player.sourceName)")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var busyWaitText: String {
        if player.state == .authorizing {
            return player.isAppleMusic ? "Waiting for Apple Music..." : "Waiting for Spotify..."
        }
        return "Reconnecting to \(player.sourceName)..."
    }

    private func controls(shown: Double, fraction: Double) -> some View {
        ControlBar(
            isPaused: player.isPaused,
            hasTrack: player.hasTrack,
            canSeek: player.canSeek && player.hasTrack && player.duration > 0,
            canSkipNext: player.canSkipNext,
            canSkipPrevious: player.canSkipPrevious,
            isSaved: player.isSaved,
            isUpdatingSaved: player.isUpdatingSaved,
            canLike: player.canLike,
            isShuffling: player.isShuffling,
            canToggleShuffle: player.canToggleShuffle,
            repeatState: player.repeatState,
            canRepeat: player.canRepeat,
            duration: player.duration,
            position: shown,
            fraction: fraction,
            onScrubBegin: { beginScrub(at: fraction) },
            onScrubChange: { value in
                guard player.canSeek, player.hasTrack, player.duration > 0 else { return }
                scrubFraction = min(max(value, 0), 1)
            },
            onScrubEnd: { endScrub() },
            onTogglePlayPause: { player.togglePlayPause() },
            onPrevious: { player.skipToPrevious() },
            onNext: { player.skipToNext() },
            onToggleSaved: { player.toggleSaved() },
            onToggleShuffle: { player.toggleShuffle() },
            onCycleRepeat: { player.cycleRepeat() }
        )
    }

    private var header: some View {
        ViewThatFits(in: .horizontal) {
            headerRow(showBrand: true, showCrateTitle: true)
            headerRow(showBrand: true, showCrateTitle: false)
            headerRow(showBrand: false, showCrateTitle: false)
        }
    }

    private func headerRow(showBrand: Bool, showCrateTitle: Bool) -> some View {
        HStack(alignment: .center, spacing: 8) {
            if showBrand {
                HStack(spacing: 8) {
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 8, height: 8)
                    Text("SPOVINYL")
                        .font(.caption.weight(.bold))
                        .tracking(3.5)
                        .foregroundStyle(Theme.cream.opacity(0.8))
                        .fixedSize()
                }
            }
            Spacer(minLength: 4)
            Button {
                showCrate = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.stack.fill")
                        .font(.caption2.weight(.semibold))
                    if showCrateTitle {
                        Text("CRATE")
                            .font(.caption2.weight(.semibold))
                            .tracking(1)
                    }
                }
                .foregroundStyle(Theme.cream.opacity(0.85))
                .padding(.horizontal, showCrateTitle ? 10 : 8)
                .padding(.vertical, 6)
                .background(Capsule().fill(Theme.panel))
                .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open crate")
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.cream.opacity(0.85))
                    .frame(width: 30, height: 28)
                    .background(Capsule().fill(Theme.panel))
                    .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open settings")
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
                    .fill(player.isConnected ? Theme.accent : (isFailed ? Theme.error : Theme.cream.opacity(0.4)))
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
        .accessibilityLabel("\(player.sourceName) status: \(statusText)")
    }

    private func trackText(centered: Bool) -> some View {
        VStack(alignment: centered ? .center : .leading, spacing: 4) {
            if player.hasTrack {
                Text(player.trackName)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                Text(player.artistName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.cream.opacity(0.86))
                    .lineLimit(1)
                Text(player.albumName)
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .lineLimit(1)
            } else if player.isConnected {
                Text("Nothing playing")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text(nothingPlayingHint)
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
                if player.isAppleMusic {
                    Button {
                        player.refreshNowPlaying()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.clockwise")
                            Text("Refresh")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 2)
                    .accessibilityLabel("Refresh now playing")
                }
            } else {
                Text("Your turntable")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Connect to \(player.sourceName) to spin your records.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
            }
        }
        .multilineTextAlignment(centered ? .center : .leading)
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }

    private var nothingPlayingHint: String {
        if player.isAppleMusic {
            return "Start a song in the Music app. When you come back here, the turntable follows it. If a song is already playing, tap Refresh."
        }
        return "Start a song in Spotify. The turntable follows whatever Spotify plays."
    }

    @ViewBuilder
    private var connectPanel: some View {
        if !player.isConfigured {
            VStack(alignment: .leading, spacing: 8) {
                Text("Spotify Client ID is not set")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Set the SPOTIFY_CLIENT_ID repository variable or edit Spovinyl/Config.swift, then rebuild. To use Apple Music now, choose Apple Music in Settings.")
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
                    player.connectOrReconnect()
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
                .disabled(!player.canConnect)
                .opacity(player.canConnect ? 1 : 0.6)
                .accessibilityLabel(connectTitle)

                if player.isSpotify && player.canConnect {
                    Button {
                        player.connectWithSpotifyApp()
                    } label: {
                        Text("Use Spotify app sign-in")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.cream.opacity(0.85))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sign in with the Spotify app")
                }
            }
        }
    }

    @ViewBuilder
    private var connectMessage: some View {
        if case .failed(let message) = player.state {
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.error)
                .fixedSize(horizontal: false, vertical: true)
            if player.needsReauthorization {
                Text("Tap Allow access again and sign in with Spotify.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if player.state == .authorizing {
            Text(authorizingHint)
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
        } else if player.state == .connecting {
            Text("Connecting to \(player.sourceName)...")
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            Text(connectHint)
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var authorizingHint: String {
        if player.isAppleMusic {
            return "Allow Spovinyl to use Apple Music in the prompt."
        }
        if player.isAppSignIn {
            return "Switch to the Spotify app and allow access. You return to Spovinyl automatically."
        }
        return "Sign in to Spotify in the window that opens. You return to Spovinyl automatically."
    }

    private var connectHint: String {
        if player.isAppleMusic {
            return "Connect to Apple Music so the turntable can follow and control your library."
        }
        return "Open Spotify, then connect so the turntable can follow and control playback."
    }

    @ViewBuilder
    private var errorBanner: some View {
        if let message = player.errorMessage, player.isConnected {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.error)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.cream.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button {
                    player.dismissError()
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

    // MARK: - State helpers

    private var isBusy: Bool {
        player.state == .authorizing || player.state == .connecting
    }

    private var isFailed: Bool {
        if case .failed = player.state { return true }
        return false
    }

    private var statusText: String {
        switch player.state {
        case .disconnected:
            return player.hasTrack ? "Offline" : "Not connected"
        case .authorizing:
            return player.isAppleMusic ? "Allow access" : "Check Spotify"
        case .connecting:
            return player.hasTrack ? "Reconnecting" : "Connecting"
        case .connected:
            return "Connected"
        case .failed:
            return player.hasTrack ? "Offline" : "Connection failed"
        }
    }

    private var connectTitle: String {
        switch player.state {
        case .authorizing:
            return player.isAppleMusic ? "Waiting for Apple Music..." : "Waiting for Spotify..."
        case .connecting:
            return "Connecting..."
        case .failed:
            return player.needsReauthorization ? "Allow access again" : "Try again"
        default:
            return "Connect to \(player.sourceName)"
        }
    }

    private func displaySeconds(live: Double) -> Double {
        if let scrubFraction {
            let duration = player.duration
            let value = scrubFraction * duration
            return duration.isFinite && duration > 0 && value.isFinite ? value : 0
        }
        return live.isFinite ? live : 0
    }

    private func displayFraction(live: Double) -> Double {
        if let scrubFraction {
            return scrubFraction.isFinite ? min(max(scrubFraction, 0), 1) : 0
        }
        let duration = player.duration
        guard duration.isFinite, duration > 0, live.isFinite else { return 0 }
        let value = live / duration
        return value.isFinite ? min(max(value, 0), 1) : 0
    }

    private func beginScrub(at fraction: Double) {
        guard player.hasTrack, player.duration > 0, player.canSeek else { return }
        scrubFraction = min(max(fraction, 0), 1)
    }

    private func endScrub(at fraction: Double? = nil) {
        guard let current = fraction ?? scrubFraction else { return }
        let clamped = min(max(current, 0), 1)
        scrubFraction = nil
        guard player.hasTrack, player.duration > 0, player.canSeek else { return }
        player.seek(to: clamped * player.duration)
    }
}
