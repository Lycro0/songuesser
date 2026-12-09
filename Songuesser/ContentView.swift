import SwiftUI

struct ContentView: View {
    @EnvironmentObject var game: GameModel
    @AppStorage("style") private var style = "Simple"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.periodic(from: .now, by: 3)) { ctx in
            // Cover colour wins on the result screen, otherwise the accent slowly cycles through the rainbow.
            let accent = game.themeColor ?? ((reduceMotion || game.reduceEffects) ? Color(hue: 0.38, saturation: 0.72, brightness: 0.95) : Theme.shifting(at: ctx.date))
            let drifting = game.themeColor == nil && !(reduceMotion || game.reduceEffects)
            TabView {
                HomeView()
                    .tabItem { Label("Play", systemImage: "play.circle.fill") }
                StatsView()
                    .tabItem { Label("Stats", systemImage: "chart.bar.fill") }
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
            }
            .tint(accent)
            .environment(\.arcade, style == "Arcade")
            .environment(\.appAccent, accent)
            .environment(\.appDrift, drifting)
            .fullScreenCover(isPresented: $game.inGame) {
                GameView()
                    .environmentObject(game)
                    .environmentObject(SpotifyService.shared)
                    .environment(\.arcade, style == "Arcade")
                    .environment(\.appAccent, accent)
                    .environment(\.appDrift, drifting)
                    .preferredColorScheme(.dark)
            }
        }
    }
}

// MARK: - Home

struct HomeView: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel
    @EnvironmentObject var spotify: SpotifyService
    @Environment(\.arcade) private var arcade

    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    dailyCard
                    section("Genre") {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(game.availableGenres) { g in genreTile(g) }
                        }
                    }
                    section("Only these artists", footer: game.customArtists.isEmpty
                            ? "Optional. Search and add artists to play just their songs."
                            : "Playing only these artists. This overrides the genre until you clear them.") {
                        ArtistPicker()
                    }
                    section("Era") {
                        VStack(alignment: .leading, spacing: 10) {
                            chipRow(Era.allCases, selected: game.era) { game.era = $0 }
                            if game.era == .custom { YearRangePicker() }
                        }
                    }
                    section("Game length", footer: game.rounds == 0 ? "Play forever, no score." : "Score up to 500 points per round, fewer with later guesses and hints.") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach([0, 5, 10, 15, 20], id: \.self) { n in
                                    Chip(title: n == 0 ? "Endless" : "\(n) rounds", selected: game.rounds == n) { game.rounds = n }
                                }
                            }
                        }
                    }
                    section("Players", footer: game.players > 1 ? "Pass the phone: players take turns each round and the highest score wins." : "Solo. Pick 2–4 to play pass-and-play.") {
                        HStack(spacing: 8) {
                            ForEach(1...4, id: \.self) { n in
                                Chip(title: n == 1 ? "Solo" : "\(n) players", selected: game.players == n) { game.players = n }
                            }
                        }
                    }
                    section("Difficulty", footer: game.difficulty.blurb) {
                        chipRow(Difficulty.allCases, selected: game.difficulty) { game.difficulty = $0 }
                    }
                    section("Clip lengths", footer: game.profile.blurb) {
                        chipRow(ClipProfile.allCases, selected: game.profile) { game.profile = $0 }
                    }
                    PrimaryButton(title: "Play \(game.genre.name)", icon: "play.fill") { game.start() }
                        .padding(.top, 4)
                    ChallengeJoin()
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, 30)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "waveform")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.black)
                .frame(width: 44, height: 44)
                .background(accent)
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("songuesser").appFont(28, .heavy).foregroundColor(game.textColor)
                Text("Name that song from a split second").appFont(13).foregroundColor(game.textColor.opacity(0.6))
            }
            Spacer()
            if game.stats.streak > 0 {
                Label("\(game.stats.streak)", systemImage: "flame.fill")
                    .appFont(15, .bold).foregroundColor(.orange)
            }
        }
        .padding(.top, 8)
    }

    private var dailyCard: some View {
        Button { Haptics.tap(); game.start(daily: true) } label: {
            HStack(spacing: 14) {
                Image(systemName: game.dailyDone ? "checkmark.seal.fill" : "calendar")
                    .font(.system(size: 26)).foregroundColor(accent)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Daily challenge").appFont(17, .bold).foregroundColor(game.textColor)
                    Text(dailySubtitle).appFont(13).foregroundColor(game.textColor.opacity(0.6))
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundColor(game.textColor.opacity(0.6))
            }
            .card()
        }
        .buttonStyle(.plain)
    }

    private var dailySubtitle: String {
        guard game.dailyDone, let r = game.dailyResult else { return "Same mystery song for everyone today" }
        let parts = r.split(separator: ":")
        if parts.count == 3, parts[1] == "W" { return "Solved in \(parts[2]) \(parts[2] == "1" ? "try" : "tries"). Play again for fun" }
        return "Missed today's song. Play again for fun"
    }

    private func section<C: View>(_ title: String, footer: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased()).tracking(1).appFont(12, .bold).foregroundColor(game.textColor.opacity(0.6))
            content()
            if let footer { Text(footer).appFont(12).foregroundColor(game.textColor.opacity(0.6)) }
        }
    }

    private func chipRow<T: Identifiable & RawRepresentable>(_ items: [T], selected: T, set: @escaping (T) -> Void) -> some View where T.RawValue == String, T.ID == String {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items) { item in
                    Chip(title: item.rawValue, selected: item.id == selected.id) { set(item) }
                }
            }
        }
    }

    private func genreTile(_ g: GenreDef) -> some View {
        let on = game.genreID == g.id && !game.usingCustomArtists
        return Button { Haptics.tap(); game.genreID = g.id } label: {
            HStack(spacing: 10) {
                Image(systemName: g.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(g.color)
                    .frame(width: 34, height: 34)
                    .background(g.color.opacity(0.2))
                    .clipShape(Circle())
                Text(g.name).appFont(14, .semibold).foregroundColor(game.textColor)
                    .lineLimit(1).minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(10)
            .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous),
                   tint: on ? g.color.opacity(0.55) : nil, interactive: true)
            .overlay(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous)
                .stroke(on ? g.color : Color.clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Stats

struct StatsView: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Stats").appFont(30, .heavy).foregroundColor(game.textColor).padding(.top, 8)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        stat("Played", "\(game.stats.played)")
                        stat("Win rate", "\(game.stats.winRate)%")
                        stat("Streak", "\(game.stats.streak)")
                        stat("Best streak", "\(game.stats.bestStreak)")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        Text("WINS BY TRY").tracking(1).appFont(12, .bold).foregroundColor(game.textColor.opacity(0.6))
                        let maxV = max(1, game.stats.dist.max() ?? 1)
                        ForEach(game.stats.dist.indices, id: \.self) { i in
                            HStack(spacing: 8) {
                                Text(clipLabel(i)).appFont(12, .semibold).foregroundColor(game.textColor.opacity(0.6)).frame(width: 36, alignment: .trailing)
                                GeometryReader { geo in
                                    Capsule().fill(accent)
                                        .frame(width: max(24, geo.size.width * CGFloat(game.stats.dist[i]) / CGFloat(maxV)))
                                        .overlay(Text("\(game.stats.dist[i])").appFont(12, .bold).foregroundColor(.black))
                                }
                                .frame(height: 24)
                            }
                        }
                    }
                    .card()
                    achievements
                    rankings
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
            }
        }
    }

    private var achievements: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ACHIEVEMENTS  \(game.unlocked.count)/\(Achievement.all.count)").tracking(1).appFont(12, .bold)
                .foregroundColor(game.textColor.opacity(0.6))
            ForEach(Achievement.all) { a in
                let on = game.unlocked.contains(a.id)
                HStack(spacing: 12) {
                    Image(systemName: on ? a.icon : "lock.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(on ? accent : game.textColor.opacity(0.4))
                        .frame(width: 34, height: 34)
                        .background((on ? accent : Color.white).opacity(0.15))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.title).appFont(14, .semibold).foregroundColor(game.textColor.opacity(on ? 1 : 0.5))
                        Text(a.detail).appFont(12).foregroundColor(game.textColor.opacity(on ? 0.7 : 0.4))
                    }
                    Spacer()
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder private var rankings: some View {
        let s = game.stats
        rankCard("Artists you know best", "checkmark.seal.fill", accent, Stats.top(s.artistWins))
        rankCard("Artists that beat you", "xmark.seal.fill", .red, Stats.top(s.artistLosses))
        rankCard("Songs you nail", "music.note", accent, Stats.top(s.songWins))
        rankCard("Songs that stump you", "music.note", .red, Stats.top(s.songLosses))
    }

    private func rankCard(_ title: String, _ icon: String, _ color: Color, _ rows: [(name: String, count: Int)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).appFont(14, .bold).foregroundColor(color)
            if rows.isEmpty { Text("Nothing yet").appFont(13).foregroundColor(game.textColor.opacity(0.6)) }
            ForEach(Array(rows.enumerated()), id: \.offset) { item in
                HStack(spacing: 8) {
                    Text("\(item.offset + 1)").appFont(13, .bold).foregroundColor(game.textColor.opacity(0.6)).frame(width: 18)
                    Text(item.element.name).appFont(14, .semibold).foregroundColor(game.textColor).lineLimit(1)
                    Spacer()
                    Text("×\(item.element.count)").appFont(14, .bold).foregroundColor(color)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func clipLabel(_ i: Int) -> String {
        let s = game.profile.steps[i]
        return s < 1 ? String(format: "%.1fs", s) : "\(Int(s))s"
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).appFont(30, .heavy).foregroundColor(accent)
            Text(title).appFont(13).foregroundColor(game.textColor.opacity(0.6))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var game: GameModel
    @EnvironmentObject var spotify: SpotifyService
    @AppStorage("style") private var style = "Simple"
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Audio") {
                    HStack {
                        Image(systemName: "speaker.fill")
                        Slider(value: $game.volume, in: 0...1)
                        Image(systemName: "speaker.wave.3.fill")
                    }
                }
                Section("Look & feel") {
                    Picker("Style", selection: $style) {
                        Text("Simple").tag("Simple")
                        Text("Arcade").tag("Arcade")
                    }
                    .pickerStyle(.segmented)
                    Toggle("Haptics", isOn: $game.hapticsOn)
                    Toggle("Menu music (replays your last songs)", isOn: $game.ambientOn)
                    Toggle("Reduce effects (no colour spread or drift)", isOn: $game.reduceEffects)
                    Toggle("Hints button", isOn: $game.hintsOn)
                }
                Section("Gameplay") {
                    Toggle("Skip remixes, live & instrumentals", isOn: $game.cleanOnly)
                    Toggle("Blurred cover clue (sharpens each clip)", isOn: $game.coverClue)
                    Toggle("Daily challenge reminder (6 pm)", isOn: $game.remindersOn)
                    Picker("Search suggestions shown", selection: $game.suggestionCount) {
                        ForEach([5, 10, 15, 20], id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section("Last.fm") {
                    TextField("Last.fm API key (optional)", text: $game.lastFMKey)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Text("Adds an \"Add similar artists\" button for your artist list and a \"fans also like\" hint. Get a free key at last.fm/api/account/create.")
                        .font(.footnote).foregroundColor(game.textColor.opacity(0.6))
                }
                Section("Spotify") {
                    if spotify.isLoggedIn {
                        LabeledContent("Signed in as", value: spotify.displayName ?? "…")
                        Button("Refresh my top artists") { Task { await spotify.loadTopArtists() } }
                        Button("Log out", role: .destructive) { spotify.logout() }
                    } else {
                        TextField("Spotify Client ID", text: $spotify.clientID)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        Button { Task { await spotify.login() } } label: {
                            HStack { Image(systemName: "person.crop.circle.badge.checkmark"); Text(spotify.busy ? "Opening Spotify…" : "Log in with Spotify") }
                        }
                        .disabled(spotify.busy)
                    }
                    if let st = spotify.status { Text(st).font(.footnote).foregroundColor(game.textColor.opacity(0.6)) }
                    DisclosureGroup("Setup help") {
                        Text("1. Go to developer.spotify.com/dashboard and create an app (choose Web API).\n2. Add this Redirect URI exactly: \(SpotifyService.redirectURI)\n3. Add your Spotify account under User Management.\n4. Copy the app's Client ID into the box above, then log in.\n\nOnce logged in, a \"Your Spotify\" genre appears using your top artists, and finished rounds get an Add to Song Guessr playlist button.")
                            .font(.footnote).foregroundColor(game.textColor.opacity(0.6))
                    }
                }
                Section("Data") {
                    Button("Reset song history (\(game.historyCount) heard)") { game.resetHistory() }
                    Button("Reset stats", role: .destructive) { confirmReset = true }
                }
                Section("About") {
                    Text("Songs, previews, covers and release years come from the Apple iTunes Search API. Artist photos and the Trending chart come from the Deezer API, and artist facts for hints from MusicBrainz. None of these need an account.")
                        .font(.footnote).foregroundColor(game.textColor.opacity(0.6))
                    Link("Source on GitHub", destination: URL(string: "https://github.com/Lycro0/songuesser")!)
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppBackground())
            .navigationTitle("Settings")
            .alert("Reset all stats?", isPresented: $confirmReset) {
                Button("Reset", role: .destructive) { game.resetStats() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This clears your streaks, win rate and best/worst artists and songs.")
            }
        }
    }
}

// MARK: - Join a challenge

struct ChallengeJoin: View {
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade
    @State private var code = ""
    @State private var bad = false
    @State private var lobby: String?
    @State private var noLobby = false

    private func start() {
        lobby = game.newLobbyLink()
        noLobby = lobby == nil
        if lobby != nil { Haptics.success() }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("LOBBIES").tracking(1).appFont(12, .bold).foregroundColor(game.textColor.opacity(0.6))
            if let link = lobby {
                HStack(spacing: 8) {
                    Text(link.replacingOccurrences(of: "https://", with: "")).appFont(14, .semibold)
                        .foregroundColor(game.textColor).lineLimit(1).minimumScaleFactor(0.6)
                    Spacer(minLength: 4)
                    ShareLink(item: "Join my Songuesser lobby 🎵 \(link)") { Image(systemName: "square.and.arrow.up") }
                    Button { UIPasteboard.general.string = link; Haptics.tap() } label: { Image(systemName: "doc.on.doc") }
                    Button("Play") { _ = game.joinChallenge(link); lobby = nil }.appFont(15, .bold)
                }
                .foregroundColor(game.textColor)
                .padding(12)
                .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous))
                Text("Share the link. Anyone can open it in a browser or paste it below, and you all get the same songs.")
                    .appFont(12).foregroundColor(game.textColor.opacity(0.6))
            } else {
                Button { start() } label: {
                    Label("Start a lobby", systemImage: "person.3.fill")
                        .appFont(15, .bold).frame(maxWidth: .infinity, minHeight: 46)
                        .foregroundColor(game.textColor)
                        .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 16, style: .continuous), interactive: true)
                }
                .buttonStyle(.plain)
                if noLobby { Text("Lobbies need a preset genre and era (not custom artists or a custom year range).").appFont(12).foregroundColor(.orange) }
            }
            HStack(spacing: 8) {
                TextField("Paste a lobby link or code", text: $code)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.go).onSubmit(go)
                Button("Play", action: go)
                    .appFont(15, .bold).foregroundColor(game.textColor)
                    .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(12)
            .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous))
            if bad { Text("That doesn't look like a Songuesser challenge code.").appFont(12).foregroundColor(.orange) }
            else { Text("Paste a lobby link here to join it.").appFont(12).foregroundColor(game.textColor.opacity(0.6)) }
        }
    }

    private func go() {
        bad = !game.joinChallenge(code)
        if !bad { code = "" }
    }
}

// MARK: - Artist picker

struct ArtistPicker: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade
    @State private var query = ""
    @State private var results: [Suggestion] = []
    @State private var task: Task<Void, Never>?
    @State private var similarBusy = false
    @EnvironmentObject var spotify: SpotifyService

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(game.textColor.opacity(0.6))
                TextField("Search artists to add…", text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { if let r = results.first { add(r) } }
                if !query.isEmpty {
                    Button { query = ""; results = [] } label: { Image(systemName: "xmark.circle.fill").foregroundColor(game.textColor.opacity(0.6)) }
                }
            }
            .padding(12)
            .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous))
            .onChange(of: query) { search($0) }

            if !results.isEmpty {
                VStack(spacing: 0) {
                    ForEach(results) { r in
                        Button { add(r) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.primary).appFont(15, .semibold).foregroundColor(game.textColor)
                                    Text(r.secondary).appFont(12).foregroundColor(game.textColor.opacity(0.6))
                                }
                                Spacer()
                                Image(systemName: "plus.circle.fill").foregroundColor(accent)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                }
                .card(0)
            }

            if !game.customArtists.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(game.customArtists, id: \.self) { a in
                            HStack(spacing: 6) {
                                Text(a).appFont(14, .semibold)
                                Button { game.removeCustomArtist(a) } label: { Image(systemName: "xmark.circle.fill") }
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(accent).foregroundColor(.black)
                            .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 20, style: .continuous))
                        }
                    }
                }
                HStack(spacing: 16) {
                    Button("Clear all artists") { game.customArtists = [] }
                        .appFont(13, .semibold).foregroundColor(.red)
                    if !game.lastFMKey.isEmpty {
                        Button(similarBusy ? "Finding…" : "Add similar artists") { addSimilar() }
                            .appFont(13, .semibold).foregroundColor(accent).disabled(similarBusy)
                    }
                }
            }
            if spotify.isLoggedIn && !spotify.playlists.isEmpty {
                Menu {
                    ForEach(spotify.playlists, id: \.id) { p in
                        Button(p.name) { usePlaylist(p.id) }
                    }
                } label: {
                    Label("Use a Spotify playlist", systemImage: "music.note.list")
                        .appFont(13, .semibold).foregroundColor(accent)
                }
            }
        }
    }

    private func addSimilar() {
        similarBusy = true
        let seeds = Array(game.customArtists.prefix(5))
        Task {
            for a in seeds { for s in await LastFM.similar(to: a, limit: 5) { game.addCustomArtist(s) } }
            similarBusy = false
        }
    }

    private func usePlaylist(_ id: String) {
        Task {
            let artists = await spotify.playlistArtists(id)
            if !artists.isEmpty { game.customArtists = artists; Haptics.success() }
        }
    }

    private func add(_ r: Suggestion) {
        game.addCustomArtist(r.primary)
        query = ""; results = []
    }

    private func search(_ q: String) {
        task?.cancel()
        let t = q.trimmingCharacters(in: .whitespaces)
        guard t.count >= 2 else { results = []; return }
        task = Task {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if Task.isCancelled { return }
            if let r = try? await ITunes.artistSuggestions(t), !Task.isCancelled { results = r }
        }
    }
}

// MARK: - Year range

struct YearRangePicker: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel

    var body: some View {
        HStack(spacing: 10) {
            yearMenu("From", $game.yearFrom)
            Image(systemName: "arrow.right").foregroundColor(game.textColor.opacity(0.6))
            yearMenu("To", $game.yearTo)
        }
        .card(10)
    }

    private func yearMenu(_ title: String, _ selection: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Text(title).appFont(13).foregroundColor(game.textColor.opacity(0.6))
            Picker(title, selection: selection) {
                ForEach(Array((1950...2026).reversed()), id: \.self) { Text(String($0)).tag($0) }
            }
            .pickerStyle(.menu)
            .tint(accent)
        }
        .frame(maxWidth: .infinity)
    }
}
