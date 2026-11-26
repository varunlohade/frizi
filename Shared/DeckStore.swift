import Foundation

/// One saved word. Never a typed sentence.
struct SavedWord: Codable, Identifiable, Equatable {
    var id: String { es }
    var es: String
    var en: String
    /// Name of a word picture in App/Assets.xcassets (`word.<picture>`), if one fits.
    var picture: String?
    /// 1 to 4.
    var strength: Int
    var savedAt: Date
    /// Target language code ("es", "ko", "zh", "ja"). Nil in older files means Spanish.
    var lang: String? = nil
    /// Reading under the word: pinyin, kana or romanization. Nil for Spanish.
    var reading: String? = nil
    /// When the tutor wants to see this word again.
    var reviewAt: Date? = nil
}

/// The deck in the App Group: `deck.json`, one writer function, atomic writes.
enum DeckStore {
    static let appGroup = "group.com.hybridlingo.app"

    static var url: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("deck.json")
    }

    static func load() -> [SavedWord] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([SavedWord].self, from: data)) ?? []
    }

    /// Adds a word, or refreshes it if it is already in the deck. Newest first.
    static func add(_ word: SavedWord) {
        var words = load()
        if let i = words.firstIndex(where: { $0.es.lowercased() == word.es.lowercased() && ($0.lang ?? "es") == (word.lang ?? "es") }) {
            words[i].en = word.en
            words[i].reading = word.reading ?? words[i].reading
        } else {
            words.insert(word, at: 0)
        }
        save(words)
    }

    static func update(_ es: String, _ change: (inout SavedWord) -> Void) {
        var words = load()
        guard let i = words.firstIndex(where: { $0.es == es }) else { return }
        change(&words[i])
        save(words)
    }

    static func save(_ words: [SavedWord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(words) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
