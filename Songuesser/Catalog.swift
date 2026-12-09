import SwiftUI

enum Era: String, CaseIterable, Identifiable {
    case all = "All years", y2020s = "2020s", y2010s = "2010s", y2000s = "2000s"
    case y1990s = "1990s", y1980s = "1980s", y1970s = "1970s", classic = "Pre-1970", custom = "Custom range"
    var id: String { rawValue }
    var range: ClosedRange<Int> {
        switch self {
        case .all: return 1900...2100
        case .y2020s: return 2020...2100
        case .y2010s: return 2010...2019
        case .y2000s: return 2000...2009
        case .y1990s: return 1990...1999
        case .y1980s: return 1980...1989
        case .y1970s: return 1970...1979
        case .classic: return 1900...1969
        case .custom: return 1900...2100
        }
    }
}

enum Difficulty: String, CaseIterable, Identifiable {
    case easy = "Easy", medium = "Medium", hard = "Hard", expert = "Expert", impossible = "Impossible"
    var id: String { rawValue }
    /// Share of the popularity-ordered artist list that is in the pool.
    var fraction: Double {
        switch self {
        case .easy: return 0.35
        case .medium: return 0.6
        case .hard: return 0.85
        default: return 1
        }
    }
    /// How many songs per artist are considered (deeper = more obscure).
    var depth: Int {
        switch self {
        case .easy: return 8
        case .medium: return 15
        case .hard: return 30
        case .expert: return 60
        case .impossible: return 200
        }
    }
    var blurb: String {
        switch self {
        case .easy: return "Top artists, biggest hits"
        case .medium: return "More artists, more album tracks"
        case .hard: return "Wide pool, deeper cuts"
        case .expert: return "Every artist, deep cuts"
        case .impossible: return "Every artist, every track"
        }
    }
}

enum ClipProfile: String, CaseIterable, Identifiable {
    case fast = "Fast", normal = "Normal", chill = "Chill"
    var id: String { rawValue }
    var steps: [Double] {
        switch self {
        case .fast: return [0.1, 0.5, 2, 8, 15]
        case .normal: return [1, 2, 4, 8, 15]
        case .chill: return [2, 4, 8, 15, 30]
        }
    }
    var blurb: String { steps.map { $0 < 1 ? String(format: "%.1f", $0) : String(Int($0)) }.joined(separator: " · ") + " s" }
}

enum GuessMode: String, CaseIterable, Identifiable {
    case song = "Song", artist = "Artist"
    var id: String { rawValue }
}

struct GenreDef: Identifiable, Hashable {
    let id: String
    let name: String
    let symbol: String
    let color: Color
    let artists: [String]

    func pool(fraction: Double) -> [String] {
        let n = min(artists.count, max(5, Int(ceil(Double(artists.count) * fraction))))
        return Array(artists.prefix(n))
    }

    static func find(_ id: String) -> GenreDef { all.first { $0.id == id } ?? everything }

    static let everything: GenreDef = {
        // Round-robin so any prefix of the list still mixes every genre.
        var out: [String] = []
        var seen = Set<String>()
        let maxLen = specific.map { $0.artists.count }.max() ?? 0
        for i in 0..<maxLen {
            for g in specific where i < g.artists.count {
                if seen.insert(g.artists[i]).inserted { out.append(g.artists[i]) }
            }
        }
        return GenreDef(id: "everything", name: "Everything", symbol: "globe.americas.fill", color: Color(red: 0.25, green: 0.9, blue: 0.5), artists: out)
    }()

    static var all: [GenreDef] { [everything] + specific }

    static let specific: [GenreDef] = [
        GenreDef(id: "kpop", name: "K-Pop", symbol: "sparkles", color: .pink, artists: [
            "BTS", "BLACKPINK", "TWICE", "Stray Kids", "NewJeans", "SEVENTEEN", "EXO", "Red Velvet",
            "ITZY", "aespa", "IVE", "LE SSERAFIM", "BIGBANG", "Girls' Generation", "TXT", "ENHYPEN",
            "PSY", "IU", "(G)I-DLE", "SHINee", "MONSTA X", "ATEEZ", "NCT 127", "NCT DREAM",
            "2NE1", "MAMAMOO", "Super Junior", "GOT7", "Wonder Girls", "f(x)", "Taeyeon", "G-Dragon",
            "Jungkook", "Jimin", "Lisa", "Jennie", "ROSÉ", "Jisoo", "Kep1er", "OH MY GIRL",
            "APINK", "EXID", "Sistar", "AOA", "T-ara", "2PM", "BEAST", "INFINITE", "iKON", "TREASURE",
            "THE BOYZ", "ZEROBASEONE", "RIIZE", "ILLIT", "NMIXX", "STAYC", "Dreamcatcher", "Epik High",
            "Crush", "Sunmi", "HyunA", "CL", "BoA", "Taemin", "Baekhyun", "Hwasa", "Chungha"]),
        GenreDef(id: "pop", name: "Pop", symbol: "star.fill", color: .purple, artists: [
            "Taylor Swift", "Ariana Grande", "Ed Sheeran", "Dua Lipa", "Justin Bieber", "Billie Eilish",
            "The Weeknd", "Harry Styles", "Olivia Rodrigo", "Bruno Mars", "Katy Perry", "Lady Gaga",
            "Rihanna", "Adele", "Sabrina Carpenter", "Miley Cyrus", "Shawn Mendes", "Selena Gomez",
            "Charlie Puth", "Doja Cat", "Lizzo", "Sia", "Camila Cabello", "Lorde", "Britney Spears",
            "Justin Timberlake", "Demi Lovato", "Chappell Roan", "Lana Del Rey", "Troye Sivan"]),
        GenreDef(id: "hiphop", name: "Hip-Hop", symbol: "mic.fill", color: .orange, artists: [
            "Drake", "Kendrick Lamar", "Eminem", "Kanye West", "Travis Scott", "JAY-Z", "Post Malone",
            "J. Cole", "Nicki Minaj", "Cardi B", "Lil Wayne", "50 Cent", "Snoop Dogg", "Tyler, The Creator",
            "Lil Baby", "Future", "Megan Thee Stallion", "21 Savage", "A$AP Rocky", "Nas", "OutKast",
            "The Notorious B.I.G.", "2Pac", "Dr. Dre", "Ice Cube", "Lil Nas X", "Juice WRLD", "Metro Boomin"]),
        GenreDef(id: "rnb", name: "R&B & Soul", symbol: "heart.fill", color: .red, artists: [
            "Beyoncé", "SZA", "Usher", "Alicia Keys", "Frank Ocean", "Chris Brown", "Mary J. Blige",
            "Whitney Houston", "Mariah Carey", "Brandy", "Aaliyah", "Destiny's Child", "Janet Jackson",
            "Stevie Wonder", "Marvin Gaye", "Daniel Caesar", "H.E.R.", "Summer Walker", "Khalid", "Miguel",
            "John Legend", "Ne-Yo", "Jhené Aiko", "Anderson .Paak", "Lauryn Hill", "Erykah Badu", "TLC",
            "Boyz II Men", "Aretha Franklin", "Al Green", "Bill Withers", "Sade"]),
        GenreDef(id: "rock", name: "Rock", symbol: "guitars.fill", color: .yellow, artists: [
            "Foo Fighters", "Imagine Dragons", "Coldplay", "Nirvana", "Green Day", "Linkin Park",
            "Red Hot Chili Peppers", "Arctic Monkeys", "The Killers", "Muse", "Radiohead", "Pearl Jam",
            "Paramore", "Fall Out Boy", "My Chemical Romance", "blink-182", "U2", "The Strokes", "Oasis",
            "Blur", "Weezer", "Kings of Leon", "Twenty One Pilots", "Queens of the Stone Age"]),
        GenreDef(id: "classicrock", name: "Classic Rock", symbol: "flame.fill", color: Color(red: 0.9, green: 0.5, blue: 0.2), artists: [
            "Queen", "The Beatles", "Led Zeppelin", "Pink Floyd", "The Rolling Stones", "AC/DC",
            "Fleetwood Mac", "Eagles", "Bon Jovi", "Guns N' Roses", "David Bowie", "Elton John",
            "Bruce Springsteen", "Aerosmith", "Journey", "Van Halen", "The Who", "Jimi Hendrix",
            "Creedence Clearwater Revival", "Billy Joel", "Tom Petty", "Dire Straits", "Rush",
            "Lynyrd Skynyrd", "Def Leppard", "KISS", "Boston", "Heart", "Foreigner", "Santana"]),
        GenreDef(id: "metal", name: "Metal", symbol: "bolt.fill", color: .gray, artists: [
            "Metallica", "Iron Maiden", "Black Sabbath", "Slipknot", "Megadeth", "Pantera",
            "System of a Down", "Avenged Sevenfold", "Disturbed", "Judas Priest", "Motörhead", "Slayer",
            "Korn", "Rammstein", "Bring Me The Horizon", "Ghost", "Gojira", "Sabaton", "Lamb of God",
            "TOOL", "Rage Against the Machine", "Mastodon", "Evanescence", "Godsmack"]),
        GenreDef(id: "indie", name: "Indie & Alt", symbol: "leaf.fill", color: .mint, artists: [
            "Tame Impala", "Mac DeMarco", "Vampire Weekend", "The 1975", "Arcade Fire", "MGMT",
            "Florence + The Machine", "Phoebe Bridgers", "Mitski", "Bon Iver", "Glass Animals", "alt-J",
            "Foster The People", "Of Monsters and Men", "Cage The Elephant", "Beach House", "The National",
            "Gorillaz", "Lord Huron", "Hozier", "Wet Leg", "beabadoobee", "Clairo", "Joji", "Cigarettes After Sex"]),
        GenreDef(id: "edm", name: "Dance & EDM", symbol: "waveform", color: .cyan, artists: [
            "Calvin Harris", "David Guetta", "Avicii", "Martin Garrix", "Marshmello", "Zedd",
            "The Chainsmokers", "Kygo", "Skrillex", "Diplo", "Tiësto", "Swedish House Mafia", "Alan Walker",
            "Daft Punk", "deadmau5", "ILLENIUM", "Flume", "Disclosure", "Major Lazer", "Alesso",
            "Armin van Buuren", "Afrojack", "Hardwell", "Steve Aoki", "Fred again..", "ODESZA", "Porter Robinson"]),
        GenreDef(id: "country", name: "Country", symbol: "sun.max.fill", color: Color(red: 0.85, green: 0.65, blue: 0.3), artists: [
            "Morgan Wallen", "Luke Combs", "Chris Stapleton", "Zach Bryan", "Luke Bryan", "Kane Brown",
            "Carrie Underwood", "Blake Shelton", "Miranda Lambert", "Keith Urban", "Johnny Cash",
            "Dolly Parton", "Willie Nelson", "Garth Brooks", "Shania Twain", "Tim McGraw", "Jason Aldean",
            "Florida Georgia Line", "Thomas Rhett", "Kacey Musgraves", "Lainey Wilson", "Jelly Roll",
            "Tyler Childers", "Brad Paisley", "Alan Jackson", "George Strait", "Kenny Chesney", "Eric Church"]),
        GenreDef(id: "latin", name: "Latin", symbol: "music.note", color: .green, artists: [
            "Bad Bunny", "Shakira", "J Balvin", "Daddy Yankee", "KAROL G", "Ozuna", "Maluma", "ROSALÍA",
            "Luis Fonsi", "Enrique Iglesias", "Ricky Martin", "Anuel AA", "Peso Pluma", "Feid",
            "Rauw Alejandro", "Becky G", "Nicky Jam", "Don Omar", "Wisin & Yandel", "Camilo",
            "Sebastián Yatra", "Romeo Santos", "Marc Anthony", "Juanes", "Carlos Vives", "Myke Towers"]),
        GenreDef(id: "jpop", name: "J-Pop & Anime", symbol: "moon.stars.fill", color: .indigo, artists: [
            "YOASOBI", "Ado", "Kenshi Yonezu", "Official HIGE DANdism", "King Gnu", "LiSA", "Aimer",
            "Fujii Kaze", "Hikaru Utada", "Perfume", "BABYMETAL", "ONE OK ROCK", "RADWIMPS",
            "Mrs. GREEN APPLE", "Eve", "ZUTOMAYO", "Aimyon", "Yorushika", "back number", "X JAPAN",
            "L'Arc~en~Ciel", "Reol", "Vaundy", "Creepy Nuts", "milet", "SEKAI NO OWARI"]),
        GenreDef(id: "retro", name: "Retro Pop", symbol: "crown.fill", color: .teal, artists: [
            "Michael Jackson", "Madonna", "Prince", "Backstreet Boys", "*NSYNC", "Spice Girls",
            "Britney Spears", "Christina Aguilera", "Celine Dion", "Duran Duran", "a-ha", "Cyndi Lauper",
            "Wham!", "George Michael", "Phil Collins", "Tears for Fears", "Depeche Mode", "The Police",
            "Culture Club", "Eurythmics", "Pet Shop Boys", "Rick Astley", "Hall & Oates", "Toto",
            "Lionel Richie", "Bryan Adams", "Savage Garden", "Aqua", "Hanson", "Destiny's Child"]),
        GenreDef(id: "jazz", name: "Jazz & Standards", symbol: "pianokeys", color: .brown, artists: [
            "Frank Sinatra", "Louis Armstrong", "Ella Fitzgerald", "Nina Simone", "Miles Davis",
            "John Coltrane", "Etta James", "Sam Cooke", "Otis Redding", "Ray Charles", "Billie Holiday",
            "Norah Jones", "Michael Bublé", "Amy Winehouse", "Diana Krall", "Nat King Cole", "Dean Martin",
            "Tony Bennett", "Earth, Wind & Fire", "Dave Brubeck", "Herbie Hancock"]),
        GenreDef(id: "afro", name: "Reggae & Afrobeats", symbol: "headphones", color: Color(red: 0.4, green: 0.8, blue: 0.2), artists: [
            "Bob Marley & The Wailers", "Burna Boy", "Wizkid", "Rema", "Tems", "Davido", "Sean Paul",
            "Shaggy", "Damian Marley", "Chronixx", "Koffee", "Jimmy Cliff", "Peter Tosh", "UB40",
            "Ayra Starr", "CKay", "Asake", "Tyla", "Fela Kuti", "Diamond Platnumz"]),
        GenreDef(id: "bollywood", name: "Bollywood & Punjabi", symbol: "music.quarternote.3", color: Color(red: 1, green: 0.4, blue: 0.5), artists: [
            "Arijit Singh", "A. R. Rahman", "Shreya Ghoshal", "Badshah", "Diljit Dosanjh", "AP Dhillon",
            "Neha Kakkar", "Sonu Nigam", "Atif Aslam", "Pritam", "Yo Yo Honey Singh", "Jubin Nautiyal",
            "Darshan Raval", "Sidhu Moose Wala", "Karan Aujla", "Kishore Kumar", "Lata Mangeshkar"])
    ]
}
