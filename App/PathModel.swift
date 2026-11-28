import SwiftUI
import UIKit

/// A starter unit, hand-written in `App/Path/path-<lang>.json` (app only; the keyboard never loads it).
struct PathUnit: Decodable, Equatable {
    struct Lesson: Decodable, Equatable {
        let title: String
        let items: [LadderItem]
    }
    let lang: String
    let unit: String
    let lessons: [Lesson]

    /// Read on demand when the Path screen opens.
    static func starter(_ lang: Language) -> PathUnit? {
        guard let url = Bundle.main.url(forResource: "path-\(lang.code)", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let unit = try? JSONDecoder().decode(PathUnit.self, from: data) else { return nil }
        let fixed = unit.lessons.map { l in
            Lesson(title: l.title, items: l.items.map { i in
                UIImage(systemName: i.symbol) == nil
                    ? LadderItem(word: i.word, reading: i.reading, meaning: i.meaning, symbol: "star", say: i.say, kind: i.kind) : i
            })
        }
        return PathUnit(lang: unit.lang, unit: unit.unit, lessons: fixed)
    }

    /// "Your words": the learner's saved words in this language, two per lesson, oldest first.
    static func yourWords(_ deck: [SavedWord], _ lang: Language) -> PathUnit {
        let words = deck.filter { ($0.lang ?? "es") == lang.code }.sorted { $0.savedAt < $1.savedAt }
        let items = words.map { w in
            LadderItem(word: w.es, reading: w.reading ?? lang.reading(w.es), meaning: w.en,
                       symbol: LessonPictures.symbol(gloss: w.en, pick: w.picture ?? ""))
        }
        let lessons = stride(from: 0, to: items.count, by: 2).map { i in
            let part = Array(items[i..<min(i + 2, items.count)])
            return Lesson(title: part.map(\.word).joined(separator: ", "), items: part)
        }
        return PathUnit(lang: lang.code, unit: "Your words", lessons: lessons)
    }
}

/// Lessons finished per unit, in the App Group. A lesson opens when the one before it is done.
enum PathProgress {
    private static var defaults: UserDefaults? { UserDefaults(suiteName: DeckStore.appGroup) }
    private static func key(_ lang: String, _ unit: String) -> String { "fz.path.\(lang).\(unit)" }

    static func done(_ lang: String, _ unit: String) -> Int { defaults?.integer(forKey: key(lang, unit)) ?? 0 }

    static func finish(_ lang: String, _ unit: String, lesson: Int) {
        if lesson + 1 > done(lang, unit) { defaults?.set(lesson + 1, forKey: key(lang, unit)) }
    }

    static func reset() {
        for (k, _) in defaults?.dictionaryRepresentation() ?? [:] where k.hasPrefix("fz.path.") { defaults?.removeObject(forKey: k) }
    }
}

/// One Path lesson in progress: the ladder steps, the pick state, and mastery after each answer.
@MainActor
final class PathRun: ObservableObject {
    let language: Language
    private(set) var steps: [LadderStep]
    /// Every item this lesson may show (its own and the ones before it), to speak a tapped choice.
    private let all: [LadderItem]
    /// Cards answered or continued (not skipped).
    private(set) var answered = 0
    @Published var index = 0
    @Published var picked: String?
    @Published var wrongPicks: Set<String> = []
    @Published var tip: String?
    @Published var shakes = 0
    @Published var sparkles = 0
    @Published var finished = false
    private var introduced: Set<String> = []
    private let haptic = UINotificationFeedbackGenerator()

    init(language: Language, items: [LadderItem], pool: [LadderItem], known: Set<String> = []) {
        self.language = language
        steps = Ladder.lesson(items, pool: pool, known: known)
        all = items + pool
    }

    /// What a tapped choice says: a word says itself; a meaning says the card's word; a sound says its letter (ㄱ says 가).
    func spoken(_ option: String, _ s: LadderStep) -> String? {
        switch s {
        case .recall: return all.first { $0.word == option }?.spoken ?? option
        case .recognize(let i, _):
            guard i.kind == "letter" else { return i.spoken }
            return all.first { $0.kind == "letter" && $0.check == option }?.spoken
        default: return nil
        }
    }

    /// Skip: nothing is recorded, so the item keeps its stage (or stays new). A skipped INTRODUCE also drops that item's
    /// later checks: nothing is tested before it is seen. Returns true when the lesson ended with nothing answered.
    func skip() -> Bool {
        guard let s = step else { return false }
        lingoLog.notice("LINGO skip path step=\(self.index, privacy: .public) kind=\(s.exercise?.rawValue ?? "-", privacy: .public) word=\(s.item?.word ?? "-", privacy: .public)")
        if case .introduce(let i) = s {
            steps = steps.enumerated().filter { $0.offset <= index || $0.element.item?.word != i.word }.map(\.element)
        }
        withAnimation(Theme.Motion.bar) { tip = nil }
        picked = nil
        wrongPicks = []
        if index + 1 >= steps.count {
            if answered == 0 { return true }
            withAnimation(Theme.Motion.panel) { finished = true }
            return false
        }
        withAnimation(Theme.Motion.panel) { index += 1 }
        return false
    }

    var step: LadderStep? { index < steps.count ? steps[index] : nil }
    var progress: Double { Double(index) / Double(max(1, steps.count)) }

    func continueIntro() {
        guard case .introduce(let i) = step else { return }
        introduced.insert(i.word)
        answered += 1
        MasteryStore.record(i.word, language.code, .introduce, correct: true, gloss: i.meaning, reading: i.reading, kind: i.kind)
        // Path words (not letters) join the deck, so the daily quiz reviews them.
        if i.kind == "word" {
            DeckStore.add(SavedWord(es: i.word, en: i.meaning, picture: nil, strength: 1, savedAt: Date(), lang: language.code, reading: i.reading))
        }
        next()
    }

    func pick(_ option: String) {
        guard let s = step, let answer = s.answer, let item = s.item, picked == nil, let ex = s.exercise else { return }
        // Every tap speaks, like Duolingo; the right pick says the word.
        if let say = spoken(option, s) { Speaker.shared.tap(say, language) }
        let firstTry = wrongPicks.isEmpty
        if option == answer {
            answered += 1
            lingoLog.notice("LINGO correct pick speak=\(self.spoken(option, s) ?? "-", privacy: .public) word=\(item.word, privacy: .public)")
            if firstTry { MasteryStore.record(item.word, language.code, ex, correct: true, introducedNow: introduced.contains(item.word), kind: item.kind) }
            if SharedFlags.keyHaptics { haptic.notificationOccurred(.success) }
            withAnimation(Theme.Motion.fly) { picked = option }
            sparkles += 1
            let shown = item.reading.map { "\(item.word) (\($0))" } ?? item.word
            withAnimation(Theme.Motion.bar.delay(0.2)) {
                tip = item.kind == "letter" ? "\(item.word) sounds like \(item.check): \(item.meaning)." : "\(shown) means “\(item.meaning)”."
            }
        } else {
            if firstTry { MasteryStore.record(item.word, language.code, ex, correct: false, kind: item.kind) }
            if SharedFlags.keyHaptics { haptic.notificationOccurred(.error) }
            wrongPicks.insert(option)
            withAnimation(.linear(duration: 0.45)) { shakes += 1 }
        }
    }

    func next() {
        withAnimation(Theme.Motion.bar) { tip = nil }
        picked = nil
        wrongPicks = []
        if index + 1 >= steps.count { withAnimation(Theme.Motion.panel) { finished = true }; return }
        withAnimation(Theme.Motion.panel) { index += 1 }
    }
}
