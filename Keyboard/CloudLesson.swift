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

    /// On-device prompt: one JSON reply, one key word (the small model does best with one).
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

    /// Cloud prompt: the whole lesson in one structured reply (the schema below holds the shape).
    static func cloudInstructions(_ lang: Language) -> String {
        """
        You teach \(lang.name) to an English speaker. Translate the sentence into natural, casual \(lang.name). \
        Then pick the 2 or 3 most useful words of your translation to teach, in sentence order (nouns, verbs, adverbs, \
        time words; never articles or particles). Each "word" is copied exactly from "translation". \
        "gloss" is what the word means IN THIS SENTENCE, in English, with person and tense (for "estaré" in "I'll be \
        there": "I'll be"), not the dictionary form. \
        "reading": pinyin for Chinese, hiragana for Japanese, romanization for Korean, empty for Spanish. \
        "picture": the key from this list that fits the word best: \(LessonPictures.keys.joined(separator: ", ")). \
        "wrong": two short English meanings that sound plausible but are wrong for this word. \
        "decoys": three \(lang.name) words that do not fit the sentence, for word tiles.
        """
    }

    static var cloudSchema: Schema {
        let word = Schema.object(properties: [
            "word": .string(), "gloss": .string(), "reading": .string(),
            "picture": .string(), "wrong": .array(items: .string(), minItems: 2, maxItems: 2),
        ], propertyOrdering: ["word", "gloss", "reading", "picture", "wrong"])
        return .object(properties: [
            "translation": .string(), "words": .array(items: word, minItems: 1, maxItems: 3),
            "decoys": .array(items: .string(), minItems: 3, maxItems: 3),
        ], propertyOrdering: ["translation", "words", "decoys"])
    }

    private struct Reply: Decodable {
        struct Word: Decodable {
            let word: String
            let gloss: String?
            let reading: String?
            let picture: String?
            let wrong: [String]?
        }
        let translation: String
        let word: String?
        let gloss: String?
        let reading: String?
        let picture: String?
        let decoys: [String]?
        let words: [Word]?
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

    private static var warming = false

    /// Keyboard appeared on a cloud-path phone with Full Access and consent: start Firebase and fetch the App Check
    /// token now, so the first tap only waits for Gemini. Sends no text: the token request carries only the device proof.
    static func warmUp() {
        guard !warming else { return }
        warming = true
        Task { @MainActor in
            let t0 = Date()
            do {
                try configure()
                _ = try await AppCheck.appCheck().token(forcingRefresh: false)
                lingoLog.notice("LINGO warm-up ok ms=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public)")
            } catch {
                warming = false
                lingoLog.error("LINGO warm-up failed error=\(String(describing: error), privacy: .public)")
            }
        }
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
        let lang = Language.current
        let note = strict ? " Check the spelling of every \(lang.name) word, and write only \(lang.name) in \"translation\" and \"word\"." : ""
        let version: String
        var text: String
        if onDevice {
            let session = ai.generativeModelSession(model: FirebaseAI.SystemLanguageModel.default, instructions: instructions(lang) + note)
            let response = try await session.respond(to: "Sentence: \(sentence)")
            version = response.rawResponse.modelVersion
            text = response.content
        } else {
            // One structured Gemini call for the whole lesson, streamed; minimal thinking for speed.
            let config = GenerationConfig(responseMIMEType: "application/json", responseSchema: cloudSchema,
                                          thinkingConfig: ThinkingConfig(thinkingLevel: .minimal))
            let model = ai.generativeModel(modelName: modelName, generationConfig: config,
                                           systemInstruction: ModelContent(role: "system", parts: cloudInstructions(lang) + note))
            var v = ""
            var firstMs: Int?, lineMs: Int?
            text = ""
            for try await chunk in try model.generateContentStream("Sentence: \(sentence)") {
                if firstMs == nil { firstMs = Int(Date().timeIntervalSince(t0) * 1000) }
                text += chunk.text ?? ""
                v = chunk.modelVersion
                if lineMs == nil, text.range(of: #""translation"\s*:\s*"(?:[^"\\]|\\.)*""#, options: .regularExpression) != nil {
                    lineMs = Int(Date().timeIntervalSince(t0) * 1000)
                }
            }
            version = v
            lingoLog.notice("LINGO cloud stream firstChunkMs=\(firstMs ?? -1, privacy: .public) translationMs=\(lineMs ?? -1, privacy: .public) doneMs=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public)")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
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
        let keys = (reply.words ?? []).map { w in
            Lesson.KeyInput(word: w.word, gloss: w.gloss ?? "", reading: w.reading, picture: w.picture, wrongMeanings: w.wrong ?? [])
        }
        let first = reply.word ?? reply.words?.first?.word
        let picked = first.flatMap { w in words.firstIndex { $0.lowercased() == Lesson.strip(w).lowercased() } }
        let index = OutputGuard.safeIndex(words: words, preferred: picked, bad: bad)
        let source: LessonSource = version.hasPrefix("apple-foundation-models") ? .onDevice : .cloud
        let reading = (reply.reading ?? reply.words?.first?.reading).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        let same = index == picked
        let badSet = Set(bad.map { $0.lowercased() })
        let lesson = Lesson(english: sentence, spanish: spanish, index: index, gloss: same ? (reply.gloss ?? reply.words?.first?.gloss) : nil,
                            picture: reply.picture ?? reply.words?.first?.picture, source: source, language: lang,
                            wordReading: same ? reading : nil, decoys: reply.decoys ?? [],
                            keys: keys.filter { !badSet.contains(Lesson.strip($0.word).lowercased()) })
        lingoLog.notice("LINGO lesson engine=firebase-\(onDevice ? "ondevice" : "cloud", privacy: .public) model=\(version, privacy: .public) totalMs=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public) memBeforeMB=\(before, privacy: .public) memMB=\(physFootprintMB(), privacy: .public) lang=\(lang.code, privacy: .public) line=\(spanish, privacy: .public) keys=\(lesson.keyWords.map(\.word).joined(separator: ","), privacy: .public) gloss=\(lesson.gloss, privacy: .public) symbol=\(lesson.symbol, privacy: .public)")
        return lesson
    }

    /// Gemini TTS for the key words and the line, all at once, into the App Group clip cache. Runs only after the
    /// owner tapped for a cloud lesson; a tap before a clip is ready plays the Apple voice. Muted tests skip it.
    static func makeClips(for l: Lesson) {
        guard !SharedFlags.muteSpeech || SharedFlags.debugMakeClips else { return }
        let lang = l.language
        let texts = Array(Set(l.keyWords.map(\.word) + [l.spanish])).filter { VoiceClips.cached($0, lang) == nil }
        guard !texts.isEmpty else { return }
        let t0 = Date()
        Task {
            let made = await withTaskGroup(of: Bool.self) { g in
                for text in texts {
                    g.addTask {
                        do {
                            let u = try await VoiceClips.synthesize(text, lang)
                            lingoLog.notice("LINGO clip ready \(u.lastPathComponent, privacy: .public) ms=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public)")
                            return true
                        } catch {
                            lingoLog.error("LINGO clip failed error=\(String(describing: error), privacy: .public)")
                            return false
                        }
                    }
                }
                return await g.reduce(0) { $0 + ($1 ? 1 : 0) }
            }
            lingoLog.notice("LINGO clips done made=\(made, privacy: .public)/\(texts.count, privacy: .public) ms=\(Int(Date().timeIntervalSince(t0) * 1000), privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
        }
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
