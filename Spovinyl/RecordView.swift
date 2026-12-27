import SwiftUI

/// The vinyl record: grooves, sheen, paper label and spindle.
/// The angle comes from the playback position (33 1/3 RPM = 200 degrees per second).
struct RecordView: View {
    let diameter: CGFloat
    let title: String
    let artist: String
    let angle: Double
    let hasTrack: Bool
    let isPlaying: Bool

    var body: some View {
        let labelSize = diameter * 0.40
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
                    Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.55), radius: diameter * 0.045, x: 0, y: diameter * 0.03)

            ZStack {
                grooves
                sheen
                label(size: labelSize)
            }
            .frame(width: diameter, height: diameter)
            .rotationEffect(.degrees(angle))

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
                    .stroke(Color.white.opacity(index % 3 == 1 ? 0.075 : 0.04), lineWidth: 1)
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
                        .clear, Color.white.opacity(0.08), .clear, .clear,
                        Color.white.opacity(0.045), .clear, .clear,
                        Color.white.opacity(0.06), .clear
                    ]),
                    center: .center
                )
            )
            .padding(diameter * 0.03)
    }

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
            Circle()
                .strokeBorder(Color.black.opacity(0.18), lineWidth: 1)
            Circle()
                .trim(from: 0.06, to: 0.30)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: size * 0.035, lineCap: .round))
                .padding(size * 0.055)
                .rotationEffect(.degrees(-90))
            VStack(spacing: size * 0.035) {
                Text(hasTrack ? title : "Spovinyl")
                    .font(.system(size: max(size * 0.115, 8), weight: .bold, design: .serif))
                    .foregroundStyle(Color(red: 0.16, green: 0.11, blue: 0.08))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                Rectangle()
                    .fill(Color(red: 0.16, green: 0.11, blue: 0.08).opacity(0.35))
                    .frame(width: size * 0.26, height: 1)
                Text(hasTrack ? artist : (isPlaying ? "Drop the needle" : "Ready when you are"))
                    .font(.system(size: max(size * 0.085, 7), weight: .medium))
                    .foregroundStyle(Color(red: 0.16, green: 0.11, blue: 0.08).opacity(0.72))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .frame(width: size * 0.62)
            .padding(.bottom, size * 0.02)
        }
        .frame(width: size, height: size)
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
        .frame(width: diameter * 0.035, height: diameter * 0.035)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.5))
    }
}
