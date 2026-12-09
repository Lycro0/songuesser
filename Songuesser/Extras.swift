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
