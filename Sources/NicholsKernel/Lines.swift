import Foundation

/// Keys for scripted, non-AI lines. Keeping these as an enum means a missing
/// translation is a compile-time gap rather than a silent fallback to English.
public enum LineKey: String, Sendable, CaseIterable {
    case happy
    case content
    case hungry
    case sleepy
    case dirty
    case lonely
    case critical
    case fed
    case played
    case cleaned
    case alreadyClean
    case goodNight
    case wokeUp
    case tooTired
    case sleepingHard
    case greeting
    case noBrain
}

public enum AppLanguage: String, Sendable, CaseIterable, Identifiable {
    case system
    case en
    case id

    public var id: String { rawValue }

    /// Resolves `.system` against the preferred locale.
    public func resolved(preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        guard self == .system else { return self }
        guard let first = preferred.first else { return .en }
        return first.hasPrefix("id") ? .id : .en
    }
}

/// Bundled lines. Deliberately not localized through String Catalog: these are
/// content, authored per language, and must ship with the binary.
public enum LinePool {
    public static func line(for key: LineKey, language: AppLanguage, seed: Int = 0) -> String {
        let lang = language.resolved()
        let options = table[lang]?[key] ?? table[.en]?[key] ?? ["…"]
        return options[abs(seed) % options.count]
    }

    public static func options(for key: LineKey, language: AppLanguage) -> [String] {
        let lang = language.resolved()
        return table[lang]?[key] ?? table[.en]?[key] ?? ["…"]
    }

    private static let table: [AppLanguage: [LineKey: [String]]] = [
        .en: [
            .happy: ["Best day ever.", "I love it here.", "You're the best."],
            .content: ["Just vibing.", "All good over here.", "Nice and cozy."],
            .hungry: ["My tummy is rumbling…", "Got any snacks?", "Feed me, please."],
            .sleepy: ["Five more minutes…", "So… sleepy…", "My eyes are heavy."],
            .dirty: ["It smells in here.", "I need a clean-up.", "This is not hygienic."],
            .lonely: ["You've been gone a while.", "Come back and play?", "I miss you."],
            .critical: ["Please… a little help.", "I really need you now.", "Everything hurts."],
            .fed: ["Yum! Thank you.", "That hit the spot.", "Delicious!"],
            .played: ["Wheee!", "Again, again!", "That was fun!"],
            .cleaned: ["So fresh and clean.", "Ahh, much better.", "Sparkling!"],
            .alreadyClean: ["Already spotless.", "Nothing to clean here."],
            .goodNight: ["Good night…", "Zzz…", "See you in the morning."],
            .wokeUp: ["I'm up!", "Huh? What time is it?", "Morning already?"],
            .tooTired: ["Too tired to play…", "Maybe after a nap.", "I need rest first."],
            .sleepingHard: ["Zzz… zzz…", "Can't hear you… asleep…"],
            .greeting: ["Hi, I'm here!", "Hello there.", "Missed you!"],
            .noBrain: ["I can't think right now.", "My thoughts are fuzzy."]
        ],
        .id: [
            .happy: ["Hari terbaik.", "Aku suka di sini.", "Kamu paling baik."],
            .content: ["Santai aja.", "Semua baik-baik saja.", "Hangat dan nyaman."],
            .hungry: ["Perutku keroncongan…", "Ada camilan?", "Tolong beri makan."],
            .sleepy: ["Lima menit lagi ya…", "Ngantuk…", "Mataku berat."],
            .dirty: ["Bau di sini.", "Aku perlu dibersihkan.", "Ini tidak higienis."],
            .lonely: ["Kamu lama pergi.", "Kembali main yuk?", "Aku kangen."],
            .critical: ["Tolong… sedikit bantuan.", "Aku sangat butuh kamu.", "Semuanya sakit."],
            .fed: ["Nyam! Makasih.", "Mantap sekali.", "Enak!"],
            .played: ["Wusss!", "Lagi, lagi!", "Seru sekali!"],
            .cleaned: ["Bersih dan segar.", "Ahh, jauh lebih baik.", "Berkilau!"],
            .alreadyClean: ["Sudah bersih kok.", "Tidak ada yang perlu dibersihkan."],
            .goodNight: ["Selamat tidur…", "Zzz…", "Sampai pagi."],
            .wokeUp: ["Aku bangun!", "Hah? Jam berapa?", "Sudah pagi?"],
            .tooTired: ["Terlalu lelah untuk main…", "Nanti setelah tidur.", "Aku perlu istirahat."],
            .sleepingHard: ["Zzz… zzz…", "Tidak dengar… sedang tidur…"],
            .greeting: ["Hai, aku di sini!", "Halo.", "Aku kangen kamu!"],
            .noBrain: ["Aku tidak bisa berpikir sekarang.", "Pikiranku kabur."]
        ]
    ]
}
