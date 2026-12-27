import SwiftUI
import UIKit

/// Settings sheet: Spotify connection, account info, add record, and about.
struct SettingsView: View {
    @EnvironmentObject private var spotify: SpotifyController
    @EnvironmentObject private var crate: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var showAddRecord = false
    @State private var confirmForget = false

    var body: some View {
        ZStack {
            RoomBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    topBar
                    Text("Settings")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                    connectionSection
                    crateSection
                    aboutSection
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
                spotify.forgetSavedToken()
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

    // MARK: - Spotify connection

    private var connectionSection: some View {
        card(title: "SPOTIFY CONNECTION") {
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

                if spotify.isConnected {
                    infoRow(label: "Account", value: "Managed in the Spotify app")
                    infoRow(label: "On-demand playback", value: onDemandText)
                    if spotify.canPlayOnDemand == false {
                        Text("Spotify reports this account cannot play songs on demand. Some controls stay disabled.")
                            .font(.footnote)
                            .foregroundStyle(Theme.error)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if !spotify.isConfigured {
                    Text("Set the SPOTIFY_CLIENT_ID repository variable or edit Spovinyl/Config.swift, then rebuild.")
                        .font(.footnote)
                        .foregroundStyle(Theme.creamDim)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button {
                        spotify.connectOrReconnect()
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
                    .disabled(!spotify.canConnect)
                    .opacity(spotify.canConnect ? 1 : 0.6)
                    .accessibilityLabel(connectButtonTitle)

                    if spotify.canConnect {
                        Button {
                            spotify.connectWithSpotifyApp()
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
                    Button {
                        openSpotify()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.up.right.square")
                            Text("Open Spotify")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open Spotify")

                    if spotify.hasSavedToken {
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
        switch spotify.state {
        case .connected:
            return "Connected to Spotify"
        case .authorizing:
            return spotify.isAppSignIn ? "Waiting for the Spotify app" : "Sign in to Spotify"
        case .connecting:
            return spotify.hasTrack ? "Reconnecting..." : "Connecting..."
        case .disconnected:
            return spotify.hasTrack ? "Connection lost" : "Not connected"
        case .failed:
            return "Could not connect"
        }
    }

    private var connectionDetail: String {
        switch spotify.state {
        case .connected:
            return "Spovinyl follows and controls playback in Spotify."
        case .authorizing:
            if spotify.isAppSignIn {
                return "Switch to Spotify and allow access. You return here automatically."
            }
            return "Sign in to Spotify in the window that opens. You return here automatically."
        case .connecting:
            return "Spovinyl is connecting quietly. Your last song stays on the turntable."
        case .disconnected:
            if spotify.hasTrack {
                return "Your last song is still on screen. Tap Reconnect to link Spotify again."
            }
            return "Connect to Spotify so the turntable can follow playback."
        case .failed(let message):
            if spotify.needsReauthorization {
                return "Spotify access expired. Tap Allow access again and sign in with Spotify."
            }
            if message.localizedCaseInsensitiveContains("not installed") {
                return "The Spotify app is not installed. Install it from the App Store, then try again."
            }
            return "\(message) Open Spotify once, then tap Reconnect. If Spotify asks you to sign in again, allow access."
        }
    }

    private var connectButtonTitle: String {
        switch spotify.state {
        case .authorizing:
            return "Waiting for Spotify..."
        case .connecting:
            return "Connecting..."
        case .failed:
            return spotify.needsReauthorization ? "Allow access again" : "Reconnect"
        default:
            return spotify.hasTrack || spotify.hasSavedToken ? "Reconnect" : "Connect to Spotify"
        }
    }

    private func openSpotify() {
        let appURL = URL(string: "spotify://")!
        if UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL, options: [:], completionHandler: nil)
        } else if let webURL = URL(string: "https://open.spotify.com") {
            UIApplication.shared.open(webURL, options: [:], completionHandler: nil)
        }
    }

    private var onDemandText: String {
        if let canPlayOnDemand = spotify.canPlayOnDemand {
            return canPlayOnDemand ? "Available" : "Limited (Free account)"
        }
        return spotify.isConnected ? "Checking..." : "Not connected"
    }

    // MARK: - Crate

    private var crateSection: some View {
        card(title: "CRATE") {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(crateCountText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                    Text("Paste a Spotify link to pin a record. Tap its sleeve in the crate to play it.")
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
                Text("Spovinyl is a personal turntable for Spotify. Spotify plays the music. Spovinyl sends commands and shows what is playing.")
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
                Text("Playback by Spotify. Song text and album art come from Spotify and are not changed.")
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
        spotify.state == .authorizing || spotify.state == .connecting
    }

    private var dotColor: Color {
        if spotify.isConnected { return Theme.accent }
        if case .failed = spotify.state { return Theme.error }
        return Theme.cream.opacity(0.45)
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
