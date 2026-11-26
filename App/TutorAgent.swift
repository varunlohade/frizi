import FirebaseAILogic
import Foundation
import FoundationModels

/// One line in the Tutor log (Profile > Tutor log): a tool call, or the end of a run with its real source.
struct TutorLogEntry: Codable, Identifiable, Equatable {
    var id = UUID()
    var date = Date()
    var run: String
    var tool: String
    var args: String
    var result: String
}

enum TutorLog {
    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("tutor-log.json") }
    static func load() -> [TutorLogEntry] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([TutorLogEntry].self, from: d)) ?? []
    }
    static func add(_ e: TutorLogEntry) {
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let all = Array((load() + [e]).suffix(200))
        if let d = try? enc.encode(all) { try? d.write(to: url, options: .atomic) }
        print("FRIZI_TUTOR run=\(e.run) tool=\(e.tool) args=\(e.args) result=\(e.result.prefix(160))")
    }
}

/// Today's plan, written by the agent's `setDailyPlan` tool; the quiz and the nudge read it.
struct DailyPlan: Codable, Equatable {
    var day: String
    var words: [String]
    var nudge: String
    var difficulty: String

    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("plan.json") }
    static func load() -> DailyPlan? {
        guard let d = try? Data(contentsOf: url), let p = try? JSONDecoder().decode(DailyPlan.self, from: d) else { return nil }
        return p.day == AppState.dayKey() ? p : nil
    }
    func save() { if let d = try? JSONEncoder().encode(self) { try? d.write(to: Self.url, options: .atomic) } }
}

/// The Tutor agent. The model decides which words to practise, schedules reviews, sets the day's plan and writes
/// the nudge, by calling these tools. The same tools work on-device (Apple Foundation Models tool calling) and in
/// the cloud (Gemini function calling): Firebase AI Logic turns each `FoundationModels.Tool` into a function
/// declaration. Route: hybrid, prefer on-device; the log shows which model really answered.
@MainActor
enum TutorAgent {
    static let instructions = """
    You are Tilde, a friendly language tutor inside the Frizi app. You plan the learner's short daily practice.
    Always use the tools: first getDeck and getRecentMistakes; then scheduleReview for words that need it;
    then pickNextLesson to choose up to 3 words for today (mistakes and weak words first); then setDailyPlan
    with those words, a one-line nudge (max 12 words, kind, mentions one word) and a difficulty (easy, normal or hard,
    harder when there are few mistakes). Use only words from getDeck. Finish with one short sentence for the learner.
    """

    static var currentRun = ""

    /// Runs the agent once. Returns the agent's final sentence and the real inference source.
    @discardableResult
    static func planToday(language: Language) async throws -> AIAnswer {
        currentRun = String(UUID().uuidString.prefix(6))
        TutorLog.add(TutorLogEntry(run: currentRun, tool: "start", args: "language=\(language.code)", result: "planning today"))
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let device = FirebaseAI.SystemLanguageModel.default
        let cloud = ai.geminiModel(name: AIRouter.cloudModelName)
        let onDeviceFirst = UserDefaults.standard.object(forKey: "fz.onDeviceFirst") as? Bool ?? true
        let model: any LanguageModelProvider = onDeviceFirst ? .hybridModel(primary: device, secondary: cloud) : .hybridModel(primary: cloud, secondary: device)
        let tools: [any FoundationModels.Tool] = [GetDeckTool(language: language.code), GetRecentMistakesTool(), SaveWordTool(language: language.code),
                                                   ScheduleReviewTool(), PickNextLessonTool(), ExplainMistakeTool(), SetDailyPlanTool()]
        let session = ai.generativeModelSession(model: model, tools: tools, instructions: instructions)
        do {
            let r = try await session.respond(to: "Plan today's practice in \(language.name). Today is \(Date().formatted(date: .complete, time: .omitted)).")
            let v = r.rawResponse.modelVersion
            let answer = AIAnswer(text: r.content, source: InferenceSource(modelVersion: v), modelVersion: v)
            TutorLog.add(TutorLogEntry(run: currentRun, tool: "done", args: "source=\(answer.source) model=\(v)", result: r.content))
            return answer
        } catch {
            TutorLog.add(TutorLogEntry(run: currentRun, tool: "failed", args: "", result: AIRouter.reason(error)))
            throw error
        }
    }

    static func log(_ tool: String, _ args: String, _ result: String) -> String {
        TutorLog.add(TutorLogEntry(run: currentRun, tool: tool, args: args, result: result))
        return result
    }
}

// MARK: - Tools

struct GetDeckTool: FoundationModels.Tool {
    let language: String
    let name = "getDeck"
    let description = "Lists the learner's saved words in the current language: word, meaning, strength 1-4, days until review."
    @Generable struct Arguments {
        @Guide(description: "Most words to return", .range(1...30)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        let words = DeckStore.load().filter { ($0.lang ?? "es") == language }.prefix(arguments.limit)
        let rows = words.map { w -> String in
            let due = w.reviewAt.map { Calendar.current.dateComponents([.day], from: Date(), to: $0).day ?? 0 } ?? 0
            return "\(w.es) = \(w.en), strength \(w.strength), review in \(max(0, due)) days"
        }
        let out = rows.isEmpty ? "The deck is empty." : rows.joined(separator: "\n")
        return await TutorAgent.log(name, "limit=\(arguments.limit)", out)
    }
}

struct GetRecentMistakesTool: FoundationModels.Tool {
    let name = "getRecentMistakes"
    let description = "Lists words the learner answered wrong recently, newest first."
    @Generable struct Arguments {
        @Guide(description: "Most mistakes to return", .range(1...10)) var limit: Int
    }
    func call(arguments: Arguments) async throws -> String {
        let m = Array(ProgressStats(events: ProgressStore.load()).recentMistakes.prefix(arguments.limit))
        return await TutorAgent.log(name, "limit=\(arguments.limit)", m.isEmpty ? "No recent mistakes." : m.joined(separator: ", "))
    }
}

struct SaveWordTool: FoundationModels.Tool {
    let language: String
    let name = "saveWord"
    let description = "Saves a new word to the learner's deck."
    @Generable struct Arguments {
        @Guide(description: "The word in the target language") var word: String
        @Guide(description: "Its English meaning") var meaning: String
    }
    func call(arguments: Arguments) async throws -> String {
        DeckStore.add(SavedWord(es: arguments.word, en: arguments.meaning, picture: nil, strength: 1, savedAt: Date(), lang: language,
                                reading: Language(code: language).reading(arguments.word)))
        return await TutorAgent.log(name, "\(arguments.word)=\(arguments.meaning)", "Saved.")
    }
}

struct ScheduleReviewTool: FoundationModels.Tool {
    let name = "scheduleReview"
    let description = "Schedules the next review of a saved word, in days from today (0 = today)."
    @Generable struct Arguments {
        @Guide(description: "A word from getDeck") var word: String
        @Guide(description: "Days from today", .range(0...30)) var days: Int
    }
    func call(arguments: Arguments) async throws -> String {
        let date = Calendar.current.date(byAdding: .day, value: arguments.days, to: Date())!
        var found = false
        DeckStore.update(arguments.word) { w in w.reviewAt = date; found = true }
        return await TutorAgent.log(name, "\(arguments.word) in \(arguments.days)d", found ? "Scheduled." : "Not in the deck.")
    }
}

struct PickNextLessonTool: FoundationModels.Tool {
    let name = "pickNextLesson"
    let description = "Checks up to 3 words chosen for today's quiz and returns those found in the deck."
    @Generable struct Arguments {
        @Guide(description: "Words from getDeck, most important first", .count(1...3)) var words: [String]
    }
    func call(arguments: Arguments) async throws -> String {
        let deck = Set(DeckStore.load().map(\.es))
        let ok = arguments.words.filter { deck.contains($0) }
        return await TutorAgent.log(name, arguments.words.joined(separator: ", "), ok.isEmpty ? "None of these are in the deck." : "OK: \(ok.joined(separator: ", "))")
    }
}

struct ExplainMistakeTool: FoundationModels.Tool {
    let name = "explainMistake"
    let description = "Gets what the learner answered for a word they got wrong, to explain the mistake."
    @Generable struct Arguments {
        @Guide(description: "A word from getRecentMistakes") var word: String
    }
    func call(arguments: Arguments) async throws -> String {
        let wrong = ProgressStore.load().filter { $0.kind == .answer && $0.correct == false && $0.word == arguments.word }.count
        let meaning = DeckStore.load().first { $0.es == arguments.word }?.en ?? "unknown"
        return await TutorAgent.log(name, arguments.word, "\(arguments.word) means \(meaning); answered wrong \(wrong) times.")
    }
}

struct SetDailyPlanTool: FoundationModels.Tool {
    let name = "setDailyPlan"
    let description = "Saves today's plan: the quiz words, the nudge text and the difficulty."
    @Generable struct Arguments {
        @Guide(description: "Up to 3 words from getDeck", .count(0...3)) var words: [String]
        @Guide(description: "One kind line for the reminder, max 12 words") var nudge: String
        @Guide(description: "Difficulty", .anyOf(["easy", "normal", "hard"])) var difficulty: String
    }
    func call(arguments: Arguments) async throws -> String {
        DailyPlan(day: AppState.dayKey(), words: arguments.words, nudge: arguments.nudge, difficulty: arguments.difficulty).save()
        return await TutorAgent.log(name, "words=\(arguments.words.joined(separator: ",")) difficulty=\(arguments.difficulty)", "Plan saved. Nudge: \(arguments.nudge)")
    }
}
