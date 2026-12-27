import SwiftUI
import UIKit

/// Transport controls: shuffle/repeat, scrubber with time labels, previous/next,
/// play/pause knob, and the like heart.
struct ControlBar: View {
    let isPaused: Bool
    let hasTrack: Bool
    let canSeek: Bool
    let canSkipNext: Bool
    let canSkipPrevious: Bool
    let isSaved: Bool
    let isUpdatingSaved: Bool
    let canLike: Bool
    let isShuffling: Bool
    let canToggleShuffle: Bool
    let repeatState: SpotifyController.RepeatState
    let canRepeat: Bool
    let duration: Double
    let position: Double
    let fraction: Double
    let onScrubBegin: () -> Void
    let onScrubChange: (Double) -> Void
    let onScrubEnd: () -> Void
    let onTogglePlayPause: () -> Void
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onToggleSaved: () -> Void
    let onToggleShuffle: () -> Void
    let onCycleRepeat: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                shuffleButton
                repeatButton
            }

            VStack(spacing: 6) {
                Slider(
                    value: Binding(
                        get: { fraction },
                        set: { value in onScrubChange(min(max(value, 0), 1)) }
                    ),
                    in: 0...1,
                    onEditingChanged: { editing in
                        if editing {
                            onScrubBegin()
                        } else {
                            onScrubEnd()
                        }
                    }
                )
                .tint(Theme.accent)
                .disabled(!canSeek || !hasTrack || duration <= 0)
                .accessibilityLabel("Playback position")
                .accessibilityValue("\(Theme.time(position)) of \(Theme.time(duration))")

                HStack {
                    Text(Theme.time(position))
                    Spacer()
                    Text(Theme.time(duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(Theme.creamDim)
            }

            HStack(spacing: 0) {
                likeButton
                Spacer(minLength: 8)
                HStack(spacing: 18) {
                    transportButton(
                        systemName: "backward.end.fill",
                        label: "Previous track",
                        enabled: hasTrack && canSkipPrevious,
                        action: onPrevious
                    )
                    playButton
                    transportButton(
                        systemName: "forward.end.fill",
                        label: "Next track",
                        enabled: hasTrack && canSkipNext,
                        action: onNext
                    )
                }
                Spacer(minLength: 8)
                Color.clear
                    .frame(width: 48, height: 48)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Options

    private var shuffleButton: some View {
        Button(action: onToggleShuffle) {
            HStack(spacing: 5) {
                Image(systemName: "shuffle")
                    .font(.system(size: 12, weight: .semibold))
                Text("Shuffle")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(isShuffling ? Theme.accent : Theme.cream.opacity(canToggleShuffle && hasTrack ? 0.75 : 0.3))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(isShuffling ? Theme.accent.opacity(0.15) : Theme.panel))
            .overlay(
                Capsule().strokeBorder(
                    isShuffling ? Theme.accent.opacity(0.4) : Theme.panelStroke,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(!hasTrack || !canToggleShuffle)
        .accessibilityLabel("Shuffle")
        .accessibilityValue(isShuffling ? "On" : "Off")
    }

    private var repeatButton: some View {
        Button(action: onCycleRepeat) {
            HStack(spacing: 5) {
                Image(systemName: repeatState == .one ? "repeat.1" : "repeat")
                    .font(.system(size: 12, weight: .semibold))
                Text(repeatLabel)
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(repeatState == .off ? Theme.cream.opacity(canRepeat && hasTrack ? 0.75 : 0.3) : Theme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Capsule().fill(repeatState == .off ? Theme.panel : Theme.accent.opacity(0.15)))
            .overlay(
                Capsule().strokeBorder(
                    repeatState == .off ? Theme.panelStroke : Theme.accent.opacity(0.4),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
        .disabled(!hasTrack || !canRepeat)
        .accessibilityLabel("Repeat")
        .accessibilityValue(repeatAccessibilityValue)
    }

    private var repeatLabel: String {
        switch repeatState {
        case .off:
            return "Repeat off"
        case .all:
            return "Repeat all"
        case .one:
            return "Repeat one"
        }
    }

    private var repeatAccessibilityValue: String {
        switch repeatState {
        case .off:
            return "Off"
        case .all:
            return "All"
        case .one:
            return "One"
        }
    }

    // MARK: - Transport

    private var likeButton: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onToggleSaved()
        } label: {
            Group {
                if isUpdatingSaved {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.cream)
                } else {
                    Image(systemName: isSaved ? "heart.fill" : "heart")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isSaved ? Theme.accent : Theme.cream.opacity(canLike ? 0.85 : 0.3))
                }
            }
            .frame(width: 48, height: 48)
            .background(Circle().fill(Theme.panel))
            .overlay(
                Circle().strokeBorder(isSaved ? Theme.accent.opacity(0.45) : Theme.panelStroke, lineWidth: 1)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canLike || isUpdatingSaved)
        .accessibilityLabel(isSaved ? "Remove from Liked Songs" : "Save to Liked Songs")
        .accessibilityValue(isSaved ? "Saved" : "Not saved")
    }

    private var playButton: some View {
        Button(action: onTogglePlayPause) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .offset(x: isPaused ? 2 : 0)
            }
            .frame(width: 74, height: 74)
            .shadow(color: Theme.accent.opacity(hasTrack ? 0.4 : 0), radius: 14, x: 0, y: 7)
            .opacity(hasTrack ? 1 : 0.4)
        }
        .buttonStyle(KnobButtonStyle())
        .disabled(!hasTrack)
        .accessibilityLabel(isPaused ? "Play" : "Pause")
    }

    private func transportButton(
        systemName: String,
        label: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.cream.opacity(enabled ? 0.9 : 0.3))
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// Slight press feedback for the round play/pause knob.
struct KnobButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.93 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
