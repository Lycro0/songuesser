import AVFoundation
import SwiftUI

/// Plays the preview from a fully downloaded buffer so every replay starts at exactly 0.0s.
@MainActor
final class ClipPlayer: ObservableObject {
    @Published var isPlaying = false
    @Published var progress: Double = 0
    var volume: Float = 0.8 { didSet { player?.volume = volume } }

    private var player: AVAudioPlayer?
    private var token = 0

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func load(url: URL) async throws {
        stop()
        let (data, _) = try await URLSession.shared.data(from: url)
        let p = try AVAudioPlayer(data: data)
        p.volume = volume
        p.prepareToPlay()
        player = p
    }

    func play(seconds: Double) {
        guard let p = player else { return }
        token += 1
        let t = token
        p.stop()
        p.currentTime = 0
        p.volume = volume
        p.prepareToPlay()
        p.play()
        isPlaying = true
        progress = 0
        DispatchQueue.main.async { [weak self] in
            withAnimation(.linear(duration: seconds)) { self?.progress = 1 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.token == t else { return }
            self.player?.stop()
            self.isPlaying = false
        }
    }

    func stop() {
        token += 1
        player?.stop()
        isPlaying = false
        withAnimation(nil) { progress = 0 }
    }
}
