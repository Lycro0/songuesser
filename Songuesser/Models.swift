import Foundation

struct Song: Identifiable, Hashable {
    let id: Int
    let title: String
    let artist: String
    let previewURL: URL
    let artworkURL: URL?
}

enum Difficulty: String, CaseIterable, Identifiable {
    case easy = "Easy", medium = "Medium", hard = "Hard", expert = "Expert", impossible = "Impossible"
    var id: String { rawValue }
    /// How many of the popularity-ordered artists are in the pool.
    var artistCount: Int {
        switch self {
        case .easy: return 12
        case .medium: return 24
        case .hard: return 40
        case .expert: return 60
        case .impossible: return 1000
        }
    }
    /// How many songs per artist are considered.
    var depth: Int {
        switch self {
        case .easy: return 8
        case .medium: return 15
        case .hard: return 30
        case .expert: return 60
        case .impossible: return 200
        }
    }
}

let kpopArtists: [String] = [
    "BTS", "BLACKPINK", "TWICE", "Stray Kids", "NewJeans", "SEVENTEEN", "EXO", "Red Velvet",
    "ITZY", "aespa", "IVE", "LE SSERAFIM", "BIGBANG", "Girls' Generation", "TXT", "ENHYPEN",
    "PSY", "IU", "(G)I-DLE", "SHINee", "MONSTA X", "ATEEZ", "NCT 127", "NCT DREAM",
    "2NE1", "MAMAMOO", "Super Junior", "GOT7", "Wonder Girls", "f(x)", "Taeyeon", "G-Dragon",
    "Jungkook", "Jimin", "V", "Lisa", "Jennie", "ROSÉ", "Jisoo", "Kep1er", "fromis_9", "OH MY GIRL",
    "APINK", "EXID", "Sistar", "AOA", "Kara", "T-ara", "2PM", "2AM", "BEAST", "INFINITE",
    "VIXX", "BTOB", "WINNER", "iKON", "TREASURE", "THE BOYZ", "ZEROBASEONE", "RIIZE", "BOYNEXTDOOR",
    "ILLIT", "BABYMONSTER", "NMIXX", "STAYC", "Dreamcatcher", "Kard", "Epik High", "Crush",
    "Zico", "Sunmi", "HyunA", "CL", "BoA", "Rain", "Taemin", "Baekhyun", "Kai", "Hwasa", "Chungha"
]
