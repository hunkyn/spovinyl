import SwiftUI

/// The tonearm. The view is `length` tall, with the pivot at the top center and
/// the stylus tip at the bottom center.
/// Rotate it around the top anchor: positive angles swing the needle left (clockwise)
/// onto the record, negative angles swing it right to rest.
struct TonearmView: View {
    let length: CGFloat

    var body: some View {
        let tube = max(5, length * 0.036)
        let headW = max(20, length * 0.13)
        let headH = max(34, length * 0.24)
        let frameW = max(60, headW * 2.5)
        return ZStack(alignment: .top) {
            // Counterweight behind the pivot.
            RoundedRectangle(cornerRadius: headW * 0.3, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.40), Color(white: 0.14), Color(white: 0.26)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: headW, height: headH)
                .offset(y: -headH * 0.82)

            // Arm tube, from the pivot down to the headshell.
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.86), Color(white: 0.55), Color(white: 0.78)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: tube, height: max(length - headH * 0.55, tube))

            // Headshell with a small accent stripe.
            ZStack {
                RoundedRectangle(cornerRadius: headW * 0.25, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.24), Color(white: 0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: headW * 0.8, height: max(3, headH * 0.1))
                    .offset(y: -headH * 0.2)
            }
            .frame(width: headW, height: headH)
            .offset(y: length - headH * 1.22)

            // Stylus. The tip sits at the bottom edge of the view, `length` from the pivot.
            Capsule()
                .fill(Color(white: 0.75))
                .frame(width: max(3, tube * 0.5), height: headH * 0.24)
                .offset(y: length - headH * 0.24)
        }
        .frame(width: frameW, height: length, alignment: .top)
    }
}

/// Pivot base that sits under the arm on the room background.
struct TonearmBase: View {
    let diameter: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color(white: 0.42), Color(white: 0.16), Color(white: 0.06)],
                        center: UnitPoint(x: 0.35, y: 0.3),
                        startRadius: 1,
                        endRadius: diameter * 0.6
                    )
                )
            Circle()
                .fill(Color(white: 0.05))
                .frame(width: diameter * 0.42, height: diameter * 0.42)
                .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
            Circle()
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(0.55), radius: diameter * 0.12, x: 0, y: diameter * 0.08)
    }
}
