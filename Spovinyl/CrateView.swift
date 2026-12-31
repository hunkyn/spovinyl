import SwiftUI
import UIKit

/// The crate: a shelf of pinned records.
/// Tap a sleeve to play it on the turntable. Tap and hold to remove it.
struct CrateView: View {
    @EnvironmentObject private var player: PlaybackModel
    @EnvironmentObject private var crate: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var showAdd = false
    @State private var recordToRemove: PinnedRecord?
    @State private var recordMenu: PinnedRecord?
    @State private var recordToRename: PinnedRecord?
    @State private var renameText = ""
    @State private var message: String?
    @State private var playingID: UUID?

    private let columns = [
        GridItem(.adaptive(minimum: 140, maximum: 200), spacing: 18, alignment: .top)
    ]

    var body: some View {
        ZStack {
            RoomBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    topBar
                    crateHeader
                    if let message {
                        banner(message)
                    }
                    if crate.records.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                            ForEach(crate.records) { record in
                                recordCard(record)
                            }
                        }
                    }
                }
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 30)
                .frame(maxWidth: 920)
                .frame(maxWidth: .infinity)
            }
            .confirmationDialog(
                recordMenu?.title ?? "Record options",
                isPresented: Binding(
                    get: { recordMenu != nil },
                    set: { if !$0 { recordMenu = nil } }
                ),
                titleVisibility: .visible,
                presenting: recordMenu
            ) { record in
                Button("Play on turntable") {
                    recordMenu = nil
                    play(record)
                }
                Button("Rename…") {
                    recordMenu = nil
                    renameText = record.title
                    recordToRename = record
                }
                Button(openActionTitle(record)) {
                    recordMenu = nil
                    openInMusicService(record)
                }
                Button("Remove from crate", role: .destructive) {
                    recordMenu = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                        recordToRemove = record
                    }
                }
                Button("Cancel", role: .cancel) {
                    recordMenu = nil
                }
            } message: { record in
                Text("Choose what to do with “\(record.title)”")
            }
        }
        .preferredColorScheme(.dark)
        .alert(
            "Rename record",
            isPresented: Binding(
                get: { recordToRename != nil },
                set: { if !$0 { recordToRename = nil } }
            )
        ) {
            TextField("Name", text: $renameText)
            Button("Save") {
                if let record = recordToRename {
                    crate.rename(record, to: renameText)
                }
                recordToRename = nil
            }
            Button("Cancel", role: .cancel) {
                recordToRename = nil
            }
        } message: {
            Text("This changes only the name in your crate.")
        }
        .sheet(isPresented: $showAdd) {
            AddRecordView()
        }
        .confirmationDialog(
            "Remove record?",
            isPresented: Binding(
                get: { recordToRemove != nil },
                set: { if !$0 { recordToRemove = nil } }
            ),
            titleVisibility: .visible,
            presenting: recordToRemove
        ) { record in
            Button("Remove “\(record.title)”", role: .destructive) {
                crate.remove(record)
                recordToRemove = nil
            }
            Button("Cancel", role: .cancel) {
                recordToRemove = nil
            }
        } message: { _ in
            Text("This removes the pin. It does not change your music library.")
        }
    }

    // MARK: - Pieces

    private var topBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 8, height: 8)
                Text("CRATE")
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
            .accessibilityLabel("Close crate")
        }
    }

    private var crateHeader: some View {
        VStack(alignment: .leading, spacing: 12) {
            heading
            if let albumURI = playingAlbumURI {
                let pinned = crate.contains(uri: albumURI)
                Button {
                    pinPlayingAlbum()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: pinned ? "checkmark.circle.fill" : "plus.circle")
                            .font(.caption.weight(.bold))
                        Text(pinned ? "Playing album is pinned" : "Pin playing album")
                            .font(.footnote.weight(.semibold))
                    }
                    .foregroundStyle(pinned ? Theme.accent : Theme.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background {
                        if pinned {
                            Capsule().fill(Theme.panel)
                        } else {
                            Capsule().fill(
                                LinearGradient(
                                    colors: [Theme.accent, Theme.accentDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        }
                    }
                    .overlay(
                        Capsule().strokeBorder(
                            pinned ? Theme.accent.opacity(0.4) : Color.clear,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(.plain)
                .disabled(pinned)
                .accessibilityLabel(pinned ? "Playing album is pinned" : "Pin playing album")
            }
        }
    }

    private var playingAlbumURI: String? {
        guard player.isAppleMusic, player.isConnected, player.hasTrack else { return nil }
        let uri = player.albumURI
        return uri.isEmpty ? nil : uri
    }

    private func pinPlayingAlbum() {
        guard let item = player.currentAppleAlbumItem() else {
            message = "This album is not in your Apple Music library."
            return
        }
        message = nil
        if !crate.add(
            uri: item.uri,
            kind: item.kind,
            title: item.title,
            subtitle: item.subtitle,
            imageData: item.imageData
        ) {
            message = "This album is already in your crate."
        }
    }

    private var heading: some View {
        HStack(alignment: .bottom, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pinned records")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                Text("Tap a sleeve to play it. Tap and hold to remove it.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button {
                showAdd = true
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

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 38, weight: .medium))
                .foregroundStyle(Theme.accent.opacity(0.85))
            Text("Your crate is empty")
                .font(.headline)
                .foregroundStyle(Theme.cream)
            Text(emptyStateText)
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                showAdd = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.footnote.weight(.bold))
                    Text("Add your first record")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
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
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 46)
        .padding(.horizontal, 22)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.panel))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Theme.panelStroke, lineWidth: 1)
        )
    }

    private var emptyStateText: String {
        if player.isAppleMusic {
            return "Tap Add record to pin an album or playlist from your Apple Music library, or tap Pin playing album. Then tap its sleeve to play it on the turntable."
        }
        return "Paste a Spotify link to pin a track, album, or playlist. Then tap its sleeve to play it on the turntable."
    }

    private func banner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.error)
            Text(text)
                .font(.footnote)
                .foregroundStyle(Theme.cream.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                message = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.creamDim)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss message")
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.error.opacity(0.12)))
        .overlay(
            RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.error.opacity(0.3), lineWidth: 1)
        )
    }

    private func recordCard(_ record: PinnedRecord) -> some View {
        let current = isCurrent(record)
        return VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.16, green: 0.13, blue: 0.11),
                                    Color(red: 0.08, green: 0.065, blue: 0.055)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    if let data = record.imageData, let image = UIImage(data: data) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(7)
                    } else {
                        VStack(spacing: 6) {
                            Image(systemName: RecordLink.symbol(forKind: record.kind))
                                .font(.system(size: 28, weight: .medium))
                            Text(RecordLink.label(forKind: record.kind))
                                .font(.caption2.weight(.medium))
                        }
                        .foregroundStyle(Theme.cream.opacity(0.5))
                    }
                    if playingID == record.id {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.black.opacity(0.35))
                        ProgressView()
                            .tint(Theme.cream)
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            current ? Theme.accent.opacity(0.75) : Color.white.opacity(0.10),
                            lineWidth: current ? 2 : 1
                        )
                )
                .shadow(color: .black.opacity(0.45), radius: 10, x: 0, y: 6)

                Text(record.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if !record.subtitle.isEmpty {
                    Text(record.subtitle)
                        .font(.caption)
                        .foregroundStyle(Theme.creamDim)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                play(record)
            }
            .onLongPressGesture(minimumDuration: 0.55) {
                recordMenu = record
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(accessibilityText(for: record))
            .accessibilityHint("Tap to play. Tap and hold for options.")
            .accessibilityAction {
                play(record)
            }
            .accessibilityAction(named: "Rename") {
                renameText = record.title
                recordToRename = record
            }
            .accessibilityAction(named: Text(openActionTitle(record))) {
                openInMusicService(record)
            }
            .accessibilityAction(named: "Remove from crate") {
                recordToRemove = record
            }

            HStack(spacing: 8) {
                Text(RecordLink.label(forKind: record.kind).uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(1.2)
                    .foregroundStyle(Theme.accent.opacity(0.9))
                if current {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(Theme.accent)
                            .frame(width: 5, height: 5)
                        Text("NOW PLAYING")
                            .font(.system(size: 9, weight: .semibold))
                            .tracking(1.2)
                            .foregroundStyle(Theme.accent)
                    }
                }
                Spacer(minLength: 4)
                recordMenuButton(record)
            }
        }
    }

    private func recordMenuButton(_ record: PinnedRecord) -> some View {
        Menu {
            Button {
                play(record)
            } label: {
                Label("Play on turntable", systemImage: "play.fill")
            }
            Button {
                renameText = record.title
                recordToRename = record
            } label: {
                Label("Rename…", systemImage: "pencil")
            }
            Button {
                openInMusicService(record)
            } label: {
                Label(openActionTitle(record), systemImage: "arrow.up.right.square")
            }
            Divider()
            Button(role: .destructive) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    recordToRemove = record
                }
            } label: {
                Label("Remove from crate", systemImage: "trash")
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.caption.weight(.bold))
                .foregroundStyle(Theme.cream.opacity(0.75))
                .frame(width: 34, height: 26)
                .background(Capsule().fill(Theme.panel))
                .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(record.title)")
    }

    private func isCurrent(_ record: PinnedRecord) -> Bool {
        guard player.isConnected, player.hasTrack else { return false }
        if record.uri == player.trackURI { return true }
        if !player.contextURI.isEmpty && record.uri == player.contextURI { return true }
        if player.isAppleMusic && !player.albumURI.isEmpty && record.uri == player.albumURI { return true }
        return false
    }

    private func openActionTitle(_ record: PinnedRecord) -> String {
        record.uri.hasPrefix("applemusic:") ? "Open in Apple Music" : "Open in Spotify"
    }

    private func openInMusicService(_ record: PinnedRecord) {
        if record.uri.hasPrefix("applemusic:") {
            let appURL = URL(string: "music://")!
            if UIApplication.shared.canOpenURL(appURL) {
                UIApplication.shared.open(appURL, options: [:], completionHandler: nil)
            } else if let webURL = URL(string: "https://music.apple.com") {
                UIApplication.shared.open(webURL, options: [:], completionHandler: nil)
            }
            return
        }
        guard let url = spotifyWebURL(for: record.uri) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    private func spotifyWebURL(for uri: String) -> URL? {
        let parts = uri.split(separator: ":").map(String.init)
        guard parts.count >= 3, parts[0].lowercased() == "spotify" else {
            return URL(string: "https://open.spotify.com")
        }
        if parts[1].lowercased() == "user" {
            if parts.count >= 5, parts[3].lowercased() == "playlist" {
                return URL(string: "https://open.spotify.com/playlist/\(parts[4])")
            }
            if parts.count >= 4, parts[3].lowercased() == "collection" {
                return URL(string: "https://open.spotify.com/collection/tracks")
            }
            return URL(string: "https://open.spotify.com")
        }
        return URL(string: "https://open.spotify.com/\(parts[1])/\(parts[2])")
    }

    private func accessibilityText(for record: PinnedRecord) -> String {
        var parts = [record.title]
        if !record.subtitle.isEmpty { parts.append(record.subtitle) }
        parts.append(RecordLink.label(forKind: record.kind))
        if isCurrent(record) { parts.append("Now playing") }
        return parts.joined(separator: ", ")
    }

    private func play(_ record: PinnedRecord) {
        guard playingID == nil else { return }
        guard player.isConnected else {
            message = "Connect to \(player.sourceName) on the turntable first, then tap the sleeve to play."
            return
        }
        message = nil
        playingID = record.id
        player.play(uri: record.uri) { success in
            playingID = nil
            if success {
                dismiss()
            } else {
                message = player.errorMessage ?? "\(player.sourceName) could not play this record."
                player.dismissError()
            }
        }
    }
}

/// Add a record to the crate. Spotify uses a pasted link; Apple Music uses the user's library.
struct AddRecordView: View {
    @EnvironmentObject private var player: PlaybackModel
    @EnvironmentObject private var crate: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var link = ""
    @State private var name = ""
    @State private var message: String?
    @State private var isAdding = false

    @State private var appleContents: AppleLibraryContents?
    @State private var isLoadingLibrary = false
    @State private var appleMessage: String?
    @State private var query = ""

    var body: some View {
        ZStack {
            RoomBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    if player.isAppleMusic {
                        appleContent
                    } else {
                        spotifyContent
                    }
                }
                .padding(22)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
        .task(id: player.source) {
            if player.isAppleMusic && player.isConnected && appleContents == nil {
                loadAppleLibrary()
            }
        }
        .onChange(of: player.isConnected) { _, connected in
            if connected && player.isAppleMusic && appleContents == nil {
                loadAppleLibrary()
            }
        }
    }

    // MARK: - Apple Music library

    @ViewBuilder
    private var appleContent: some View {
        Text("Pin an album or playlist from your Apple Music library. The cover and text come from your library.")
            .font(.footnote)
            .foregroundStyle(Theme.creamDim)
            .fixedSize(horizontal: false, vertical: true)

        if let appleMessage {
            Text(appleMessage)
                .font(.footnote)
                .foregroundStyle(Theme.error)
                .fixedSize(horizontal: false, vertical: true)
        }

        if !player.isConnected {
            Text("Connect to Apple Music on the turntable first, then add a record.")
                .font(.footnote)
                .foregroundStyle(Theme.creamDim)
                .fixedSize(horizontal: false, vertical: true)
            if player.canConnect {
                Button {
                    player.connectOrReconnect()
                } label: {
                    Text("Connect to Apple Music")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 16)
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
                .accessibilityLabel("Connect to Apple Music")
            }
        } else if let appleContents {
            if appleContents.isEmpty {
                Text("No albums or playlists found in your Apple Music library. Add music in the Apple Music app first, then try again.")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    reloadAppleLibrary()
                } label: {
                    Text("Reload library")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(Theme.accent.opacity(0.12)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reload library")
            } else {
                appleSearchRow
                let playlists = filtered(appleContents.playlists)
                let albums = filtered(appleContents.albums)
                if playlists.isEmpty && albums.isEmpty {
                    Text("No albums or playlists match your search.")
                        .font(.footnote)
                        .foregroundStyle(Theme.creamDim)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    if !playlists.isEmpty {
                        appleSection(title: "PLAYLISTS", items: playlists)
                    }
                    if !albums.isEmpty {
                        appleSection(title: "ALBUMS", items: albums)
                    }
                }
            }
        } else {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .tint(Theme.cream)
                Text("Reading your Apple Music library...")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
    }

    private var appleSearchRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.footnote)
                    .foregroundStyle(Theme.creamDim)
                TextField("Search albums and playlists", text: $query)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline)
                    .foregroundStyle(Theme.cream)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.creamDim)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(Theme.panelStroke, lineWidth: 1)
            )
            Button {
                reloadAppleLibrary()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Theme.panel))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Theme.panelStroke, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(isLoadingLibrary)
            .accessibilityLabel("Reload library")
        }
    }

    private func filtered(_ items: [AppleLibraryItem]) -> [AppleLibraryItem] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return items }
        return items.filter {
            $0.title.localizedCaseInsensitiveContains(text)
                || $0.subtitle.localizedCaseInsensitiveContains(text)
        }
    }

    private func loadAppleLibrary() {
        guard !isLoadingLibrary else { return }
        isLoadingLibrary = true
        appleMessage = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let contents = AppleLibrary.load()
            DispatchQueue.main.async {
                appleContents = contents
                isLoadingLibrary = false
            }
        }
    }

    private func reloadAppleLibrary() {
        guard !isLoadingLibrary else { return }
        appleContents = nil
        appleMessage = nil
        loadAppleLibrary()
    }

    private func appleSection(title: String, items: [AppleLibraryItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(1)
                .foregroundStyle(Theme.cream.opacity(0.7))
            ForEach(items) { item in
                appleRow(item)
            }
        }
    }

    private func appleRow(_ item: AppleLibraryItem) -> some View {
        let pinned = crate.contains(uri: item.uri)
        return Button {
            pin(item)
        } label: {
            HStack(spacing: 12) {
                appleCover(item)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.cream)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption)
                            .foregroundStyle(Theme.creamDim)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: pinned ? "checkmark.circle.fill" : "plus.circle")
                    .font(.title3)
                    .foregroundStyle(pinned ? Theme.accent : Theme.cream.opacity(0.75))
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.panel))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(pinned ? Theme.accent.opacity(0.4) : Theme.panelStroke, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            [item.title, item.subtitle, pinned ? "Pinned" : "Add to crate"]
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
        )
    }

    @ViewBuilder
    private func appleCover(_ item: AppleLibraryItem) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.white.opacity(0.06))
            if let data = item.imageData, let image = UIImage(data: data) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: RecordLink.symbol(forKind: item.kind))
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(Theme.cream.opacity(0.6))
            }
        }
        .frame(width: 54, height: 54)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func pin(_ item: AppleLibraryItem) {
        guard !crate.contains(uri: item.uri) else {
            appleMessage = "This record is already in your crate."
            return
        }
        crate.add(
            uri: item.uri,
            kind: item.kind,
            title: item.title,
            subtitle: item.subtitle,
            imageData: item.imageData
        )
        dismiss()
    }

    // MARK: - Spotify link

    @ViewBuilder
    private var spotifyContent: some View {
        Text("Paste a Spotify link or URI for a track, album, or playlist.")
            .font(.footnote)
            .foregroundStyle(Theme.creamDim)
            .fixedSize(horizontal: false, vertical: true)

        field(title: "SPOTIFY LINK") {
            HStack(spacing: 8) {
                TextField("https://open.spotify.com/...", text: $link)
                    .textFieldStyle(.plain)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                    .font(.subheadline)
                    .foregroundStyle(Theme.cream)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Theme.panelStroke, lineWidth: 1)
                    )
                Button("Paste") {
                    if let text = UIPasteboard.general.string {
                        link = text
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Theme.accent.opacity(0.12)))
                .buttonStyle(.plain)
                .accessibilityLabel("Paste link")
            }
        }

        field(title: "NAME (OPTIONAL)") {
            TextField("Used only if Spotify cannot read the link", text: $name)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .foregroundStyle(Theme.cream)
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.06)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(Theme.panelStroke, lineWidth: 1)
                )
        }

        if let message {
            Text(message)
                .font(.footnote)
                .foregroundStyle(Theme.error)
                .fixedSize(horizontal: false, vertical: true)
        }

        Button {
            add()
        } label: {
            HStack(spacing: 8) {
                if isAdding {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.ink)
                }
                Text(isAdding ? "Reading link..." : "Add to crate")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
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
        .disabled(isAdding || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        .opacity(isAdding || link.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.6 : 1)

        Text("Spovinyl reads the title and cover from Spotify. If Spotify cannot read the link, the record is saved with your name and no cover, and it still plays.")
            .font(.caption2)
            .foregroundStyle(Theme.creamDim)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Add record")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.cream)
            Spacer(minLength: 8)
            Button("Cancel") {
                dismiss()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.cream.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(Theme.panel))
            .overlay(Capsule().strokeBorder(Theme.panelStroke, lineWidth: 1))
            .buttonStyle(.plain)
        }
    }

    private func field<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .tracking(1)
                .foregroundStyle(Theme.cream.opacity(0.7))
            content()
        }
    }

    private func add() {
        guard !isAdding else { return }
        guard let parsed = RecordLink.parse(link) else {
            message = "That is not a Spotify track, album, playlist, artist, or podcast link. Paste a full open.spotify.com link."
            return
        }
        guard !crate.contains(uri: parsed.uri) else {
            message = "This record is already in your crate."
            return
        }
        guard player.isConnected else {
            message = "Connect to Spotify on the turntable first, then add the link."
            return
        }

        message = nil
        let typedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        isAdding = true
        player.fetchRecordDetails(uri: parsed.uri) { result in
            isAdding = false
            switch result {
            case .success(let details):
                let title = details.title.isEmpty
                    ? (typedName.isEmpty ? parsed.fallbackTitle : typedName)
                    : details.title
                crate.add(
                    uri: parsed.uri,
                    kind: parsed.kind,
                    title: title,
                    subtitle: details.subtitle,
                    imageData: details.imageData
                )
                dismiss()
            case .failure:
                let title = typedName.isEmpty ? parsed.fallbackTitle : typedName
                crate.add(
                    uri: parsed.uri,
                    kind: parsed.kind,
                    title: title,
                    subtitle: "",
                    imageData: nil
                )
                dismiss()
            }
        }
    }
}
