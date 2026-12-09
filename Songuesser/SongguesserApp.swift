import SwiftUI

@main
struct SonguesserApp: App {
    @StateObject private var game = GameModel()
    @State private var showIntro = true
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            ZStack {
                ContentView()
                    .environmentObject(game)
                    .environmentObject(SpotifyService.shared)
                    .preferredColorScheme(.dark)
                    .task { await game.loadTrending() }
                if showIntro {
                    IntroView(visible: $showIntro).transition(.opacity).zIndex(1)
                }
            }
            .onAppear { game.ambient.start() }
            .onChange(of: phase) { p in
                if p == .active && !game.inGame { game.ambient.resumeIfNeeded() }
            }
        }
    }
}
