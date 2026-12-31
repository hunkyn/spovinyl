import SwiftUI
import UIKit

/// Settings sheet: music source, connection, add record, and about.
struct SettingsView: View {
    @EnvironmentObject private var player: PlaybackModel
    @EnvironmentObject private var crate: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var showAddRecord = false
    @State private var confirmForget = false
    @State private var diagnosticsNote: String? = Diagnostics.note()
    @State private var copiedNote = false

    var body: some View {
        ZStack {
            RoomBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    topBar
                    Text("Settings")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                    sourceSection
                    connectionSection
                    crateSection
                    aboutSection
                    if let diagnosticsNote {
                        diagnosticsSection(diagnosticsNote)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 30)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showAddRecord) {
            AddRecordView()
        }
        .confirmationDialog(
            "Forget saved token?",
            isPresented: $confirmForget,
            titleVisibility: .visible
        ) {
            Button("Forget token", role: .destructive) {
                player.forgetSavedToken()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Spovinyl will remove the saved Spotify token from this device. You must connect to Spotify again.")
        }
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 8, height: 8)
                Text("SETTINGS")
                    .font(.caption.weight(.bold))
                    .tracking(3.5)
                    .foregroundStyle(Theme.cream.opacity(0.8))
            }
            Spacer(minLength: 8)
            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.panel))
                    .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close settings")
        }
    }

    // MARK: - Music source

    private var sourceSection: some View {
        card(title: "MUSIC SOURCE") {
            VStack(alignment: .leading, spacing: 10) {
                Picker(
                    "Music source",
                    selection: Binding(
                        get: { player.source },
                        set: { player.setSource($0) }
                    )
                ) {
                    ForEach(MusicSource.allCases) { source in
                        Text(source.name).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityLabel("Music source")

                Text(player.source.detail)
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Connection

    private var connectionSection: some View {
        card(title: player.isAppleMusic ? "APPLE MUSIC" : "SPOTIFY CONNECTION") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    statusIcon
                    VStack(alignment: .leading, spacing: 4) {
                        Text(connectionTitle)
                            .font(.headline)
                            .foregroundStyle(Theme.cream)
                        Text(connectionDetail)
                            .font(.footnote)
                            .foregroundStyle(Theme.creamDim)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if player.isConnected {
                    if player.isAppleMusic {
                        infoRow(label: "Access", value: "Library allowed")
                        infoRow(label: "Account", value: "Managed in the Apple Music app")
                    } else {
                        infoRow(label: "Account", value: "Managed in the Spotify app")
                        infoRow(label: "On-demand playback", value: onDemandText)
                        if player.canPlayOnDemand == false {
                            Text("Spotify reports this account cannot play songs on demand. Some controls stay disabled.")
                                .font(.footnote)
                                .foregroundStyle(Theme.error)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if !player.isConfigured {
                    Text("Set the SPOTIFY_CLIENT_ID repository variable or edit Spovinyl/Config.swift, then rebuild.")
                        .font(.footnote)
                        .foregroundStyle(Theme.creamDim)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button {
                        player.connectOrReconnect()
                    } label: {
                        HStack(spacing: 8) {
                            if isBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .tint(Theme.ink)
                            }
                            Text(connectButtonTitle)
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
                    .accessibilityLabel(connectButtonTitle)

                    if player.isSpotify && player.canConnect {
                        Button {
                            player.connectWithSpotifyApp()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                Text("Use Spotify app sign-in")
                            }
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

                HStack(spacing: 10) {
                    if player.isAppleMusic && player.isConnected {
                        Button {
                            player.refreshNowPlaying()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                Text("Refresh")
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.cream.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Refresh now playing")
                    }
                    Button {
                        openMusicService()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.right.square")
                            Text(player.isAppleMusic ? "Open Apple Music" : "Open Spotify")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(player.isAppleMusic ? "Open Apple Music" : "Open Spotify")

                    if player.isSpotify && player.hasSavedToken {
                        Button {
                            confirmForget = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "key.slash")
                                Text("Forget token")
                            }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.cream.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Forget saved token")
                    }
                }
            }
        }
    }

    private var statusIcon: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 38, height: 38)
            if isBusy {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.cream)
            } else {
                Circle()
                    .fill(dotColor)
                    .frame(width: 11, height: 11)
            }
        }
        .accessibilityHidden(true)
    }

    private var connectionTitle: String {
        switch player.state {
        case .connected:
            return "Connected to \(player.sourceName)"
        case .authorizing:
            if player.isAppleMusic { return "Allow Apple Music access" }
            return player.isAppSignIn ? "Waiting for the Spotify app" : "Sign in to Spotify"
        case .connecting:
            return player.hasTrack ? "Reconnecting..." : "Connecting..."
        case .disconnected:
            return player.hasTrack ? "Connection lost" : "Not connected"
        case .failed:
            return "Could not connect"
        }
    }

    private var connectionDetail: String {
        switch player.state {
        case .connected:
            if player.isAppleMusic {
                return "Spovinyl follows and controls playback in the Music app."
            }
            return "Spovinyl follows and controls playback in Spotify."
        case .authorizing:
            if player.isAppleMusic {
                return "Allow Spovinyl to use Apple Music in the prompt."
            }
            if player.isAppSignIn {
                return "Switch to Spotify and allow access. You return here automatically."
            }
            return "Sign in to Spotify in the window that opens. You return here automatically."
        case .connecting:
            return "Spovinyl is connecting quietly. Your last song stays on the turntable."
        case .disconnected:
            if player.hasTrack {
                return "Your last song is still on screen. Tap Reconnect to link \(player.sourceName) again."
            }
            if player.isAppleMusic {
                return "Connect to Apple Music so the turntable can follow your library."
            }
            return "Connect to Spotify so the turntable can follow playback."
        case .failed(let message):
            if player.isSpotify {
                if player.needsReauthorization {
                    return "Spotify access expired. Tap Allow access again and sign in with Spotify."
                }
                if message.localizedCaseInsensitiveContains("not installed") {
                    return "The Spotify app is not installed. Install it from the App Store, then try again."
                }
                return "\(message) Open Spotify once, then tap Reconnect. If Spotify asks you to sign in again, allow access."
            }
            return message
        }
    }

    private var connectButtonTitle: String {
        switch player.state {
        case .authorizing:
            return player.isAppleMusic ? "Waiting for Apple Music..." : "Waiting for Spotify..."
        case .connecting:
            return "Connecting..."
        case .failed:
            if player.needsReauthorization { return "Allow access again" }
            return player.isAppleMusic ? "Try again" : "Reconnect"
        default:
            if player.isSpotify && (player.hasTrack || player.hasSavedToken) {
                return "Reconnect"
            }
            return "Connect to \(player.sourceName)"
        }
    }

    private func openMusicService() {
        let appURL = URL(string: player.isAppleMusic ? "music://" : "spotify://")!
        let webURL = URL(string: player.isAppleMusic ? "https://music.apple.com" : "https://open.spotify.com")!
        if UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL, options: [:], completionHandler: nil)
        } else {
            UIApplication.shared.open(webURL, options: [:], completionHandler: nil)
        }
    }

    private var onDemandText: String {
        if let canPlayOnDemand = player.canPlayOnDemand {
            return canPlayOnDemand ? "Available" : "Limited (Free account)"
        }
        return player.isConnected ? "Checking..." : "Not connected"
    }

    // MARK: - Crate

    private var crateSection: some View {
        card(title: "CRATE") {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(crateCountText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                    Text(crateHint)
                        .font(.footnote)
                        .foregroundStyle(Theme.creamDim)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button {
                    showAddRecord = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus")
                            .font(.footnote.weight(.bold))
                        Text("Add record")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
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
                .accessibilityLabel("Add record")
            }
        }
    }

    private var crateHint: String {
        if player.isAppleMusic {
            return "Pin an album or playlist from your Apple Music library, or pin the playing album in the crate. Tap a sleeve to play it."
        }
        return "Paste a Spotify link to pin a record. Tap its sleeve in the crate to play it."
    }

    private var crateCountText: String {
        let count = crate.records.count
        if count == 0 {
            return "No pinned records"
        }
        return count == 1 ? "1 pinned record" : "\(count) pinned records"
    }

    // MARK: - About

    private var aboutSection: some View {
        card(title: "ABOUT") {
            VStack(alignment: .leading, spacing: 10) {
                infoRow(label: "Spovinyl", value: versionText)
                Text("Spovinyl is a personal turntable for Spotify and Apple Music. Music plays in your Spotify or Apple Music app. Spovinyl sends commands and shows what is playing.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: URL(string: "https://open.spotify.com")!) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.right.square")
                        Text("open.spotify.com")
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Theme.accent.opacity(0.12)))
                }
                .accessibilityLabel("Open Spotify on the web")
                Text("Playback by Spotify and Apple Music. Song text and album art come from the active service and are not changed.")
                    .font(.caption2)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var versionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "Version \(version) (build \(build))"
    }

    // MARK: - Helpers

    private var isBusy: Bool {
        player.state == .authorizing || player.state == .connecting
    }

    private var dotColor: Color {
        if player.isConnected { return Theme.accent }
        if case .failed = player.state { return Theme.error }
        return Theme.cream.opacity(0.45)
    }

    // MARK: - Last run note

    private func diagnosticsSection(_ note: String) -> some View {
        card(title: "LAST RUN NOTE") {
            VStack(alignment: .leading, spacing: 10) {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = note
                        copiedNote = true
                    } label: {
                        Text(copiedNote ? "Copied" : "Copy note")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Copy last run note")
                    Button {
                        Diagnostics.clearNote()
                        diagnosticsNote = nil
                        copiedNote = false
                    } label: {
                        Text("Clear")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.cream.opacity(0.85))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear last run note")
                }
            }
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
            Spacer(minLength: 8)
            Text(value)
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.trailing)
        }
    }

    private func card<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(1.2)
                .foregroundStyle(Theme.cream.opacity(0.7))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.panelStroke, lineWidth: 1)
        )
    }
}
