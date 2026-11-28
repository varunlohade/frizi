import Foundation
import FoundationModels
import os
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

/// The twelve word pictures (`word.<key>` in the app's asset catalog; the keyboard does not ship them), by English meaning.
enum WordPictures {
    /// Picture key -> the English label on its card.
    static let labels: [String: String] = [
        "agua": "water", "cafe": "coffee", "casa": "house", "cine": "movies", "libro": "book", "manana": "tomorrow",
        "mesa": "table", "pan": "bread", "reunion": "meeting", "tarde": "afternoon", "telefono": "phone", "tren": "train",
    ]
    private static let byMeaning: [String: String] = {
        var m = Dictionary(uniqueKeysWithValues: labels.map { ($1, $0) })
        for (k, v) in ["home": "casa", "movie": "cine", "cinema": "cine", "telephone": "telefono", "evening": "tarde"] { m[k] = v }
        return m
    }()

    /// The picture for a meaning ("house, home" -> casa), if there is one.
    static func key(_ meaning: String) -> String? {
        meaning.lowercased().split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.compactMap { byMeaning[$0] }.first
    }

    /// Four pictures: the answer, then pictures of nearby words, then any others; shuffled.
    static func options(_ answer: String, near: [String]) -> [String] {
        var out = [answer]
        for k in near + labels.keys.sorted().shuffled() where !out.contains(k) && labels[k] != nil {
            out.append(k)
            if out.count == 4 { break }
        }
        return out.shuffled()
    }
}

/// A ready lesson: three cards, built in plain code from the Spanish line and the model's pick.
struct Lesson: Equatable {
    struct Tile: Identifiable, Equatable { let id: Int; let word: String }

    /// A key word as the model gave it.
    struct KeyInput: Equatable {
        let word: String
        let gloss: String
        let reading: String?
        let picture: String?
        /// Two wrong English meanings, for "pick the meaning".
        let wrongMeanings: [String]
    }

    /// One word card: picture, the word with its reading, its meaning here, and a quick check.
    struct KeyWord: Equatable {
        let word: String
        let gloss: String
        let reading: String?
        let symbol: String
        /// True: "What does it mean?" with English options. False: "Which word means …?" with target-language options.
        let asksMeaning: Bool
        let options: [String]
        let tip: String
        /// Wrong English meanings (the model's), for RECOGNIZE.
        var wrongMeanings: [String] = []
        /// Other target-language words (the sentence's other key words, then decoys), for RECALL.
        var otherWords: [String] = []
        var answer: String { asksMeaning ? gloss : word }

        var item: LadderItem {
            LadderItem(word: word, reading: reading, meaning: gloss.isEmpty ? word : gloss, symbol: symbol)
        }
    }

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
    /// Cards 1…n: the sentence's key words one at a time (1 to 3), before the tiles.
    let keyWords: [KeyWord]
    /// Where the lesson was made: on this phone, or Gemini in the cloud (non-AI phones, after a tap).
    var source: LessonSource = .onDevice
    /// False when the on-device line failed the tense guard twice: only the word card is shown, never the line.
    var lineChecked = true

    static func strip(_ w: String) -> String { w.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }

    static func words(_ line: String, _ language: Language = Language(code: "es")) -> [String] { language.tokens(line) }

    init(english: String, spanish: String, index: Int?, gloss: String?, picture: String?, source: LessonSource = .onDevice,
         language: Language = Language(code: "es"), wordReading: String? = nil, decoys: [String] = [], lineChecked: Bool = true,
         keys: [KeyInput] = []) {
        self.english = english
        self.lineChecked = lineChecked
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
        // The picture is for the most picturable word of the sentence (the model's pick), never a generic person.
        symbol = LessonPictures.symbol(gloss: gloss, pick: picture ?? "")
        let shown = answerReading.map { "\(answer) (\($0))" } ?? answer.lowercased()
        pictureTip = gloss.isEmpty ? "\(shown) is the missing word." : "\(shown) means “\(gloss)”."
        // Key words: the model's (cloud: 2-3), each copied from the line; else the one taught word (on-device).
        var seen: Set<String> = []
        var inputs: [KeyInput] = keys.compactMap { k in
            let key = Self.strip(k.word).lowercased()
            guard let w = words.first(where: { Self.strip($0).lowercased() == key }), seen.insert(key).inserted else { return nil }
            let r = k.reading.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
            return KeyInput(word: Self.strip(w), gloss: k.gloss.trimmingCharacters(in: .whitespaces), reading: r, picture: k.picture,
                            wrongMeanings: k.wrongMeanings)
        }
        inputs = Array(inputs.prefix(3))
        if inputs.isEmpty {
            inputs = [KeyInput(word: answer, gloss: gloss, reading: answerReading, picture: picture, wrongMeanings: [])]
        }
        let keyWordList = inputs.map(\.word)
        let wordDecoys = language.code == "es" ? SpanishWords.decoys(3, kind: SpanishWords.kind(of: answer), avoid: words)
            : decoys.filter { !words.contains($0) }
        keyWords = inputs.enumerated().map { i, k in
            let r = language.hasReading ? (k.reading ?? language.reading(k.word)) : nil
            let meanings = k.wrongMeanings.filter { !$0.isEmpty && $0.lowercased() != k.gloss.lowercased() }
            // Alternate the check: cards 1 and 3 ask the meaning, card 2 asks the word.
            let asksMeaning = !k.gloss.isEmpty && meanings.count >= 2 && (i % 2 == 0 || inputs.count == 1)
            // Other key words of this sentence first (real words to tell apart), then decoys.
            let pool = Array((keyWordList.filter { $0 != k.word } + wordDecoys.filter { !keyWordList.contains($0) }).prefix(2))
            let others = asksMeaning ? Array(meanings.prefix(2)) : pool
            let shownWord = r.map { "\(k.word) (\($0))" } ?? k.word
            let tip = k.gloss.isEmpty ? "\(shownWord) is in your sentence." : "\(shownWord) means “\(k.gloss)”."
            return KeyWord(word: k.word, gloss: k.gloss, reading: r, symbol: LessonPictures.symbol(gloss: k.gloss, pick: k.picture ?? ""),
                           asksMeaning: asksMeaning, options: ([asksMeaning ? k.gloss : k.word] + others).shuffled(), tip: tip,
                           wrongMeanings: Array(meanings.prefix(2)), otherWords: pool)
        }
        // The line's reading word by word; key words use the model's reading (明日 → あした, not あす).
        let known = Dictionary(keyWords.compactMap { k in k.reading.map { (k.word, $0) } }, uniquingKeysWith: { a, _ in a })
        let ar = answerReading
        reading = language.hasReading ? words.map { w in
            known[Self.strip(w)] ?? (w == answer ? ar : nil) ?? language.reading(w) ?? w
        }.joined(separator: " ") : nil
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

/// The on-device lesson with FoundationModels directly (app preview, and the keyboard's second engine).
@MainActor
enum LessonGenerator {
    /// Apple Intelligence is on and ready, and the debug flag does not force the cloud path.
    static var isAvailable: Bool { !SharedFlags.forceNoAI && SystemLanguageModel.default.availability == .available }

    private static var warm: LanguageModelSession?

    /// Loads the model while the owner types.
    static func prewarm() {
        guard warm == nil, isAvailable else { return }
        let s = LanguageModelSession()
        s.prewarm()
        warm = s
    }

    static func generate(_ sentence: String) async throws -> Lesson {
        try await OnDeviceLesson.make(sentence, DirectFMAsker())
    }
}
