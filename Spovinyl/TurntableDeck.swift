import Foundation
import SwiftUI

/// The turntable: walnut plinth, spinning record with a progress ring, and the tonearm.
/// Drag across the record to seek.
struct TurntableDeck: View {
    let title: String
    let artist: String
    let position: Double      // seconds shown (interpolated or the scrub preview)
    let duration: Double
    let isPlaying: Bool
    let hasTrack: Bool
    let isScrubbing: Bool
    let reduceMotion: Bool
    let onScrubChange: (Double) -> Void
    let onScrubEnd: (Double) -> Void

    var body: some View {
        GeometryReader { geo in
            let W = geo.size.width
            let H = geo.size.height
            let recordD = 0.68 * H
            let recordCenter = CGPoint(x: 0.40 * W, y: 0.54 * H)
            let pivot = CGPoint(x: 0.86 * W, y: 0.13 * H)
            let armLength = 0.59 * H
            let playAngle = -37.5
            let restAngle = 2.5
            let onRecord = isPlaying && hasTrack
            let armAngle = onRecord ? playAngle : restAngle
            let progress = duration > 0 ? min(max(position / duration, 0), 1) : 0
            let recordAngle = reduceMotion ? 0 : (position * 200.0).truncatingRemainder(dividingBy: 360)
            let ringD = recordD + max(14, 0.035 * H)

            ZStack(alignment: .topLeading) {
                plinth(width: W, height: H)

                // Recessed platter well.
                Circle()
                    .fill(Color.black.opacity(0.35))
                    .frame(width: recordD + 0.06 * H, height: recordD + 0.06 * H)
                    .position(recordCenter)

                progressRing(progress: progress)
                    .frame(width: ringD, height: ringD)
                    .position(recordCenter)

                RecordView(
                    diameter: recordD,
                    title: title,
                    artist: artist,
                    angle: recordAngle,
                    hasTrack: hasTrack,
                    isPlaying: isPlaying
                )
                .position(recordCenter)

                // Drag across the record to seek.
                Circle()
                    .fill(Color.clear)
                    .contentShape(Circle())
                    .frame(width: recordD, height: recordD)
                    .position(recordCenter)
                    .gesture(scrubGesture(diameter: recordD, enabled: hasTrack && duration > 0))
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

    private func progressRing(progress: Double) -> some View {
        let fraction = min(max(progress, 0), 1)
        return ZStack {
            Circle()
                .stroke(Color.white.opacity(0.07), lineWidth: 3)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(
                    Theme.accent,
                    style: StrokeStyle(lineWidth: isScrubbing ? 5 : 3.5, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Theme.accent.opacity(0.55), radius: 4)
        }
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
