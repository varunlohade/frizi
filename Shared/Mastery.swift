import Foundation

/// How well the learner knows one word or letter. A lesson never tests a `new` item; the sentence build needs every
/// word at `recognized` or better.
enum Stage: Int, Codable, Comparable, CaseIterable {
    case new, seen, recognized, recalled, mastered

    static func < (a: Stage, b: Stage) -> Bool { a.rawValue < b.rawValue }

    var name: String { String(describing: self) }

    /// Days until the next review once the item reaches this stage (simple spaced repetition).
    var reviewDays: Int {
        switch self { case .new: 0; case .seen: 1; case .recognized: 3; case .recalled: 7; case .mastered: 14 }
    }
}

/// One item's mastery in one language.
struct MasteryEntry: Codable, Equatable {
    var lang: String
    var word: String
    var stage: Stage
    var nextReview: Date
    var gloss: String?
    var reading: String?
    /// "word" (a deck word) or "letter" (a Path letter, syllable or tone, never shown in the deck).
    var kind: String = "word"

    var key: String { MasteryStore.key(word, lang) }
    var isDue: Bool { nextReview <= Date() }
}

/// The exercises of the ladder, in teaching order.
enum Exercise: String { case introduce, recognize, recall, phrase, sentence }

/// `mastery.json` in the App Group, next to `deck.json`. The app and the keyboard both write it; Firestore keeps a copy.
enum MasteryStore {
    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("mastery.json") }

    /// Fewer than this many words at `recognized` or better: the learner is a beginner in that language.
    static let beginnerBelow = 5

    static func key(_ word: String, _ lang: String) -> String { "\(lang)_\(Lesson.strip(word).lowercased())" }

    static func load() -> [String: MasteryEntry] {
        guard let data = try? Data(contentsOf: url) else { return [:] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (try? d.decode([String: MasteryEntry].self, from: data)) ?? [:]
    }

    static func save(_ all: [String: MasteryEntry]) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        guard let data = try? e.encode(all) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func entry(_ word: String, _ lang: String) -> MasteryEntry? { load()[key(word, lang)] }

    static func stage(_ word: String, _ lang: String, in all: [String: MasteryEntry]? = nil) -> Stage {
        (all ?? load())[key(word, lang)]?.stage ?? .new
    }

    private static let migratedKey = "fz.masteryMigrated"

    /// Deck words saved before mastery existed start at `seen` (once). Words saved later without a card stay `new`
    /// until a lesson introduces them, so the quiz never asks them.
    static func migrate(_ deck: [SavedWord]) {
        let defaults = UserDefaults(suiteName: DeckStore.appGroup)
        guard defaults?.bool(forKey: migratedKey) != true else { return }
        defaults?.set(true, forKey: migratedKey)
        var all = load()
        var changed = false
        for w in deck {
            let lang = w.lang ?? "es"
            let k = key(w.es, lang)
            if all[k] == nil {
                all[k] = MasteryEntry(lang: lang, word: w.es, stage: .seen, nextReview: w.reviewAt ?? Date(), gloss: w.en, reading: w.reading)
                changed = true
            }
        }
        if changed { save(all) }
    }

    static func isBeginner(_ lang: String, in all: [String: MasteryEntry]? = nil) -> Bool {
        (all ?? load()).values.filter { $0.lang == lang && $0.kind == "word" && $0.stage >= .recognized }.count < beginnerBelow
    }

    /// Items at `seen` or better whose review date has come, oldest first. `new` items are never due.
    static func due(_ lang: String, in all: [String: MasteryEntry]? = nil) -> [MasteryEntry] {
        (all ?? load()).values.filter { $0.lang == lang && $0.stage >= .seen && $0.isDue }.sorted { $0.nextReview < $1.nextReview }
    }

    /// One exercise done. `introducedNow`: the item was introduced earlier in this same lesson, so a right answer
    /// moves it at most to `recognized` (a check right after the card is not yet proof of memory).
    @discardableResult
    static func record(_ word: String, _ lang: String, _ exercise: Exercise, correct: Bool, introducedNow: Bool = false,
                       gloss: String? = nil, reading: String? = nil, kind: String = "word") -> Stage {
        var all = load()
        let k = key(word, lang)
        var e = all[k] ?? MasteryEntry(lang: lang, word: Lesson.strip(word), stage: .new, nextReview: Date(), gloss: gloss, reading: reading, kind: kind)
        if let gloss, !gloss.isEmpty { e.gloss = gloss }
        if let reading, !reading.isEmpty { e.reading = reading }
        let before = e.stage
        if !correct {
            e.stage = max(.seen, Stage(rawValue: e.stage.rawValue - 1) ?? .seen)
            e.nextReview = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        } else {
            switch exercise {
            case .introduce:
                e.stage = max(e.stage, .seen)
            case .recognize:
                if e.stage == .seen && !introducedNow { e.stage = .recognized }
            case .recall:
                if introducedNow { e.stage = max(e.stage, .recognized) }
                else if e.stage >= .recognized && e.stage < .mastered { e.stage = Stage(rawValue: e.stage.rawValue + 1)! }
                else if e.stage == .seen { e.stage = .recognized }
            case .phrase, .sentence:
                break
            }
            if e.stage != before || e.isDue {
                e.nextReview = Calendar.current.date(byAdding: .day, value: e.stage.reviewDays, to: Date()) ?? Date()
            }
        }
        all[k] = e
        save(all)
        return e.stage
    }

    /// Debug and tests: put words at a stage (e.g. an intermediate Spanish learner).
    static func set(_ words: [String], _ lang: String, _ stage: Stage) {
        var all = load()
        for w in words {
            let k = key(w, lang)
            var e = all[k] ?? MasteryEntry(lang: lang, word: Lesson.strip(w), stage: stage, nextReview: Date())
            e.stage = stage
            e.nextReview = Calendar.current.date(byAdding: .day, value: stage.reviewDays, to: Date()) ?? Date()
            all[k] = e
        }
        save(all)
    }

    /// The tutor's scheduleReview tool moves the next review.
    static func schedule(_ word: String, _ lang: String, _ date: Date) {
        var all = load()
        guard var e = all[key(word, lang)] else { return }
        e.nextReview = date
        all[key(word, lang)] = e
        save(all)
    }

    /// Deck words the quiz may ask: introduced at least once (`seen` or better).
    static func quizzable(_ deck: [SavedWord], _ lang: String) -> [SavedWord] {
        let all = load()
        return deck.filter { ($0.lang ?? "es") == lang && stage($0.es, lang, in: all) >= .seen }
    }

    static func reset() {
        try? FileManager.default.removeItem(at: url)
        UserDefaults(suiteName: DeckStore.appGroup)?.removeObject(forKey: migratedKey)
    }
}
