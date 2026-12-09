import Foundation

func normalize(_ s: String) -> String {
    let t = s.lowercased().replacingOccurrences(of: "\\(.*?\\)|\\[.*?\\]", with: "", options: .regularExpression)
    return String(t.filter { $0.isLetter || $0.isNumber })
}

/// Apple iTunes Search API: free, no key. Gives 30s previews, cover art, album, release date, genre and store links.
enum ITunes {
    struct Response: Decodable { let results: [Track] }
    struct Track: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let previewUrl: String?
        let artworkUrl100: String?
        let primaryGenreName: String?
        let collectionName: String?
        let releaseDate: String?
        let trackViewUrl: String?
        let artistId: Int?
        let collectionId: Int?
        let wrapperType: String?
    }

    private static func fetch(_ items: [URLQueryItem]) async throws -> [Track] {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        c.queryItems = items
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try JSONDecoder().decode(Response.self, from: data).results
    }

    static func songs(term: String, limit: Int, byArtist: Bool = false, requirePreview: Bool = true) async throws -> [Song] {
        var items = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "country", value: "US"),
            URLQueryItem(name: "limit", value: String(min(limit, 200)))
        ]
        if byArtist { items.append(URLQueryItem(name: "attribute", value: "artistTerm")) }
        let tracks = try await fetch(items)
        return build(tracks, requirePreview: requirePreview)
    }

    static func build(_ tracks: [Track], requirePreview: Bool) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for t in tracks {
            guard let id = t.trackId, let title = t.trackName, let artist = t.artistName else { continue }
            let preview = t.previewUrl.flatMap { URL(string: $0) }
            if requirePreview && preview == nil { continue }
            guard seen.insert(normalize(title) + "|" + normalize(artist)).inserted else { continue }
            let year = t.releaseDate.flatMap { Int($0.prefix(4)) }
            out.append(Song(
                id: id, title: title, artist: artist, previewURL: preview,
                thumbURL: t.artworkUrl100.flatMap { URL(string: $0) },
                artworkURL: t.artworkUrl100.flatMap { URL(string: $0.replacingOccurrences(of: "100x100", with: "600x600")) },
                album: t.collectionName, year: year, genre: t.primaryGenreName,
                storeURL: t.trackViewUrl.flatMap { URL(string: $0) }))
        }
        return out
    }

    // MARK: Full catalog (artist -> albums -> songs)

    private static func lookup(_ items: [URLQueryItem]) async throws -> [Track] {
        var c = URLComponents(string: "https://itunes.apple.com/lookup")!
        c.queryItems = items
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        return try JSONDecoder().decode(Response.self, from: data).results
    }

    static func artistID(_ name: String) async throws -> Int? {
        let tracks = try await fetch([
            URLQueryItem(name: "term", value: name),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "musicArtist"),
            URLQueryItem(name: "limit", value: "5")
        ])
        let n = normalize(name)
        return (tracks.first { normalize($0.artistName ?? "") == n } ?? tracks.first)?.artistId
    }

    static func albums(of artistID: Int) async throws -> [Int] {
        let r = try await lookup([
            URLQueryItem(name: "id", value: String(artistID)),
            URLQueryItem(name: "entity", value: "album"),
            URLQueryItem(name: "limit", value: "200")
        ])
        return r.filter { $0.wrapperType == "collection" }.compactMap { $0.collectionId }
    }

    static func albumSongs(_ collectionID: Int) async throws -> [Song] {
        let r = try await lookup([
            URLQueryItem(name: "id", value: String(collectionID)),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "200")
        ])
        return build(r.filter { $0.wrapperType == "track" }, requirePreview: true)
    }

    static func songSuggestions(_ q: String, count: Int = 5) async throws -> [Suggestion] {
        let songs = try await songs(term: q, limit: 60, requirePreview: false)
        return songs.prefix(count).map {
            Suggestion(id: "s\($0.id)", primary: $0.title,
                       secondary: [$0.artist, $0.year.map(String.init)].compactMap { $0 }.joined(separator: " · "),
                       art: $0.thumbURL, song: $0, artistName: $0.artist)
        }
    }

    static func artistSuggestions(_ q: String, count: Int = 5) async throws -> [Suggestion] {
        let tracks = try await fetch([
            URLQueryItem(name: "term", value: q),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "musicArtist"),
            URLQueryItem(name: "limit", value: "30")
        ])
        var seen = Set<String>()
        var out: [Suggestion] = []
        for t in tracks {
            guard let name = t.artistName, seen.insert(normalize(name)).inserted else { continue }
            out.append(Suggestion(id: "a\(name)", primary: name, secondary: t.primaryGenreName ?? "Artist",
                                  art: nil, song: nil, artistName: name))
        }
        return Array(out.prefix(count))
    }
}

/// Deezer public API: free, no key. Used for artist photos.
enum Deezer {
    struct Response: Decodable { let data: [Artist] }
    struct Artist: Decodable { let name: String; let picture_xl: String? }

    static func artistImage(_ name: String) async -> URL? {
        var c = URLComponents(string: "https://api.deezer.com/search/artist")!
        c.queryItems = [URLQueryItem(name: "q", value: name), URLQueryItem(name: "limit", value: "3")]
        guard let url = c.url, let (data, _) = try? await URLSession.shared.data(from: url),
              let r = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let match = r.data.first { normalize($0.name) == normalize(name) } ?? r.data.first
        return match?.picture_xl.flatMap { URL(string: $0) }
    }
}

/// True if `songArtist` is the wanted artist (or lists them as one of several collaborators).
func artistMatches(_ songArtist: String, _ wanted: String) -> Bool {
    let w = normalize(wanted)
    guard !w.isEmpty else { return false }
    if normalize(songArtist) == w { return true }
    let delimited = songArtist.replacingOccurrences(
        of: "\\s+(?:&|feat\\.?|ft\\.?|featuring|with|x|×|and)\\s+|,\\s*|/",
        with: "|", options: [.regularExpression, .caseInsensitive])
    return delimited.split(separator: "|").contains { normalize(String($0)) == w }
}

/// Remixes, live takes, instrumentals, karaoke etc.
func isAltVersion(_ title: String) -> Bool {
    title.range(of: "[\\(\\[\\-–—][^\\)\\]]*\\b(live|remix|instrumental|karaoke|acoustic|sped up|slowed|reverb|tribute|cover|demo|mix|edit|ver\\.?|version)\\b",
                options: [.regularExpression, .caseInsensitive]) != nil
}
