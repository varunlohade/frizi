import FirebaseAILogic
import FirebaseAppCheck
import FirebaseCore
import Foundation
import FoundationModels

/// Route 1 through Firebase AI Logic, both ways:
/// - on-device: FirebaseAI.SystemLanguageModel only (Apple Intelligence), may prefetch while typing;
/// - cloud: Gemini only, after the owner taps the chip (phones without Apple Intelligence, or after an on-device failure).
/// The same lesson is built from either reply. The badge reads the reply's model, not the route asked for.
@MainActor
enum FirebaseLesson {
    static let modelName = "gemini-3.5-flash-lite"

    static func instructions(_ lang: Language) -> String {
        """
        You teach \(lang.name) to an English speaker. Translate the sentence into natural, casual \(lang.name), \
        then pick the one most useful word in your translation to teach (a noun, adverb or verb, not an article or particle). \
        Reply with JSON only, no code fence: \
        {"translation": "...", "word": "...", "gloss": "...", "reading": "...", "picture": "...", "decoys": ["...", "...", "..."]}. \
        "word" is copied exactly from "translation". \
        "gloss" is what that word means IN THIS SENTENCE, with person and tense (for "estaré" in "I'll be there": "I'll be"), \
        not the dictionary form. \
        "reading" is the word's everyday reading: pinyin for Chinese, hiragana for Japanese, romanization for Korean, \
        empty for Spanish. \
        "picture" is one of these, for the most picturable word of the whole sentence (a noun or time word, e.g. tomorrow is \
        sunrise; never a person for a verb): \(LessonPictures.keys.joined(separator: ", ")). \
        "decoys" are three \(lang.name) words of the same kind as "word" that do not fit the sentence.
        """
    }

    private struct Reply: Decodable {
        let translation: String
        let word: String?
        let gloss: String?
        let reading: String?
        let picture: String?
        let decoys: [String]?
    }

    private static var configured = false

    /// Firebase starts only on the first cloud tap, so keyboards on Apple Intelligence phones never load it.
    static func configure() throws {
        guard !configured else { return }
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else { throw CloudLessonError.notConfigured }
        #if DEBUG
        if let token = SharedFlags.appCheckDebugToken { setenv("AppCheckDebugToken", token, 1) }
        AppCheck.setAppCheckProviderFactory(AppCheckDebugProviderFactory())
        #else
        AppCheck.setAppCheckProviderFactory(KeyboardDeviceCheckFactory())
        #endif
        if FirebaseApp.app() == nil { FirebaseApp.configure() }
        configured = true
    }

    /// "Worth a lesson?" for a finished sentence. On-device only (Apple Intelligence through Firebase's
    /// SystemLanguageModel): the sentence never leaves the phone for this decision. Throws if the answer did not
    /// come from the on-device model.
    static func worthLesson(_ sentence: String) async throws -> Bool {
        try configure()
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let lang = Language.current
        let session = ai.generativeModelSession(model: FirebaseAI.SystemLanguageModel.default, instructions: """
        You decide if an English sentence someone typed is worth a tiny \(lang.name) lesson. Reply with one word: yes or no.
        Say no for: greetings or fillers only ("ok", "lol", "thanks so much"), codes, names, lists, addresses,
        numbers, links, very private or sensitive content, or text that is not English. Say yes for an everyday
        sentence with a useful word to learn.
        """)
        let t0 = Date()
        let r = try await session.respond(to: "Sentence: \(sentence)")
        let v = r.rawResponse.modelVersion
        guard v.hasPrefix("apple-foundation-models") else { throw CloudLessonError.notConfigured }
        let yes = r.content.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("yes")
        lingoLog.notice("LINGO worth=\(yes ? "yes" : "no", privacy: .public) source=on-device model=\(v, privacy: .public) ms=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public)")
        return yes
    }

    /// `strict`: the one re-ask after a lesson line failed the spelling guard.
    static func generate(_ sentence: String, onDevice: Bool, strict: Bool = false) async throws -> Lesson {
        #if DEBUG
        if !onDevice && SharedFlags.debugFailCloud { throw CloudLessonError.debugForcedFailure }
        #endif
        try configure()
        if !onDevice { try await checkAppCheck() }
        let t0 = Date()
        let before = physFootprintMB()
        let ai = FirebaseAI.firebaseAI(backend: .googleAI())
        let model: any LanguageModelProvider = onDevice ? FirebaseAI.SystemLanguageModel.default : ai.geminiModel(name: modelName)
        let lang = Language.current
        let note = strict ? " Check the spelling of every \(lang.name) word, and write only \(lang.name) in \"translation\" and \"word\"." : ""
        let session = ai.generativeModelSession(model: model, instructions: instructions(lang) + note)
        let response = try await session.respond(to: "Sentence: \(sentence)")
        let version = response.rawResponse.modelVersion
        var text = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            text = text.split(separator: "\n").dropFirst().filter { !$0.hasPrefix("```") }.joined(separator: "\n")
        }
        guard let data = text.data(using: .utf8), let reply = try? JSONDecoder().decode(Reply.self, from: data), !reply.translation.isEmpty else {
            lingoLog.error("LINGO lesson unreadable reply: \(text, privacy: .public)")
            throw CloudLessonError.unreadable
        }
        var spanish = reply.translation.trimmingCharacters(in: .whitespacesAndNewlines)
        if let last = sentence.last, !".!?".contains(last), spanish.hasSuffix(".") { spanish.removeLast() }
        let words = Lesson.words(spanish, lang)
        let bad = OutputGuard.misspelled(spanish, lang)
        if !bad.isEmpty {
            lingoLog.notice("LINGO guard spelling lang=\(lang.code, privacy: .public) line=\(spanish, privacy: .public) bad=\(bad.joined(separator: ","), privacy: .public) strict=\(strict, privacy: .public)")
            if !strict, let again = try? await generate(sentence, onDevice: onDevice, strict: true),
               OutputGuard.misspelled(again.spanish, lang).count < bad.count { return again }
        }
        let picked = reply.word.flatMap { w in words.firstIndex { $0.lowercased() == Lesson.strip(w).lowercased() } }
        let index = OutputGuard.safeIndex(words: words, preferred: picked, bad: bad)
        let source: LessonSource = version.hasPrefix("apple-foundation-models") ? .onDevice : .cloud
        let reading = reply.reading.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        let same = index == picked
        let lesson = Lesson(english: sentence, spanish: spanish, index: index, gloss: same ? reply.gloss : nil, picture: reply.picture, source: source,
                            language: lang, wordReading: same ? reading : nil, decoys: reply.decoys ?? [])
        lingoLog.notice("LINGO lesson engine=firebase-\(onDevice ? "ondevice" : "cloud", privacy: .public) model=\(version, privacy: .public) totalMs=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public) memBeforeMB=\(before, privacy: .public) memMB=\(physFootprintMB(), privacy: .public) lang=\(lang.code, privacy: .public) line=\(spanish, privacy: .public) key=\(lesson.answer, privacy: .public) gloss=\(lesson.gloss, privacy: .public) symbol=\(lesson.symbol, privacy: .public)")
        return lesson
    }

    /// Gets the App Check token first, so a DeviceCheck or App Check failure shows its own code. Without this the
    /// SDK sends a placeholder token and the failure looks like a Gemini error. The token is cached for the real call.
    private static func checkAppCheck() async throws {
        do {
            _ = try await AppCheck.appCheck().token(forcingRefresh: false)
        } catch {
            let ns = error as NSError
            lingoLog.error("LINGO App Check token failed domain=\(ns.domain, privacy: .public) code=\(ns.code, privacy: .public) error=\(String(describing: error), privacy: .public)")
            throw CloudLessonError.appCheck(ns.code)
        }
    }

    enum CloudLessonError: ReasonCoded {
        case notConfigured, unreadable, debugForcedFailure, appCheck(Int)
        var reasonCode: String {
            switch self {
            case .notConfigured: "Firebase not set up"
            case .unreadable: "Gemini reply unreadable"
            case .debugForcedFailure: "debug: forced failure"
            case .appCheck(let code): "App Check failed: \(code)"
            }
        }
    }
}

/// The keyboard's first on-device engine: Apple Intelligence through Firebase AI Logic's SystemLanguageModel.
/// Throws if the reply did not come from the on-device model.
struct FirebaseOnDeviceAsker: OnDeviceAsker {
    let engine = "firebase-ondevice"
    func ask<T: Generable>(_ instructions: String, _ prompt: String, _ type: T.Type) async throws -> T {
        #if DEBUG
        if SharedFlags.debugFailFirebaseOnDevice { throw FirebaseLesson.CloudLessonError.debugForcedFailure }
        #endif
        let ai = try await MainActor.run { () throws -> FirebaseAI in
            try FirebaseLesson.configure()
            return FirebaseAI.firebaseAI(backend: .googleAI())
        }
        let session = ai.generativeModelSession(model: FirebaseAI.SystemLanguageModel.default, instructions: instructions)
        let r = try await session.respond(to: prompt, generating: T.self, options: FoundationModels.GenerationOptions(temperature: 0))
        guard r.rawResponse.modelVersion.hasPrefix("apple-foundation-models") else { throw FirebaseLesson.CloudLessonError.notConfigured }
        return r.content
    }
}

#if !DEBUG
/// Keyboard extensions cannot use App Attest (Apple does not allow it there),
/// so the keyboard proves itself with DeviceCheck. The main app keeps App Attest.
private final class KeyboardDeviceCheckFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? { DeviceCheckProvider(app: app) }
}
#endif
