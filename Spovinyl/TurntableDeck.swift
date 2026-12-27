import Foundation
import SwiftUI
import UIKit

/// The turntable: the record and the tonearm on the dark room background.
/// There is no cabinet, so the record fills the screen.
/// Drag across the record to seek.
struct TurntableDeck: View {
    /// Real LP speed: 33 1/3 RPM = 200 degrees per second.
    private static let realDegreesPerSecond = (33.0 + 1.0 / 3.0) * 6.0
    /// Visual spin: 1/8 of the real speed (25 degrees per second, 14.4 seconds per
    /// turn), so the record looks calm. The angle still comes from the playback
    /// position, so the record starts, stops, and seeks with Spotify.
    private static let visualDegreesPerSecond = realDegreesPerSecond / 8.0
    /// The stylus lands on the grooves at this part of the record radius.
    private static let grooveRadiusRatio = 0.60
    /// Arm angle at rest: to the right of the record, still on screen.
    private static let restAngle = -25.0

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
            // The record fills the width when the height permits. The rest of the
            // height holds the tonearm pivot and counterweight above the record.
            let recordD = max(min(W * 0.96, H * 0.79), 1)
            let R = recordD / 2
            let recordCenter = CGPoint(x: W / 2, y: H / 2 + 0.112 * recordD)
            let pivot = CGPoint(x: recordCenter.x + 0.30 * recordD, y: recordCenter.y - 1.30 * R)

            // Arm geometry. Derive the playing angle from the pivot and the record
            // center, so the stylus lands on the grooves at any record size.
            let dx = Double(recordCenter.x - pivot.x)
            let dy = Double(recordCenter.y - pivot.y)
            let pivotToCenter = hypot(dx, dy)
            let armLength = CGFloat(max(pivotToCenter - Self.grooveRadiusRatio * Double(R), 0.2 * Double(recordD)))
            // Positive angles swing the arm clockwise (left, onto the record).
            let playAngle = atan2(-dx, dy) * 180 / .pi
            let onRecord = isPlaying && hasTrack
            let armAngle = onRecord ? playAngle : Self.restAngle
            let recordAngle = reduceMotion ? 0 : (position * Self.visualDegreesPerSecond).truncatingRemainder(dividingBy: 360)

            // Arm rest: on the right side, off the record.
            let restRad = Self.restAngle * .pi / 180
            let restCradle = CGPoint(
                x: pivot.x + CGFloat(-sin(restRad)) * armLength * 0.84,
                y: pivot.y + CGFloat(cos(restRad)) * armLength * 0.84
            )

            ZStack(alignment: .topLeading) {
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
                armRest(height: recordD)
                    .position(restCradle)
                    .accessibilityHidden(true)

                TonearmView(length: armLength)
                    .rotationEffect(.degrees(armAngle), anchor: .top)
                    .position(x: pivot.x, y: pivot.y + armLength / 2)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.65), value: armAngle)
                    .accessibilityHidden(true)

                TonearmBase(diameter: max(28, 0.115 * recordD))
                    .position(pivot)
                    .accessibilityHidden(true)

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
                    .position(x: max(58, 0.16 * W), y: max(22, 0.06 * H))
                }
            }
            .frame(width: W, height: H)
        }
        .accessibilityElement(children: .contain)
    }

    /// Small post that holds the arm when it rests.
    private func armRest(height: CGFloat) -> some View {
        let w = max(13, height * 0.042)
        let h = max(9, height * 0.030)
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
