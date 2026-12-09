import Foundation

enum ITunes {
    struct Response: Decodable { let results: [Track] }
    struct Track: Decodable {
        let trackId: Int?
        let trackName: String?
        let artistName: String?
        let previewUrl: String?
        let artworkUrl100: String?
        let primaryGenreName: String?
    }

    static func search(_ term: String, limit: Int, byArtist: Bool = false, kpopOnly: Bool = false) async throws -> [Song] {
        var c = URLComponents(string: "https://itunes.apple.com/search")!
        var items = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "media", value: "music"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: String(min(limit, 200))),
            URLQueryItem(name: "country", value: "US")
        ]
        if byArtist { items.append(URLQueryItem(name: "attribute", value: "artistTerm")) }
        c.queryItems = items
        let (data, _) = try await URLSession.shared.data(from: c.url!)
        let r = try JSONDecoder().decode(Response.self, from: data)
        var seen = Set<String>()
        var out: [Song] = []
        for t in r.results {
            guard let id = t.trackId, let title = t.trackName, let artist = t.artistName,
                  let p = t.previewUrl, let url = URL(string: p) else { continue }
            if kpopOnly && t.primaryGenreName != "K-Pop" { continue }
            let key = normalize(title) + "|" + normalize(artist)
            if !seen.insert(key).inserted { continue }
            let art = t.artworkUrl100.flatMap { URL(string: $0.replacingOccurrences(of: "100x100", with: "400x400")) }
            out.append(Song(id: id, title: title, artist: artist, previewURL: url, artworkURL: art))
        }
        return out
    }
}

func normalize(_ s: String) -> String {
    let t = s.lowercased().replacingOccurrences(of: "\\(.*?\\)|\\[.*?\\]", with: "", options: .regularExpression)
    return String(t.filter { $0.isLetter || $0.isNumber })
}
