import Foundation

/// "Try the demo" only (for judges): sample words and five days of quizzes, clearly labelled in the app.
/// Nothing in normal use reads this.
enum DemoData {

    /// Sample words for "Try the demo".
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

    /// "Try the demo" only: writes the seeded words and five days of finished quizzes to the real stores.
    /// Demo events carry word "demo", so `clear()` removes exactly what `seed()` added.
    static func seed() {
        for w in deck { DeckStore.add(w) }
        let cal = Calendar(identifier: .iso8601)
        let today = cal.startOfDay(for: Date())
        var events = ProgressStore.load()
        for d in 1...5 {
            let day = cal.date(byAdding: .day, value: -d, to: today)!.addingTimeInterval(20 * 3600)
            events.append(ProgressEvent(kind: .quizDone, date: day, word: "demo", xp: [18, 28, 12, 44, 33][d - 1], seconds: 240))
        }
        ProgressStore.save(events)
    }

    static func clear() {
        let demoWords = Set(deck.map(\.es))
        DeckStore.save(DeckStore.load().filter { !demoWords.contains($0.es) })
        ProgressStore.save(ProgressStore.load().filter { $0.word != "demo" })
    }
}
