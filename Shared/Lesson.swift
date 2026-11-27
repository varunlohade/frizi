import Foundation
import FoundationModels
import os
import Translation
import UIKit

let lingoLog = Logger(subsystem: "com.hybridlingo", category: "lesson")

/// Picture keys the model may pick, each an English idea mapped to an SF Symbol. Symbols cost no image memory.
enum LessonPictures {
    static let map: [String: String] = [
        "tomorrow": "sunrise", "morning": "sunrise", "today": "sun.max", "sun": "sun.max", "night": "moon.stars",
        "tonight": "moon.stars", "week": "calendar", "day": "calendar", "date": "calendar", "time": "clock",
        "hour": "clock", "late": "clock", "coffee": "cup.and.saucer", "tea": "cup.and.saucer", "food": "fork.knife",
        "eat": "fork.knife", "dinner": "fork.knife", "lunch": "fork.knife", "breakfast": "fork.knife",
        "drink": "wineglass", "wine": "wineglass", "water": "drop", "home": "house", "house": "house", "car": "car",
        "drive": "car", "plane": "airplane", "trip": "airplane", "airport": "airplane", "train": "tram", "bus": "bus",
        "bike": "bicycle", "there": "mappin.and.ellipse", "here": "mappin.and.ellipse", "place": "mappin.and.ellipse",
        "city": "building.2", "map": "map", "walk": "figure.walk", "go": "figure.walk", "come": "figure.walk",
        "run": "figure.run", "book": "book", "read": "book", "phone": "phone", "call": "phone",
        "message": "envelope", "write": "pencil", "love": "heart", "like": "heart", "buy": "cart", "shop": "cart",
        "money": "dollarsign.circle", "gift": "gift", "birthday": "birthday.cake", "party": "party.popper",
        "music": "music.note", "song": "music.note", "friend": "person.2", "family": "person.3", "people": "person.2",
        "dog": "dog", "cat": "cat", "pet": "pawprint", "work": "briefcase", "office": "briefcase",
        "school": "graduationcap", "learn": "graduationcap", "sleep": "bed.double", "bed": "bed.double",
        "tired": "zzz", "beach": "beach.umbrella", "sea": "water.waves", "rain": "cloud.rain", "weather": "cloud.sun",
        "cold": "snowflake", "hot": "flame", "doctor": "cross.case", "sick": "cross.case", "game": "gamecontroller",
        "play": "gamecontroller", "movie": "film", "photo": "camera", "park": "tree", "tree": "tree",
        "hello": "hand.wave", "goodbye": "hand.wave", "thanks": "hands.clap", "yes": "hand.thumbsup",
        "question": "questionmark.bubble", "talk": "bubble.left.and.bubble.right", "happy": "face.smiling",
        "fast": "hare", "slow": "tortoise", "cook": "frying.pan", "kitchen": "frying.pan", "good": "star",
    ]
    static let keys = map.keys.sorted()

    /// The SF Symbol: the model's pick (the most picturable word of the sentence) wins, then the gloss, then a star.
    static func symbol(gloss: String, pick: String) -> String {
        let g = gloss.lowercased().trimmingCharacters(in: .whitespaces)
        let name = map[pick] ?? map[g] ?? g.split(separator: " ").compactMap { map[String($0)] }.first ?? "star"
        return UIImage(systemName: name) == nil ? "star" : name
    }
}

/// What the model picks. Tiny on purpose: the translation comes from elsewhere.
@Generable
struct KeyPick: Equatable {
    @Guide(description: "Number of the Spanish word to teach: a noun, adverb or verb, not an article")
    var index: Int
    @Guide(description: "That word's English meaning, one or two words")
    var gloss: String
    @Guide(description: "Picture for that meaning", .anyOf(LessonPictures.keys))
    var picture: String
}

/// A ready lesson: three cards, built in plain code from the Spanish line and the model's pick.
struct Lesson: Equatable {
    struct Tile: Identifiable, Equatable { let id: Int; let word: String }

    let english: String
    /// The line in the target language (named `spanish` from build 1; any of the four languages).
    let spanish: String
    let language: Language
    /// Reading of the whole line (pinyin, kana, romanization); nil for Spanish.
    let reading: String?
    let symbol: String
    /// Card a: the line with the key word as `nil`, and the three options.
    let blanked: [String?]
    let answer: String
    /// The key word's meaning in this sentence (person and tense), e.g. "I'll be".
    let gloss: String
    /// The key word's reading, confirmed by the model when it gave one.
    let answerReading: String?
    let options: [String]
    let pictureTip: String
    /// Card b: the words in order, and every tile (words plus decoys) shuffled.
    let words: [String]
    let tiles: [Tile]
    let buildTip: String
    let finalTip: String
    /// Where the lesson was made: on this phone, or Gemini in the cloud (non-AI phones, after a tap).
    var source: LessonSource = .onDevice

    static func strip(_ w: String) -> String { w.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }

    static func words(_ line: String, _ language: Language = Language(code: "es")) -> [String] { language.tokens(line) }

    init(english: String, spanish: String, pick: KeyPick?) {
        self.init(english: english, spanish: spanish, index: pick?.index, gloss: pick?.gloss, picture: pick?.picture)
    }

    init(english: String, spanish: String, index: Int?, gloss: String?, picture: String?, source: LessonSource = .onDevice,
         language: Language = Language(code: "es"), wordReading: String? = nil, decoys: [String] = []) {
        self.english = english
        self.spanish = spanish
        self.source = source
        self.language = language
        let words = Self.words(spanish, language)
        self.words = words
        // The model's index if it is a real word; else the longest word.
        let longest = words.indices.max { words[$0].count < words[$1].count } ?? 0
        let hit = index.map { words.indices.contains($0) ? $0 : longest } ?? longest
        let answer = words.isEmpty ? spanish : words[hit]
        self.answer = answer
        blanked = words.enumerated().map { $0.offset == hit ? nil : $0.element }
        let picks: [String]
        if language.code == "es" {
            let capital = answer.first?.isUppercase == true
            picks = SpanishWords.decoys(2, kind: SpanishWords.kind(of: answer), avoid: words)
                .map { capital ? $0.prefix(1).uppercased() + $0.dropFirst() : $0 }
        } else {
            picks = Array(decoys.filter { !words.contains($0) }.prefix(2))
        }
        options = ([answer] + picks).shuffled()
        let gloss = gloss?.trimmingCharacters(in: .whitespaces) ?? ""
        self.gloss = gloss
        answerReading = language.hasReading ? (wordReading ?? language.reading(answer)) : nil
        // The line's reading word by word; the taught word uses the model's reading (明日 → あした, not あす).
        let ar = answerReading
        reading = language.hasReading ? words.map { $0 == answer ? (ar ?? language.reading($0) ?? $0) : (language.reading($0) ?? $0) }.joined(separator: " ") : nil
        // The picture is for the most picturable word of the sentence (the model's pick), never a generic person.
        symbol = LessonPictures.symbol(gloss: gloss, pick: picture ?? "")
        let shown = answerReading.map { "\(answer) (\($0))" } ?? answer.lowercased()
        pictureTip = gloss.isEmpty ? "\(shown) is the missing word." : "\(shown) means “\(gloss)”."
        let tileDecoys = language.code == "es" ? SpanishWords.decoys(2, kind: .function, avoid: words) : Array(decoys.filter { !words.contains($0) }.suffix(1))
        tiles = (words + tileDecoys).enumerated().map { Tile(id: $0.offset, word: $0.element) }.shuffled()
        buildTip = "\(words.count) \(language.name) words say it all."
        finalTip = "Send it in \(language.name) and practise for real."
    }
}

/// phys_footprint of this process, the number iOS checks against the extension memory limit.
func physFootprintMB() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    return kr == KERN_SUCCESS ? (Double(info.phys_footprint) / 1_048_576 * 10).rounded() / 10 : -1
}

/// The Foundation Models fallback's answer: the tense first, so the Spanish verb follows it.
@Generable
struct SpanishLine {
    @Guide(description: "Tense of the English sentence", .anyOf(["past", "present", "future"]))
    var tense: String
    @Guide(description: "Natural Spanish translation, with the verb in that same tense")
    var spanish: String
}

/// English -> Spanish line. Apple's Translation framework when en->es is installed, else Foundation Models.
enum Translator {
    static let en = Locale.Language(identifier: "en")
    static let es = Locale.Language(identifier: "es")

    static let fmInstructions = """
    Translate English into natural Spanish. First name the English tense. "I'll", "will" and "going to" \
    are future, and the Spanish verb must be in the future tense too.
    English: I'll call you tonight. Tense: future. Spanish: Te llamaré esta noche.
    English: we will be at the beach on Sunday. Tense: future. Spanish: Estaremos en la playa el domingo.
    """

    static let strictNote = " Check the spelling of every Spanish word, with its accents and ñ."

    /// The Spanish line and which engine made it ("translation" or "fm"). `strict`: the re-ask after a spelling
    /// mistake, Foundation Models with a spelling reminder.
    static func spanish(_ english: String, strict: Bool = false) async throws -> (String, String) {
        let status = await LanguageAvailability().status(from: en, to: es)
        if status == .installed, !strict {
            do {
                let session = TranslationSession(installedSource: en, target: es)
                return (try await session.translate(english).targetText, "translation")
            } catch {
                try Task.checkCancellation()
                lingoLog.error("LINGO translation failed, using FM: \(String(describing: error), privacy: .public)")
            }
        } else {
            lingoLog.notice("LINGO translation en->es status=\(String(describing: status), privacy: .public), using FM")
        }
        let session = LanguageModelSession(instructions: fmInstructions + (strict ? strictNote : ""))
        let r = try await session.respond(to: "English: \(english)", generating: SpanishLine.self,
                                          options: GenerationOptions(temperature: strict ? 0.3 : 0))
        return (r.content.spanish, "fm")
    }
}

/// One lesson: translate, then a tiny model call picks the key word, then plain code builds the cards.
@MainActor
enum LessonGenerator {
    /// Apple Intelligence is on and ready, and the debug flag does not force the cloud path.
    static var isAvailable: Bool { !SharedFlags.forceNoAI && SystemLanguageModel.default.availability == .available }

    static let instructions = """
    You pick one Spanish word to teach from a translated sentence. Prefer the most useful noun, adverb or verb. \
    Give its English meaning and the closest picture.
    """

    /// A prewarmed session for the next pick, made while the owner types.
    private static var warm: LanguageModelSession?

    static func prewarm() {
        guard warm == nil, isAvailable else { return }
        let s = LanguageModelSession(instructions: instructions)
        s.prewarm()
        warm = s
    }

    static func generate(_ sentence: String) async throws -> Lesson {
        let before = physFootprintMB()
        let t0 = Date()
        var (spanish, engine) = try await Translator.spanish(sentence)
        spanish = spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        // Spelling guard: a misspelled line is made once more with a spelling reminder; the better line wins.
        var bad = OutputGuard.misspelled(spanish, Language(code: "es"))
        if !bad.isEmpty, let again = try? await Translator.spanish(sentence, strict: true) {
            let line = again.0.trimmingCharacters(in: .whitespacesAndNewlines)
            let badAgain = OutputGuard.misspelled(line, Language(code: "es"))
            lingoLog.notice("LINGO guard spelling line=\(spanish, privacy: .public) bad=\(bad.joined(separator: ","), privacy: .public) retry=\(line, privacy: .public) badAfter=\(badAgain.joined(separator: ","), privacy: .public)")
            if badAgain.count < bad.count { (spanish, engine, bad) = (line, again.1, badAgain) }
        }
        // The owner typed no end mark, so the line gets none either.
        if let last = sentence.last, !".!?".contains(last), spanish.hasSuffix(".") { spanish.removeLast() }
        let t1 = Date()
        try Task.checkCancellation()
        let words = Lesson.words(spanish)
        let numbered = words.enumerated().map { "\($0.offset): \($0.element)" }.joined(separator: ", ")
        let session = warm ?? LanguageModelSession(instructions: instructions)
        warm = nil
        var pick: KeyPick?
        do {
            pick = try await session.respond(to: "English: \(sentence)\nSpanish words: \(numbered)", generating: KeyPick.self,
                                             options: GenerationOptions(temperature: 0)).content
        } catch {
            try Task.checkCancellation()
            lingoLog.error("LINGO pick failed, using longest word: \(String(describing: error), privacy: .public)")
        }
        let t2 = Date()
        let index = OutputGuard.safeIndex(words: words, preferred: pick?.index, bad: bad)
        let lesson = index == pick?.index ? Lesson(english: sentence, spanish: spanish, pick: pick)
            : Lesson(english: sentence, spanish: spanish, index: index, gloss: nil, picture: pick?.picture)
        let ms = { (a: Date, b: Date) in Int(b.timeIntervalSince(a) * 1000) }
        lingoLog.notice("LINGO lesson engine=\(engine, privacy: .public) translateMs=\(ms(t0, t1), privacy: .public) fmMs=\(ms(t1, t2), privacy: .public) totalMs=\(ms(t0, Date()), privacy: .public) memBeforeMB=\(before, privacy: .public) memAfterMB=\(physFootprintMB(), privacy: .public) es=\(spanish, privacy: .public) key=\(lesson.answer, privacy: .public) gloss=\(pick?.gloss ?? "-", privacy: .public) symbol=\(lesson.symbol, privacy: .public)")
        return lesson
    }
}
