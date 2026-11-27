import Foundation
import FoundationModels

/// Step 1 of an on-device lesson: the English sentence's tense and person, so step 2 can keep them.
@Generable
struct SourceTense: Equatable {
    @Guide(description: "Tense of the main verb. \"I'll\", \"will\", \"going to\" + verb are future", .anyOf(["past", "present", "future"]))
    var tense: String
    @Guide(description: "Grammatical person of the subject", .anyOf(["I", "you", "he or she", "it", "we", "they"]))
    var person: String
}

/// Step 2a: the main verb alone, in the target language, tense and person. Asked apart: the small model keeps a
/// tense far better in one word than inside a whole line.
@Generable
struct VerbForm: Equatable {
    @Guide(description: "Only the main verb, conjugated in the tense and person the instructions name")
    var verb: String
}

/// Step 2b: the translation, which must use that verb form.
@Generable
struct TranslatedLine: Equatable {
    @Guide(description: "The whole sentence translated, every part of it, natural and casual")
    var translation: String
}

/// Step 3: the word to teach from the finished line.
@Generable
struct WordPick: Equatable {
    @Guide(description: "The one most useful word to teach, copied exactly from the translation: a noun, adverb or verb")
    var word: String
    @Guide(description: "What that word means in this sentence, with person and tense, e.g. \"I'll be\"")
    var gloss: String
    @Guide(description: "That word's reading: pinyin for Chinese, hiragana for Japanese, romanization for Korean, empty for Spanish")
    var reading: String
    @Guide(description: "Picture for the most picturable word of the sentence", .anyOf(LessonPictures.keys))
    var picture: String
    @Guide(description: "Three words of the same kind as the taught word that do not fit the sentence", .count(3))
    var decoys: [String]
}

/// One on-device model, asked for a @Generable answer. Firebase's SystemLanguageModel (keyboard) or
/// FoundationModels directly.
protocol OnDeviceAsker: Sendable {
    /// For the log: "firebase-ondevice" or "fm-direct".
    var engine: String { get }
    func ask<T: Generable>(_ instructions: String, _ prompt: String, _ type: T.Type) async throws -> T
}

/// FoundationModels directly (no Firebase).
struct DirectFMAsker: OnDeviceAsker {
    let engine = "fm-direct"
    func ask<T: Generable>(_ instructions: String, _ prompt: String, _ type: T.Type) async throws -> T {
        let session = LanguageModelSession(instructions: instructions)
        return try await session.respond(to: prompt, generating: T.self, options: GenerationOptions(temperature: 0)).content
    }
}

/// The on-device lesson in two model steps (tense, then translation with that tense), then the tense guard.
enum OnDeviceLesson {
    struct Timeout: Error {}

    static let classifyInstructions = """
    You read one English sentence and name the tense of its main verb and the person of its subject. \
    "I'll", "will", "won't" and "going to" + verb are future. "-ed" forms, "was", "were", "did" are past.
    """

    /// Two examples per tense and language; only the ones for the sentence's tense go in the prompt.
    static let examples: [String: [String: [(String, String)]]] = [
        "es": [
            "future": [("I'll call you tonight.", "Te llamaré esta noche."), ("We're going to eat at home.", "Vamos a comer en casa.")],
            "present": [("I'm at home now.", "Estoy en casa ahora."), ("She works in the city.", "Ella trabaja en la ciudad.")],
            "past": [("I saw the movie yesterday.", "Vi la película ayer."), ("We were at the beach.", "Estuvimos en la playa.")],
        ],
        "ko": [
            "future": [("I'll call you tonight.", "오늘 밤에 전화할게요."), ("We're going to eat at home.", "우리는 집에서 먹을 거예요.")],
            "present": [("I'm at home now.", "지금 집에 있어요."), ("She works in the city.", "그녀는 도시에서 일해요.")],
            "past": [("I saw the movie yesterday.", "어제 영화를 봤어요."), ("We were at the beach.", "우리는 해변에 있었어요.")],
        ],
        "zh": [
            "future": [("I'll call you tonight.", "我今晚会给你打电话。"), ("We're going to eat at home.", "我们要在家吃饭。")],
            "present": [("I'm at home now.", "我现在在家。"), ("She works in the city.", "她在城里工作。")],
            "past": [("I saw the movie yesterday.", "我昨天看了那部电影。"), ("We went to the beach.", "我们去了海边。")],
        ],
        "ja": [
            "future": [("I'll call you tonight.", "今夜電話するね。"), ("We're going to eat at home.", "家で食べるつもりです。")],
            "present": [("I'm at home now.", "今、家にいます。"), ("She works in the city.", "彼女は街で働いています。")],
            "past": [("I saw the movie yesterday.", "昨日その映画を見ました。"), ("We went to the beach.", "私たちは海に行きました。")],
        ],
    ]

    /// How each language marks a tense, for the prompt.
    static let grammar: [String: [String: String]] = [
        "es": ["future": "Spanish future: infinitive + -é, -ás, -á, -emos, -án (estar → estaré, ir → iré, tener → tendré), or ir a + infinitive (voy a estar).",
               "past": "Spanish past: preterite (estuve, fui, vi) or imperfect (estaba, iba)."],
        "ko": ["future": "Korean future: -ㄹ게요 / -을게요 for a promise, -ㄹ 거예요 / -을 거예요 for a plan.",
               "past": "Korean past: -았어요 / -었어요."],
        "zh": ["future": "Chinese future: 会 or 要 before the verb, or a time word such as 明天.",
               "past": "Chinese past: 了 or 过 after the verb, or a time word such as 昨天."],
        "ja": ["future": "Japanese future: the plain non-past form (-ます / dictionary form), often with a time word such as 明日.",
               "past": "Japanese past: -ました / -た."],
    ]

    static func verbInstructions(_ lang: Language, _ t: SourceTense) -> String {
        "Write only the main verb of the English sentence in \(lang.name), conjugated in the \(t.tense) tense for \"\(t.person)\". "
            + (grammar[lang.code]?[t.tense] ?? "")
    }

    static func translateInstructions(_ lang: Language, _ t: SourceTense, verb: String) -> String {
        let shots = (examples[lang.code]?[t.tense] ?? []).map { "English: \($0.0) \(lang.name): \($0.1)" }.joined(separator: "\n")
        return """
        Translate the English sentence into natural, casual \(lang.name). Translate every part of it. \
        The English verb is \(t.tense) tense, person "\(t.person)": keep that tense and person. \
        Use this verb form: \(verb).
        \(shots)
        """
    }

    static func pickInstructions(_ lang: Language) -> String {
        """
        You teach \(lang.name) to an English speaker. From the \(lang.name) translation, pick the one most useful word to teach \
        (a noun, adverb or verb, not an article or particle). "gloss" is what that word means in this sentence, with person \
        and tense, not the dictionary form. "decoys" are \(lang.name) words.
        """
    }

    /// The tense guard, then the length guard.
    static func lineProblem(_ english: String, _ line: String, _ lang: Language) -> String? {
        OutputGuard.tenseProblem(english: english, line: line, lang) ?? OutputGuard.meaningProblem(english: english, line: line, lang)
    }

    /// The first engine whose line passes the guard wins. An engine that throws, takes longer than `timeout`, or
    /// fails the guard twice hands over to the next; the last unchecked lesson is kept for the word card.
    static func chain(_ sentence: String, _ askers: [OnDeviceAsker], timeout: Duration) async throws -> Lesson {
        var last: Error = Timeout()
        var unchecked: Lesson?
        for asker in askers {
            let t0 = Date()
            do {
                let l = try await withTimeout(timeout) { try await make(sentence, asker) }
                if l.lineChecked { return l }
                unchecked = l
                lingoLog.notice("LINGO on-device engine=\(asker.engine, privacy: .public) line failed the guard; next engine")
            } catch {
                try Task.checkCancellation()
                last = error
                lingoLog.error("LINGO on-device engine=\(asker.engine, privacy: .public) failed after \(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public) ms: \(String(describing: error), privacy: .public); next engine")
            }
        }
        if let unchecked { return unchecked }
        throw last
    }

    static func withTimeout<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T?.self) { g in
            g.addTask { try await work() }
            g.addTask { try await Task.sleep(for: limit); return nil }
            defer { g.cancelAll() }
            guard let first = try await g.next(), let value = first else { throw Timeout() }
            return value
        }
    }

    /// Classify, translate under that tense, guard; one re-ask if the guard fails. A line that still fails comes
    /// back with `lineChecked == false`: the keyboard then shows the word card only, or asks the cloud after a tap.
    static func make(_ sentence: String, _ asker: OnDeviceAsker, lang: Language = .current) async throws -> Lesson {
        let t0 = Date()
        let before = physFootprintMB()
        var tense = try await asker.ask(classifyInstructions, "Sentence: \(sentence)", SourceTense.self)
        let ruleFuture = OutputGuard.englishIsFuture(sentence)
        if ruleFuture, tense.tense != "future" {
            lingoLog.notice("LINGO tense classifier said \(tense.tense, privacy: .public); English rule says future")
            tense.tense = "future"
        }
        let verb = try await asker.ask(verbInstructions(lang, tense), "Sentence: \(sentence)", VerbForm.self).verb
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let t1 = Date()
        let instructions = translateInstructions(lang, tense, verb: verb)
        var line = try await asker.ask(instructions, "English: \(sentence)", TranslatedLine.self)
        var problem = lineProblem(sentence, line.translation, lang)
        var bad = OutputGuard.misspelled(line.translation, lang)
        var verdict = "ok"
        if problem != nil || !bad.isEmpty {
            let why = problem.map { "Your last translation \"\(line.translation)\" \($0). Translate the whole sentence, in the \(tense.tense) tense. \(grammar[lang.code]?[tense.tense] ?? "")" }
                ?? "Check the spelling of every \(lang.name) word, and write only \(lang.name)."
            lingoLog.notice("LINGO guard lang=\(lang.code, privacy: .public) line=\(line.translation, privacy: .public) tense=\(problem ?? "ok", privacy: .public) bad=\(bad.joined(separator: ","), privacy: .public); asking again")
            let again = try await asker.ask(instructions + "\n" + why, "English: \(sentence)", TranslatedLine.self)
            let p2 = lineProblem(sentence, again.translation, lang)
            let b2 = OutputGuard.misspelled(again.translation, lang)
            // The re-ask wins when it fixes the tense, or keeps it and spells better.
            if (problem != nil && p2 == nil) || (p2 == nil && b2.count < bad.count) { (line, problem, bad) = (again, p2, b2) }
            verdict = problem == nil ? "retry-ok" : "failed"
        }
        var text = line.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = sentence.last, !".!?".contains(last), text.hasSuffix(".") || text.hasSuffix("。") { text.removeLast() }
        let words = Lesson.words(text, lang)
        let t2 = Date()
        let pick = try await asker.ask(pickInstructions(lang), "English: \(sentence)\n\(lang.name): \(text)", WordPick.self)
        let picked = words.firstIndex { $0.lowercased() == Lesson.strip(pick.word).lowercased() }
        var index = OutputGuard.safeIndex(words: words, preferred: picked, bad: bad)
        let checked = problem == nil
        // A line with the wrong tense: never teach its verb.
        if !checked, lang.code == "es", let i = index, words.indices.contains(i), SpanishWords.kind(of: words[i]) == .verb {
            index = words.indices.filter { SpanishWords.kind(of: words[$0]) != .verb }.max { words[$0].count < words[$1].count } ?? index
        }
        let same = index == picked
        let reading = pick.reading.trimmingCharacters(in: .whitespaces)
        let lesson = Lesson(english: sentence, spanish: text, index: index, gloss: same ? pick.gloss : nil, picture: pick.picture,
                            source: .onDevice, language: lang, wordReading: same && !reading.isEmpty ? reading : nil,
                            decoys: pick.decoys, lineChecked: checked)
        let ms = { (a: Date, b: Date) in Int(b.timeIntervalSince(a) * 1000) }
        lingoLog.notice("LINGO lesson engine=\(asker.engine, privacy: .public) source=on-device tense=\(tense.tense, privacy: .public) person=\(tense.person, privacy: .public) guard=\(verdict, privacy: .public) classifyMs=\(ms(t0, t1), privacy: .public) translateMs=\(ms(t1, t2), privacy: .public) totalMs=\(ms(t0, Date()), privacy: .public) memBeforeMB=\(before, privacy: .public) memMB=\(physFootprintMB(), privacy: .public) lang=\(lang.code, privacy: .public) verb=\(verb, privacy: .public) line=\(text, privacy: .public) key=\(lesson.answer, privacy: .public) gloss=\(lesson.gloss, privacy: .public) checked=\(checked, privacy: .public)")
        return lesson
    }
}
