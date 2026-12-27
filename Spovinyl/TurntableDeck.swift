import Foundation
import SwiftUI
import UIKit

/// The turntable: walnut plinth, spinning record, and the tonearm.
/// Drag across the record to seek.
struct TurntableDeck: View {
    /// Standard LP speed: 33 1/3 RPM = 200 degrees per second.
    private static let realDegreesPerSecond = (33.0 + 1.0 / 3.0) * 6.0
    /// Visual spin: 1/8 of the real speed (25 degrees per second, 14.4 seconds per
    /// turn), so the record looks calm. The angle still comes from the playback
    /// position, so the record starts, stops, and seeks with Spotify.
    private static let visualDegreesPerSecond = realDegreesPerSecond / 8.0
    /// The stylus lands this far from the record center while playing (on the grooves).
    private static let grooveRadius = 0.21
    /// Arm angle at rest: slightly right of straight down, fully inside the plinth.
    private static let restAngle = -8.0

    let artwork: UIImage?
    let title: String
    let artist: String
    let position: Double      // seconds shown (interpolated or the scrub preview)
    let isPlaying: Bool
    let hasTrack: Bool
    let reduceMotion: Bool
    let onScrubChange: (Double) -> Void
    let onScrubEnd: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let recordD = 0.68 * H
            let recordCenter = CGPoint(x: 0.40 * W, y: 0.54 * H)
            let pivot = CGPoint(x: 0.86 * W, y: 0.22 * H)

            // Arm geometry. Derive the playing angle from the pivot and the record
            // center, so the stylus lands on the grooves at any deck size.
            let dx = Double(recordCenter.x - pivot.x)
            let dy = Double(recordCenter.y - pivot.y)
            let pivotToCenter = hypot(dx, dy)
            let armLength = CGFloat(max(pivotToCenter - Self.grooveRadius * Double(H), 0.2 * Double(H)))
            // Positive angles swing the arm clockwise (left, onto the record).
            let playAngle = atan2(-dx, dy) * 180 / .pi
            let onRecord = isPlaying && hasTrack
            let armAngle = onRecord ? playAngle : Self.restAngle
            let recordAngle = reduceMotion ? 0 : (position * Self.visualDegreesPerSecond).truncatingRemainder(dividingBy: 360)

            // Arm rest: where the stylus sits when the arm is down.
            let restRad = Self.restAngle * .pi / 180
            let restCradle = CGPoint(
                x: pivot.x + CGFloat(-sin(restRad)) * armLength * 0.82,
                y: pivot.y + CGFloat(cos(restRad)) * armLength * 0.82
            )

            ZStack(alignment: .topLeading) {
                plinth(width: W, height: H)

                // Recessed platter well.
                Circle()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: recordD + 0.06 * H, height: recordD + 0.06 * H)
                    .position(recordCenter)

                RecordView(
                    diameter: recordD,
                    artwork: artwork,
                    title: title,
                    artist: artist,
                    angle: recordAngle,
                    hasTrack: hasTrack
                )
                .position(recordCenter)

                // Drag across the record to seek.
                Circle()
                    .fill(Color.clear)
                    .contentShape(Circle())
                    .frame(width: recordD, height: recordD)
                    .position(recordCenter)
                    .gesture(scrubGesture(diameter: recordD, enabled: hasTrack))
                    .accessibilityHidden(true)

                // Arm rest post, under the tonearm.
                armRest(height: H)
                    .position(restCradle)
                    .accessibilityHidden(true)

                TonearmView(length: armLength)
                    .rotationEffect(.degrees(armAngle), anchor: .top)
                    .position(x: pivot.x, y: pivot.y + armLength / 2)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: armAngle)
                    .accessibilityHidden(true)

                TonearmBase(diameter: max(34, 0.105 * H))
                    .position(pivot)
                    .accessibilityHidden(true)

                Text("SPOVINYL")
                    .font(.system(size: max(9, H * 0.03), weight: .semibold, design: .serif))
                    .tracking(max(2, H * 0.012))
                    .foregroundStyle(Theme.cream.opacity(0.55))
                    .position(x: W * 0.40, y: H * 0.94)

                if reduceMotion && onRecord {
                    HStack(spacing: 5) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 9, weight: .bold))
                        Text("Playing")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Theme.cream)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(Color.black.opacity(0.45)))
                    .position(x: max(60, 0.14 * W), y: max(24, 0.085 * H))
                }
            }
            .frame(width: W, height: H)
        }
        .aspectRatio(1.22, contentMode: .fit)
        .accessibilityElement(children: .contain)
    }

    private func plinth(width: CGFloat, height: CGFloat) -> some View {
        let radius = max(18, height * 0.055)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [Theme.walnutLight, Theme.walnutDark],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            shape.fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.14), Color.clear, Color.black.opacity(0.25)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            WoodGrain(cornerRadius: radius)
            shape.strokeBorder(Theme.walnutEdge, lineWidth: max(2, height * 0.007))
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(0.25), Color.clear],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 1
            )
        }
        .frame(width: width, height: height)
        .shadow(color: .black.opacity(0.6), radius: height * 0.06, x: 0, y: height * 0.045)
    }

    /// Small post on the plinth that holds the arm when it rests.
    private func armRest(height: CGFloat) -> some View {
        let w = max(16, height * 0.05)
        let h = max(11, height * 0.036)
        return ZStack {
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.36), Color(white: 0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            Capsule()
                .fill(Color.black.opacity(0.45))
                .frame(width: w * 0.55, height: h * 0.35)
                .offset(y: -h * 0.12)
        }
        .frame(width: w, height: h)
        .shadow(color: .black.opacity(0.5), radius: h * 0.2, x: 0, y: h * 0.15)
    }

    private func scrubGesture(diameter: CGFloat, enabled: Bool) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard enabled else { return }
                let fraction = min(max(value.location.x / diameter, 0), 1)
                onScrubChange(fraction)
            }
            .onEnded { value in
                guard enabled else { return }
                let fraction = min(max(value.location.x / diameter, 0), 1)
                onScrubEnd(fraction)
            }
    }
}

/// Subtle wood grain lines inside the plinth.
private struct WoodGrain: View {
    let cornerRadius: CGFloat

    var body: some View {
        Canvas { context, size in
            let lineCount = 9
            for i in 0..<lineCount {
                let baseY = size.height * (CGFloat(i) + 0.5) / CGFloat(lineCount)
                var dark = Path()
                var light = Path()
                dark.move(to: CGPoint(x: 0, y: baseY))
                light.move(to: CGPoint(x: 0, y: baseY + 2))
                let steps = 6
                for s in 1...steps {
                    let x = size.width * CGFloat(s) / CGFloat(steps)
                    let wobble = sin(CGFloat(i * 7 + s) * 0.9) * size.height * 0.012
                    dark.addLine(to: CGPoint(x: x, y: baseY + wobble))
                    light.addLine(to: CGPoint(x: x, y: baseY + wobble + 2))
                }
                context.stroke(dark, with: .color(Color.black.opacity(0.10)), lineWidth: 1)
                context.stroke(light, with: .color(Color.white.opacity(0.04)), lineWidth: 1)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .allowsHitTesting(false)
    }
}
