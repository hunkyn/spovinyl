import SwiftUI

@main
struct SpovinylApp: App {
    @StateObject private var spotify = SpotifyController()
    @StateObject private var crate = RecordStore()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(spotify)
                .environmentObject(crate)
                .onOpenURL { url in
                    spotify.handleCallbackURL(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        spotify.handleForeground()
                    case .background:
                        spotify.disconnect()
                    default:
                        break
                    }
                }
                .task {
                    // Reconnect with the saved Keychain token on launch.
                    spotify.handleForeground()
                }
        }
    }
}
