import FirebaseAILogic
import Foundation
import FoundationModels

/// One line in the Tutor log (Profile > Tutor log): a tool call, or the start or end of a run.
struct TutorLogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var run: String
    var tool: String
    var args: String
    var result: String
    /// "on-device" or "cloud" from the model's reported version, set when the run ends; "failed" if it threw.
    var source: String? = nil
}

enum TutorLog {
    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("tutor-log.json") }
    static func load() -> [TutorLogEntry] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([TutorLogEntry].self, from: d)) ?? []
    }
    private static func save(_ all: [TutorLogEntry]) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        if let d = try? enc.encode(Array(all.suffix(300))) { try? d.write(to: url, options: .atomic) }
    }
    static func add(_ e: TutorLogEntry) {
        save(load() + [e])
        print("FRIZI_TUTOR run=\(e.run) tool=\(e.tool) args=\(e.args) result=\(e.result.prefix(160))")
    }
    /// The model reports where it ran only at the end of a run, so every line of the run gets that source then.
    static func stamp(run: String, source: String) {
        save(load().map { e in var e = e; if e.run == run { e.source = source }; return e })
        print("FRIZI_TUTOR run=\(run) source=\(source)")
    }
}

/// Today's plan, written by the agent's `setDailyPlan` tool; the quiz and the nudge read it.
struct DailyPlan: Codable, Equatable {
    var day: String
    var words: [String]
    /// One per word: "translate" (target to English) or "build" (English to target).
    var exercises: [String] = []
    var nudge: String
    /// "easy", "normal" or "hard": how many decoy keys the quiz adds.
    var difficulty: String
    var language: String? = nil

    /// One file per language, so switching language keeps each day's plan.
    static func url(_ language: String) -> URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("plan-\(language).json") }
    /// Today's plan for this language, or nil.
    static func load(language: String) -> DailyPlan? {
        guard let d = try? Data(contentsOf: url(language)), let p = try? JSONDecoder().decode(DailyPlan.self, from: d) else { return nil }
        return p.day == AppState.dayKey() ? p : nil
    }
    func save() { if let d = try? JSONEncoder().encode(self) { try? d.write(to: Self.url(language ?? "es"), options: .atomic) } }

    func exercise(for word: String) -> String {
        guard let i = words.firstIndex(of: word), i < exercises.count else { return "translate" }
        return exercises[i]
    }
    var decoys: Int { switch difficulty { case "easy": 1; case "hard": 4; default: 2 } }
}

/// The Tutor agent. The model decides which words to practise, schedules reviews, picks exercise types and
/// difficulty, writes the nudge and explains mistakes, by calling these tools. The same tools run on-device
/// (Apple Foundation Models tool calling) and in the cloud (Gemini function calling): Firebase AI Logic turns
/// each `FoundationModels.Tool` into a function declaration. Route 7: hybrid, prefer on-device; the log shows
/// which model really answered.
@MainActor
enum TutorAgent {
    static let planInstructions = """
    You are Tilde, a friendly language tutor inside the Frizi app. You plan the learner's short daily quiz.
    Always use the tools, in this order:
    1. getDeck and getRecentMistakes.
    2. pickNextLesson with up to 3 words for today: mistakes first, then words due for review, then weak words.
    3. scheduleReview only for words you are NOT quizzing today (a date 1 to 7 days ahead; weaker words sooner).
    4. setDailyPlan with those words, one exercise per word ("translate" = read the target sentence and answer in
       English; "build" = build the target-language sentence from English; use "build" only for strength 3 or more),
       a nudge (one kind line, max 12 words, names one of today's words) and a difficulty
       (easy when there are 2 or more recent mistakes, hard when there are none and most words are strong, else normal).
    Use only words from getDeck, exactly as written. Then reply with one short sentence for the learner.
    """

    static let explainInstructions = """
    You are Tilde, a friendly language tutor. The learner just got a quiz question wrong.
    Call explainMistake for the word, then scheduleReview for that word tomorrow.
    Then reply with one kind sentence (max 25 words, in English). Compare the learner's answer with the expected answer
    IN THE ANSWER LANGUAGE named in the prompt: say what is missing, extra or in the wrong order there.
    Do not talk about the grammar of the other language. Quote the saved word once.
    Examples:
    Direction: Spanish to English. Answer language: English. Expected: I go to the cinema today. Learner: cinema I
    -> Nearly! In English it's "I go to the cinema today": start with "I go", then "to the cinema" (el cine).
    Direction: Japanese to English. Answer language: English. Expected: see you tomorrow. Learner: tomorrow
    -> You have "tomorrow" (明日) right; add "see you" in front: "see you tomorrow".
    Direction: English to Spanish. Answer language: Spanish. Expected: Leo el libro rojo. Learner: libro rojo
    -> Close! Add "Leo" (I read) at the start and "el" before "libro": "Leo el libro rojo".
    Direction: English to Korean. Answer language: Korean. Expected: 내일 갈게요. Learner: 갈게요 내일
    -> Good words! In Korean the time comes first: "내일 갈게요" (내일 = tomorrow).
    """

    static var currentRun = ""
    private static var planTask: Task<DailyPlan?, Never>?
    /// Runs go one at a time: each tool call is logged under the run that made it, and the pacer sees one session.
    private static var queue: Task<Void, Never>?

    private static func session(instructions: String, tools: [any FoundationModels.Tool]) -> GenerativeModelSession {
        FirebaseAI.firebaseAI(backend: .googleAI()).generativeModelSession(model: AIRouter.model(for: .tutor), tools: tools, instructions: instructions)
    }

    private static func run(_ kind: String, prompt: String, instructions: String, tools: [any FoundationModels.Tool]) async throws -> AIAnswer {
        let previous = queue
        let mine = Task { () async throws -> AIAnswer in
            await previous?.value
            return try await runNow(kind, prompt: prompt, instructions: instructions, tools: tools)
        }
        queue = Task { _ = await mine.result }
        return try await mine.value
    }

    private static func runNow(_ kind: String, prompt: String, instructions: String, tools: [any FoundationModels.Tool]) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw AIRouter.RouterError.firebaseNotConfigured }
        let run = "\(kind)-\(UUID().uuidString.prefix(4))"
        currentRun = run
        TutorLog.add(TutorLogEntry(run: run, tool: "start", args: kind, result: prompt))
        do {
            // A tool-calling run makes about 5 requests; the pacer keeps the session under Gemini's rate limit.
            let r = try await AIRouter.paced(cost: 5) { try await session(instructions: instructions, tools: tools).respond(to: prompt) }
            let v = r.rawResponse.modelVersion
            let text = honest(r.content, run: run)
            if text != r.content { TutorLog.add(TutorLogEntry(run: run, tool: "note", args: "", result: "Dropped a claim of a review that was not scheduled.")) }
            let answer = AIAnswer(text: text, source: InferenceSource(modelVersion: v), modelVersion: v)
            TutorLog.add(TutorLogEntry(run: run, tool: "done", args: "model=\(v)", result: text))
            TutorLog.stamp(run: run, source: answer.source == .onDevice ? "on-device" : "cloud")
            return answer
        } catch {
            TutorLog.add(TutorLogEntry(run: run, tool: "failed", args: "", result: AIRouter.reason(error)))
            TutorLog.stamp(run: run, source: "failed")
            throw error
        }
    }

    /// The model may claim a review it did not schedule (the call was rejected or never made). Unless this run's
    /// scheduleReview really succeeded, sentences about scheduling are dropped from the reply.
    static func honest(_ text: String, run: String) -> String {
        let scheduled = TutorLog.load().contains { $0.run == run && $0.tool == "scheduleReview" && $0.result.hasPrefix("Scheduled") }
        guard !scheduled else { return text }
        var sentences: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .bySentences) { sub, _, _, _ in
            if let sub { sentences.append(sub.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
        let kept = sentences.filter { !$0.lowercased().contains("schedul") }
        return kept.isEmpty || kept.count == sentences.count ? text : kept.joined(separator: " ")
    }

    /// Runs the planning agent once. The plan itself is saved by the `setDailyPlan` tool.
    @discardableResult
    static func planToday(language: Language) async throws -> AIAnswer {
        let tools: [any FoundationModels.Tool] = [GetDeckTool(language: language.code), GetRecentMistakesTool(language: language.code), ScheduleReviewTool(language: language.code),
                                                   PickNextLessonTool(language: language.code), SetDailyPlanTool(language: language.code),
                                                   SaveWordTool(language: language.code)]
        let prompt = "Plan today's practice in \(language.name). Today is \(AppState.dayKey())."
        return try await run("plan", prompt: prompt, instructions: planInstructions, tools: tools)
    }

    /// Today's plan: the saved one, or one run of the agent (shared by Home and the quiz). Nil if the agent failed
    /// or did not call setDailyPlan; the quiz then picks words by its own rule.
    static func ensurePlan(language: Language, deckEmpty: Bool) async -> DailyPlan? {
        if let p = DailyPlan.load(language: language.code) { return p }
        guard !deckEmpty else { return nil }
        if let t = planTask { return await t.value }
        // After a failed run, wait 15 minutes before the next automatic one (no retry storm on every app open).
        let failedKey = "fz.planFailedAt.\(language.code)"
        if Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: failedKey) < 15 * 60 { return nil }
        let t = Task<DailyPlan?, Never> {
            _ = try? await planToday(language: language)
            let p = DailyPlan.load(language: language.code)
            if p == nil {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: failedKey)
                TutorLog.add(TutorLogEntry(run: currentRun, tool: "note", args: "", result: "No plan saved; the quiz uses its own pick. Next try in 15 minutes."))
            } else {
                UserDefaults.standard.removeObject(forKey: failedKey)
            }
            return p
        }
        planTask = t
        let p = await t.value
        planTask = nil
        return p
    }

    /// After a wrong answer: the agent looks the mistake up, schedules the word for tomorrow and explains it.
    static func explain(word: String, target: String, expected: String, given: String, language: Language, build: Bool) async -> AIAnswer? {
        let tools: [any FoundationModels.Tool] = [ExplainMistakeTool(language: language.code), ScheduleReviewTool(language: language.code), GetDeckTool(language: language.code)]
        let prompt = """
        Direction: \(build ? "English to \(language.name)" : "\(language.name) to English"). Answer language: \(build ? language.name : "English").
        Today is \(AppState.dayKey()).
        Word: \(word)
        Question: \(target)
        Expected answer: \(expected)
        Learner's answer: \(given)
        """
        return try? await run("explain", prompt: prompt, instructions: explainInstructions, tools: tools)
    }

    /// Home "Type anything to learn it": the agent picks the key word of the line and saves it with `saveWord`.
    static func learn(_ text: String, language: Language) async -> AIAnswer? {
        let tools: [any FoundationModels.Tool] = [SaveWordTool(language: language.code), GetDeckTool(language: language.code)]
        let instructions = """
        You are Tilde, a friendly language tutor. The learner typed an English line they want to learn in \(language.name).
        Pick the one most useful word or short phrase in it, translate it to \(language.name), and call saveWord with it
        (dictionary form, with an article for Spanish nouns) and its English meaning. Then reply with one short line:
        the \(language.name) for the whole line, then " · saved: " and the saved word.
        """
        return try? await run("learn", prompt: "Line: \(text)", instructions: instructions, tools: tools)
    }

    nonisolated static func log(_ tool: String, _ args: String, _ result: String) async -> String {
        await MainActor.run { TutorLog.add(TutorLogEntry(run: currentRun, tool: tool, args: args, result: result)) }
        return result
    }

    /// Bad tool calls per run and tool. The first one tells the model how to fix the call; a second one tells it to stop.
    private static var rejections: [String: Int] = [:]

    /// Rejects a tool call: logs "rejected: why" in the Tutor log and returns the message the model sees.
    nonisolated static func reject(_ tool: String, _ args: String, _ why: String, fix: String) async -> String {
        let again = await MainActor.run { () -> Bool in
            let key = "\(currentRun)/\(tool)"
            rejections[key, default: 0] += 1
            return rejections[key]! > 1
        }
        print("FRIZI_GUARD tool rejected tool=\(tool) args=\(args) why=\(why) retry=\(again ? "no" : "yes")")
        _ = await log(tool, args, "rejected: \(why)")
        return again ? "Rejected again: \(why). Do not call \(tool) again; go on without it." : "Rejected: \(why). \(fix)"
    }

    /// The deck's wordIds in this language, for a rejection message.
    nonisolated static func wordIds(_ language: String) -> String {
        let ids = MasteryStore.quizzable(DeckStore.load(), language).prefix(12).map { "\"\($0.es)\"" }
        return ids.isEmpty ? "none, the deck is empty" : ids.joined(separator: ", ")
    }
}

// MARK: - Tools

private func dueText(_ w: SavedWord) -> String {
    let m = MasteryStore.entry(w.es, w.lang ?? "es")
    guard let r = m?.nextReview ?? w.reviewAt else { return "due now" }
    let d = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: r)).day ?? 0
    return d <= 0 ? "due now" : "due \(AppState.dayKey(r))"
}

struct GetDeckTool: FoundationModels.Tool {
    let language: String
    let name = "getDeck"
    let description = "Lists the saved words the learner has already been taught: wordId (the word), English meaning, strength 1-4 (4 = known), mastery stage, review date."
    @Generable struct Arguments {
        @Guide(description: "Most words to return", .range(1...30)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        // Words never introduced (mastery "new") are left out: the quiz must not test unseen words.
        let words = MasteryStore.quizzable(DeckStore.load(), language).prefix(arguments.limit)
        let rows = words.map { "\($0.es) = \($0.en), strength \($0.strength), \(MasteryStore.stage($0.es, language).name), \(dueText($0))" }
        return await TutorAgent.log(name, "limit=\(arguments.limit)", rows.isEmpty ? "The deck is empty." : rows.joined(separator: "\n"))
    }
}

struct GetRecentMistakesTool: FoundationModels.Tool {
    let language: String
    let name = "getRecentMistakes"
    let description = "Lists words the learner answered wrong recently, newest first."
    @Generable struct Arguments {
        @Guide(description: "Most mistakes to return", .range(1...10)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        var seen = Set<String>()
        let mine = Set(DeckStore.load().filter { ($0.lang ?? "es") == language }.map(\.es))
        let m = ProgressStats(events: ProgressStore.load()).recentMistakes.filter { mine.contains($0) && seen.insert($0).inserted }.prefix(arguments.limit)
        return await TutorAgent.log(name, "limit=\(arguments.limit)", m.isEmpty ? "No recent mistakes." : m.joined(separator: ", "))
    }
}

struct SaveWordTool: FoundationModels.Tool {
    let language: String
    let name = "saveWord"
    let description = "Saves a new word to the learner's deck. Use only when the learner needs a word that is not in the deck."
    @Generable struct Arguments {
        @Guide(description: "The word in the target language") var word: String
        @Guide(description: "Its English meaning") var meaning: String
    }
    func call(arguments: Arguments) async throws -> String {
        let lang = Language(code: language)
        let args = "\(arguments.word) = \(arguments.meaning)"
        let word = arguments.word.trimmingCharacters(in: .whitespacesAndNewlines)
        if let why = OutputGuard.languageProblem(word, lang) {
            return await TutorAgent.reject(name, args, "\"\(word)\" is \(why)",
                                           fix: "Call saveWord again with the \(lang.name) word, written in \(lang.name), and its English meaning.")
        }
        if arguments.meaning.trimmingCharacters(in: .whitespaces).isEmpty || arguments.meaning.lowercased() == word.lowercased() {
            return await TutorAgent.reject(name, args, "the meaning must be the English translation", fix: "Call saveWord again with the English meaning.")
        }
        let exists = DeckStore.load().contains { $0.es == arguments.word }
        if !exists {
            DeckStore.add(SavedWord(es: arguments.word, en: arguments.meaning, picture: nil, strength: 1, savedAt: Date(), lang: language,
                                    reading: Language(code: language).reading(arguments.word)))
        }
        return await TutorAgent.log(name, args, exists ? "Already in the deck." : "Saved.")
    }
}

struct ScheduleReviewTool: FoundationModels.Tool {
    let language: String
    let name = "scheduleReview"
    let description = "Schedules the next review of a saved word on a date (yyyy-MM-dd, today or later)."
    @Generable struct Arguments {
        @Guide(description: "The wordId from getDeck") var wordId: String
        @Guide(description: "Review date, yyyy-MM-dd") var date: String
    }
    func call(arguments: Arguments) async throws -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let args = "wordId=\(arguments.wordId) date=\(arguments.date)"
        guard DeckStore.load().contains(where: { $0.es == arguments.wordId && ($0.lang ?? "es") == language }) else {
            return await TutorAgent.reject(name, args, "wordId \"\(arguments.wordId)\" is not in the deck",
                                           fix: "Use a wordId exactly as getDeck lists it: \(TutorAgent.wordIds(language)).")
        }
        let today = Calendar.current.startOfDay(for: Date())
        let last = Calendar.current.date(byAdding: .day, value: 14, to: today)!
        guard let d = f.date(from: arguments.date), d >= today, d <= last else {
            return await TutorAgent.reject(name, args, "the date must be yyyy-MM-dd, from \(AppState.dayKey(today)) to \(AppState.dayKey(last))",
                                           fix: "Call scheduleReview again with a date in that range.")
        }
        DeckStore.update(arguments.wordId) { $0.reviewAt = d }
        MasteryStore.schedule(arguments.wordId, language, d)
        return await TutorAgent.log(name, args, "Scheduled for \(arguments.date).")
    }
}

struct PickNextLessonTool: FoundationModels.Tool {
    let language: String
    let name = "pickNextLesson"
    let description = "Checks the words chosen for today's quiz. Returns, for each, whether it is in the deck, its strength and review date."
    @Generable struct Arguments {
        @Guide(description: "wordIds from getDeck, most important first", .count(1...3)) var words: [String]
    }
    func call(arguments: Arguments) async throws -> String {
        let deck = MasteryStore.quizzable(DeckStore.load(), language)
        let args = arguments.words.joined(separator: ", ")
        let unknown = arguments.words.filter { id in !deck.contains { $0.es == id } }
        if !unknown.isEmpty {
            return await TutorAgent.reject(name, args, "not in the deck: \(unknown.joined(separator: ", "))",
                                           fix: "Call pickNextLesson again with wordIds exactly as getDeck lists them: \(TutorAgent.wordIds(language)).")
        }
        let rows = arguments.words.compactMap { id in deck.first { $0.es == id }.map { "\(id): OK, strength \($0.strength), \(dueText($0))" } }
        return await TutorAgent.log(name, args, rows.joined(separator: "\n"))
    }
}

struct ExplainMistakeTool: FoundationModels.Tool {
    let language: String
    let name = "explainMistake"
    let description = "Looks up a word the learner got wrong: its meaning, strength, how often it was wrong and the wrong answers given."
    @Generable struct Arguments {
        @Guide(description: "The wordId") var word: String
    }
    func call(arguments: Arguments) async throws -> String {
        let wrong = ProgressStore.load().filter { $0.kind == .answer && $0.correct == false && $0.word == arguments.word }
        let given = wrong.compactMap(\.answer).suffix(3).map { "\"\($0)\"" }.joined(separator: ", ")
        guard let w = DeckStore.load().first(where: { $0.es == arguments.word && ($0.lang ?? "es") == language }) else {
            return await TutorAgent.reject(name, arguments.word, "\"\(arguments.word)\" is not in the deck",
                                           fix: "Call explainMistake again with the word from the prompt, exactly as written.")
        }
        let out = "\(w.es) means \"\(w.en)\", strength \(w.strength), wrong \(wrong.count) times" + (given.isEmpty ? "." : "; answers given: \(given).")
        return await TutorAgent.log(name, arguments.word, out)
    }
}

struct SetDailyPlanTool: FoundationModels.Tool {
    let language: String
    let name = "setDailyPlan"
    let description = "Saves today's plan: the quiz words, one exercise type per word, the nudge text and the difficulty."
    @Generable struct Arguments {
        @Guide(description: "1 to 3 wordIds from getDeck", .count(1...3)) var words: [String]
        @Guide(description: "One per word, same order: translate or build", .count(1...3), .element(.anyOf(["translate", "build"]))) var exercises: [String]
        @Guide(description: "One kind line for the reminder, max 12 words") var nudge: String
        @Guide(description: "Difficulty", .anyOf(["easy", "normal", "hard"])) var difficulty: String
    }
    func call(arguments: Arguments) async throws -> String {
        let deck = Set(DeckStore.load().filter { ($0.lang ?? "es") == language }.map(\.es))
        let args = "words=\(arguments.words.joined(separator: ",")) exercises=\(arguments.exercises.joined(separator: ",")) difficulty=\(arguments.difficulty) nudge=\(arguments.nudge)"
        let pairs = zip(arguments.words, arguments.exercises + Array(repeating: "translate", count: 3)).filter { deck.contains($0.0) }
        let unknown = arguments.words.filter { !deck.contains($0) }
        if !unknown.isEmpty {
            return await TutorAgent.reject(name, args, "not in the deck: \(unknown.joined(separator: ", "))",
                                           fix: "Call setDailyPlan again with wordIds exactly as getDeck lists them: \(TutorAgent.wordIds(language)).")
        }
        // Guard: a difficulty outside the three levels (the on-device model once sent "") becomes "normal", and the result says so.
        let level = ["easy", "normal", "hard"].contains(arguments.difficulty) ? arguments.difficulty : "normal"
        DailyPlan(day: AppState.dayKey(), words: pairs.map(\.0), exercises: pairs.map { $0.1 == "build" ? "build" : "translate" },
                  nudge: arguments.nudge, difficulty: level, language: language).save()
        // A word in today's quiz is due today: undo any later review the model set for it in this run.
        var moved: [String] = []
        let today = Calendar.current.startOfDay(for: Date())
        for w in pairs.map(\.0) {
            DeckStore.update(w) { if let r = $0.reviewAt, r > today { $0.reviewAt = nil; moved.append(w) } }
        }
        let note = moved.isEmpty ? "" : " Due today, not later: \(moved.joined(separator: ", "))."
            + (level == arguments.difficulty ? "" : " Difficulty \"\(arguments.difficulty)\" is not easy, normal or hard; set to normal.")
        return await TutorAgent.log(name, args, "Plan saved: \(pairs.map(\.0).joined(separator: ", ")).\(note)")
    }
}
