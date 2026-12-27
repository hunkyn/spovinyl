import SwiftUI
import UIKit

/// The crate: a shelf of pinned Spotify records.
/// Tap a sleeve to play it on the turntable. Tap and hold to remove it.
struct CrateView: View {
    @EnvironmentObject private var spotify: SpotifyController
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
                    heading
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
                Button("Open in Spotify") {
                    recordMenu = nil
                    openInSpotify(record)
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
            Text("This removes the pin. It does not change your Spotify library.")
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
            Text("Paste a Spotify link to pin a track, album, or playlist. Then tap its sleeve to play it on the turntable.")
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
            .accessibilityAction(named: "Open in Spotify") {
                openInSpotify(record)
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
                openInSpotify(record)
            } label: {
                Label("Open in Spotify", systemImage: "arrow.up.right.square")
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
        guard spotify.isConnected, spotify.hasTrack else { return false }
        if record.uri == spotify.trackURI { return true }
        return !spotify.contextURI.isEmpty && record.uri == spotify.contextURI
    }

    private func openInSpotify(_ record: PinnedRecord) {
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
        guard spotify.isConnected else {
            message = "Connect to Spotify on the turntable first, then tap the sleeve to play."
            return
        }
        message = nil
        playingID = record.id
        spotify.play(uri: record.uri) { success in
            playingID = nil
            if success {
                dismiss()
            } else {
                message = spotify.errorMessage ?? "Spotify could not play this record."
                spotify.dismissError()
            }
        }
    }
}

/// Add a Spotify link to the crate.
struct AddRecordView: View {
    @EnvironmentObject private var spotify: SpotifyController
    @EnvironmentObject private var crate: RecordStore
    @Environment(\.dismiss) private var dismiss

    @State private var link = ""
    @State private var name = ""
    @State private var message: String?
    @State private var isAdding = false

    var body: some View {
        ZStack {
            RoomBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    header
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
                .padding(22)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .preferredColorScheme(.dark)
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
        guard spotify.isConnected else {
            message = "Connect to Spotify on the turntable first, then add the link."
            return
        }

        message = nil
        let typedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        isAdding = true
        spotify.fetchRecordDetails(uri: parsed.uri) { result in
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
