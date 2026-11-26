import Foundation
import FoundationModels
import os

let lingoLog = Logger(subsystem: "com.hybridlingo", category: "lesson")

/// The pictures the model may pick for the key word. SF Symbols, so no image memory.
enum LessonSymbols {
    static let all = ["sunrise", "sun.max", "moon", "cup.and.saucer", "fork.knife", "house", "car", "airplane", "tram",
                      "figure.walk", "book", "phone", "envelope", "heart", "clock", "calendar", "cart", "gift",
                      "music.note", "person.2", "pawprint", "briefcase", "bed.double", "map", "star"]
}

/// What the model returns. Flat, translation first, so each later field can lean on it.
@Generable
struct LessonDraft: Equatable {
    @Guide(description: "Natural Spanish translation of the whole English sentence")
    var spanish: String
    @Guide(description: "One key noun or adverb from the English sentence")
    var keyWordEnglish: String
    @Guide(description: "That word in Spanish, spelled exactly as in the translation")
    var keyWordSpanish: String
    @Guide(description: "Two wrong Spanish words of the same kind as the key word", .count(2))
    var pictureDecoys: [String]
    @Guide(description: "A picture for the key word", .anyOf(LessonSymbols.all))
    var symbol: String
    @Guide(description: "Tip about the key word, at most 12 words, in English")
    var pictureTip: String
    @Guide(description: "Two other real Spanish words, not in the translation, not English", .count(2))
    var tileDecoys: [String]
    @Guide(description: "Tip about Spanish word order in this sentence, at most 12 words, in English")
    var buildTip: String
    @Guide(description: "Tip on when to use this Spanish line, at most 12 words, in English")
    var finalTip: String
}

/// A ready lesson: three cards built from one draft.
struct Lesson: Equatable {
    struct Tile: Identifiable, Equatable { let id: Int; let word: String }

    let english: String
    let spanish: String
    let symbol: String
    /// Card a: the Spanish line with the key word as `nil`, and the three options.
    let blanked: [String?]
    let answer: String
    let options: [String]
    let pictureTip: String
    /// Card b: the words in order, and every tile (words plus decoys) shuffled.
    let words: [String]
    let tiles: [Tile]
    let buildTip: String
    let finalTip: String

    static func strip(_ w: String) -> String { w.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }

    init(english: String, draft d: LessonDraft) {
        self.english = english
        spanish = d.spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        symbol = LessonSymbols.all.contains(d.symbol) ? d.symbol : "star"
        let words = spanish.split(separator: " ").map { Self.strip(String($0)) }.filter { !$0.isEmpty }
        self.words = words
        // The key word must be in the line. If the model named one that is not, the longest word stands in.
        let key = Self.strip(d.keyWordSpanish)
        let hit = words.firstIndex { $0.caseInsensitiveCompare(key) == .orderedSame }
            ?? words.indices.max { words[$0].count < words[$1].count } ?? 0
        let answer = words.isEmpty ? key : words[hit]
        self.answer = answer
        blanked = words.enumerated().map { $0.offset == hit ? nil : $0.element }
        let lower = Set(words.map { $0.lowercased() })
        var seen: Set<String> = [answer.lowercased()]
        let picks = d.pictureDecoys.map(Self.strip).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        options = ([answer] + picks.prefix(2)).shuffled()
        pictureTip = d.pictureTip
        var used = lower
        let decoys = d.tileDecoys.map(Self.strip).filter { !$0.isEmpty && used.insert($0.lowercased()).inserted }.prefix(2)
        tiles = (words + decoys).enumerated().map { Tile(id: $0.offset, word: $0.element) }.shuffled()
        buildTip = d.buildTip
        finalTip = d.finalTip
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

/// One new on-device session per sentence.
enum LessonGenerator {
    static var isAvailable: Bool { SystemLanguageModel.default.availability == .available }

    static let instructions = """
    You write a tiny Spanish lesson for one English sentence. Translate naturally and keep the English tense \
    ("I'll" and "will" use the Spanish future). Every decoy is a real Spanish word, never English, \
    and all decoys differ from each other and from the answer. The symbol pictures the key word.
    Example 1. English: see you at the beach. spanish: nos vemos en la playa. key word: beach = playa. \
    picture decoys: casa, tienda. symbol: sun.max. pictureTip: Playa means beach; it is feminine, la playa. \
    tile decoys: el, mar. buildTip: "En la playa" keeps the same order as "at the beach". \
    finalTip: A friendly goodbye before a beach day.
    Example 2. English: we will eat at home. spanish: comeremos en casa. key word: home = casa. \
    picture decoys: escuela, tienda. symbol: house. pictureTip: Casa means house and home. \
    tile decoys: comemos, la. buildTip: The future ending -emos already means "we will". \
    finalTip: Use it to say where dinner happens tonight.
    """

    static func generate(_ sentence: String) async throws -> Lesson {
        let before = physFootprintMB()
        let start = Date()
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: "English sentence: \"\(sentence)\"", generating: LessonDraft.self,
                                                 options: GenerationOptions(temperature: 0.3))
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        lingoLog.notice("LINGO lesson latencyMs=\(ms, privacy: .public) memBeforeMB=\(before, privacy: .public) memAfterMB=\(physFootprintMB(), privacy: .public) es=\(response.content.spanish, privacy: .public)")
        return Lesson(english: sentence, draft: response.content)
    }
}
