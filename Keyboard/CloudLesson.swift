import FirebaseAILogic
import FirebaseAppCheck
import FirebaseCore
import Foundation

/// Route 1 on phones without Apple Intelligence: after the owner taps the chip, one sentence goes to Gemini
/// through Firebase AI Logic, and the same lesson is built from the reply. No prefetch, no keystrokes.
@MainActor
enum CloudLesson {
    static let modelName = "gemini-3.5-flash-lite"

    static let instructions = """
    You teach Spanish to an English speaker. Translate the sentence into natural, casual Spanish, \
    then pick the one most useful Spanish word in your translation to teach (a noun, adverb or verb, not an article). \
    Reply with JSON only, no code fence: {"spanish": "...", "word": "...", "gloss": "...", "picture": "..."}. \
    "word" is copied exactly from "spanish". "gloss" is its English meaning in one or two words. \
    "picture" is one of: \(LessonPictures.keys.joined(separator: ", ")).
    """

    private struct Reply: Decodable { let spanish: String; let word: String?; let gloss: String?; let picture: String? }

    private static var configured = false

    /// Firebase starts only on the first cloud tap, so keyboards on Apple Intelligence phones never load it.
    private static func configure() throws {
        guard !configured else { return }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { throw CloudLessonError.notConfigured }
        #if DEBUG
        if let token = SharedFlags.appCheckDebugToken { setenv("AppCheckDebugToken", token, 1) }
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(KeyboardAppAttestFactory())
        #endif
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        configured = true
    }

    static func generate(_ sentence: String) async throws -> Lesson {
        #if DEBUG
        if SharedFlags.debugFailCloud { throw CloudLessonError.debugForcedFailure }
        #endif
        try configure()
        let t0 = Date()
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let session = ai.generativeModelSession(model: ai.geminiModel(name: modelName), instructions: instructions)
        let response = try await session.respond(to: "Sentence: \(sentence)")
        let version = response.rawResponse.modelVersion
        var text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            text = text.split(separator: "\n").dropFirst().filter { !$0.hasPrefix("```") }.joined(separator: "\n")
        }
        guard let data = text.data(using: .utf8), let reply = try? JSONDecoder().decode(Reply.self, from: data), !reply.spanish.isEmpty else {
            lingoLog.error("LINGO cloud lesson unreadable reply: \(text, privacy: .public)")
            throw CloudLessonError.unreadable
        }
        var spanish = reply.spanish.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = sentence.last, !".!?".contains(last), spanish.hasSuffix(".") { spanish.removeLast() }
        let words = Lesson.words(spanish)
        let index = reply.word.flatMap { w in words.firstIndex { $0.lowercased() == Lesson.strip(w).lowercased() } }
        let source: LessonSource = version.hasPrefix("apple-foundation-models") ? .onDevice : .cloud
        let lesson = Lesson(english: sentence, spanish: spanish, index: index, gloss: reply.gloss, picture: reply.picture, source: source)
        lingoLog.notice("LINGO lesson engine=cloud model=\(version, privacy: .public) totalMs=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public) memMB=\(physFootprintMB(), privacy: .public) es=\(spanish, privacy: .public) key=\(lesson.answer, privacy: .public)")
        return lesson
    }

    enum CloudLessonError: Error { case notConfigured, unreadable, debugForcedFailure }
}

#if !DEBUG
private final class KeyboardAppAttestFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? { AppAttestProvider(app: app) }
}
#endif
