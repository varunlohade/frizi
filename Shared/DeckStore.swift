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

    static func save(_ words: [SavedWord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(words) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
