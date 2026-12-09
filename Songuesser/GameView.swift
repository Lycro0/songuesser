import SwiftUI

struct GameView: View {
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade
    @State private var query = ""

    var body: some View {
        ZStack {
            AppBackground()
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
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if game.phase == .playing { inputBar }
        }
        .overlay(alignment: .top) {
            if let t = game.toast {
                Text(t.text)
                    .appFont(15, .bold)
                    .padding(.horizontal, 18).padding(.vertical, 10)
                    .background(t.good ? Theme.accent : Color.red.opacity(0.9))
                    .foregroundColor(t.good ? .black : .white)
                    .clipShape(Capsule())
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
                    .frame(width: 36, height: 36).background(Color.white.opacity(0.1)).clipShape(Circle())
            }
            .foregroundColor(.white)
            Spacer()
            VStack(spacing: 1) {
                Text(game.isDaily ? "Daily challenge" : game.genre.name).appFont(16, .bold).foregroundColor(.white)
                Text(game.isDaily ? "All genres" : (game.rounds > 0 ? "Round \(min(game.roundNumber, game.rounds))/\(game.rounds) · " : "") + "\(game.eraLabel) · \(game.difficulty.rawValue)")
                    .appFont(11).foregroundColor(.gray)
            }
            Spacer()
            Group {
                if game.rounds > 0 && !game.isDaily {
                    Label("\(game.score)", systemImage: "star.fill").foregroundColor(Theme.accent)
                } else {
                    Label("\(game.stats.streak)", systemImage: "flame.fill").foregroundColor(.orange)
                }
            }
            .appFont(14, .bold)
            .frame(width: 60, alignment: .trailing)
        }
    }

    private var clipBar: some View {
        HStack(spacing: 6) {
            ForEach(game.steps.indices, id: \.self) { i in
                let unlocked = i <= game.stage
                let current = i == game.stage && !game.finished
                let s = game.steps[i]
                Text(s < 1 ? String(format: "%.1fs", s) : "\(Int(s))s")
                    .appFont(12, .bold)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(current ? Theme.accent : (unlocked ? Theme.accent.opacity(0.3) : Color.white.opacity(0.07)))
                    .foregroundColor(current ? .black : (unlocked ? .white : .gray))
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 10, style: .continuous))
                    .shadow(color: arcade && current ? Theme.accent.opacity(0.8) : .clear, radius: 8)
                    .animation(.easeInOut(duration: 0.25), value: game.stage)
            }
        }
    }

    @ViewBuilder private var content: some View {
        if game.showSummary { SummaryCard() } else {
        switch game.phase {
        case .idle, .loading:
            VStack(spacing: 12) {
                ProgressView().tint(Theme.accent).scaleEffect(1.3)
                Text("Finding a song…").appFont(14).foregroundColor(.gray)
            }.padding(.vertical, 60)
        case .error(let msg):
            VStack(spacing: 14) {
                Image(systemName: "wifi.exclamationmark").font(.system(size: 36)).foregroundColor(.red)
                Text(msg).appFont(14).foregroundColor(.white).multilineTextAlignment(.center)
                PrimaryButton(title: "Try again", icon: "arrow.clockwise") { Task { await game.newRound() } }
            }.padding(.vertical, 30)
        case .playing:
            VStack(spacing: 10) {
                PlayButton(clip: game.clip) { game.playClip() }
                Text(game.mode == .song ? "Which song is this?" : "Which artist is this?")
                    .appFont(16, .semibold).foregroundColor(.white)
                Text("Listen for synths, drums or voices").appFont(12).foregroundColor(.gray)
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
                    Text(g.text).appFont(14).foregroundColor(.white).lineLimit(1)
                    Spacer()
                }
                .card(10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.easeInOut, value: game.guesses.count)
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
                VStack(spacing: 0) {
                    ForEach(game.suggestions.prefix(5)) { s in
                        Button {
                            query = ""
                            game.submit(s)
                        } label: {
                            HStack(spacing: 10) {
                                AsyncImage(url: s.art) { $0.resizable().scaledToFill() } placeholder: {
                                    Image(systemName: game.mode == .song ? "music.note" : "person.fill").foregroundColor(.gray)
                                }
                                .frame(width: 38, height: 38)
                                .background(Color.white.opacity(0.08))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(s.primary).appFont(15, .semibold).foregroundColor(.white).lineLimit(1)
                                    Text(s.secondary).appFont(12).foregroundColor(.gray).lineLimit(1)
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
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 4 : 14, style: .continuous))
            }

            HStack(spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundColor(.gray)
                    TextField(game.mode == .song ? "Search for the song title…" : "Search for the artist…", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(send)
                    if !query.isEmpty {
                        Button { query = ""; game.suggestions = [] } label: {
                            Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                        }
                    }
                }
                .padding(12)
                .background(Color.white.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 4 : 12, style: .continuous))
                .onChange(of: query) { game.updateSuggestions(for: $0) }

                Button(action: send) {
                    Image(systemName: "arrow.up").font(.system(size: 18, weight: .bold))
                        .foregroundColor(.black).frame(width: 46, height: 46)
                        .background(query.isEmpty ? Color.gray : Theme.accent).clipShape(Circle())
                }
                .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            HStack(spacing: 8) {
                let next = game.stage < game.steps.count - 1 ? game.steps[game.stage + 1] : nil
                Button { query = ""; game.skip() } label: {
                    Label(next.map { "Skip (+\($0 < 1 ? String(format: "%.1f", $0) : String(Int($0)))s)" } ?? "Give up", systemImage: "forward.fill")
                        .appFont(14, .semibold).frame(maxWidth: .infinity, minHeight: 42)
                        .background(Color.white.opacity(0.1)).foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 12, style: .continuous))
                }
                if game.hintsOn && game.hintLevel < 3 {
                    Button { game.nextHint() } label: {
                        Label("Hint", systemImage: "lightbulb.fill")
                            .appFont(14, .semibold).frame(width: 100, height: 42)
                            .background(Color.yellow.opacity(0.18)).foregroundColor(.yellow)
                            .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 12, style: .continuous))
                    }
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func send() {
        let q = query
        query = ""
        game.submitTyped(q)
    }
}

// MARK: - Play button

struct PlayButton: View {
    @ObservedObject var clip: ClipPlayer
    @Environment(\.arcade) private var arcade
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.1), lineWidth: 7)
                Circle().trim(from: 0, to: clip.progress)
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: clip.isPlaying ? "speaker.wave.3.fill" : "play.fill")
                    .font(.system(size: 40)).foregroundColor(.black)
                    .frame(width: 104, height: 104)
                    .background(Theme.accent)
                    .clipShape(arcade ? AnyShape(Rectangle()) : AnyShape(Circle()))
                    .shadow(color: Theme.accent.opacity(arcade ? 0.8 : 0.35), radius: clip.isPlaying ? 22 : 10)
            }
            .frame(width: 128, height: 128)
            .scaleEffect(clip.isPlaying ? 1.04 : 1)
            .animation(.easeInOut(duration: 0.3), value: clip.isPlaying)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Result

struct ResultCard: View {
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
                        Image(systemName: "person.fill").foregroundColor(.gray)
                    }
                    .frame(width: 58, height: 58)
                    .background(Color.black)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(Theme.bg, lineWidth: 3))
                    .offset(x: 14, y: 14)
                }
                .padding(.top, 6)

                Text(game.phase == .won ? "Nailed it in \(game.guesses.count + 1) \(game.guesses.isEmpty ? "try" : "tries")! 🎉" : "It was…")
                    .appFont(16, .bold).foregroundColor(game.phase == .won ? Theme.accent : .red)
                Text(s.title).appFont(24, .heavy).foregroundColor(.white).multilineTextAlignment(.center)
                Text(s.artist).appFont(16, .semibold).foregroundColor(.gray)
                if game.rounds > 0 && !game.isDaily {
                    Text(game.lastPoints > 0 ? "+\(game.lastPoints) pts" : "No points")
                        .appFont(15, .bold).foregroundColor(Theme.accent)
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
                        ShareLink(item: game.shareText) {
                            Label("Challenge", systemImage: "person.2.fill")
                                .appFont(16, .bold).frame(maxWidth: .infinity, minHeight: 50)
                                .background(Color.white.opacity(0.1)).foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 14, style: .continuous))
                        }
                    }
                    if let url = s.storeURL {
                        Link(destination: url) {
                            Label("Open in Apple Music", systemImage: "arrow.up.right.square")
                                .appFont(15, .semibold).frame(maxWidth: .infinity, minHeight: 44)
                                .background(Color.white.opacity(0.1)).foregroundColor(.white)
                                .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 14, style: .continuous))
                        }
                    }
                    spotifyButton(s)
                    if let m = spMsg {
                        Text(m).appFont(12).foregroundColor(spOK ? Theme.accent : .orange).multilineTextAlignment(.center)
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
                if spBusy { ProgressView().tint(.black) }
                Image(systemName: spOK ? "checkmark.circle.fill" : "plus.circle.fill")
                Text(spOK ? "In \(SpotifyService.playlistName)" : "Add to \(SpotifyService.playlistName) on Spotify")
            }
            .appFont(15, .bold).frame(maxWidth: .infinity, minHeight: 46)
            .background(green).foregroundColor(.black)
            .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 14, style: .continuous))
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
            .background(Color.white.opacity(0.08)).foregroundColor(.white)
            .clipShape(Capsule())
    }
}

// MARK: - Summary

struct SummaryCard: View {
    @EnvironmentObject var game: GameModel
    @Environment(\.arcade) private var arcade

    var body: some View {
        VStack(spacing: 14) {
            Text("Game over").appFont(26, .heavy).foregroundColor(.white)
            Text("\(game.score)").appFont(56, .heavy).foregroundColor(Theme.accent)
            Text("points · \(game.roundLog.filter { $0.won }.count)/\(game.roundLog.count) correct")
                .appFont(14).foregroundColor(.gray)
            VStack(spacing: 6) {
                ForEach(game.roundLog) { r in
                    HStack(spacing: 10) {
                        Image(systemName: r.won ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundColor(r.won ? Theme.accent : .red)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(r.title).appFont(14, .semibold).foregroundColor(.white).lineLimit(1)
                            Text(r.artist).appFont(12).foregroundColor(.gray).lineLimit(1)
                        }
                        Spacer()
                        Text("+\(r.points)").appFont(14, .bold).foregroundColor(.white)
                    }
                    .card(10)
                }
            }
            ShareLink(item: game.summaryText) {
                Label("Share score", systemImage: "square.and.arrow.up")
                    .appFont(16, .bold).frame(maxWidth: .infinity, minHeight: 50)
                    .background(Color.white.opacity(0.1)).foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 3 : 14, style: .continuous))
            }
            PrimaryButton(title: "Play again", icon: "arrow.clockwise") { game.start() }
            PrimaryButton(title: "Back to menu", icon: "house.fill", filled: false) { game.close() }
        }
    }
}
