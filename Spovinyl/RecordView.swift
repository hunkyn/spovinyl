import SwiftUI
import UIKit

/// The vinyl record: grooves, sheen, album art label and spindle.
/// The album art is shown unchanged (Spotify rule): no crop, no blur, no overlay, no animation.
/// It stays still on the record center. The grooves and sheen turn at the visual
/// speed set by `TurntableDeck`; the angle comes from the playback position.
struct RecordView: View {
    let diameter: CGFloat
    let artwork: UIImage?
    let title: String
    let artist: String
    let angle: Double
    let hasTrack: Bool

    var body: some View {
        // A large label (60% of the record) shows the cover art better.
        let labelSize = diameter * 0.60
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.17), Color(white: 0.075), Color(white: 0.03)],
                        center: .center,
                        startRadius: diameter * 0.08,
                        endRadius: diameter * 0.52
                    )
                )
                .overlay(
                    Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.55), radius: diameter * 0.045, x: 0, y: diameter * 0.03)

            ZStack {
                grooves
                sheen
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(angle))

            label(size: labelSize)
            spindle
        }
        .frame(width: diameter, height: diameter)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Record")
        .accessibilityValue(hasTrack ? "\(title) by \(artist)" : "No track")
    }

    private var grooves: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { index in
                let inset = diameter * (0.045 + Double(index) * 0.027)
                Circle()
                    .stroke(Color.white.opacity(index % 3 == 1 ? 0.10 : 0.055), lineWidth: 1)
                    .padding(inset)
            }
            Circle()
                .stroke(Color.black.opacity(0.55), lineWidth: 1.5)
                .padding(diameter * 0.038)
        }
    }

    private var sheen: some View {
        Circle()
            .fill(
                AngularGradient(
                    gradient: Gradient(colors: [
                        .clear, Color.white.opacity(0.20), .clear, .clear,
                        Color.white.opacity(0.11), .clear, .clear,
                        Color.white.opacity(0.16), .clear
                    ]),
                    center: .center
                )
            )
            .padding(diameter * 0.03)
    }

    /// Round center label. The album art fills the circle, so no square edge shows.
    /// The art stays still and unedited; it is only clipped to a circle at the corners.
    private func label(size: CGFloat) -> some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.97, green: 0.92, blue: 0.82),
                            Color(red: 0.86, green: 0.78, blue: 0.64)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            if let artwork {
                Image(uiImage: artwork)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                placeholder(size: size)
            }
            Circle()
                .strokeBorder(Color.black.opacity(0.18), lineWidth: 1)
        }
        .frame(width: size, height: size)
    }

    private func placeholder(size: CGFloat) -> some View {
        VStack(spacing: size * 0.04) {
            Image(systemName: "music.note")
                .font(.system(size: max(size * 0.20, 12), weight: .medium))
                .foregroundStyle(Color(red: 0.16, green: 0.11, blue: 0.08).opacity(0.55))
            Text("Spovinyl")
                .font(.system(size: max(size * 0.12, 8), weight: .bold, design: .serif))
                .foregroundStyle(Color(red: 0.16, green: 0.11, blue: 0.08))
        }
    }

    private var spindle: some View {
        ZStack {
            Circle().fill(Color(white: 0.10))
            Circle().fill(
                RadialGradient(
                    colors: [Color.white.opacity(0.7), .clear],
                    center: UnitPoint(x: 0.35, y: 0.3),
                    startRadius: 0,
                    endRadius: diameter * 0.03
                )
            )
        }
        .frame(width: diameter * 0.030, height: diameter * 0.030)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
    }
}
