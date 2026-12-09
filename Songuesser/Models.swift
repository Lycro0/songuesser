import SwiftUI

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

struct Flash: Equatable {
    let id = UUID()
    let good: Bool
}

struct Stats: Codable {
    var played = 0
    var won = 0
    var streak = 0
    var bestStreak = 0
    var dist = [0, 0, 0, 0, 0]
    var artistWins: [String: Int] = [:]
    var artistLosses: [String: Int] = [:]
    var songWins: [String: Int] = [:]
    var songLosses: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        played = try c.decodeIfPresent(Int.self, forKey: .played) ?? 0
        won = try c.decodeIfPresent(Int.self, forKey: .won) ?? 0
        streak = try c.decodeIfPresent(Int.self, forKey: .streak) ?? 0
        bestStreak = try c.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        dist = try c.decodeIfPresent([Int].self, forKey: .dist) ?? [0, 0, 0, 0, 0]
        artistWins = try c.decodeIfPresent([String: Int].self, forKey: .artistWins) ?? [:]
        artistLosses = try c.decodeIfPresent([String: Int].self, forKey: .artistLosses) ?? [:]
        songWins = try c.decodeIfPresent([String: Int].self, forKey: .songWins) ?? [:]
        songLosses = try c.decodeIfPresent([String: Int].self, forKey: .songLosses) ?? [:]
    }

    var winRate: Int { played == 0 ? 0 : Int((Double(won) / Double(played) * 100).rounded()) }

    static func top(_ d: [String: Int], _ n: Int = 3) -> [(name: String, count: Int)] {
        d.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(n).map { (name: $0.key, count: $0.value) }
    }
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

struct Spread: Equatable {
    let id = UUID()
    var color: Color
    var to: Color? = nil
    let good: Bool
}
