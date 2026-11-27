import FirebaseAILogic
import Foundation
import FoundationModels

/// Where an answer really came from. Set from the SDK's response, never from the route we asked for.
enum InferenceSource: Equatable {
    case onDevice, cloud
    /// No model answered: the app's own string check ran (Apple Intelligence off and cloud failed).
    case basicCheck

    init(modelVersion: String) {
        self = modelVersion.hasPrefix("apple-foundation-models") ? .onDevice : .cloud
    }
}

struct AIAnswer {
    let text: String
    let source: InferenceSource
    let modelVersion: String
}

/// The six routes from PLAN.md section 4. Every route goes through Firebase AI Logic.
/// A new session per request, because a session keeps history.
enum AIRoute: CaseIterable {
    /// 1. Keyboard chip, English line to Spanish. On-device only, never cloud.
    case chip
    /// 2. Long-press, split a line into word pairs. On-device only.
    case wordPairs
    /// 3. Deck card example sentence. Prefer on-device, cloud fallback.
    case deckExample
    /// 4. Quiz question from saved words. Prefer on-device, cloud fallback.
    case quizQuestion
    /// 5. Quiz grading and grammar reason. Prefer cloud, then on-device. Done by hand in QuizGrader, not with
    /// HybridModel: the SDK's hybrid fallback hides why the cloud call failed (a 401 fell back silently).
    case quizGrade
    /// 6. Demo chip on canned lines. Prefer on-device, cloud fallback.
    case demoChip
    /// 7. Tutor agent (TutorAgent): tool calling over the saved deck. Prefer on-device, cloud fallback.
    case tutor

    var allowsCloud: Bool { self != .chip && self != .wordPairs }
}

enum AIRouter {
    static let cloudModelName = "gemini-3.5-flash-lite"

    private static var ai: FirebaseAI { FirebaseAI.firebaseAI(backend: .googleAI()) }

    static func model(for route: AIRoute) -> any LanguageModelProvider {
        let device = FirebaseAI.SystemLanguageModel.default
        guard route.allowsCloud, !forceOnDevice else { return device }
        let cloud = ai.geminiModel(name: cloudModelName)
        // Profile > "On-device first" off: the cloud answers first for routes 3, 4, 6 and 7 (on-device stays the fallback).
        let onDeviceFirst = UserDefaults.standard.object(forKey: "fz.onDeviceFirst") as? Bool ?? true
        return onDeviceFirst ? .hybridModel(primary: device, secondary: cloud) : .hybridModel(primary: cloud, secondary: device)
    }

    /// Debug launch argument "-forceOnDevice": every app route uses the on-device model only, with no cloud fallback.
    static var forceOnDevice: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-forceOnDevice")
        #else
        false
        #endif
    }

    static var onDeviceAvailable: Bool { FirebaseAI.SystemLanguageModel.default.isAvailable }

    static func respond(_ route: AIRoute, to prompt: String, instructions: String? = nil) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw RouterError.firebaseNotConfigured }
        let session = ai.generativeModelSession(model: model(for: route), instructions: instructions)
        let response = try await paced(cost: 1) { try await session.respond(to: prompt) }
        let version = response.rawResponse.modelVersion
        return AIAnswer(text: response.content, source: InferenceSource(modelVersion: version), modelVersion: version)
    }

    /// Cloud only, through Firebase. Route 5 primary and the debug probe.
    static func respondCloud(to prompt: String, instructions: String? = nil) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw RouterError.firebaseNotConfigured }
        guard !forceOnDevice else { throw RouterError.cloudDisabled }
        let session = ai.generativeModelSession(model: ai.geminiModel(name: cloudModelName), instructions: instructions)
        let response = try await paced(cost: 1) { try await session.respond(to: prompt) }
        let version = response.rawResponse.modelVersion
        return AIAnswer(text: response.content, source: InferenceSource(modelVersion: version), modelVersion: version)
    }

    /// A short, plain reason for a failed cloud call, for logs and the fallback note.
    static func reason(_ error: Error) -> String {
        if let u = error as? URLError, [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(u.code) { return "offline" }
        let text = String(describing: error)
        if let r = text.range(of: "httpResponseCode: ") {
            let code = text[r.upperBound...].prefix { $0.isNumber }
            if code == "429" { return "the cloud is busy (rate limit), try again in a minute" }
            let msg = text.range(of: "message: \"").map { m in text[m.upperBound...].prefix { $0 != "\"" } } ?? ""
            return "HTTP \(code) \(msg.prefix(80))".trimmingCharacters(in: .whitespaces)
        }
        if case RouterError.firebaseNotConfigured = error { return "Firebase not configured" }
        if case RouterError.cloudDisabled = error { return "cloud off (-forceOnDevice)" }
        return String(text.prefix(120))
    }

    /// On-device only, through Firebase. Routes 1 and 2 use this; route 5 uses it when the cloud call throws.
    static func respondOnDevice(to prompt: String, instructions: String? = nil) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw RouterError.firebaseNotConfigured }
        let session = ai.generativeModelSession(model: FirebaseAI.SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt)
        let version = response.rawResponse.modelVersion
        return AIAnswer(text: response.content, source: InferenceSource(modelVersion: version), modelVersion: version)
    }

    enum RouterError: Error { case firebaseNotConfigured, cloudDisabled }

    /// Client-side pacing for cloud calls: a request budget per minute (under Gemini's free-tier 15), and on a
    /// 429 a wait (the server's "retry in" time, else 4 s, 8 s) and up to two retries.
    static func paced<T>(cost: Int, _ op: () async throws -> T) async throws -> T {
        var attempt = 0
        while true {
            await CloudPacer.shared.reserve(cost)
            do { return try await op() } catch {
                let text = String(describing: error)
                guard attempt < 2, text.contains("httpResponseCode: 429") else { throw error }
                let wait = min(20, retryAfter(text) ?? 4 * pow(2, Double(attempt)))
                print("FRIZI_PACE 429, retry \(attempt + 1) in \(Int(wait)) s")
                try? await Task.sleep(for: .seconds(wait))
                attempt += 1
            }
        }
    }

    private static func retryAfter(_ text: String) -> Double? {
        guard let r = text.range(of: "retry in ") else { return nil }
        return Double(text[r.upperBound...].prefix { $0.isNumber || $0 == "." })
    }
}

/// Counts cloud requests in the last minute and waits when the next one would go over the budget.
actor CloudPacer {
    static let shared = CloudPacer()
    private let perMinute = 12
    private var stamps: [Date] = []

    func reserve(_ cost: Int) async {
        while true {
            let now = Date()
            stamps = stamps.filter { now.timeIntervalSince($0) < 60 }
            if stamps.count + cost <= perMinute || stamps.isEmpty {
                stamps += Array(repeating: now, count: cost)
                return
            }
            let oldest = stamps[min(stamps.count - 1, stamps.count + cost - perMinute - 1)]
            let wait = max(0.5, 60.5 - now.timeIntervalSince(oldest))
            print("FRIZI_PACE waiting \(Int(wait)) s (\(stamps.count) requests in the last minute)")
            try? await Task.sleep(for: .seconds(wait))
        }
    }
}

/// Route 5: grade one quiz answer.
struct Grade: Equatable {
    let correct: Bool
    let why: String
    let source: InferenceSource
    /// Why the cloud was not used, when route 5 fell back.
    var fallbackReason: String? = nil
}

enum QuizGrader {
    static let instructions = """
    You grade a beginner's translation quiz. The learner either translates a target-language sentence to English, \
    or builds the target-language sentence from English. \
    Reply with exactly one line: the word yes or no, a | character, then one short, kind sentence (max 20 words) \
    that explains the mistake or one grammar point. When the answer is wrong, compare it with the expected answer in the \
    language the learner answered in (word order, missing or extra words); do not discuss the other language's word order. \
    Say yes when the learner's answer means the same as the expected answer. \
    Example for "Tengo hambre" answered "I am hungry": yes|Spanish uses "tener" (to have) for hunger, so "tengo hambre" is "I have hunger".
    Use the grammar of the language in the exercise only. Chinese, Japanese and Korean have no articles (no "a" or "the"): \
    never ask for an article in them.
    """

    /// Two examples per language, added to the instructions for that language.
    static let examples: [String: String] = [
        "es": """
        Example: build "La película es divertida" for "The movie is fun", answered "La película es divertida": yes|Spanish puts "la" before "película" because it is feminine.
        Example: build "Voy al parque" for "I'm going to the park", answered "Voy el parque": no|"a" + "el" joins into "al": "Voy al parque".
        """,
        "zh": """
        Example: build "我明天去公园" for "I'll go to the park tomorrow", answered "我 明天 去 公园": yes|Chinese puts the time word 明天 before the verb; nouns like 公园 need no article.
        Example: build "我喝咖啡" for "I drink coffee", answered "咖啡 我 喝": no|Chinese keeps subject, verb, object order: 我喝咖啡.
        """,
        "ja": """
        Example: build "明日公園に行きます" for "I'll go to the park tomorrow", answered "明日 公園 に 行きます": yes|に marks where you go; Japanese has no articles.
        Example: build "コーヒーを飲みます" for "I drink coffee", answered "飲みます を コーヒー": no|The verb comes last in Japanese: コーヒーを飲みます.
        """,
        "ko": """
        Example: build "내일 공원에 갈 거예요" for "I'll go to the park tomorrow", answered "내일 공원에 갈 거예요": yes|-에 marks the place you go; Korean has no articles.
        Example: build "커피를 마셔요" for "I drink coffee", answered "마셔요 커피를": no|The verb comes last in Korean: 커피를 마셔요.
        """,
    ]

    static func prompt(spanish: String, expected: String, answer: String, language: Language = Language(code: "es"), english: String? = nil) -> String {
        if let english { return "Build the \(language.name) sentence for: \(english)\nExpected \(language.name): \(spanish)\nLearner's answer: \(answer)" }
        return "\(language.name): \(spanish)\nExpected English: \(expected)\nLearner's answer: \(answer)"
    }

    /// The stricter prompt for the one re-ask after a grade that disagrees with itself.
    static let strictInstructions = instructions + """
     Be strict: compare the learner's answer with the expected answer word by word. Say no if a word is missing, \
    extra or in an order that changes the meaning. Your yes or no must agree with your sentence.
    """

    /// Cloud first (route 5 hybrid). If that throws, on-device through Firebase. If that throws too, a plain string check.
    /// Every model grade goes through `OutputGuard.checkGrade`: a sure contradiction is corrected in code; an unsure one
    /// is asked again once with a stricter prompt, then the basic check decides.
    /// `english` set: a "build" exercise (English to target); `expected` is then the target tiles.
    static func grade(spanish: String, expected: String, answer: String, language: Language = Language(code: "es"), english: String? = nil) async -> Grade {
        let p = prompt(spanish: spanish, expected: expected, answer: answer, language: language, english: english)
        let fallback = basic(expected: expected, answer: answer, language: language)
        // The same words as expected: right, with no model call (a model once asked for an article in Chinese).
        if fallback.correct { return Grade(correct: true, why: "That matches the expected answer.", source: .basicCheck) }
        func ask(cloud: Bool, strict: Bool) async throws -> Grade {
            let ins = (strict ? strictInstructions : instructions) + "\n" + (examples[language.code] ?? "")
            let a = cloud ? try await AIRouter.respondCloud(to: p, instructions: ins) : try await AIRouter.respondOnDevice(to: p, instructions: ins)
            print("FRIZI_GRADE source=\(a.source) model=\(a.modelVersion) strict=\(strict) text=\(a.text)")
            return parse(a.text, source: a.source, fallback: fallback)
        }
        /// The grade, corrected when code is sure; nil when unsure.
        func guarded(_ g: Grade) -> Grade? {
            switch OutputGuard.checkGrade(correct: g.correct, why: g.why, expected: expected, answer: answer, language: language, target: english != nil) {
            case .ok:
                return g
            case let .corrected(correct, note):
                print("FRIZI_GUARD grade corrected source=\(g.source) verdict=\(g.correct ? "yes" : "no")->\(correct ? "yes" : "no") because \(note); answer=\(answer) expected=\(expected)")
                return Grade(correct: correct, why: correct ? "That matches the expected answer." : "The answer is: \(expected)",
                             source: g.source, fallbackReason: g.fallbackReason)
            case let .unsure(note):
                print("FRIZI_GUARD grade unsure source=\(g.source) because \(note); asking again with a stricter prompt")
                return nil
            }
        }
        func checked(cloud: Bool, reason: String?) async throws -> Grade {
            var g = try await ask(cloud: cloud, strict: false)
            g.fallbackReason = reason
            if let ok = guarded(g) { return ok }
            if var again = try? await ask(cloud: cloud, strict: true) {
                again.fallbackReason = reason
                if let ok = guarded(again) { return ok }
            }
            print("FRIZI_GUARD grade still unsure after the re-ask; using the basic check")
            var b = fallback
            b.fallbackReason = reason
            return b
        }
        let reason: String
        do {
            return try await checked(cloud: true, reason: nil)
        } catch {
            reason = AIRouter.reason(error)
            print("FRIZI_GRADE cloud failed, reason=\(reason) error=\(error)")
        }
        do {
            // Forced on-device is not a fallback: the cloud was never asked.
            return try await checked(cloud: false, reason: AIRouter.forceOnDevice ? nil : reason)
        } catch {
            print("FRIZI_GRADE on-device failed: \(error)")
        }
        var g = fallback
        g.fallbackReason = reason
        return g
    }

    static func parse(_ text: String, source: InferenceSource, fallback: Grade) -> Grade {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "\n").first.map(String.init) ?? ""
        let parts = line.split(separator: "|", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, let verdict = parts.first?.lowercased(), verdict == "yes" || verdict == "no" else {
            return Grade(correct: fallback.correct, why: line.isEmpty ? fallback.why : line, source: source)
        }
        let why = parts[1].contains("<") || parts[1].isEmpty ? fallback.why : parts[1]
        return Grade(correct: verdict == "yes", why: why, source: source)
    }

    static func normalized(_ s: String) -> String {
        s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }.joined(separator: " ")
    }

    static func basic(expected: String, answer: String, language: Language = Language(code: "es")) -> Grade {
        // Chinese and Japanese are written without spaces, so tiles joined with spaces still match.
        let join = { (s: String) in language.usesSpaces ? normalized(s) : normalized(s).replacingOccurrences(of: " ", with: "") }
        let ok = join(expected) == join(answer)
        return Grade(correct: ok, why: ok ? "That matches the meaning." : "The answer is: \(expected)", source: .basicCheck)
    }
}

#if DEBUG
/// Launch argument "-cloudProbe": one cloud-only call to Gemini, printed to the console. No retries.
enum CloudProbe {
    static func run() {
        Task {
            do {
                let a = try await AIRouter.respondCloud(to: "Translate to Spanish, reply with the Spanish only: See you tomorrow at the meeting.")
                print("FRIZI_CLOUD_PROBE=ok source=\(a.source) model=\(a.modelVersion) text=\(a.text)")
            } catch {
                print("FRIZI_CLOUD_PROBE=failed reason=\(AIRouter.reason(error)) error=\(error)")
            }
            let g = await QuizGrader.grade(spanish: "¿Nos vemos mañana en la reunión?", expected: "See you tomorrow at the meeting", answer: "See you tomorrow at the table")
            print("FRIZI_ROUTE5_PROBE source=\(g.source) correct=\(g.correct) why=\(g.why) fallbackReason=\(g.fallbackReason ?? "-")")
        }
    }
}

/// Logged at every debug launch: Apple's on-device model state in the app process. "-onDeviceProbe" also runs
/// one in-app translation through route 3 and one keyboard-style lesson (LessonGenerator), on-device.
enum OnDeviceProbe {
    @MainActor static func run() {
        print("FRIZI_ONDEVICE availability=\(FoundationModels.SystemLanguageModel.default.availability) forceOnDevice=\(AIRouter.forceOnDevice)")
        if ProcessInfo.processInfo.arguments.contains("-guardProbe") { GuardProbe.run() }
        guard ProcessInfo.processInfo.arguments.contains("-onDeviceProbe") else { return }
        Task {
            do {
                let a = try await AIRouter.respond(.deckExample, to: "Translate to Spanish, reply with the Spanish only: See you tomorrow at the meeting.")
                print("FRIZI_ONDEVICE_PROBE route=deckExample source=\(a.source) model=\(a.modelVersion) text=\(a.text)")
            } catch {
                print("FRIZI_ONDEVICE_PROBE route=deckExample failed error=\(error)")
            }
            do {
                let l = try await LessonGenerator.generate("I'll call you tomorrow")
                print("FRIZI_ONDEVICE_PROBE lesson es=\(l.spanish) key=\(l.answer) source=\(l.source)")
            } catch {
                print("FRIZI_ONDEVICE_PROBE lesson failed error=\(error)")
            }
        }
    }
}
/// Launch argument "-guardProbe": the bad on-device outputs from demo/night/ondevice/README.md, sent through the
/// real grade path and the real Tutor tools, so the log shows each guard at work.
enum GuardProbe {
    @MainActor static func run() {
        Task { @MainActor in
            let g = await QuizGrader.grade(spanish: "La película es divertida", expected: "The movie is fun", answer: "fun The")
            print("FRIZI_GUARD_PROBE grade answer=\"fun The\" correct=\(g.correct) source=\(g.source) why=\(g.why)")
            TutorAgent.currentRun = "guard-probe"
            do {
                let save = try SaveWordTool.Arguments(GeneratedContent(properties: ["word": "coffee", "meaning": "beverage"]))
                print("FRIZI_GUARD_PROBE saveWord(coffee) -> \(try await SaveWordTool(language: "es").call(arguments: save))")
                let review = try ScheduleReviewTool.Arguments(GeneratedContent(properties: ["wordId": "1", "date": AppState.dayKey()]))
                print("FRIZI_GUARD_PROBE scheduleReview(1) -> \(try await ScheduleReviewTool(language: "es").call(arguments: review))")
                print("FRIZI_GUARD_PROBE scheduleReview(1) again -> \(try await ScheduleReviewTool(language: "es").call(arguments: review))")
                let claim = "Nearly! Add \"see you\" in front. I have scheduled a review of el cine for tomorrow."
                print("FRIZI_GUARD_PROBE honest reply (review was rejected) -> \(TutorAgent.honest(claim, run: "guard-probe"))")
            } catch {
                print("FRIZI_GUARD_PROBE tools failed: \(error)")
            }
            print("FRIZI_GUARD_PROBE spelling \"Te llamaré maíana\" bad=\(OutputGuard.misspelled("Te llamaré maíana", Language(code: "es")))")
            for (en, line, code) in [("I'll be there tomorrow", "Estoy allí mañana", "es"), ("I'll be there tomorrow", "Estaré allí mañana", "es"),
                                     ("I'm going to call you", "Voy a llamarte", "es"), ("I'll be there", "거기 있어요", "ko"),
                                     ("I'll be there", "거기 있을게요", "ko"), ("I'll be there tomorrow", "내일 거기 있어요", "ko"),
                                     ("I'll be there", "我在那里", "zh"), ("I'll be there tomorrow", "我明天在那里", "zh"),
                                     ("I'll be there", "そこにいました", "ja"), ("I'll be there", "そこにいます", "ja"), ("I was there", "Estoy allí", "es")] {
                print("FRIZI_GUARD_PROBE tense \"\(en)\" -> \"\(line)\" problem=\(OutputGuard.tenseProblem(english: en, line: line, Language(code: code)) ?? "none")")
            }
            print("FRIZI_GUARD_PROBE spelling ko \"내일 call 할게요\" bad=\(OutputGuard.misspelled("내일 call 할게요", Language(code: "ko")))")
        }
    }
}
#endif
