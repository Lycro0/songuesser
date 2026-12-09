import Foundation
import AuthenticationServices
import CryptoKit
import UIKit
import SwiftUI

enum SpotifyError: Error {
    case message(String)
    case http(Int, String)
}

private enum Keychain {
    private static func base(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "net.lycro.songuesser",
         kSecAttrAccount as String: key]
    }
    @discardableResult
    static func set(_ value: String?, key: String) -> Bool {
        SecItemDelete(base(key) as CFDictionary)
        guard let value, let data = value.data(using: .utf8) else { return true }
        var add = base(key)
        add[kSecValueData as String] = data
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    static func get(_ key: String) -> String? {
        var q = base(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

/// Spotify login (Authorization Code + PKCE, no client secret) and playlist helper.
/// Uses the post-February-2026 endpoints: POST /me/playlists and POST /playlists/{id}/items.
@MainActor
final class SpotifyService: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = SpotifyService()
    static let redirectURI = "songuesser://callback"
    static let playlistName = "Song Guessr"
    private let scopes = "playlist-modify-private playlist-modify-public playlist-read-private user-top-read"

    @Published var clientID: String { didSet { UserDefaults.standard.set(clientID, forKey: "spotifyClientID") } }
    @Published var isLoggedIn = false
    @Published var displayName: String?
    @Published var topArtists: [String] = []
    @Published var playlists: [(id: String, name: String)] = []
    @Published var status: String?
    @Published var busy = false

    private var accessToken: String?
    private var expiry = Date.distantPast
    private var refreshToken: String?
    private var userID: String?
    private var session: ASWebAuthenticationSession?
    private let d = UserDefaults.standard

    override init() {
        let d = UserDefaults.standard
        clientID = d.string(forKey: "spotifyClientID") ?? ""
        super.init()
        refreshToken = Keychain.get("spotifyRefresh") ?? d.string(forKey: "spotifyRefreshFallback")
        isLoggedIn = refreshToken != nil
        if isLoggedIn { Task { await loadProfile() } }
    }

    // MARK: Login

    func login() async {
        let cid = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cid.isEmpty else { status = "Paste your Spotify Client ID first."; return }
        busy = true; status = nil
        defer { busy = false }

        let verifier = Self.randomString(64)
        let state = Self.randomString(16)
        var c = URLComponents(string: "https://accounts.spotify.com/authorize")!
        c.queryItems = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: cid),
            URLQueryItem(name: "redirect_uri", value: Self.redirectURI),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "code_challenge", value: Self.challenge(verifier))
        ]
        let authURL = c.url!
        do {
            let callback: URL = try await withCheckedThrowingContinuation { cont in
                let s = ASWebAuthenticationSession(url: authURL, callbackURLScheme: "songuesser") { url, err in
                    if let url { cont.resume(returning: url) } else { cont.resume(throwing: err ?? URLError(.cancelled)) }
                }
                s.presentationContextProvider = self
                self.session = s
                if !s.start() { cont.resume(throwing: SpotifyError.message("Couldn't open the Spotify login page.")) }
            }
            let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            if let err = items.first(where: { $0.name == "error" })?.value {
                throw SpotifyError.message("Spotify said: \(err)")
            }
            guard items.first(where: { $0.name == "state" })?.value == state,
                  let code = items.first(where: { $0.name == "code" })?.value else {
                throw SpotifyError.message("Login response didn't match. Try again.")
            }
            try await tokenRequest([
                "grant_type": "authorization_code", "code": code, "redirect_uri": Self.redirectURI,
                "client_id": cid, "code_verifier": verifier
            ])
            await loadProfile()
            status = "Logged in."
        } catch {
            if let e = error as? ASWebAuthenticationSessionError, e.code == .canceledLogin { return }
            status = describe(error)
        }
    }

    func logout() {
        accessToken = nil; refreshToken = nil; userID = nil
        Keychain.set(nil, key: "spotifyRefresh")
        d.removeObject(forKey: "spotifyRefreshFallback")
        d.removeObject(forKey: "spotifyPlaylistID")
        d.removeObject(forKey: "spotifyAdded")
        isLoggedIn = false; displayName = nil; topArtists = []; status = "Logged out."
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
                .flatMap { $0.windows }.first { $0.isKeyWindow } ?? ASPresentationAnchor()
        }
    }

    // MARK: Tokens

    private struct Token: Decodable { let access_token: String; let expires_in: Int; let refresh_token: String? }

    private func tokenRequest(_ params: [String: String]) async throws {
        var req = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = params.map { "\($0.key)=\(Self.enc($0.value))" }.joined(separator: "&").data(using: .utf8)
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw SpotifyError.http(code, String(data: data, encoding: .utf8) ?? "") }
        let t = try JSONDecoder().decode(Token.self, from: data)
        accessToken = t.access_token
        expiry = Date().addingTimeInterval(Double(t.expires_in) - 30)
        if let r = t.refresh_token {
            refreshToken = r
            if !Keychain.set(r, key: "spotifyRefresh") { d.set(r, forKey: "spotifyRefreshFallback") }
        }
        isLoggedIn = true
    }

    private func validToken() async throws -> String {
        if let t = accessToken, expiry > Date() { return t }
        guard let r = refreshToken else { throw SpotifyError.message("Log in with Spotify first.") }
        do {
            try await tokenRequest(["grant_type": "refresh_token", "refresh_token": r,
                                    "client_id": clientID.trimmingCharacters(in: .whitespacesAndNewlines)])
        } catch SpotifyError.http(let c, _) where c == 400 || c == 401 {
            logout()
            throw SpotifyError.message("Your Spotify session expired. Please log in again.")
        }
        return accessToken ?? ""
    }

    // MARK: API

    private func api(_ method: String, _ path: String, query: [URLQueryItem] = [], json: [String: Any]? = nil) async throws -> Data {
        let token = try await validToken()
        var c = URLComponents(string: "https://api.spotify.com/v1" + path)!
        if !query.isEmpty { c.queryItems = query }
        var req = URLRequest(url: c.url!)
        req.httpMethod = method
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        if let json {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: json)
        }
        let (data, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw SpotifyError.http(code, String(data: data, encoding: .utf8) ?? "") }
        return data
    }

    private struct Me: Decodable { let id: String; let display_name: String? }
    private struct Artists: Decodable { struct A: Decodable { let name: String }; let items: [A] }

    func loadProfile() async {
        do {
            let me = try JSONDecoder().decode(Me.self, from: try await api("GET", "/me"))
            userID = me.id
            displayName = me.display_name ?? me.id
        } catch { status = describe(error); return }
        await loadTopArtists()
        await loadPlaylists()
    }

    func loadPlaylists() async {
        guard let data = try? await api("GET", "/me/playlists", query: [URLQueryItem(name: "limit", value: "50")]),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return }
        playlists = items.compactMap { i in
            guard let id = i["id"] as? String, let name = i["name"] as? String else { return nil }
            return (id: id, name: name)
        }
    }

    /// The most frequent artists in a playlist (first 100 tracks).
    func playlistArtists(_ id: String) async -> [String] {
        var data = try? await api("GET", "/playlists/\(id)/items", query: [URLQueryItem(name: "limit", value: "100")])
        if data == nil { data = try? await api("GET", "/playlists/\(id)/tracks", query: [URLQueryItem(name: "limit", value: "100")]) }
        guard let data, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = json["items"] as? [[String: Any]] else { return [] }
        var counts: [String: Int] = [:]
        for i in items {
            let t = (i["track"] as? [String: Any]) ?? (i["item"] as? [String: Any])
            for a in (t?["artists"] as? [[String: Any]]) ?? [] {
                if let n = a["name"] as? String { counts[n, default: 0] += 1 }
            }
        }
        return counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(40).map { $0.key }
    }

    func loadTopArtists() async {
        guard let data = try? await api("GET", "/me/top/artists", query: [
            URLQueryItem(name: "limit", value: "50"), URLQueryItem(name: "time_range", value: "medium_term")]),
              let a = try? JSONDecoder().decode(Artists.self, from: data) else { return }
        topArtists = a.items.map { $0.name }
    }

    // MARK: Playlist

    struct Track { let uri: String; let url: URL? }

    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            struct Ext: Decodable { let spotify: String? }
            struct Art: Decodable { let name: String }
            let uri: String; let name: String; let artists: [Art]; let external_urls: Ext?
        }
        struct Tracks: Decodable { let items: [Item] }
        let tracks: Tracks
    }

    func findTrack(title: String, artist: String) async throws -> Track? {
        var best: SearchResponse.Item?
        for q in ["track:\(title) artist:\(artist)", "\(title) \(artist)"] {
            let data = try await api("GET", "/search", query: [
                URLQueryItem(name: "q", value: q), URLQueryItem(name: "type", value: "track"), URLQueryItem(name: "limit", value: "10")])
            let items = try JSONDecoder().decode(SearchResponse.self, from: data).tracks.items
            let nt = normalize(title), na = normalize(artist)
            best = items.first { normalize($0.name) == nt && $0.artists.contains { normalize($0.name).contains(na) || na.contains(normalize($0.name)) } }
                ?? items.first { normalize($0.name) == nt }
            if best != nil { break }
            if best == nil, q.hasPrefix("track:") { best = nil; continue }
        }
        guard let b = best else { return nil }
        return Track(uri: b.uri, url: b.external_urls?.spotify.flatMap { URL(string: $0) })
    }

    private struct PlaylistList: Decodable {
        struct P: Decodable { struct O: Decodable { let id: String }; let id: String; let name: String; let owner: O }
        let items: [P]; let next: String?
    }
    private struct Created: Decodable { let id: String }

    private func playlistID() async throws -> String {
        if let id = d.string(forKey: "spotifyPlaylistID") { return id }
        for page in 0..<4 {
            let data = try await api("GET", "/me/playlists", query: [
                URLQueryItem(name: "limit", value: "50"), URLQueryItem(name: "offset", value: String(page * 50))])
            let list = try JSONDecoder().decode(PlaylistList.self, from: data)
            if let p = list.items.first(where: { $0.name == Self.playlistName && $0.owner.id == userID }) {
                d.set(p.id, forKey: "spotifyPlaylistID")
                return p.id
            }
            if list.next == nil { break }
        }
        let data = try await api("POST", "/me/playlists", json: [
            "name": Self.playlistName, "public": false,
            "description": "Songs I liked while playing Songuesser"])
        let id = try JSONDecoder().decode(Created.self, from: data).id
        d.set(id, forKey: "spotifyPlaylistID")
        d.removeObject(forKey: "spotifyAdded")
        return id
    }

    /// Finds the song on Spotify and adds it to the "Song Guessr" playlist (created on first use).
    func addToPlaylist(title: String, artist: String) async -> (ok: Bool, message: String) {
        guard isLoggedIn else { return (false, "Log in with Spotify first.") }
        do {
            guard let track = try await findTrack(title: title, artist: artist) else {
                return (false, "Couldn't find this song on Spotify.")
            }
            var added = Set(d.stringArray(forKey: "spotifyAdded") ?? [])
            if added.contains(track.uri) { return (true, "Already in \(Self.playlistName)") }
            var pid = try await playlistID()
            do {
                _ = try await api("POST", "/playlists/\(pid)/items", json: ["uris": [track.uri]])
            } catch SpotifyError.http(404, _) {
                d.removeObject(forKey: "spotifyPlaylistID")
                pid = try await playlistID()
                _ = try await api("POST", "/playlists/\(pid)/items", json: ["uris": [track.uri]])
            }
            added.insert(track.uri)
            d.set(Array(added), forKey: "spotifyAdded")
            return (true, "Added to \(Self.playlistName)")
        } catch {
            return (false, describe(error))
        }
    }

    // MARK: Helpers

    private func describe(_ error: Error) -> String {
        switch error {
        case SpotifyError.message(let m): return m
        case SpotifyError.http(let c, let body):
            switch c {
            case 400 where body.contains("invalid_client"): return "Spotify doesn't recognise that Client ID."
            case 400 where body.contains("redirect"): return "Add \(Self.redirectURI) as a Redirect URI in your Spotify app settings."
            case 401: return "Spotify session problem. Log out and log in again."
            case 403: return "Spotify refused this (403). Make sure your account is added under User Management for your Spotify app, then log out and in again."
            case 429: return "Spotify is rate limiting. Try again in a moment."
            default: return "Spotify error \(c)."
            }
        default: return error.localizedDescription
        }
    }

    private static func randomString(_ n: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return String((0..<n).map { _ in chars.randomElement()! })
    }

    private static func challenge(_ verifier: String) -> String {
        Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func enc(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")) ?? s
    }
}
