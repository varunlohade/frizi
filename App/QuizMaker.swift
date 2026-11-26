import Foundation

/// One quiz question, made from a saved word.
struct QuizQuestion: Equatable {
    let word: String
    let lang: String
    /// The sentence in the target language.
    let target: String
    let reading: String?
    /// The expected English answer; its words (plus decoys) become the key tiles.
    let english: String
    let keys: [String]
    let context: String
    /// Where the sentence came from (route 4); nil when the template was used.
    let source: InferenceSource?
}

/// Route 4: quiz questions from the owner's own deck. Prefer on-device, cloud fallback (hybrid via Firebase).
enum QuizMaker {
    static let instructions = """
    You write one very short practice sentence for a beginner. Use the given word exactly as given. \
    Reply with JSON only, no code fence: {"sentence": "...", "english": "..."}. \
    "sentence" is in the target language, at most 7 words. "english" is its natural English translation, at most 7 words, \
    no punctuation except an apostrophe.
    """

    private struct Reply: Decodable { let sentence: String; let english: String }

    /// Mistakes first, then words due for review, then the weakest. Up to `count` words.
    static func pick(deck: [SavedWord], mistakes: [String], count: Int) -> [SavedWord] {
        var picked: [SavedWord] = []
        func add(_ w: SavedWord) { if picked.count < count, !picked.contains(where: { $0.es == w.es }) { picked.append(w) } }
        for m in mistakes { if let w = deck.first(where: { $0.es == m }) { add(w) } }
        for w in deck.filter({ ($0.reviewAt ?? .distantPast) <= Date() }).sorted(by: { $0.strength < $1.strength }) { add(w) }
        for w in deck.sorted(by: { $0.strength < $1.strength }) { add(w) }
        return picked
    }

    static func questions(deck: [SavedWord], mistakes: [String], count: Int = 3) async -> [QuizQuestion] {
        var out: [QuizQuestion] = []
        for w in pick(deck: deck, mistakes: mistakes, count: count) {
            out.append(await question(for: w, deck: deck))
        }
        return out
    }

    static func question(for w: SavedWord, deck: [SavedWord]) async -> QuizQuestion {
        let lang = Language(code: w.lang)
        var target = w.es, english = w.en, source: InferenceSource? = nil
        do {
            let a = try await AIRouter.respond(.quizQuestion, to: "Target language: \(lang.name)\nWord: \(w.es) (\(w.en))", instructions: instructions)
            if let r = decode(a.text), !r.sentence.isEmpty, !r.english.isEmpty {
                target = r.sentence; english = r.english; source = a.source
            }
            print("FRIZI_QUIZ_QUESTION source=\(a.source) model=\(a.modelVersion) word=\(w.es)")
        } catch {
            print("FRIZI_QUIZ_QUESTION template word=\(w.es) reason=\(AIRouter.reason(error))")
        }
        let words = english.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters) }.filter { !$0.isEmpty }
        let others = deck.filter { $0.es != w.es }.flatMap { $0.en.split(separator: " ").map(String.init) }
            .filter { o in !words.contains { $0.lowercased() == o.lowercased() } }
        let decoys = Array(Set(others)).shuffled().prefix(2)
        // Reading word by word; the saved word keeps the reading the model confirmed (明日 あした).
        let reading: String? = lang.hasReading
            ? lang.tokens(target).map { $0 == w.es ? (w.reading ?? lang.reading($0) ?? $0) : (lang.reading($0) ?? $0) }.joined(separator: " ")
            : nil
        return QuizQuestion(word: w.es, lang: lang.code, target: target, reading: reading, english: words.joined(separator: " "),
                            keys: (words + decoys).shuffled(), context: "A word you saved \(saved(w.savedAt))", source: source)
    }

    private static func decode(_ text: String) -> Reply? {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("```") { t = t.split(separator: "\n").dropFirst().filter { !$0.hasPrefix("```") }.joined(separator: "\n") }
        return t.data(using: .utf8).flatMap { try? JSONDecoder().decode(Reply.self, from: $0) }
    }

    private static func saved(_ d: Date) -> String {
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: d), to: Calendar.current.startOfDay(for: Date())).day ?? 0
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        default: return "on \(d.formatted(.dateTime.weekday(.wide)))"
        }
    }
}
