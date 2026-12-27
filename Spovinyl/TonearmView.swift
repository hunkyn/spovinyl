import SwiftUI

/// The tonearm. The view is `length` tall with the pivot at the top center.
/// Rotate it around the top anchor: negative angles swing the needle left onto the record,
/// positive angles swing it right to rest.
struct TonearmView: View {
    let length: CGFloat

    var body: some View {
        ZStack(alignment: .top) {
            // Counterweight behind the pivot.
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.40), Color(white: 0.14), Color(white: 0.26)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 24, height: 44)
                .offset(y: -36)

            // Arm tube.
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.86), Color(white: 0.55), Color(white: 0.78)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .frame(width: 7, height: length)

            // Headshell with a small accent stripe and stylus.
            ZStack {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(white: 0.24), Color(white: 0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 20, height: 4)
                    .offset(y: -9)
            }
            .frame(width: 24, height: 44)
            .overlay(alignment: .bottom) {
                Capsule()
                    .fill(Color(white: 0.75))
                    .frame(width: 3, height: 10)
                    .offset(y: 8)
            }
            .offset(y: length - 24)
        }
        .frame(width: 60, height: length, alignment: .top)
    }
}

/// Pivot base that sits on the plinth under the arm.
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
