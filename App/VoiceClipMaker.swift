import AVFoundation
import Foundation

/// Gemini TTS (Firebase AI Logic, Gemini Developer API free tier): one clip per saved word, made once and kept in the
/// App Group (`VoiceClips`), so the app and the keyboard play it offline. Only the saved word is sent, never the sentence.
@MainActor
enum VoiceClipMaker {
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
        try await AIRouter.paced(cost: 1) { try await VoiceClips.synthesize(text, lang) }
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
