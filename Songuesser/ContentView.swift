import SwiftUI

let bgColor = Color(red: 3/255, green: 7/255, blue: 4/255)
let accent = Color(red: 0.25, green: 0.9, blue: 0.5)

struct ContentView: View {
    @EnvironmentObject var game: GameModel
    @AppStorage("style") private var style = "Simple"
    @State private var query = ""
    @State private var showSettings = false

    private var arcade: Bool { style == "Arcade" }
    private func font(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: arcade ? .monospaced : .default)
    }

    var body: some View {
        ZStack {
            bgColor.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 18) {
                    header
                    clipBar
                    guessList
                    switch game.phase {
                    case .loading:
                        ProgressView().tint(accent).padding(40)
                    case .error(let msg):
                        VStack(spacing: 12) {
                            Text(msg).foregroundColor(.red)
                            Button("Retry") { Task { await game.newRound() } }.buttonStyle(.borderedProminent).tint(accent)
                        }
                    case .playing:
                        playArea
                    case .won, .lost:
                        resultCard
                    }
                }
                .padding()
            }
        }
        .sheet(isPresented: $showSettings, onDismiss: { Task { await game.newRound() } }) {
            SettingsView(style: $style)
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("songuesser").font(font(26, .heavy)).foregroundColor(accent)
                Text("K-Pop · \(game.difficulty.rawValue)").font(font(12)).foregroundColor(.gray)
            }
            Spacer()
            Label("\(game.streak)", systemImage: "flame.fill").font(font(15, .semibold)).foregroundColor(.orange)
            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill").font(.title3).foregroundColor(.gray)
            }.padding(.leading, 8)
        }
    }

    private var clipBar: some View {
        HStack(spacing: 6) {
            ForEach(GameModel.steps.indices, id: \.self) { i in
                let unlocked = i <= game.stage
                let label = GameModel.steps[i] < 1 ? String(format: "%.1fs", GameModel.steps[i]) : "\(Int(GameModel.steps[i]))s"
                Text(label)
                    .font(font(12, .semibold))
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(unlocked ? accent.opacity(i == game.stage && !game.finished ? 0.9 : 0.35) : Color.white.opacity(0.07))
                    .foregroundColor(unlocked ? (i == game.stage && !game.finished ? .black : .white) : .gray)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))
                    .shadow(color: arcade && unlocked ? accent.opacity(0.7) : .clear, radius: 6)
            }
        }
    }

    private var guessList: some View {
        VStack(spacing: 6) {
            ForEach(Array(game.guesses.enumerated()), id: \.offset) { _, g in
                HStack {
                    Image(systemName: g == "Skipped" ? "forward.fill" : "xmark").foregroundColor(g == "Skipped" ? .gray : .red)
                    Text(g).font(font(14)).foregroundColor(.white).lineLimit(1)
                    Spacer()
                }
                .padding(10)
                .background(Color.white.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))
            }
        }
    }

    private var playArea: some View {
        VStack(spacing: 16) {
            Button { game.playClip() } label: {
                Image(systemName: game.isPlaying ? "speaker.wave.3.fill" : "play.fill")
                    .font(.system(size: 34))
                    .foregroundColor(.black)
                    .frame(width: 84, height: 84)
                    .background(accent)
                    .clipShape(arcade ? AnyShape(Rectangle()) : AnyShape(Circle()))
                    .shadow(color: accent.opacity(arcade ? 0.8 : 0.3), radius: arcade ? 14 : 8)
            }
            Text("Listen for synths, drums or voices").font(font(12)).foregroundColor(.gray)

            TextField("Search for the song title…", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(12)
                .background(Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))
                .onChange(of: query) { game.updateSuggestions(for: $0) }

            VStack(spacing: 0) {
                ForEach(game.suggestions) { s in
                    Button {
                        query = ""
                        game.submit(s)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.title).font(font(15, .semibold)).foregroundColor(.white)
                            Text(s.artist).font(font(12)).foregroundColor(.gray)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                    }
                    Divider().overlay(Color.white.opacity(0.1))
                }
            }
            .background(Color.white.opacity(game.suggestions.isEmpty ? 0 : 0.05))
            .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))

            Button {
                query = ""
                game.skip()
            } label: {
                let next = GameModel.steps[min(game.stage + 1, 4)]
                Text(game.stage < 4 ? "Skip (+\(next < 1 ? String(format: "%.1f", next) : String(Int(next)))s)" : "Give up")
                    .font(font(15, .semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Color.white.opacity(0.1))
                    .foregroundColor(.white)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))
            }
        }
    }

    private var resultCard: some View {
        VStack(spacing: 12) {
            if let s = game.song {
                AsyncImage(url: s.artworkURL) { img in img.resizable().scaledToFit() } placeholder: { Color.white.opacity(0.08) }
                    .frame(width: 180, height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 14))
                Text(game.phase == .won ? "Correct!" : "It was…")
                    .font(font(14, .semibold)).foregroundColor(game.phase == .won ? accent : .red)
                Text(s.title).font(font(22, .bold)).foregroundColor(.white).multilineTextAlignment(.center)
                Text(s.artist).font(font(15)).foregroundColor(.gray)
            }
            HStack(spacing: 10) {
                Button { game.playClip() } label: { pill("Play again", "play.fill") }
                ShareLink(item: game.shareText) { pill("Challenge a friend", "person.2.fill") }
            }
            Button { Task { await game.newRound() } } label: {
                Text("Next song").font(font(16, .bold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(accent).foregroundColor(.black)
                    .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 12))
            }
        }
    }

    private func pill(_ t: String, _ icon: String) -> some View {
        Label(t, systemImage: icon).font(font(14, .semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.white.opacity(0.1)).foregroundColor(.white)
            .clipShape(RoundedRectangle(cornerRadius: arcade ? 2 : 10))
    }
}

struct AnyShape: Shape {
    private let make: @Sendable (CGRect) -> Path
    init<S: Shape>(_ s: S) { make = { s.path(in: $0) } }
    func path(in rect: CGRect) -> Path { make(rect) }
}

struct SettingsView: View {
    @EnvironmentObject var game: GameModel
    @Binding var style: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Game") {
                    LabeledContent("Genre", value: "K-Pop")
                    LabeledContent("Era", value: "All years")
                    Picker("Difficulty", selection: $game.difficulty) {
                        ForEach(Difficulty.allCases) { Text($0.rawValue).tag($0) }
                    }
                }
                Section("Audio") {
                    HStack { Image(systemName: "speaker.fill"); Slider(value: $game.volume, in: 0...1); Image(systemName: "speaker.wave.3.fill") }
                }
                Section("Style") {
                    Picker("Style", selection: $style) { Text("Simple").tag("Simple"); Text("Arcade").tag("Arcade") }
                        .pickerStyle(.segmented)
                }
                Section { Text("Changing settings starts a new round.").font(.footnote).foregroundColor(.secondary) }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}
