import SwiftUI
import UserNotifications

// MARK: - Last.fm (needs a free API key, entered in Settings)

enum LastFM {
    static var key: String { (UserDefaults.standard.string(forKey: "lastfmKey") ?? "").trimmingCharacters(in: .whitespaces) }
    static var enabled: Bool { !key.isEmpty }

    static func similar(to artist: String, limit: Int = 6) async -> [String] {
        guard enabled else { return [] }
        var c = URLComponents(string: "https://ws.audioscrobbler.com/2.0/")!
        c.queryItems = [
            URLQueryItem(name: "method", value: "artist.getsimilar"),
            URLQueryItem(name: "artist", value: artist),
            URLQueryItem(name: "api_key", value: key),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "limit", value: String(limit)),
            URLQueryItem(name: "autocorrect", value: "1")
        ]
        guard let url = c.url, let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sim = json["similarartists"] as? [String: Any],
              let list = sim["artist"] as? [[String: Any]] else { return [] }
        return list.compactMap { $0["name"] as? String }
    }
}

// MARK: - MusicBrainz (no key; asks for a descriptive User-Agent and ~1 request/second)

struct ArtistFacts {
    var country: String?
    var formed: String?
    var type: String?

    var line: String? {
        var parts: [String] = []
        if let t = type { parts.append(t == "Group" ? "A group" : t == "Person" ? "A solo artist" : t) }
        if let c = country { parts.append("from \(c)") }
        if let f = formed { parts.append("active since \(f)") }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

enum MusicBrainz {
    private static var cache: [String: ArtistFacts] = [:]

    static func facts(for artist: String) async -> ArtistFacts? {
        if let c = cache[artist] { return c }
        var c = URLComponents(string: "https://musicbrainz.org/ws/2/artist/")!
        c.queryItems = [URLQueryItem(name: "query", value: "artist:\"\(artist)\""),
                        URLQueryItem(name: "fmt", value: "json"), URLQueryItem(name: "limit", value: "1")]
        guard let url = c.url else { return nil }
        var req = URLRequest(url: url)
        req.setValue("Songuesser/2.0 (https://github.com/Lycro0/songuesser)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: req),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let a = (json["artists"] as? [[String: Any]])?.first else { return nil }
        var f = ArtistFacts()
        f.type = a["type"] as? String
        f.country = (a["area"] as? [String: Any])?["name"] as? String
        if let begin = (a["life-span"] as? [String: Any])?["begin"] as? String { f.formed = String(begin.prefix(4)) }
        cache[artist] = f
        return f
    }
}

// MARK: - Deezer charts (no key)

enum DeezerCharts {
    static func topArtists(limit: Int = 100) async -> [String] {
        guard let url = URL(string: "https://api.deezer.com/chart/0/artists?limit=\(limit)"),
              let (data, _) = try? await URLSession.shared.data(from: url),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = json["data"] as? [[String: Any]] else { return [] }
        return list.compactMap { $0["name"] as? String }
    }
}

// MARK: - Achievements

struct Achievement: Identifiable {
    let id: String
    let title: String
    let detail: String
    let icon: String

    static let all: [Achievement] = [
        .init(id: "firstWin", title: "First blood", detail: "Win your first round", icon: "flag.checkered"),
        .init(id: "wins10", title: "Getting warm", detail: "Win 10 rounds", icon: "flame"),
        .init(id: "wins50", title: "Music head", detail: "Win 50 rounds", icon: "headphones"),
        .init(id: "wins200", title: "Walking jukebox", detail: "Win 200 rounds", icon: "crown.fill"),
        .init(id: "streak5", title: "On a roll", detail: "5 wins in a row", icon: "bolt.fill"),
        .init(id: "streak10", title: "Unstoppable", detail: "10 wins in a row", icon: "bolt.horizontal.fill"),
        .init(id: "instant", title: "Instant recognition", detail: "Win on the shortest clip", icon: "stopwatch.fill"),
        .init(id: "perfect", title: "Perfect game", detail: "Win every round of a 5+ round game", icon: "star.circle.fill"),
        .init(id: "daily", title: "Daily driver", detail: "Win a daily challenge", icon: "calendar.badge.checkmark"),
        .init(id: "played100", title: "Century", detail: "Play 100 rounds", icon: "100.circle.fill"),
        .init(id: "versus", title: "Rivalry", detail: "Finish a multiplayer game", icon: "person.2.fill")
    ]
}

// MARK: - Challenge codes

struct ChallengeCode {
    static let prefix = "SGQ-"

    static func encode(seed: UInt64, genre: String, era: String, difficulty: String, profile: String,
                       rounds: Int, yearFrom: Int, yearTo: Int, artists: [String]) -> String {
        let dict: [String: Any] = ["s": String(seed), "g": genre, "e": era, "d": difficulty, "p": profile,
                                   "r": rounds, "yf": yearFrom, "yt": yearTo, "a": artists]
        guard let data = try? JSONSerialization.data(withJSONObject: dict) else { return "" }
        return prefix + data.base64EncodedString()
    }

    static func decode(_ text: String) -> [String: Any]? {
        guard let r = text.range(of: prefix) else { return nil }
        let b64 = text[r.upperBound...].split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? ""
        guard let data = Data(base64Encoded: b64),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj
    }
}

// MARK: - Daily reminder

enum Reminders {
    static let id = "songuesser.daily"

    static func set(enabled: Bool, hour: Int = 18) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard enabled else { return }
        center.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            guard ok else { return }
            let content = UNMutableNotificationContent()
            content.title = "Today's daily challenge is ready"
            content.body = "One song, five clips. Can you name it?"
            content.sound = .default
            var comps = DateComponents(); comps.hour = hour; comps.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}

// MARK: - Short lobby codes (lycro.net/songuesser/CODE)

/// A 7-character code that carries the game settings and seed, so the app and the website can play the same game
/// without a server. Layout (35 bits): genre 5 · era 3 · difficulty 3 · clips 2 · rounds 2 · seed 17 · check 3.
enum ShortCode {
    static let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
    static let roundOptions = [5, 10, 15, 20]
    static let seedMax: UInt64 = (1 << 17) - 1
    static var eras: [Era] { Era.allCases.filter { $0 != .custom } }
    static var genreIDs: [String] { GenreDef.all.map { $0.id } }
    static let baseURL = "https://lycro.net/songuesser/"

    struct Settings { let seed: UInt64; let genre: String; let era: Era; let difficulty: Difficulty; let profile: ClipProfile; let rounds: Int }

    static func encode(seed: UInt64, genre: String, era: Era, difficulty: Difficulty, profile: ClipProfile, rounds: Int) -> String? {
        guard let g = genreIDs.firstIndex(of: genre), g < 32,
              let e = eras.firstIndex(of: era),
              let d = Difficulty.allCases.firstIndex(of: difficulty),
              let p = ClipProfile.allCases.firstIndex(of: profile),
              let r = roundOptions.firstIndex(of: rounds), seed <= seedMax else { return nil }
        var v = UInt64(g)
        v = v << 3 | UInt64(e)
        v = v << 3 | UInt64(d)
        v = v << 2 | UInt64(p)
        v = v << 2 | UInt64(r)
        v = v << 17 | seed
        v = v << 3 | (v % 7)
        return String((0..<7).map { alphabet[Int((v >> UInt64(30 - 5 * $0)) & 31)] })
    }

    static func decode(_ raw: String) -> Settings? {
        let chars = raw.uppercased().filter { alphabet.contains($0) }
        guard chars.count == 7 else { return nil }
        var v: UInt64 = 0
        for c in chars { v = v << 5 | UInt64(alphabet.firstIndex(of: c)!) }
        let check = v & 7
        var body = v >> 3
        guard body % 7 == check else { return nil }
        let seed = body & seedMax; body >>= 17
        let r = Int(body & 3); body >>= 2
        let p = Int(body & 3); body >>= 2
        let d = Int(body & 7); body >>= 3
        let e = Int(body & 7); body >>= 3
        let g = Int(body & 31)
        guard g < genreIDs.count, e < eras.count, d < Difficulty.allCases.count, p < ClipProfile.allCases.count else { return nil }
        return Settings(seed: seed, genre: genreIDs[g], era: eras[e], difficulty: Difficulty.allCases[d],
                        profile: ClipProfile.allCases[p], rounds: roundOptions[r])
    }

    /// Finds a short code in pasted text or a lycro.net/songuesser/CODE link.
    static func find(in text: String) -> Settings? {
        let parts = text.split(whereSeparator: { !$0.isLetter && !$0.isNumber })
        for p in parts.reversed() where p.count == 7 { if let s = decode(String(p)) { return s } }
        return nil
    }
}
