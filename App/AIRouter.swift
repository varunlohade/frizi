import FirebaseAILogic
import Foundation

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
    /// 5. Quiz grading and grammar reason. Prefer cloud, on-device when offline.
    case quizGrade
    /// 6. Demo chip on canned lines. Prefer on-device, cloud fallback.
    case demoChip

    var allowsCloud: Bool { self != .chip && self != .wordPairs }
}

enum AIRouter {
    static let cloudModelName = "gemini-3.5-flash-lite"

    private static var ai: FirebaseAI { FirebaseAI.firebaseAI(backend: .googleAI()) }

    private static func model(for route: AIRoute) -> any LanguageModelProvider {
        let device = FirebaseAI.SystemLanguageModel.default
        guard route.allowsCloud else { return device }
        let cloud = ai.geminiModel(name: cloudModelName)
        switch route {
        case .quizGrade: return .hybridModel(primary: cloud, secondary: device)
        default: return .hybridModel(primary: device, secondary: cloud)
        }
    }

    static var onDeviceAvailable: Bool { FirebaseAI.SystemLanguageModel.default.isAvailable }

    static func respond(_ route: AIRoute, to prompt: String, instructions: String? = nil) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw RouterError.firebaseNotConfigured }
        let session = ai.generativeModelSession(model: model(for: route), instructions: instructions)
        let response = try await session.respond(to: prompt)
        let version = response.rawResponse.modelVersion
        return AIAnswer(text: response.content, source: InferenceSource(modelVersion: version), modelVersion: version)
    }

    /// On-device only, through Firebase. Routes 1 and 2 use this; route 5 uses it when the cloud call throws.
    static func respondOnDevice(to prompt: String, instructions: String? = nil) async throws -> AIAnswer {
        guard FirebaseSetup.isConfigured else { throw RouterError.firebaseNotConfigured }
        let session = ai.generativeModelSession(model: FirebaseAI.SystemLanguageModel.default, instructions: instructions)
        let response = try await session.respond(to: prompt)
        let version = response.rawResponse.modelVersion
        return AIAnswer(text: response.content, source: InferenceSource(modelVersion: version), modelVersion: version)
    }

    enum RouterError: Error { case firebaseNotConfigured }
}

/// Route 5: grade one quiz answer.
struct Grade: Equatable {
    let correct: Bool
    let why: String
    let source: InferenceSource
}

enum QuizGrader {
    static let instructions = """
    You grade a Spanish-to-English translation quiz for a beginner. \
    Reply with exactly one line: the word yes or no, a | character, then one short, kind sentence (max 20 words) \
    that explains one Spanish grammar point in the sentence. \
    Say yes when the learner's answer means the same as the expected answer. \
    Example for "Tengo hambre" answered "I am hungry": yes|Spanish uses "tener" (to have) for hunger, so "tengo hambre" is "I have hunger".
    """

    static func prompt(spanish: String, expected: String, answer: String) -> String {
        "Spanish: \(spanish)\nExpected English: \(expected)\nLearner's answer: \(answer)"
    }

    /// Cloud first (route 5 hybrid). If that throws, on-device through Firebase. If that throws too, a plain string check.
    static func grade(spanish: String, expected: String, answer: String) async -> Grade {
        let p = prompt(spanish: spanish, expected: expected, answer: answer)
        do {
            let a = try await AIRouter.respond(.quizGrade, to: p, instructions: instructions)
            print("FRIZI_GRADE source=\(a.source) model=\(a.modelVersion)")
            return parse(a.text, source: a.source, fallback: basic(expected: expected, answer: answer))
        } catch {
            print("FRIZI_GRADE cloud route failed: \(error)")
        }
        do {
            let a = try await AIRouter.respondOnDevice(to: p, instructions: instructions)
            print("FRIZI_GRADE source=\(a.source) model=\(a.modelVersion)")
            return parse(a.text, source: a.source, fallback: basic(expected: expected, answer: answer))
        } catch {
            print("FRIZI_GRADE on-device failed: \(error)")
        }
        return basic(expected: expected, answer: answer)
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

    static func basic(expected: String, answer: String) -> Grade {
        let ok = normalized(expected) == normalized(answer)
        return Grade(correct: ok, why: ok ? "That matches the meaning." : "The answer is: \(expected)", source: .basicCheck)
    }
}

#if DEBUG
/// Launch argument "-cloudProbe": one cloud-only call to Gemini, printed to the console. No retries.
enum CloudProbe {
    static func run() {
        Task {
            do {
                let ai = FirebaseAI.firebaseAI(backend: .googleAI())
                let session = ai.generativeModelSession(model: ai.geminiModel(name: AIRouter.cloudModelName), instructions: QuizGrader.instructions)
                let r = try await session.respond(to: QuizGrader.prompt(spanish: "¿Nos vemos mañana?", expected: "See you tomorrow?", answer: "See you tomorrow?"))
                let v = r.rawResponse.modelVersion
                print("FRIZI_CLOUD_PROBE=ok source=\(InferenceSource(modelVersion: v)) model=\(v) text=\(r.content)")
            } catch {
                print("FRIZI_CLOUD_PROBE=failed \(error)")
            }
        }
    }
}
#endif
