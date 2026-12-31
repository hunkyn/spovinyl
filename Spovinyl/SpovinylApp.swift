import SwiftUI

@main
struct SpovinylApp: App {
    @StateObject private var player = PlaybackModel()
    @StateObject private var crate = RecordStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(player)
                .environmentObject(crate)
                .onOpenURL { url in
                    player.handleCallbackURL(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        player.handleForeground()
                    case .background:
                        player.handleBackground()
                    default:
                        break
                    }
                }
                .task {
                    // Reconnect with the saved token or Apple Music access on launch.
                    player.handleForeground()
                }
        }
    }
}
