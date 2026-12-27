import Foundation
import SwiftUI

/// Colors and shared helpers for the warm listening-room look.
enum Theme {
    static let backgroundTop = Color(red: 0.115, green: 0.095, blue: 0.085)
    static let backgroundBottom = Color(red: 0.055, green: 0.045, blue: 0.04)
    static let glow = Color(red: 0.62, green: 0.36, blue: 0.18)
    static let walnutLight = Color(red: 0.40, green: 0.25, blue: 0.14)
    static let walnutDark = Color(red: 0.21, green: 0.12, blue: 0.065)
    static let walnutEdge = Color(red: 0.10, green: 0.06, blue: 0.035)
    static let cream = Color(red: 0.965, green: 0.92, blue: 0.84)
    static let creamDim = Color(red: 0.965, green: 0.92, blue: 0.84).opacity(0.62)
    static let accent = Color(red: 0.93, green: 0.55, blue: 0.24)
    static let accentDeep = Color(red: 0.72, green: 0.36, blue: 0.12)
    static let error = Color(red: 1.0, green: 0.48, blue: 0.42)
    static let panel = Color.white.opacity(0.055)
    static let panelStroke = Color.white.opacity(0.09)
    static let ink = Color(red: 0.15, green: 0.08, blue: 0.04)

    /// Formats seconds as m:ss.
    static func time(_ seconds: Double) -> String {
        let total = max(Int(seconds.rounded(.down)), 0)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

/// Dark room background with a soft warm light from the top left.
struct RoomBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Theme.backgroundTop, Theme.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [Theme.glow.opacity(0.28), .clear],
                center: UnitPoint(x: 0.25, y: 0.08),
                startRadius: 20,
                endRadius: 620
            )
            RadialGradient(
                colors: [Color.black.opacity(0.45), .clear],
                center: .bottom,
                startRadius: 40,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}
