import SwiftUI

@main
struct SpovinylApp: App {
    @StateObject private var player = PlaybackModel()
    @StateObject private var crate = RecordStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Diagnostics.start()
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        Diagnostics.step("launch \(version) (\(build))")
    }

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
                        Diagnostics.step("active")
                        player.handleForeground()
                    case .background:
                        Diagnostics.markClosed()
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
