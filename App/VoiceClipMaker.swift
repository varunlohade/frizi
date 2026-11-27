import FirebaseAILogic
import AVFoundation
import Foundation

/// Gemini TTS (Firebase AI Logic, Gemini Developer API free tier): one clip per saved word, made once and kept in the
/// App Group (`VoiceClips`), so the app and the keyboard play it offline. Only the saved word is sent, never the sentence.
@MainActor
enum VoiceClipMaker {
    static let modelName = "gemini-3.8-flash-lite-tts"
    private static var running = false

    /// Makes the missing clips, a few per launch (free-tier limits). Stops at the first error.
    static func fill(_ deck: [SavedWord], limit: Int = 5) async {
        guard FirebaseSetup.isConfigured, !running else { return }
        #if DEBUG
        // Test runs are muted and keep the free quota; -fzMakeClips turns clips on for a check.
        guard !SharedFlags.muteSpeech || ProcessInfo.processInfo.arguments.contains("-fzMakeClips") else { return }
        #endif
        running = true
        defer { running = false }
        let missing = deck.filter { VoiceClips.cached($0.es, Language(code: $0.lang)) == nil }.prefix(limit)
        for w in missing {
            do {
                let url = try await make(w.es, Language(code: w.lang))
                lingoLog.notice("LINGO clip saved \(url.lastPathComponent, privacy: .public) for \(w.es, privacy: .public)")
            } catch {
                lingoLog.error("LINGO clip failed for \(w.es, privacy: .public): \(String(describing: error), privacy: .public)")
                return
            }
        }
    }

    static func make(_ text: String, _ lang: Language) async throws -> URL {
        let config = GenerationConfig(responseModalities: [.audio],
                                      speechConfig: SpeechConfig(voiceName: "Kore", languageCode: Speaker.voiceLanguage(lang)))
        let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(modelName: modelName, generationConfig: config)
        let response = try await AIRouter.paced(cost: 1) { try await model.generateContent(text) }
        guard let part = response.inlineDataParts.first else { throw ClipError.noAudio }
        let wav = part.data.prefix(4) == Data("RIFF".utf8) ? part.data : wavHeader(pcmBytes: part.data.count) + part.data
        try FileManager.default.createDirectory(at: VoiceClips.dir, withIntermediateDirectories: true)
        let url = VoiceClips.url(text, lang)
        try wav.write(to: url, options: .atomic)
        return url
    }

    enum ClipError: Error { case noAudio }

    /// 16-bit mono PCM at 24 kHz (the streaming format) wrapped as WAV.
    private static func wavHeader(pcmBytes n: Int) -> Data {
        func le<T: FixedWidthInteger>(_ v: T) -> Data { withUnsafeBytes(of: v.littleEndian) { Data($0) } }
        let rate: UInt32 = 24_000
        var d = Data("RIFF".utf8) + le(UInt32(36 + n)) + Data("WAVEfmt ".utf8)
        d += le(UInt32(16)) + le(UInt16(1)) + le(UInt16(1)) + le(rate) + le(rate * 2) + le(UInt16(2)) + le(UInt16(16))
        return d + Data("data".utf8) + le(UInt32(n))
    }

    #if DEBUG
    /// -clipProbe: one clip each for es, ko, zh and ja (4 free-tier calls), then the duration (read, not played)
    /// and the plan a tap would use.
    static func probe() async {
        for (text, code) in [("mañana", "es"), ("내일", "ko"), ("公园", "zh"), ("明日", "ja")] {
            let lang = Language(code: code)
            do {
                let url = try await make(text, lang)
                let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0
                let seconds = (try? AVAudioPlayer(contentsOf: url))?.duration ?? -1
                print("FRIZI_CLIP ok \(code) \(url.lastPathComponent) bytes=\(size) seconds=\(String(format: "%.2f", seconds)) plan=\(Speaker.plan(text, lang, slow: false).label)")
            } catch {
                print("FRIZI_CLIP fail \(code) \(error)")
            }
        }
    }
    #endif
}
