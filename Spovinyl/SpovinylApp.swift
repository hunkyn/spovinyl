import SwiftUI

@main
struct SpovinylApp: App {
    @StateObject private var spotify = SpotifyController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(spotify)
                .onOpenURL { url in
                    spotify.handleCallbackURL(url)
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active:
                        spotify.reconnectIfPossible()
                    case .background:
                        spotify.disconnect()
                    default:
                        break
                    }
                }
        }
    }
}
