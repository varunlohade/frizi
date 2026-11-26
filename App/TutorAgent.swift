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

    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("plan.json") }
    /// Today's plan for this language, or nil.
    static func load(language: String? = nil) -> DailyPlan? {
        guard let d = try? Data(contentsOf: url), let p = try? JSONDecoder().decode(DailyPlan.self, from: d) else { return nil }
        guard p.day == AppState.dayKey() else { return nil }
        if let language, (p.language ?? "es") != language { return nil }
        return p
    }
    func save() { if let d = try? JSONEncoder().encode(self) { try? d.write(to: Self.url, options: .atomic) } }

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
    2. scheduleReview for each word you are not quizzing today (a date 1 to 7 days ahead; weaker words sooner).
    3. pickNextLesson with up to 3 words for today: mistakes first, then words due for review, then weak words.
    4. setDailyPlan with those words, one exercise per word ("translate" = read the target sentence and answer in
       English; "build" = build the target-language sentence from English; use "build" only for strength 3 or more),
       a nudge (one kind line, max 12 words, names one of today's words) and a difficulty
       (easy when there are 2 or more recent mistakes, hard when there are none and most words are strong, else normal).
    Use only words from getDeck, exactly as written. Then reply with one short sentence for the learner.
    """

    static let explainInstructions = """
    You are Tilde, a friendly language tutor. The learner just got a quiz question wrong.
    Call explainMistake for the word, then scheduleReview for that word tomorrow.
    Then reply with one kind sentence (max 25 words, in English) that explains the mistake. Quote the target-language word.
    """

    static var currentRun = ""
    private static var planTask: Task<DailyPlan?, Never>?

    private static func session(instructions: String, tools: [any FoundationModels.Tool]) -> GenerativeModelSession {
        FirebaseAI.firebaseAI(backend: .googleAI()).generativeModelSession(model: AIRouter.model(for: .tutor), tools: tools, instructions: instructions)
    }

    private static func run(_ kind: String, prompt: String, instructions: String, tools: [any FoundationModels.Tool]) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw AIRouter.RouterError.firebaseNotConfigured }
        let run = "\(kind)-\(UUID().uuidString.prefix(4))"
        currentRun = run
        TutorLog.add(TutorLogEntry(run: run, tool: "start", args: kind, result: prompt))
        do {
            let r = try await session(instructions: instructions, tools: tools).respond(to: prompt)
            let v = r.rawResponse.modelVersion
            let answer = AIAnswer(text: r.content, source: InferenceSource(modelVersion: v), modelVersion: v)
            TutorLog.add(TutorLogEntry(run: run, tool: "done", args: "model=\(v)", result: r.content))
            TutorLog.stamp(run: run, source: answer.source == .onDevice ? "on-device" : "cloud")
            return answer
        } catch {
            TutorLog.add(TutorLogEntry(run: run, tool: "failed", args: "", result: AIRouter.reason(error)))
            TutorLog.stamp(run: run, source: "failed")
            throw error
        }
    }

    /// Runs the planning agent once. The plan itself is saved by the `setDailyPlan` tool.
    @discardableResult
    static func planToday(language: Language) async throws -> AIAnswer {
        let tools: [any FoundationModels.Tool] = [GetDeckTool(language: language.code), GetRecentMistakesTool(), ScheduleReviewTool(),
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
        let t = Task<DailyPlan?, Never> {
            _ = try? await planToday(language: language)
            let p = DailyPlan.load(language: language.code)
            if p == nil { TutorLog.add(TutorLogEntry(run: currentRun, tool: "note", args: "", result: "No plan saved; the quiz uses its own pick.")) }
            return p
        }
        planTask = t
        let p = await t.value
        planTask = nil
        return p
    }

    /// After a wrong answer: the agent looks the mistake up, schedules the word for tomorrow and explains it.
    static func explain(word: String, target: String, expected: String, given: String, language: Language) async -> AIAnswer? {
        let tools: [any FoundationModels.Tool] = [ExplainMistakeTool(), ScheduleReviewTool(), GetDeckTool(language: language.code)]
        let prompt = """
        Language: \(language.name). Today is \(AppState.dayKey()).
        Word: \(word)
        Question: \(target)
        Expected answer: \(expected)
        Learner's answer: \(given)
        """
        return try? await run("explain", prompt: prompt, instructions: explainInstructions, tools: tools)
    }

    nonisolated static func log(_ tool: String, _ args: String, _ result: String) async -> String {
        await MainActor.run { TutorLog.add(TutorLogEntry(run: currentRun, tool: tool, args: args, result: result)) }
        return result
    }
}

// MARK: - Tools

private func dueText(_ w: SavedWord) -> String {
    guard let r = w.reviewAt else { return "due now" }
    let d = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date()), to: Calendar.current.startOfDay(for: r)).day ?? 0
    return d <= 0 ? "due now" : "due \(AppState.dayKey(r))"
}

struct GetDeckTool: FoundationModels.Tool {
    let language: String
    let name = "getDeck"
    let description = "Lists the learner's saved words: wordId (the word), English meaning, strength 1-4 (4 = known), review date."
    @Generable struct Arguments {
        @Guide(description: "Most words to return", .range(1...30)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        let words = DeckStore.load().filter { ($0.lang ?? "es") == language }.prefix(arguments.limit)
        let rows = words.map { "\($0.es) = \($0.en), strength \($0.strength), \(dueText($0))" }
        return await TutorAgent.log(name, "limit=\(arguments.limit)", rows.isEmpty ? "The deck is empty." : rows.joined(separator: "\n"))
    }
}

struct GetRecentMistakesTool: FoundationModels.Tool {
    let name = "getRecentMistakes"
    let description = "Lists words the learner answered wrong recently, newest first."
    @Generable struct Arguments {
        @Guide(description: "Most mistakes to return", .range(1...10)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        var seen = Set<String>()
        let m = ProgressStats(events: ProgressStore.load()).recentMistakes.filter { seen.insert($0).inserted }.prefix(arguments.limit)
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
        let exists = DeckStore.load().contains { $0.es == arguments.word }
        if !exists {
            DeckStore.add(SavedWord(es: arguments.word, en: arguments.meaning, picture: nil, strength: 1, savedAt: Date(), lang: language,
                                    reading: Language(code: language).reading(arguments.word)))
        }
        return await TutorAgent.log(name, "\(arguments.word) = \(arguments.meaning)", exists ? "Already in the deck." : "Saved.")
    }
}

struct ScheduleReviewTool: FoundationModels.Tool {
    let name = "scheduleReview"
    let description = "Schedules the next review of a saved word on a date (yyyy-MM-dd, today or later)."
    @Generable struct Arguments {
        @Guide(description: "The wordId from getDeck") var wordId: String
        @Guide(description: "Review date, yyyy-MM-dd") var date: String
    }
    func call(arguments: Arguments) async throws -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
        let args = "wordId=\(arguments.wordId) date=\(arguments.date)"
        guard let d = f.date(from: arguments.date) else { return await TutorAgent.log(name, args, "Error: date must be yyyy-MM-dd.") }
        guard d >= Calendar.current.startOfDay(for: Date()) else { return await TutorAgent.log(name, args, "Error: the date is in the past.") }
        guard DeckStore.load().contains(where: { $0.es == arguments.wordId }) else { return await TutorAgent.log(name, args, "Error: not in the deck.") }
        DeckStore.update(arguments.wordId) { $0.reviewAt = d }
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
        let deck = DeckStore.load().filter { ($0.lang ?? "es") == language }
        let rows = arguments.words.map { id in
            deck.first { $0.es == id }.map { "\(id): OK, strength \($0.strength), \(dueText($0))" } ?? "\(id): not in the deck"
        }
        return await TutorAgent.log(name, arguments.words.joined(separator: ", "), rows.joined(separator: "\n"))
    }
}

struct ExplainMistakeTool: FoundationModels.Tool {
    let name = "explainMistake"
    let description = "Looks up a word the learner got wrong: its meaning, strength, how often it was wrong and the wrong answers given."
    @Generable struct Arguments {
        @Guide(description: "The wordId") var word: String
    }
    func call(arguments: Arguments) async throws -> String {
        let wrong = ProgressStore.load().filter { $0.kind == .answer && $0.correct == false && $0.word == arguments.word }
        let given = wrong.compactMap(\.answer).suffix(3).map { "\"\($0)\"" }.joined(separator: ", ")
        guard let w = DeckStore.load().first(where: { $0.es == arguments.word }) else {
            return await TutorAgent.log(name, arguments.word, "Not in the deck.")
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
        guard !pairs.isEmpty else { return await TutorAgent.log(name, args, "Error: none of these words are in the deck.") }
        DailyPlan(day: AppState.dayKey(), words: pairs.map(\.0), exercises: pairs.map { $0.1 == "build" ? "build" : "translate" },
                  nudge: arguments.nudge, difficulty: arguments.difficulty, language: language).save()
        return await TutorAgent.log(name, args, "Plan saved: \(pairs.map(\.0).joined(separator: ", ")).")
    }
}
