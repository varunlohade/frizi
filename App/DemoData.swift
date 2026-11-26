import Foundation

/// Fake data for screens that have no real source yet. Everything fake in the app comes from here.
enum DemoData {
    static let profileName = "Alex Rivera"

    /// Seeds the App Group deck on first launch, so Home and Deck have words before the keyboard saves any.
    static let deck: [SavedWord] = {
        let now = Date()
        func w(_ es: String, _ en: String, _ pic: String?, _ s: Int, _ daysAgo: Double) -> SavedWord {
            SavedWord(es: es, en: en, picture: pic, strength: s, savedAt: now.addingTimeInterval(-daysAgo * 86_400))
        }
        return [
            w("el café", "the café", "cafe", 4, 0.1), w("tarde", "late", "tarde", 2, 0.3), w("la mesa", "the table", "mesa", 1, 0.5),
            w("la reunión", "the meeting", "reunion", 1, 1), w("hasta mañana", "see you tomorrow", "manana", 4, 1.5), w("el tren", "the train", "tren", 1, 2),
            w("el agua", "the water", "agua", 3, 2.5), w("la casa", "the house", "casa", 2, 3), w("el libro", "the book", "libro", 3, 3.5),
            w("el teléfono", "the phone", "telefono", 2, 4), w("el pan", "the bread", "pan", 4, 5), w("el cine", "the cinema", "cine", 1, 6),
        ]
    }()

    /// The deck in the design shows 48 words; the seed has 12 with pictures. Shown counts come from the real store.
    static func seedDeckIfEmpty() {
        if DeckStore.load().isEmpty { DeckStore.save(deck) }
    }

    /// Streak days before today (Mon to Fri done), as in the design.
    static let streakBeforeToday = 5
    static let bestStreak = 6
    /// XP for Mon to Fri; today comes from real quiz XP.
    static let weekXP: [Int] = [18, 28, 12, 44, 33]
    static let totalXPBeforeThisWeek = 220
    static let minutesThisWeek = 21

    struct Question {
        let spanish: String
        let english: String
        let keys: [String]
        let context: String
    }

    /// Quiz questions. Route 4 (generate from the deck) is not built yet, so these are canned.
    static let quiz: [Question] = [
        Question(spanish: "¿Nos vemos mañana en la reunión?", english: "See you tomorrow at the meeting",
                 keys: ["See", "you", "tomorrow", "at", "the", "meeting", "we", "table"], context: "From a text you sent on Tuesday"),
        Question(spanish: "Llego tarde al café", english: "I am late to the café",
                 keys: ["I", "am", "late", "to", "the", "café", "train", "early"], context: "From a text you sent on Monday"),
        Question(spanish: "El tren sale por la tarde", english: "The train leaves in the afternoon",
                 keys: ["The", "train", "leaves", "in", "the", "afternoon", "table", "morning"], context: "From a text you sent on Friday"),
    ]
}
