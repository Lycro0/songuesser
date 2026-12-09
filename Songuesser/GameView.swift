import SwiftUI

struct GameView: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade
    @State private var query = ""

    var body: some View {
        ZStack {
            AppBackground()
            if let sp = game.spread {
                SpreadView(color: sp.color, to: sp.to).id(sp.id).transition(.opacity)
            }
            VStack(spacing: 0) {
                topBar.padding(.horizontal, 18).padding(.top, 8)
                ScrollView {
                    VStack(spacing: 18) {
                        clipBar
                        if let n = game.notice { Text(n).appFont(12).foregroundColor(.orange).multilineTextAlignment(.center) }
                        content
                        if !game.showSummary {
                            guessList
                            hintList
                        }
                    }
                    .padding(.horizontal, 18).padding(.vertical, 12)
                }
                .modifier(Shake(animatableData: CGFloat(game.shake)))
                .animation(.linear(duration: 0.4), value: game.shake)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if game.phase == .playing { inputBar }
        }
        .overlay {
            if let f = game.flash { FlashView(good: f.good).id(f.id) }
        }
        .overlay(alignment: .top) {
            if let t = game.toast {
                Text(t.text)
                    .appFont(15, .bold)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .foregroundColor(game.textColor)
                    .glass(Capsule(), tint: t.good ? accent : .red)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            Button { game.close() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                    .frame(width: 36, height: 36).glass(Circle(), interactive: true)
            }
            .foregroundColor(game.textColor)
            Spacer()
            VStack(spacing: 1) {
                Text(game.isDaily ? "Daily challenge" : game.genre.name).appFont(16, .bold).foregroundColor(game.textColor)
                Text(game.isDaily ? "All genres" : (game.rounds > 0 ? "Round \(min(game.roundNumber, game.rounds))/\(game.rounds) · " : "") + "\(game.eraLabel) · \(game.difficulty.rawValue)")
                    .appFont(11).foregroundColor(game.textColor.opacity(0.6))
            }
            Spacer()
            Group {
                if game.showsScore {
                    Label(game.players > 1 ? "P\(game.currentPlayer + 1) · \(game.playerScores[game.currentPlayer])" : "\(game.score)",
                          systemImage: "star.fill").foregroundColor(game.textColor)
                } else {
                    Label("\(game.stats.streak)", systemImage: "flame.fill").foregroundColor(.orange)
                }
            }
            .appFont(14, .bold)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .frame(width: 80, alignment: .trailing)
        }
    }

    private var clipBar: some View {
        GlassGroup(spacing: 6) {
        HStack(spacing: 6) {
            ForEach(game.steps.indices, id: \.self) { i in
                let unlocked = i <= game.stage
                let current = i == game.stage && !game.finished
                let s = game.steps[i]
                Text(s < 1 ? String(format: "%.1fs", s) : "\(Int(s))s")
                    .appFont(12, .bold)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundColor(current || unlocked ? game.textColor : game.textColor.opacity(0.6))
                    .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 12, style: .continuous),
                           tint: current ? accent : (unlocked ? accent.opacity(0.35) : nil))
                    .shadow(color: arcade && current ? accent.opacity(0.8) : .clear, radius: 8)
                    .animation(.easeOut(duration: 0.12), value: game.stage)
            }
        }
        }
    }

    @ViewBuilder private var content: some View {
        if game.showSummary { SummaryCard() } else {
        switch game.phase {
        case .idle, .loading:
            VStack(spacing: 12) {
                ProgressView().tint(accent).scaleEffect(1.3)
                Text("Finding a song…").appFont(14).foregroundColor(game.textColor.opacity(0.6))
            }.padding(.vertical, 60)
        case .error(let msg):
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 36)).foregroundColor(.red)
                Text(msg).appFont(14).foregroundColor(game.textColor).multilineTextAlignment(.center)
                PrimaryButton(title: "Try again", icon: "arrow.clockwise") { Task { await game.newRound() } }
            }.padding(.vertical, 30)
        case .playing:
            VStack(spacing: 10) {
                PlayButton(clip: game.clip) { game.playClip() }
                Text(game.mode == .song ? "Which song is this?" : "Which artist is this?")
                    .appFont(16, .semibold).foregroundColor(game.textColor)
                Text("Listen for synths, drums or voices").appFont(12).foregroundColor(game.textColor.opacity(0.6))
                if game.coverClue, let art = game.song?.artworkURL {
                    // Cover clue: the artwork starts very blurry and sharpens with every clip.
                    AsyncImage(url: art) { $0.resizable().scaledToFill() } placeholder: { Color.white.opacity(0.08) }
                        .frame(width: 150, height: 150)
                        .blur(radius: max(0, 36 - CGFloat(game.stage) * (36 / CGFloat(max(1, game.steps.count - 1)))), opaque: true)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .animation(.easeOut(duration: 0.3), value: game.stage)
                        .padding(.top, 6)
                }
            }.padding(.top, 8)
        case .won, .lost:
            ResultCard()
        }
        }
    }

    private var guessList: some View {
        VStack(spacing: 6) {
            ForEach(game.guesses) { g in
                HStack(spacing: 10) {
                    Image(systemName: g.skipped ? "forward.fill" : "xmark.circle.fill")
                        .foregroundColor(g.skipped ? .gray : .red)
                    Text(g.text).appFont(14).foregroundColor(game.textColor).lineLimit(1)
                    Spacer()
                }
                .card(10)
                .overlay(RoundedRectangle(cornerRadius: arcade ? 4 : 20, style: .continuous)
                    .stroke(g.skipped ? Color.clear : Color.red.opacity(0.75), lineWidth: 1.5))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeOut(duration: 0.15), value: game.guesses.count)
    }

    @ViewBuilder private var hintList: some View {
        if !game.hintTexts.isEmpty && game.phase == .playing {
            VStack(spacing: 6) {
                ForEach(game.hintTexts, id: \.self) { h in
                    Label(h, systemImage: "lightbulb.fill").appFont(14, .semibold)
                        .foregroundColor(.yellow).frame(maxWidth: .infinity, alignment: .leading).card(10)
                }
            }
        }
    }

    private var inputBar: some View {
        VStack(spacing: 8) {
            if !game.suggestions.isEmpty {
                ScrollView {
                  VStack(spacing: 0) {
                    ForEach(game.suggestions) { s in
                        Button {
                            query = ""
                            game.submit(s)
                        } label: {
                            HStack(spacing: 10) {
                                AsyncImage(url: s.art) { $0.resizable().scaledToFill() } placeholder: {
                                    Image(systemName: game.mode == .song ? "music.note" : "person.fill").foregroundColor(game.textColor.opacity(0.6))
                                }
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.primary).appFont(15, .semibold).foregroundColor(game.textColor).lineLimit(1)
                                    Text(s.secondary).appFont(12).foregroundColor(game.textColor.opacity(0.6)).lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Divider().overlay(Color.white.opacity(0.08))
                    }
                  }
                }
                .frame(maxHeight: 290)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 4 : 16, style: .continuous))
            }

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(game.textColor.opacity(0.6))
                    TextField(game.mode == .song ? "Search for the song title…" : "Search for the artist…", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(send)
                    if !query.isEmpty {
                        Button { query = ""; game.suggestions = [] } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(game.textColor.opacity(0.6))
                        }
                    }
                }
                .padding(12)
                .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 22, style: .continuous))
                .onChange(of: query) { game.updateSuggestions(for: $0) }

                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold))
                        .foregroundColor(game.textColor).frame(width: 46, height: 46)
                        .glass(Circle(), tint: query.isEmpty ? nil : accent, interactive: true)
                }
                .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack(spacing: 8) {
                let next = game.stage < game.steps.count - 1 ? game.steps[game.stage + 1] : nil
                Button { query = ""; game.skip() } label: {
                    Label(next.map { "Skip (+\($0 < 1 ? String(format: "%.1f", $0) : String(Int($0)))s)" } ?? "Give up", systemImage: "forward.fill")
                        .appFont(14, .semibold).frame(maxWidth: .infinity, minHeight: 42)
                        .foregroundColor(game.textColor)
                        .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 16, style: .continuous), interactive: true)
                }
                if game.hintsOn && game.hintLevel < game.maxHints {
                    Button { game.nextHint() } label: {
                        Label("Hint", systemImage: "lightbulb.fill")
                            .appFont(14, .semibold).frame(width: 100, height: 42)
                            .foregroundColor(game.textColor)
                            .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 16, style: .continuous), tint: .yellow.opacity(0.6), interactive: true)
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .glass(RoundedRectangle(cornerRadius: arcade ? 4 : 30, style: .continuous))
        .padding(.horizontal, 10).padding(.bottom, 4)
    }

    private func send() {
        let q = query
        query = ""
        Task { await game.submitTyped(q) }
    }
}

// MARK: - Play button

struct PlayButton: View {
    @EnvironmentObject var game: GameModel
    @Environment(\.appAccent) private var accent
    @ObservedObject var clip: ClipPlayer
    @Environment(\.arcade) private var arcade
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 7)
                TimelineView(.animation(minimumInterval: nil, paused: !clip.isPlaying)) { ctx in
                    let p = clip.startDate.map { min(1, max(0, ctx.date.timeIntervalSince($0) / max(0.01, clip.duration))) } ?? 0
                    Circle().trim(from: 0, to: p)
                        .stroke(accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                Image(systemName: clip.isPlaying ? "speaker.wave.3.fill" : "play.fill")
                    .font(.system(size: 40)).foregroundColor(game.textColor)
                    .frame(width: 104, height: 104)
                    .glass(arcade ? AnyShape(Rectangle()) : AnyShape(Circle()), tint: accent, interactive: true)
                    .shadow(color: accent.opacity(arcade ? 0.8 : 0.35), radius: clip.isPlaying ? 22 : 10)
            }
            .frame(width: 128, height: 128)
            .scaleEffect(clip.isPlaying ? 1.04 : 1)
            .animation(.easeOut(duration: 0.12), value: clip.isPlaying)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Result

struct ResultCard: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel
    @EnvironmentObject var spotify: SpotifyService
    @Environment(\.arcade) private var arcade
    @State private var spBusy = false
    @State private var spOK = false
    @State private var spMsg: String?

    var body: some View {
        if let s = game.song {
            VStack(spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    AsyncImage(url: s.artworkURL) { $0.resizable().scaledToFill() } placeholder: {
                        Rectangle().fill(Color.white.opacity(0.08))
                    }
                    .frame(width: 220, height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 4 : 18, style: .continuous))
                    .shadow(color: .black.opacity(0.5), radius: 16, y: 8)

                    AsyncImage(url: game.artistImage) { $0.resizable().scaledToFill() } placeholder: {
                        Image(systemName: "person.fill").foregroundColor(game.textColor.opacity(0.6))
                    }
                    .frame(width: 58, height: 58)
                    .background(Color.black)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.bg, lineWidth: 3))
                    .offset(x: 14, y: 14)
                }
                .padding(.top, 6)

                Text(game.phase == .won ? "Nailed it in \(game.guesses.count + 1) \(game.guesses.isEmpty ? "try" : "tries")! 🎉" : "It was…")
                    .appFont(16, .bold).foregroundColor(game.phase == .won ? accent : game.textColor.opacity(0.8))
                Text(s.title).appFont(24, .heavy).foregroundColor(game.textColor).multilineTextAlignment(.center)
                Text(s.artist).appFont(16, .semibold).foregroundColor(game.textColor.opacity(0.6))
                if game.showsScore {
                    Text(game.lastPoints > 0 ? "+\(game.lastPoints) pts" : "No points")
                        .appFont(15, .bold).foregroundColor(game.textColor)
                }

                HStack(spacing: 8) {
                    if let a = s.album { tag(a, "opticaldisc") }
                    if let y = s.year { tag(String(y), "calendar") }
                    if let g = s.genre { tag(g, "music.note") }
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        PrimaryButton(title: "Replay", icon: "play.fill", filled: false) { game.playClip() }
                        ShareLink(item: game.isDaily ? game.shareText : game.challengeText) {
                            Label("Challenge", systemImage: "person.2.fill")
                                .appFont(16, .bold).frame(maxWidth: .infinity, minHeight: 50)
                                .foregroundColor(game.textColor)
.glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous), interactive: true)
                        }
                    }
                    if let url = s.storeURL {
                        Link(destination: url) {
                            Label("Open in Apple Music", systemImage: "arrow.up.right.square")
                                .appFont(15, .semibold).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundColor(game.textColor)
.glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous), interactive: true)
                        }
                    }
                    if let yt = URL(string: "https://music.youtube.com/search?q=" + ("\(s.title) \(s.artist)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")) {
                        Link(destination: yt) {
                            Label("Open in YouTube Music", systemImage: "play.rectangle")
                                .appFont(15, .semibold).frame(maxWidth: .infinity, minHeight: 44)
                                .foregroundColor(game.textColor)
                                .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous), interactive: true)
                        }
                    }
                    spotifyButton(s)
                    if let m = spMsg {
                        Text(m).appFont(12).foregroundColor(spOK ? accent : .orange).multilineTextAlignment(.center)
                    }
                    if !game.isDaily {
                        PrimaryButton(title: game.nextTitle, icon: "forward.end.fill") { game.nextRound() }
                    } else {
                        PrimaryButton(title: "Back to menu", icon: "house.fill") { game.close() }
                    }
                }
            }
        }
    }

    private func spotifyButton(_ s: Song) -> some View {
        let green = Color(red: 0.11, green: 0.73, blue: 0.33)
        return Button {
            Task { await addToSpotify(s) }
        } label: {
            HStack {
                if spBusy { ProgressView().tint(.white) }
                Image(systemName: spOK ? "checkmark.circle.fill" : "plus.circle.fill")
                Text(spOK ? "In \(SpotifyService.playlistName)" : "Add to \(SpotifyService.playlistName) on Spotify")
            }
            .appFont(15, .bold).frame(maxWidth: .infinity, minHeight: 46)
            .foregroundColor(game.textColor)
            .glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous), tint: green, interactive: true)
        }
        .disabled(spBusy)
    }

    private func addToSpotify(_ s: Song) async {
        spMsg = nil
        if !spotify.isLoggedIn {
            if spotify.clientID.trimmingCharacters(in: .whitespaces).isEmpty {
                spOK = false; spMsg = "Add your Spotify Client ID in Settings first."; return
            }
            spBusy = true
            await spotify.login()
            spBusy = false
            if !spotify.isLoggedIn { spOK = false; spMsg = spotify.status; return }
        }
        spBusy = true
        let r = await spotify.addToPlaylist(title: s.title, artist: s.artist)
        spBusy = false
        spOK = r.ok; spMsg = r.message
        if r.ok { Haptics.success() } else { Haptics.error() }
    }

    private func tag(_ text: String, _ icon: String) -> some View {
        Label(text, systemImage: icon).appFont(12, .semibold).lineLimit(1)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .foregroundColor(game.textColor)
            .glass(Capsule())
    }
}

// MARK: - Summary

struct SummaryCard: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade

    var body: some View {
        VStack(spacing: 14) {
            Text("Game over").appFont(26, .heavy).foregroundColor(game.textColor)
            if game.players > 1 {
                let best = game.playerScores.prefix(game.players).max() ?? 0
                ForEach(0..<game.players, id: \.self) { i in
                    HStack {
                        Text("Player \(i + 1)").appFont(18, .bold)
                        if game.playerScores[i] == best && best > 0 { Image(systemName: "crown.fill") }
                        Spacer()
                        Text("\(game.playerScores[i])").appFont(22, .heavy)
                    }
                    .foregroundColor(game.textColor)
                    .card(12)
                }
            } else {
                Text("\(game.score)").appFont(56, .heavy).foregroundColor(game.textColor)
            }
            Text("points · \(game.roundLog.filter { $0.won }.count)/\(game.roundLog.count) correct")
                .appFont(14).foregroundColor(game.textColor.opacity(0.6))
            VStack(spacing: 6) {
                ForEach(game.roundLog) { r in
                    HStack(spacing: 10) {
                        Image(systemName: r.won ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(r.won ? accent : .red)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.title).appFont(14, .semibold).foregroundColor(game.textColor).lineLimit(1)
                            Text(r.artist).appFont(12).foregroundColor(game.textColor.opacity(0.6)).lineLimit(1)
                        }
                        Spacer()
                        Text("+\(r.points)").appFont(14, .bold).foregroundColor(game.textColor)
                    }
                    .card(10)
                }
            }
            ShareLink(item: game.summaryText) {
                Label("Share score", systemImage: "square.and.arrow.up")
                    .appFont(16, .bold).frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundColor(game.textColor)
.glass(RoundedRectangle(cornerRadius: arcade ? 3 : 18, style: .continuous), interactive: true)
            }
            PrimaryButton(title: "Play again", icon: "arrow.clockwise") { game.start() }
            PrimaryButton(title: "Back to menu", icon: "house.fill", filled: false) { game.close() }
        }
    }
}

// MARK: - Feedback effects

struct FlashView: View {
    let good: Bool
    @State private var pop = false

    /// No screen flashing: just a white tick or cross that pops in.
    var body: some View {
        Image(systemName: good ? "checkmark.circle.fill" : "xmark.circle.fill")
            .font(.system(size: 130))
            .foregroundStyle(.white)
            .shadow(color: (good ? Color.green : Color.red).opacity(0.8), radius: 24)
            .scaleEffect(pop ? 1 : 0.4)
            .opacity(pop ? 1 : 0)
            .allowsHitTesting(false)
            .transition(.opacity)
            .onAppear { withAnimation(.spring(response: 0.25, dampingFraction: 0.65)) { pop = true } }
    }
}

/// Colour oozes out from the centre of the screen in lobes, like an infection. `to` crossfades slowly over it.
struct SpreadView: View {
    let color: Color
    var to: Color? = nil
    @State private var go = false

    var body: some View {
        GeometryReader { geo in
            let reach = max(geo.size.width, geo.size.height)
            ZStack {
                blobs(color, reach)
                blobs(to ?? color, reach).opacity(to == nil ? 0 : 1)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .blur(radius: 20)
            .drawingGroup()
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear { go = true }
    }

    private func blobs(_ c: Color, _ reach: CGFloat) -> some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                let angle = Double(i) / 9 * 2 * .pi + 0.4
                let travel = reach * CGFloat(0.22 + 0.16 * Double((i * 5) % 4) / 3)
                Circle()
                    .fill(RadialGradient(colors: [c.opacity(0.85), c.opacity(0)],
                                         center: .center, startRadius: 0, endRadius: reach * 0.5))
                    .frame(width: reach, height: reach)
                    .scaleEffect(go ? 1 : 0.02)
                    .offset(x: go ? CGFloat(cos(angle)) * travel : 0, y: go ? CGFloat(sin(angle)) * travel : 0)
                    .animation(.easeOut(duration: 1.25).delay(Double(i) * 0.04), value: go)
            }
            Circle()
                .fill(RadialGradient(colors: [c.opacity(0.9), c.opacity(0.25)],
                                     center: .center, startRadius: 0, endRadius: reach * 0.6))
                .frame(width: reach * 1.4, height: reach * 1.4)
                .scaleEffect(go ? 1 : 0.01)
                .animation(.easeIn(duration: 1.2), value: go)
        }
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 12 * sin(animatableData * .pi * 4), y: 0))
    }
}
