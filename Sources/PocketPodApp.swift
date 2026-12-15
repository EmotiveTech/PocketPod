import SwiftUI

@main
struct PocketPodApp: App {
    @StateObject private var spotify = SpotifyManager()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(spotify)
                .preferredColorScheme(.dark)
                .onOpenURL { url in
                    spotify.handleRedirectURL(url)
                }
        }
    }
}
