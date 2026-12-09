import AVFoundation
import SwiftUI

struct AmbientTrack: Codable, Equatable {
    let url: String
    let title: String
    let artist: String
}

/// Menu music: replays the last songs you were on, quietly, and slowly crossfades from one into the next so it never loops
/// the same 30 seconds. Starts with the song you were last on, every time the app opens or you leave a game.
@MainActor
final class AmbientPlayer: ObservableObject {
    private let d = UserDefaults.standard
    private(set) var tracks: [AmbientTrack] = []
    var enabled = true
    /// Supplies fresh songs from the current genre / artists so the menu music keeps moving on instead of looping the same few.
    var supply: (() async -> AmbientTrack?)?
    var level: Float = 0.35 { didSet { current?.setVolume(level, fadeDuration: 0.3) } }

    private var current: AVAudioPlayer?
    private var fading: AVAudioPlayer?
    private var task: Task<Void, Never>?
    private var cache: [String: Data] = [:]
    private let fade: TimeInterval = 3

    init() {
        if let data = d.data(forKey: "ambientTracks"), let t = try? JSONDecoder().decode([AmbientTrack].self, from: data) { tracks = t }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
    }

    /// Remember a song as the latest one you were on.
    func record(_ s: Song) {
        guard let u = s.previewURL?.absoluteString else { return }
        tracks.removeAll { $0.url == u }
        tracks.insert(AmbientTrack(url: u, title: s.title, artist: s.artist), at: 0)
        if tracks.count > 15 { tracks.removeLast(tracks.count - 15) }
        if let data = try? JSONEncoder().encode(tracks) { d.set(data, forKey: "ambientTracks") }
    }

    func start() {
        guard enabled, task == nil, !tracks.isEmpty else { return }
        task = Task { await run() }
    }

    /// Picks the music back up if iOS paused it while the app was in the background.
    func resumeIfNeeded() {
        guard task != nil else { start(); return }
        if let c = current, !c.isPlaying { c.play() }
        if let f = fading, !f.isPlaying { f.play() }
    }

    func stop(fade t: TimeInterval = 0.6) {
        task?.cancel(); task = nil
        let a = current, b = fading
        current = nil; fading = nil
        a?.setVolume(0, fadeDuration: t); b?.setVolume(0, fadeDuration: t)
        DispatchQueue.main.asyncAfter(deadline: .now() + t + 0.1) { a?.stop(); b?.stop() }
    }

    private func load(_ t: AmbientTrack) async -> AVAudioPlayer? {
        let data: Data
        if let c = cache[t.url] { data = c }
        else {
            guard let url = URL(string: t.url), let (dd, _) = try? await URLSession.shared.data(from: url) else { return nil }
            data = dd
            if cache.count >= 6, let k = cache.keys.first { cache.removeValue(forKey: k) }
            cache[t.url] = dd
        }
        return try? AVAudioPlayer(data: data)
    }

    private func run() async {
        var track = tracks[0]
        guard var player = await load(track) else { task = nil; return }
        player.volume = 0
        player.prepareToPlay()
        player.play()
        player.setVolume(level, fadeDuration: 2)
        current = player

        while !Task.isCancelled {
            let wait = max(1, player.duration - fade - player.currentTime)
            var next = tracks.filter { $0.url != track.url }.randomElement() ?? track
            if let fresh = await supply?(), fresh.url != track.url {
                next = fresh
                if !tracks.contains(where: { $0.url == fresh.url }) {
                    tracks.append(fresh)
                    if tracks.count > 40 { tracks.remove(at: Int.random(in: 1..<tracks.count)) }
                    if let data = try? JSONEncoder().encode(tracks) { d.set(data, forKey: "ambientTracks") }
                }
            }
            async let upcoming = load(next)
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            if Task.isCancelled { return }
            guard let np = await upcoming else { player.currentTime = 0; continue }
            np.volume = 0
            np.prepareToPlay()
            np.play()
            np.setVolume(level, fadeDuration: fade)
            let old = player
            fading = old
            old.setVolume(0, fadeDuration: fade)
            current = np; player = np; track = next
            try? await Task.sleep(nanoseconds: UInt64((fade + 0.1) * 1_000_000_000))
            old.stop()
            if fading === old { fading = nil }
        }
    }
}
