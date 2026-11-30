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
    static func starter(_ lang: Language) -> PathUnit? { load("path-\(lang.code)") }

    /// The traveller unit (`path-<lang>-trip.json`): words a tourist needs, after the starter unit.
    static func trip(_ lang: Language) -> PathUnit? { load("path-\(lang.code)-trip") }

    /// The trip unit follows the Path's rule: it opens when the unit before it is done, or at once for a learner who is not new.
    static func tripOpen(starter: PathUnit?, level: Level) -> Bool {
        guard level == .new, let s = starter else { return true }
        return PathProgress.done(s.lang, s.unit) >= s.lessons.count
    }

    private static func load(_ name: String) -> PathUnit? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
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

    /// `mistakes`: wrong taps in this run; the best (fewest) run is kept for the lesson's stars.
    static func finish(_ lang: String, _ unit: String, lesson: Int, mistakes: Int? = nil) {
        if lesson + 1 > done(lang, unit) { defaults?.set(lesson + 1, forKey: key(lang, unit)) }
        if let mistakes {
            let k = mistakesKey(lang, unit, lesson)
            defaults?.set(min(mistakes, defaults?.object(forKey: k) as? Int ?? mistakes), forKey: k)
        }
    }

    private static func mistakesKey(_ lang: String, _ unit: String, _ lesson: Int) -> String { "\(key(lang, unit)).mistakes.\(lesson)" }

    /// 3 stars with no mistakes, 2 with one or two, else 1. A lesson finished before scores were kept has 3.
    static func stars(_ lang: String, _ unit: String, lesson: Int) -> Int {
        guard let m = defaults?.object(forKey: mistakesKey(lang, unit, lesson)) as? Int else { return 3 }
        return m == 0 ? 3 : m <= 2 ? 2 : 1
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
    /// Wrong taps in this run, for the lesson's stars.
    private(set) var mistakes = 0
    @Published var index = 0
    @Published var picked: String?
    @Published var wrongPicks: Set<String> = []
    @Published var tip: String?
    @Published var shakes = 0
    @Published var sparkles = 0
    @Published var finished = false
    /// "Build the character": the consonant and the vowel tapped so far.
    @Published var consonant: String?
    @Published var vowel: String?
    private var introduced: Set<String> = []
    private let haptic = UINotificationFeedbackGenerator()

    init(language: Language, items: [LadderItem], pool: [LadderItem], known: Set<String> = []) {
        self.language = language
        var steps = Ladder.lesson(items, pool: pool, known: known)
        // A word with a picture is recognized by its picture.
        let near = (items + pool).compactMap { WordPictures.key($0.meaning) }
        steps = steps.map { s in
            guard case .recognize(let i, _) = s, i.kind == "word", let key = WordPictures.key(i.meaning) else { return s }
            return .picture(i, WordPictures.options(key, near: near))
        }
        steps += Self.composeSteps(items, letters: (items + pool).map(\.word))
        self.steps = steps
        all = items + pool
    }

    /// Korean syllable lessons end with "Build the character": each syllable of the lesson, then one new syllable
    /// (the first consonant with another vowel, 마 -> 머). Tiles are only letters already taught.
    static func composeSteps(_ items: [LadderItem], letters: [String]) -> [LadderStep] {
        let syllables = items.filter { Hangul.split($0.word) != nil }
        guard !syllables.isEmpty else { return [] }
        let consonants = letters.filter(Hangul.isConsonant), vowels = letters.filter(Hangul.isVowel)
        var builds = syllables
        if let base = syllables.first(where: { Hangul.split($0.word)?.0 != "ㅇ" }) ?? syllables.first,
           let (c, v) = Hangul.split(base.word), let other = vowels.first(where: { $0 != v }), let new = Hangul.compose(c, other),
           !letters.contains(new) {
            builds.append(LadderItem(word: new, reading: Language.koreanRR(new), meaning: "\(c) + \(other)", symbol: "square.grid.2x2", kind: "letter"))
        }
        return builds.compactMap { b in
            guard let (c, v) = Hangul.split(b.word), consonants.contains(c), vowels.contains(v) else { return nil }
            let tiles = [c, v] + Array(consonants.filter { $0 != c }.shuffled().prefix(2)) + Array(vowels.filter { $0 != v }.shuffled().prefix(2))
            return .compose(b, tiles.shuffled())
        }
    }

    /// A tap on a letter tile: it fills the consonant or the vowel slot and says its sound. With both filled, the
    /// syllable is checked (0xAC00 + (L * 21 + V) * 28); a wrong one shakes and empties the slots.
    func tapPart(_ part: String) {
        guard case .compose(let item, _) = step, picked == nil else { return }
        if let say = all.first(where: { $0.word == part })?.spoken { Speaker.shared.tap(say, language) }
        if Hangul.isConsonant(part) { consonant = part } else { vowel = part }
        guard let c = consonant, let v = vowel, let built = Hangul.compose(c, v) else { return }
        let firstTry = wrongPicks.isEmpty
        let taught = all.contains { $0.word == item.word }
        if built == item.word {
            answered += 1
            Speaker.shared.tap(item.spoken, language)
            lingoLog.notice("LINGO compose right \(c, privacy: .public)+\(v, privacy: .public)=\(built, privacy: .public)")
            if firstTry && taught { MasteryStore.record(item.word, language.code, .recall, correct: true, introducedNow: introduced.contains(item.word), kind: item.kind) }
            if SharedFlags.keyHaptics { haptic.notificationOccurred(.success) }
            withAnimation(Theme.Motion.fly) { picked = built }
            sparkles += 1
            withAnimation(Theme.Motion.bar.delay(0.2)) { tip = "\(c) + \(v) makes \(built) (\(item.reading ?? ""))." }
        } else {
            if firstTry && taught { MasteryStore.record(item.word, language.code, .recall, correct: false, kind: item.kind) }
            if SharedFlags.keyHaptics { haptic.notificationOccurred(.error) }
            wrongPicks.insert(built)
            mistakes += 1
            withAnimation(.linear(duration: 0.45)) { shakes += 1 }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                guard let self, self.picked == nil else { return }
                withAnimation(Theme.Motion.squash) { self.consonant = nil; self.vowel = nil }
            }
        }
    }

    /// A tap on a filled slot takes that letter out.
    func clearPart(consonant isConsonant: Bool) {
        guard picked == nil else { return }
        withAnimation(Theme.Motion.squash) { if isConsonant { consonant = nil } else { vowel = nil } }
    }

    /// What a tapped choice says: a word says itself; a meaning says the card's word; a sound says its letter (ㄱ says 가).
    func spoken(_ option: String, _ s: LadderStep) -> String? {
        switch s {
        case .recall: return all.first { $0.word == option }?.spoken ?? option
        case .picture(let i, _):
            // The right picture says the word; another says its own word only if the learner has met it.
            if WordPictures.key(i.meaning) == option { return i.spoken }
            return all.first { $0.kind == "word" && WordPictures.key($0.meaning) == option }?.spoken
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
        consonant = nil
        vowel = nil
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
            mistakes += 1
            withAnimation(.linear(duration: 0.45)) { shakes += 1 }
        }
    }

    func next() {
        withAnimation(Theme.Motion.bar) { tip = nil }
        picked = nil
        wrongPicks = []
        consonant = nil
        vowel = nil
        if index + 1 >= steps.count { withAnimation(Theme.Motion.panel) { finished = true }; return }
        withAnimation(Theme.Motion.panel) { index += 1 }
    }
}

/// Hangul letters and open syllables (no final consonant).
enum Hangul {
    /// The 19 initial consonants in Unicode order, as compatibility letters.
    static let initials = ["ㄱ", "ㄲ", "ㄴ", "ㄷ", "ㄸ", "ㄹ", "ㅁ", "ㅂ", "ㅃ", "ㅅ", "ㅆ", "ㅇ", "ㅈ", "ㅉ", "ㅊ", "ㅋ", "ㅌ", "ㅍ", "ㅎ"]

    static func isConsonant(_ s: String) -> Bool { initials.contains(s) }
    /// ㅏ (U+314F) ... ㅣ (U+3163): the 21 vowels in Unicode order.
    static func vowelIndex(_ s: String) -> Int? {
        guard s.unicodeScalars.count == 1, let v = s.unicodeScalars.first?.value, (0x314F...0x3163).contains(v) else { return nil }
        return Int(v - 0x314F)
    }
    static func isVowel(_ s: String) -> Bool { vowelIndex(s) != nil }

    /// ㅁ + ㅓ = 머: 0xAC00 + (L * 21 + V) * 28.
    static func compose(_ consonant: String, _ vowel: String) -> String? {
        guard let l = initials.firstIndex(of: consonant), let v = vowelIndex(vowel),
              let u = Unicode.Scalar(UInt32(0xAC00 + (l * 21 + v) * 28)) else { return nil }
        return String(Character(u))
    }

    /// 머 -> (ㅁ, ㅓ). Nil for anything but one open syllable.
    static func split(_ s: String) -> (String, String)? {
        guard s.unicodeScalars.count == 1, let c = s.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(c) else { return nil }
        let i = Int(c) - 0xAC00
        guard i % 28 == 0, let v = Unicode.Scalar(UInt32(0x314F + (i % 588) / 28)) else { return nil }
        return (initials[i / 588], String(Character(v)))
    }
}
