import Foundation

struct Song: Identifiable, Hashable {
    let id: Int
    let title: String
    let artist: String
    let previewURL: URL?
    let thumbURL: URL?
    let artworkURL: URL?
    let album: String?
    let year: Int?
    let genre: String?
    let storeURL: URL?
}

struct Suggestion: Identifiable, Hashable {
    let id: String
    let primary: String
    let secondary: String
    let art: URL?
    let song: Song?
    let artistName: String
}

struct Guess: Identifiable {
    let id = UUID()
    let text: String
    let skipped: Bool
}

struct Toast: Equatable {
    let id = UUID()
    let text: String
    let good: Bool
}

struct Stats: Codable {
    var played = 0
    var won = 0
    var streak = 0
    var bestStreak = 0
    var dist = [0, 0, 0, 0, 0]

    var winRate: Int { played == 0 ? 0 : Int((Double(won) / Double(played) * 100).rounded()) }
}

struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

struct RoundLog: Identifiable {
    let id = UUID()
    let title: String
    let artist: String
    let points: Int
    let won: Bool
}
