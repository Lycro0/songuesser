import SwiftUI

@main
struct SonguesserApp: App {
    @StateObject private var game = GameModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(game)
                .environmentObject(SpotifyService.shared)
                .preferredColorScheme(.dark)
                .task { await game.loadTrending() }
        }
    }
}
