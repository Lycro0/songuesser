import Foundation
import AVFoundation
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Phase: Equatable { case loading, playing, won, lost, error(String) }

    static let steps: [Double] = [0.1, 0.5, 2, 8, 15]

    @Published var phase: Phase = .loading
    @Published var stage = 0
    @Published var guesses: [String] = []
    @Published var suggestions: [Song] = []
    @Published var isPlaying = false
    @Published var streak = 0
    @Published var difficulty: Difficulty {
        didSet { UserDefaults.standard.set(difficulty.rawValue, forKey: "difficulty") }
    }
    @Published var volume: Double {
        didSet { player.volume = Float(volume); UserDefaults.standard.set(volume, forKey: "volume") }
    }
    @Published var song: Song?

    private let player = AVPlayer()
    private var stopTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?

    var finished: Bool { phase == .won || phase == .lost }
    var currentClip: Double { Self.steps[min(stage, Self.steps.count - 1)] }

    init() {
        difficulty = Difficulty(rawValue: UserDefaults.standard.string(forKey: "difficulty") ?? "") ?? .easy
        let v = UserDefaults.standard.object(forKey: "volume") as? Double ?? 0.8
        volume = v
        player.volume = Float(v)
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        try? AVAudioSession.sharedInstance().setActive(true)
        Task { await newRound() }
    }

    func newRound() async {
        stopTask?.cancel(); player.pause(); isPlaying = false
        phase = .loading; stage = 0; guesses = []; suggestions = []; song = nil
        let artists = Array(kpopArtists.prefix(difficulty.artistCount))
        for _ in 0..<6 {
            do {
                guard let artist = artists.randomElement() else { break }
                var songs = try await ITunes.search(artist, limit: difficulty.depth, byArtist: true)
                let na = normalize(artist)
                let matching = songs.filter { normalize($0.artist).contains(na) }
                if !matching.isEmpty { songs = matching }
                guard let pick = songs.randomElement() else { continue }
                let item = AVPlayerItem(url: pick.previewURL)
                player.replaceCurrentItem(with: item)
                var ready = false
                for _ in 0..<100 {
                    if item.status == .readyToPlay { ready = true; break }
                    if item.status == .failed { break }
                    try await Task.sleep(nanoseconds: 100_000_000)
                }
                if !ready { continue }
                song = pick
                phase = .playing
                playClip()
                return
            } catch { continue }
        }
        phase = .error("Couldn't load a song. Check your connection.")
    }

    func playClip() {
        guard song != nil else { return }
        let length = finished ? 15 : currentClip
        stopTask?.cancel()
        player.pause()
        stopTask = Task { [weak self] in
            guard let self else { return }
            await self.player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            if Task.isCancelled { return }
            self.player.play()
            self.isPlaying = true
            try? await Task.sleep(nanoseconds: UInt64(length * 1_000_000_000))
            if Task.isCancelled { return }
            self.player.pause()
            self.isPlaying = false
        }
    }

    func skip() {
        guard phase == .playing else { return }
        guesses.append("Skipped")
        advance()
    }

    func submit(_ guess: Song) {
        guard phase == .playing, let answer = song else { return }
        suggestions = []
        let sameTitle = normalize(guess.title) == normalize(answer.title)
        let a = normalize(guess.artist), b = normalize(answer.artist)
        if guess.id == answer.id || (sameTitle && (a.contains(b) || b.contains(a))) {
            phase = .won
            streak += 1
            playClip()
        } else {
            guesses.append("\(guess.title) – \(guess.artist)")
            advance()
        }
    }

    private func advance() {
        if stage < Self.steps.count - 1 {
            stage += 1
            playClip()
        } else {
            phase = .lost
            streak = 0
            playClip()
        }
    }

    func updateSuggestions(for query: String) {
        searchTask?.cancel()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { suggestions = []; return }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            if Task.isCancelled { return }
            if let r = try? await ITunes.search(q, limit: 25, kpopOnly: true), !Task.isCancelled {
                suggestions = Array(r.prefix(6))
            }
        }
    }

    var shareText: String {
        let row = Self.steps.indices.map { i -> String in
            if phase == .won && i == stage { return "🟩" }
            if i < guesses.count { return guesses[i] == "Skipped" ? "⬛" : "🟥" }
            return "⬜"
        }.joined()
        return "Songuesser K-Pop \(row)\nThink you can beat it?"
    }
}
