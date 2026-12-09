import Foundation
import SwiftUI

@MainActor
final class GameModel: ObservableObject {
    enum Phase: Equatable { case idle, loading, playing, won, lost, error(String) }

    private let d = UserDefaults.standard
    let clip = ClipPlayer()

    // MARK: Selections (persisted)
    @Published var genreID: String { didSet { d.set(genreID, forKey: "genre") } }
    @Published var era: Era { didSet { d.set(era.rawValue, forKey: "era") } }
    @Published var difficulty: Difficulty { didSet { d.set(difficulty.rawValue, forKey: "difficulty") } }
    @Published var mode: GuessMode { didSet { d.set(mode.rawValue, forKey: "mode") } }
    @Published var profile: ClipProfile { didSet { d.set(profile.rawValue, forKey: "profile") } }
    /// When not empty, only these artists are played (overrides the genre).
    @Published var yearFrom: Int { didSet { d.set(yearFrom, forKey: "yearFrom") } }
    @Published var yearTo: Int { didSet { d.set(yearTo, forKey: "yearTo") } }
    /// 0 = endless, otherwise a fixed number of rounds with a score.
    @Published var rounds: Int { didSet { d.set(rounds, forKey: "rounds") } }
    @Published var cleanOnly: Bool { didSet { d.set(cleanOnly, forKey: "cleanOnly") } }
    @Published var customArtists: [String] { didSet { d.set(customArtists, forKey: "customArtists") } }

    // MARK: Settings (persisted)
    @Published var volume: Double { didSet { d.set(volume, forKey: "volume"); clip.volume = Float(volume); ambient.level = Float(volume) * 0.45 } }
    @Published var hapticsOn: Bool { didSet { d.set(hapticsOn, forKey: "haptics") } }
    /// How many search suggestions are listed: 5, 10, 15 or 20.
    @Published var suggestionCount: Int { didSet { d.set(suggestionCount, forKey: "suggestionCount") } }
    @Published var hintsOn: Bool { didSet { d.set(hintsOn, forKey: "hintsOn") } }
    @Published var ambientOn: Bool { didSet { d.set(ambientOn, forKey: "ambientOn"); ambient.enabled = ambientOn; if ambientOn && !inGame { ambient.start() } else if !ambientOn { ambient.stop() } } }
    let ambient = AmbientPlayer()
    @Published var players: Int { didSet { d.set(players, forKey: "players") } }
    @Published var coverClue: Bool { didSet { d.set(coverClue, forKey: "coverClue") } }
    @Published var reduceEffects: Bool { didSet { d.set(reduceEffects, forKey: "reduceEffects") } }
    @Published var remindersOn: Bool { didSet { d.set(remindersOn, forKey: "remindersOn"); Reminders.set(enabled: remindersOn) } }
    @Published var lastFMKey: String { didSet { d.set(lastFMKey, forKey: "lastfmKey") } }
    @Published var trendingArtists: [String] = []
    @Published var unlocked: Set<String> = []
    @Published var playerScores = [0, 0, 0, 0]
    @Published var extraHint: String?

    // MARK: Round state
    @Published var inGame = false
    @Published var phase: Phase = .idle
    @Published var stage = 0
    @Published var guesses: [Guess] = []
    @Published var suggestions: [Suggestion] = []
    @Published var hintLevel = 0
    @Published var song: Song?
    @Published var artistImage: URL?
    @Published var toast: Toast?
    @Published var notice: String?
    @Published var isDaily = false
    @Published var roundNumber = 1
    @Published var score = 0
    @Published var lastPoints = 0
    @Published var roundLog: [RoundLog] = []
    @Published var showSummary = false
    @Published var themeColor: Color?
    @Published var flash: Flash?
    @Published var spread: Spread?
    @Published var textColor: Color = .white
    @Published var shake = 0
    @Published var steps: [Double] = ClipProfile.fast.steps

    // MARK: Stats / daily
    @Published var stats: Stats
    @Published var dailyResult: String?

    private var searchTask: Task<Void, Never>?
    private var lastQuery = ""
    private var playedIDs: [Int] = []
    private var carryNotice: String?
    private var artistIDs: [String: Int] = [:]
    private var albumIDs: [Int: [Int]] = [:]
    private var trackCache: [Int: [Song]] = [:]
    private var flashTask: Task<Void, Never>?
    private var spreadTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var challengeSeed: UInt64?
    @Published var gameSeed: UInt64 = 1

    var finished: Bool { phase == .won || phase == .lost }
    var spotifyGenre: GenreDef? {
        let a = SpotifyService.shared.topArtists
        guard !a.isEmpty else { return nil }
        return GenreDef(id: "spotify", name: "Your Spotify", symbol: "person.crop.circle.fill",
                        color: Color(red: 0.11, green: 0.73, blue: 0.33), artists: a)
    }
    var trendingGenre: GenreDef? {
        guard !trendingArtists.isEmpty else { return nil }
        return GenreDef(id: "trending", name: "Trending now", symbol: "chart.line.uptrend.xyaxis",
                        color: Color(red: 0.98, green: 0.45, blue: 0.2), artists: trendingArtists)
    }
    var availableGenres: [GenreDef] { GenreDef.all + (trendingGenre.map { [$0] } ?? []) + (spotifyGenre.map { [$0] } ?? []) }
    var showsScore: Bool { !isDaily && (rounds > 0 || players > 1) }
    var currentPlayer: Int { (roundNumber - 1) % max(1, players) }

    func loadTrending() async {
        let a = await DeezerCharts.topArtists()
        if !a.isEmpty { trendingArtists = a }
    }
    var usingCustomArtists: Bool { !isDaily && !customArtists.isEmpty }
    var genre: GenreDef {
        if usingCustomArtists {
            return GenreDef(id: "custom", name: customArtists.count == 1 ? customArtists[0] : "Custom artists",
                            symbol: "person.2.fill", color: Theme.accent, artists: customArtists)
        }
        if genreID == "spotify", let s = spotifyGenre { return s }
        if genreID == "trending", let t = trendingGenre { return t }
        return GenreDef.find(genreID)
    }

    func addCustomArtist(_ name: String) {
        guard !customArtists.contains(where: { normalize($0) == normalize(name) }) else { return }
        customArtists.append(name)
        Haptics.tap()
    }
    func removeCustomArtist(_ name: String) { customArtists.removeAll { $0 == name } }
    var dayNumber: Int { Int(Date().timeIntervalSince1970 / 86400) }

    var dailyDone: Bool { dailyResult?.hasPrefix("\(dayNumber):") == true }

    init() {
        let d = UserDefaults.standard
        genreID = d.string(forKey: "genre") ?? "kpop"
        era = Era(rawValue: d.string(forKey: "era") ?? "") ?? .all
        difficulty = Difficulty(rawValue: d.string(forKey: "difficulty") ?? "") ?? .easy
        mode = .song
        profile = ClipProfile(rawValue: d.string(forKey: "profile") ?? "") ?? .fast
        customArtists = d.stringArray(forKey: "customArtists") ?? []
        yearFrom = d.object(forKey: "yearFrom") as? Int ?? 2010
        yearTo = d.object(forKey: "yearTo") as? Int ?? 2020
        rounds = d.object(forKey: "rounds") as? Int ?? 0
        cleanOnly = d.object(forKey: "cleanOnly") as? Bool ?? true
        volume = d.object(forKey: "volume") as? Double ?? 0.8
        hapticsOn = d.object(forKey: "haptics") as? Bool ?? true
        hintsOn = d.object(forKey: "hintsOn") as? Bool ?? true
        players = d.object(forKey: "players") as? Int ?? 1
        ambientOn = d.object(forKey: "ambientOn") as? Bool ?? true
        coverClue = d.object(forKey: "coverClue") as? Bool ?? false
        reduceEffects = d.object(forKey: "reduceEffects") as? Bool ?? false
        remindersOn = d.object(forKey: "remindersOn") as? Bool ?? false
        lastFMKey = d.string(forKey: "lastfmKey") ?? ""
        unlocked = Set(d.stringArray(forKey: "achievements") ?? [])
        suggestionCount = d.object(forKey: "suggestionCount") as? Int ?? 10
        if let data = d.data(forKey: "stats"), let s = try? JSONDecoder().decode(Stats.self, from: data) { stats = s } else { stats = Stats() }
        dailyResult = d.string(forKey: "dailyResult")
        playedIDs = d.array(forKey: "playedIDs") as? [Int] ?? []
        clip.volume = Float(volume)
        ambient.enabled = ambientOn
        ambient.level = Float(volume) * 0.45
        if let c = d.array(forKey: "lastTheme") as? [Double], c.count == 3 {
            let col = Color(red: c[0], green: c[1], blue: c[2])
            themeColor = col
            textColor = CoverColor.light(col)
        }
        ambient.supply = { [weak self] in await self?.nextAmbientTrack() }
    }

    /// The next song that would come up in the current mode: another song from the selected genre or custom artists.
    func nextAmbientTrack() async -> AmbientTrack? {
        let g = usingCustomArtists ? GenreDef(id: "custom", name: "", symbol: "", color: .white, artists: customArtists) : genre
        let pool = g.pool(fraction: difficulty.fraction)
        guard let artist = pool.randomElement(),
              let songs = try? await ITunes.songs(term: artist, limit: 15, byArtist: true) else { return nil }
        let ok = songs.filter { artistMatches($0.artist, artist) && !isAltVersion($0.title) && $0.previewURL != nil }
        guard let s = ok.randomElement(), let u = s.previewURL?.absoluteString else { return nil }
        return AmbientTrack(url: u, title: s.title, artist: s.artist)
    }

    // MARK: Rounds

    func yearRange(for e: Era) -> ClosedRange<Int> {
        e == .custom ? min(yearFrom, yearTo)...max(yearFrom, yearTo) : e.range
    }
    var eraLabel: String { era == .custom ? "\(min(yearFrom, yearTo))–\(max(yearFrom, yearTo))" : era.rawValue }
    var totalRounds: Int { isDaily ? 1 : rounds }
    var nextTitle: String {
        if rounds == 0 { return "Next song" }
        return roundNumber < rounds ? "Next round (\(roundNumber + 1)/\(rounds))" : "See results"
    }

    func nextRound() {
        guard phase != .loading else { return }
        if rounds > 0 && roundNumber >= rounds {
            clip.stop()
            showSummary = true
            if players > 1 { unlock(["versus"]) }
        } else {
            roundNumber += 1
            Task { await newRound() }
        }
    }

    func start(daily: Bool = false, seed: UInt64? = nil) {
        isDaily = daily
        challengeSeed = seed
        ambient.stop(fade: 0.5)
        gameSeed = seed ?? UInt64.random(in: 1...ShortCode.seedMax)
        playerScores = [0, 0, 0, 0]
        roundNumber = 1; score = 0; lastPoints = 0; roundLog = []; showSummary = false
        inGame = true
        Task { await newRound() }
    }

    func close() {
        clip.stop()
        spreadTask?.cancel(); spread = nil
        withAnimation(.easeOut(duration: 0.2)) { textColor = CoverColor.light(themeColor) }
        inGame = false
        phase = .idle
        ambient.start()
    }

    func newRound() async {
        clip.stop()
        spreadTask?.cancel(); spread = nil
        withAnimation(.easeOut(duration: 0.2)) { textColor = CoverColor.light(themeColor) }
        phase = .loading; stage = 0; guesses = []; suggestions = []; song = nil
        hintLevel = 0; artistImage = nil; notice = carryNotice; carryNotice = nil; toast = nil; extraHint = nil
        if players > 1 && !isDaily { notice = "Player \(currentPlayer + 1)'s turn" }
        steps = profile.steps

        let g = isDaily ? GenreDef.everything : genre
        let diff: Difficulty = isDaily ? .medium : difficulty
        let wantedEra: Era = isDaily ? .all : era
        var activeEra = wantedEra
        var rng = SplitMix(seed: isDaily ? UInt64(dayNumber) : gameSeed &+ UInt64(roundNumber) &* 7919)
        func rand(_ n: Int) -> Int { Int(rng.next() % UInt64(n)) }
        let pool = g.id == "custom" ? g.artists : g.pool(fraction: diff.fraction)
        // Custom artists and the hardest levels draw from the artist's whole catalog, every album and single.
        let fullCatalog = !isDaily && challengeSeed == nil && (usingCustomArtists || diff == .expert || diff == .impossible)
        let played: Set<Int> = (isDaily || challengeSeed != nil) ? [] : Set(playedIDs)
        var reachedAPI = false

        for attempt in 0..<12 {
            if attempt == 8 && activeEra != .all {
                activeEra = .all
                notice = "No \(eraLabel) songs found for this genre, so I'm playing all years."
            }
            let artist = pool[rand(pool.count)]
            let shortKpop = normalize(artist).count <= 5 && GenreDef.specific[0].artists.contains(artist)
            let era = activeEra
            let range = yearRange(for: era)
            let clean = cleanOnly || challengeSeed != nil
            let passes: (Song) -> Bool = { s in
                guard s.previewURL != nil, !played.contains(s.id) else { return false }
                if clean && isAltVersion(s.title) { return false }
                if shortKpop && s.genre != "K-Pop" { return false }
                if era != .all { guard let y = s.year, range.contains(y) else { return false } }
                return true
            }
            do {
                let pick = try await choose(artist: artist, full: fullCatalog, depth: diff.depth, passes: passes, rand: rand)
                reachedAPI = true
                if let pick { try await begin(pick); return }
            } catch { continue }
        }
        // Everything in this pool has been played already: start over instead of repeating at random.
        if reachedAPI && !playedIDs.isEmpty && !isDaily {
            resetHistory()
            carryNotice = "You've heard every song in this pool, so the song history was reset."
            await newRound()
            return
        }
        phase = .error("Couldn't load a song. Check your connection and try again.")
    }

    private func choose(artist: String, full: Bool, depth: Int, passes: (Song) -> Bool, rand: (Int) -> Int) async throws -> Song? {
        if full { return try await catalogPick(artist: artist, accept: passes, rand: rand) }
        var songs = try await ITunes.songs(term: artist, limit: depth, byArtist: true)
        songs = songs.filter { artistMatches($0.artist, artist) && passes($0) }
        songs.sort { $0.id < $1.id }
        return songs.isEmpty ? nil : songs[rand(songs.count)]
    }

    /// Walks the artist's albums in random order (a few lookups per round, cached) until it finds an unplayed song.
    private func catalogPick(artist: String, accept: (Song) -> Bool, rand: (Int) -> Int) async throws -> Song? {
        let aid: Int
        if let cached = artistIDs[artist] { aid = cached }
        else if let found = try await ITunes.artistID(artist) { artistIDs[artist] = found; aid = found }
        else { return nil }
        let albums: [Int]
        if let cached = albumIDs[aid] { albums = cached }
        else { albums = try await ITunes.albums(of: aid); albumIDs[aid] = albums }
        guard !albums.isEmpty else { return nil }

        var order = albums
        for i in stride(from: order.count - 1, to: 0, by: -1) { order.swapAt(i, rand(i + 1)) }
        var fetched = 0
        for c in order {
            if trackCache[c] == nil {
                if fetched >= 6 { continue }
                trackCache[c] = (try? await ITunes.albumSongs(c)) ?? []
                fetched += 1
            }
            let ok = (trackCache[c] ?? []).filter { artistMatches($0.artist, artist) && accept($0) }
            if !ok.isEmpty { return ok[rand(ok.count)] }
        }
        return nil
    }

    private func begin(_ pick: Song) async throws {
        guard let url = pick.previewURL else { throw URLError(.badURL) }
        try await clip.load(url: url)
        song = pick
        ambient.record(pick)
        phase = .playing
        if !isDaily && challengeSeed == nil {
            playedIDs.append(pick.id)
            if playedIDs.count > 5000 { playedIDs.removeFirst(playedIDs.count - 5000) }
            d.set(playedIDs, forKey: "playedIDs")
        }
        playClip()
        Task { artistImage = await Deezer.artistImage(pick.artist) }
        Task { await loadExtraHint(for: pick) }
    }

    func resetHistory() {
        playedIDs = []
        d.removeObject(forKey: "playedIDs")
    }

    var historyCount: Int { playedIDs.count }

    func playClip() {
        guard song != nil else { return }
        Haptics.tap()
        clip.play(seconds: finished ? 31 : steps[min(stage, steps.count - 1)])
    }

    // MARK: Guessing

    func skip() {
        guard phase == .playing else { return }
        guesses.append(Guess(text: "Skipped", skipped: true))
        advance(pulsed: false)
    }

    func submit(_ s: Suggestion) {
        guard phase == .playing, let answer = song else { return }
        suggestions = []
        if isCorrect(s, answer: answer) {
            showToast("Correct! 🎉", good: true)
            finish(won: true, pulsed: false)
        } else {
            guesses.append(Guess(text: s.secondary.isEmpty ? s.primary : "\(s.primary) – \(s.secondary.components(separatedBy: " · ").first ?? "")", skipped: false))
            showToast("Not quite", good: false)
            triggerFlash(good: false)
            shake += 1
            advance(pulsed: true)
        }
    }

    /// Return key. Accepts "title", "title artist" or "artist title" typed in full, otherwise looks up
    /// what was typed and takes a correct result if there is one, else the top result.
    func submitTyped(_ text: String) async {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, phase == .playing, let answer = song else { return }
        searchTask?.cancel()
        let raw = Suggestion(id: "typed", primary: t, secondary: "", art: nil, song: nil, artistName: t)
        if isCorrect(raw, answer: answer) { submit(raw); return }
        var list = suggestions
        if list.isEmpty || lastQuery != t {
            let fresh: [Suggestion]? = mode == .song ? try? await ITunes.songSuggestions(t, count: suggestionCount) : try? await ITunes.artistSuggestions(t, count: suggestionCount)
            if let fresh { list = fresh }
        }
        guard phase == .playing else { return }
        if let hit = list.first(where: { isCorrect($0, answer: answer) }) { submit(hit); return }
        if let top = list.first { submit(top); return }
        submit(raw)
    }

    private func isCorrect(_ s: Suggestion, answer: Song) -> Bool {
        switch mode {
        case .song:
            if let g = s.song {
                if g.id == answer.id { return true }
                let a = normalize(g.artist), b = normalize(answer.artist)
                return normalize(g.title) == normalize(answer.title) && (a.contains(b) || b.contains(a))
            }
            let n = normalize(s.primary), title = normalize(answer.title), artist = normalize(answer.artist)
            return n == title || (n.contains(title) && n.contains(artist))
        case .artist:
            let a = normalize(s.artistName), b = normalize(answer.artist)
            guard !a.isEmpty else { return false }
            return a == b || (a.count >= 4 && b.contains(a)) || (b.count >= 4 && a.contains(b))
        }
    }

    private func advance(pulsed: Bool) {
        if stage < steps.count - 1 {
            stage += 1
            playClip()
        } else {
            finish(won: false, pulsed: pulsed)
        }
    }

    private func finish(won: Bool, pulsed: Bool) {
        phase = won ? .won : .lost
        if !pulsed {
            if spread == nil { triggerFlash(good: won) }
            if !won { shake += 1 }
        }
        let counts = !(isDaily && dailyDone)
        if counts {
            stats.played += 1
            if won {
                stats.won += 1; stats.streak += 1
                stats.bestStreak = max(stats.bestStreak, stats.streak)
                stats.dist[min(stage, 4)] += 1
            } else {
                stats.streak = 0
            }
            if let s = song {
                let songKey = "\(s.title) · \(s.artist)"
                if won {
                    stats.artistWins[s.artist, default: 0] += 1
                    stats.songWins[songKey, default: 0] += 1
                } else {
                    stats.artistLosses[s.artist, default: 0] += 1
                    stats.songLosses[songKey, default: 0] += 1
                }
            }
            if let data = try? JSONEncoder().encode(stats) { d.set(data, forKey: "stats") }
        }
        if isDaily && counts {
            dailyResult = "\(dayNumber):\(won ? "W" : "L"):\(stage + 1)"
            d.set(dailyResult, forKey: "dailyResult")
        }
        let pts = won ? max(25, 500 - 100 * stage - 50 * hintLevel) : 0
        lastPoints = pts
        score += pts
        playerScores[currentPlayer] += pts
        if let s = song { roundLog.append(RoundLog(title: s.title, artist: s.artist, points: pts, won: won)) }
        checkAchievements(won: won)
        celebrate(won: won)
        clip.play(seconds: 31)
    }

    private func unlock(_ ids: [String]) {
        let new = ids.filter { !unlocked.contains($0) }
        guard let first = new.first else { return }
        unlocked.formUnion(new)
        d.set(Array(unlocked), forKey: "achievements")
        if let a = Achievement.all.first(where: { $0.id == first }) {
            Task { try? await Task.sleep(nanoseconds: 1_800_000_000); showToast("🏆 \(a.title)", good: true) }
        }
    }

    private func checkAchievements(won: Bool) {
        var ids: [String] = []
        if stats.won >= 1 { ids.append("firstWin") }
        if stats.won >= 10 { ids.append("wins10") }
        if stats.won >= 50 { ids.append("wins50") }
        if stats.won >= 200 { ids.append("wins200") }
        if stats.bestStreak >= 5 { ids.append("streak5") }
        if stats.bestStreak >= 10 { ids.append("streak10") }
        if stats.played >= 100 { ids.append("played100") }
        if won && stage == 0 { ids.append("instant") }
        if won && isDaily { ids.append("daily") }
        if rounds >= 5 && !isDaily && roundLog.count == rounds && roundLog.allSatisfy({ $0.won }) { ids.append("perfect") }
        unlock(ids)
    }

    // MARK: Challenge codes

    /// A short code (and link) when the game can be described by one; nil for custom artists, custom year ranges,
    /// endless games and the dynamic packs.
    var shortCode: String? {
        guard !usingCustomArtists, era != .custom else { return nil }
        return ShortCode.encode(seed: gameSeed, genre: genreID, era: era, difficulty: difficulty, profile: profile, rounds: rounds == 0 ? 10 : rounds)
    }

    var challengeCode: String {
        ChallengeCode.encode(seed: gameSeed, genre: genreID, era: era.rawValue, difficulty: difficulty.rawValue,
                             profile: profile.rawValue, rounds: rounds == 0 ? 10 : rounds, yearFrom: yearFrom, yearTo: yearTo,
                             artists: customArtists)
    }

    /// A link anyone can open in a browser or paste into "Join a lobby" in the app.
    var challengeText: String {
        if let c = shortCode { return "Join my Songuesser lobby 🎵 \(ShortCode.baseURL)\(c)" }
        return "Join my Songuesser challenge 🎵 \(challengeCode)"
    }

    /// A fresh lobby with the current settings. nil if they can't be put in a short code.
    func newLobbyLink() -> String? {
        guard !usingCustomArtists, era != .custom,
              let c = ShortCode.encode(seed: UInt64.random(in: 0...ShortCode.seedMax), genre: genreID, era: era, difficulty: difficulty,
                                       profile: profile, rounds: rounds == 0 ? 10 : rounds) else { return nil }
        return ShortCode.baseURL + c
    }

    /// Applies a pasted challenge code and starts that game. Returns false if the code isn't valid.
    @discardableResult
    func joinChallenge(_ text: String) -> Bool {
        if let s = ShortCode.find(in: text) {
            genreID = s.genre; era = s.era; difficulty = s.difficulty; profile = s.profile; rounds = s.rounds
            customArtists = []
            start(seed: s.seed)
            return true
        }
        guard let c = ChallengeCode.decode(text), let seedStr = c["s"] as? String, let seed = UInt64(seedStr) else { return false }
        if let g = c["g"] as? String { genreID = g }
        if let e = c["e"] as? String, let v = Era(rawValue: e) { era = v }
        if let x = c["d"] as? String, let v = Difficulty(rawValue: x) { difficulty = v }
        if let p = c["p"] as? String, let v = ClipProfile(rawValue: p) { profile = v }
        if let r = c["r"] as? Int { rounds = r }
        if let a = c["yf"] as? Int { yearFrom = a }
        if let b = c["yt"] as? Int { yearTo = b }
        customArtists = (c["a"] as? [String]) ?? []
        start(seed: seed)
        return true
    }

    /// After the pulse: the album cover's colour spreads out from the middle of the screen, then becomes the app's accent.
    /// Green (right) or red (wrong) spreads out from the middle of the screen. For a wrong guess mid-round it fades away.
    private func beginSpread(good: Bool) {
        spreadTask?.cancel()
        Haptics.spread(good: good)
        if reduceEffects { return }
        spread = Spread(color: good ? .green : .red, good: good)
        spreadTask = Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { spread = nil } }
        }
    }

    /// Round over: the green/red spread slowly turns into the album cover's colours, which then stay until the next round.
    private func celebrate(won: Bool) {
        guard let s = song else { return }
        spreadTask?.cancel()
        spreadTask = Task {
            let colorTask = Task { await coverColor(for: s) }
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            let color = await colorTask.value
            guard !Task.isCancelled, song?.id == s.id, let color else { return }
            let shade = CoverColor.shade(color)
            if let c = UIColor(color).cgColor.components, c.count >= 3 { d.set([Double(c[0]), Double(c[1]), Double(c[2])], forKey: "lastTheme") }
            if reduceEffects {
                withAnimation(.easeOut(duration: 0.3)) { themeColor = color; textColor = CoverColor.text(on: shade) }
                return
            }
            withAnimation(.easeInOut(duration: 2.5)) {
                spread?.to = shade
                themeColor = color
                textColor = CoverColor.text(on: shade)
            }
        }
    }

    private func coverColor(for s: Song) async -> Color? {
        guard let url = s.thumbURL ?? s.artworkURL,
              let (data, _) = try? await URLSession.shared.data(from: url),
              let img = UIImage(data: data) else { return nil }
        return CoverColor.dominant(img)
    }

    var summaryText: String {
        let correct = roundLog.filter { $0.won }.count
        if players > 1 {
            let rows = (0..<players).map { "P\($0 + 1): \(playerScores[$0])" }.joined(separator: " · ")
            return "Songuesser versus · \(genre.name)\n\(rows)\nBeat us: https://github.com/Lycro0/songuesser"
        }
        return "Songuesser · \(genre.name) · \(eraLabel)\n\(score) pts · \(correct)/\(roundLog.count) correct\nBeat me: https://github.com/Lycro0/songuesser"
    }

    func resetStats() {
        stats = Stats()
        d.removeObject(forKey: "stats")
    }

    // MARK: Suggestions

    func updateSuggestions(for query: String) {
        searchTask?.cancel()
        let q = query.trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { suggestions = []; return }
        let m = mode
        let n = suggestionCount
        lastQuery = q
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if Task.isCancelled { return }
            var result: [Suggestion] = []
            do {
                if m == .song { result = try await ITunes.songSuggestions(q, count: n) }
                else { result = try await ITunes.artistSuggestions(q, count: n) }
            } catch { return }
            if Task.isCancelled { return }
            suggestions = result
        }
    }

    // MARK: Hints

    var maxHints: Int { extraHint == nil ? 3 : 4 }

    /// A fourth hint from MusicBrainz (where the artist is from) or Last.fm (similar artists), when available.
    private func loadExtraHint(for s: Song) async {
        var line: String?
        if LastFM.enabled {
            let sim = await LastFM.similar(to: s.artist, limit: 3)
            if !sim.isEmpty { line = "Fans of this artist also like \(sim.joined(separator: ", "))" }
        }
        if line == nil, let f = await MusicBrainz.facts(for: s.artist), let l = f.line { line = l }
        if song?.id == s.id { extraHint = line }
    }

    func nextHint() {
        guard hintsOn, hintLevel < maxHints else { return }
        hintLevel += 1
        Haptics.tap()
    }

    var hintTexts: [String] {
        guard let s = song else { return [] }
        let words = s.title.split(separator: " ").count
        // If the genre or artist is already narrowed down, a genre hint tells you nothing, so give something else.
        let genreKnown = !isDaily && (genreID != "everything" || usingCustomArtists)
        let singleArtist = usingCustomArtists && customArtists.count == 1
        var out: [String] = []
        if hintLevel >= 1 { out.append(s.year.map { "Released in \($0)" } ?? "Year unknown") }
        if hintLevel >= 2 {
            if !genreKnown {
                out.append("Genre: \(s.genre ?? "Unknown")")
            } else if let album = s.album, normalize(album) != normalize(s.title), mode == .song || !singleArtist {
                out.append("Album: \(album)")
            } else {
                out.append("The title has \(words) \(words == 1 ? "word" : "words")")
            }
        }
        if hintLevel >= 3 {
            let letter = s.title.prefix(1).uppercased()
            if mode == .artist { out.append("Title starts with “\(letter)”") }
            else if singleArtist { out.append("Title starts with “\(letter)” and has \(words) \(words == 1 ? "word" : "words")") }
            else { out.append("Artist starts with “\(s.artist.prefix(1).uppercased())”") }
        }
        if hintLevel >= 4, let e = extraHint { out.append(e) }
        return out
    }

    // MARK: Sharing / toast

    var shareText: String {
        let row = steps.indices.map { i -> String in
            if phase == .won && i == guesses.count { return "🟩" }
            if i < guesses.count { return guesses[i].skipped ? "⬛" : "🟥" }
            return "⬜"
        }.joined()
        let label = isDaily ? "Daily #\(dayNumber)" : "\(genre.name) · \(eraLabel) · \(difficulty.rawValue)"
        let hints = hintLevel > 0 ? " (💡\(hintLevel))" : ""
        return "Songuesser \(label)\n\(row)\(hints)\nBeat me: https://github.com/Lycro0/songuesser"
    }

    private func triggerFlash(good: Bool) {
        let f = Flash(good: good)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { flash = f }
        Haptics.pulse(good: good)
        beginSpread(good: good)
        flashTask?.cancel()
        flashTask = Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if Task.isCancelled { return }
            withAnimation(.easeOut(duration: 0.15)) { if flash == f { flash = nil } }
        }
    }

    private func showToast(_ text: String, good: Bool) {
        let t = Toast(text: text, good: good)
        withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) { toast = t }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if Task.isCancelled { return }
            withAnimation { if toast == t { toast = nil } }
        }
    }
}
