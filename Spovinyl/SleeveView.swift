import SwiftUI
import UIKit

/// Album art in a static sleeve card. The art is shown unchanged: no crop, no blur, no overlay.
struct SleeveView: View {
    let artwork: UIImage?
    let title: String
    let artist: String

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            ZStack {
                RoundedRectangle(cornerRadius: side * 0.045, style: .continuous)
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
                if let artwork {
                    Image(uiImage: artwork)
                        .resizable()
                        .scaledToFit()
                        .padding(side * 0.045)
                        .accessibilityLabel(title.isEmpty ? "Album art" : "Album art for \(title)")
                } else {
                    placeholder(side: side)
                }
            }
            .frame(width: side, height: side)
            .overlay(
                RoundedRectangle(cornerRadius: side * 0.045, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.5), radius: side * 0.06, x: 0, y: side * 0.04)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func placeholder(side: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: side * 0.03, style: .continuous)
                .fill(Color.white.opacity(0.04))
                .padding(side * 0.045)
            VStack(spacing: side * 0.04) {
                Image(systemName: "music.note")
                    .font(.system(size: side * 0.16, weight: .medium))
                    .foregroundStyle(Theme.cream.opacity(0.45))
                Text("Album art")
                    .font(.system(size: max(side * 0.065, 9), weight: .medium))
                    .foregroundStyle(Theme.cream.opacity(0.45))
            }
        }
    }
}
