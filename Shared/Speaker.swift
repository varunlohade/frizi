import AVFoundation
import CryptoKit
import FirebaseAILogic
import SwiftUI

/// Saved-word clips (Gemini TTS through Firebase, made once by the app) in the App Group, so the keyboard plays them too.
enum VoiceClips {
    static var dir: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: DeckStore.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("clips", isDirectory: true)
    }

    /// clips/<lang>-<first 8 bytes of the text's SHA-256, hex>.wav
    static func url(_ text: String, _ lang: Language) -> URL {
        let hash = SHA256.hash(data: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        return dir.appendingPathComponent("\(lang.code)-\(hash).wav")
    }

    static func cached(_ text: String, _ lang: Language) -> URL? {
        let u = url(text, lang)
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }

    static let modelName = "gemini-3.8-flash-lite-tts"

    /// One Gemini TTS clip (Firebase AI Logic, free tier), saved as WAV at `url(text, lang)`. Firebase must be configured.
    @MainActor static func synthesize(_ text: String, _ lang: Language) async throws -> URL {
        let config = GenerationConfig(responseModalities: [.audio],
                                      speechConfig: SpeechConfig(voiceName: "Kore", languageCode: Speaker.voiceLanguage(lang)))
        let model = FirebaseAI.firebaseAI(backend: .googleAI()).generativeModel(modelName: modelName, generationConfig: config)
        let response = try await model.generateContent(text)
        guard let part = response.inlineDataParts.first else { throw ClipError.noAudio }
        let wav = part.data.prefix(4) == Data("RIFF".utf8) ? part.data : wavHeader(pcmBytes: part.data.count) + part.data
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let u = url(text, lang)
        try wav.write(to: u, options: .atomic)
        return u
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
}

/// Speaks a target-language word or line. A cached Gemini clip first, else the best installed Apple voice (offline).
/// Tap = normal, a second tap on the same text within 2 s or a long press = slow.
/// Audio session: `.playback` + `.spokenAudio` + `.duckOthers` in the app and the keyboard. A tap is a user request
/// (like Duolingo), so it plays even with the silent switch on; music ducks while the word plays, then comes back.
/// Tests set `SharedFlags.muteSpeech`: the plan is logged and shown, never played.
@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    static let shared = Speaker()

    @Published private(set) var speakingText: String?
    /// The last request, e.g. "clip ja-1a2b….wav normal" or "voice com.apple.voice.premium.ko-KR.Yuna slow", for tests and the log.
    @Published private(set) var lastRequest = ""

    /// Made on a tap and dropped when it finishes, so the keyboard does not keep the speech engine in memory.
    private var synth: AVSpeechSynthesizer?
    private var player: AVAudioPlayer?
    private var lastTap: (text: String, at: Date)?

    static func voiceLanguage(_ lang: Language) -> String {
        switch lang.code { case "ko": "ko-KR"; case "zh": "zh-CN"; case "ja": "ja-JP"; default: SharedFlags.spanishAccent }
    }

    /// Normal speed per language: a little under the system default (0.5), slower for Chinese tones and Japanese/Korean syllables.
    static func rate(_ lang: Language, slow: Bool) -> Float {
        if slow { return 0.35 }
        switch lang.code { case "zh": return 0.42; case "ja", "ko": return 0.45; default: return 0.46 }
    }

    /// One installed voice, reduced to what the choice needs.
    struct Voice: Equatable {
        let id: String
        let language: String
        /// 1 default, 2 enhanced, 3 premium.
        let quality: Int
    }

    nonisolated static var installed: [Voice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { !$0.voiceTraits.contains(.isNoveltyVoice) && !$0.voiceTraits.contains(.isPersonalVoice) }
            .map { Voice(id: $0.identifier, language: $0.language, quality: $0.quality.rawValue) }
    }

    /// Premium > enhanced > default, in the exact locale. Spanish falls back to the other accent; nothing else falls back.
    static func bestVoice(_ lang: Language, among voices: [Voice] = installed) -> Voice? {
        let want = voiceLanguage(lang)
        let locales = lang.code == "es" ? [want, want == "es-ES" ? "es-MX" : "es-ES"] : [want]
        for locale in locales {
            // Highest quality; on a tie the first id in alphabetical order, so the choice is stable.
            if let best = voices.filter({ $0.language == locale }).max(by: { ($0.quality, $1.id) < ($1.quality, $0.id) }) { return best }
        }
        return nil
    }

    /// True when only a default-quality voice exists for this language: Profile offers the one-time voice tip.
    static func needsBetterVoice(_ lang: Language, among voices: [Voice] = installed) -> Bool {
        (bestVoice(lang, among: voices)?.quality ?? 1) < 2
    }

    enum Plan: Equatable {
        case clip(URL, rate: Float)
        case voice(id: String?, language: String, rate: Float)

        var label: String {
            switch self {
            case .clip(let u, let r): "clip \(u.lastPathComponent) \(r < 1 ? "slow" : "normal")"
            case .voice(let id, let l, let r): "voice \(id ?? l) \(r <= 0.35 ? "slow" : "normal")"
            }
        }
    }

    /// What a tap would play, without playing it.
    static func plan(_ text: String, _ lang: Language, slow: Bool) -> Plan {
        if let clip = VoiceClips.cached(text, lang) { return .clip(clip, rate: slow ? 0.7 : 1) }
        return .voice(id: bestVoice(lang)?.id, language: voiceLanguage(lang), rate: rate(lang, slow: slow))
    }

    func tap(_ text: String, _ lang: Language) {
        let slow = lastTap.map { $0.text == text && Date().timeIntervalSince($0.at) < 2 } ?? false
        speak(text, lang, slow: slow)
    }

    func speak(_ text: String, _ lang: Language, slow: Bool) {
        lastTap = (text, Date())
        let plan = Self.plan(text, lang, slow: slow)
        lastRequest = plan.label
        // Setting the category plays nothing, so the muted test runs still prove the session works (also in the keyboard).
        var session = "ok"
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            if !SharedFlags.muteSpeech { try AVAudioSession.sharedInstance().setActive(true) }
        } catch { session = "error \(error.localizedDescription)" }
        // Loading and preparing a clip is silent too: "ready" proves it decodes where it will play.
        var clip = "none"
        if case .clip(let url, _) = plan { clip = (try? AVAudioPlayer(contentsOf: url))?.prepareToPlay() == true ? "ready" : "unreadable" }
        lingoLog.notice("LINGO speak \(plan.label, privacy: .public) session=\(session, privacy: .public) clip=\(clip, privacy: .public) muted=\(SharedFlags.muteSpeech, privacy: .public)")
        guard !SharedFlags.muteSpeech else { return }
        synth?.stopSpeaking(at: .immediate)
        player?.stop()
        synth = nil
        player = nil
        speakingText = text
        if case .clip(let url, let r) = plan, let p = try? AVAudioPlayer(contentsOf: url) {
            p.delegate = self
            p.enableRate = true
            p.rate = r
            player = p
            p.play()
            return
        }
        let u = AVSpeechUtterance(string: text)
        u.voice = Self.bestVoice(lang).flatMap { AVSpeechSynthesisVoice(identifier: $0.id) } ?? AVSpeechSynthesisVoice(language: Self.voiceLanguage(lang))
        u.rate = Self.rate(lang, slow: slow)
        let s = AVSpeechSynthesizer()
        s.delegate = self
        synth = s
        s.speak(u)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.finished() }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
    }

    nonisolated func audioPlayerDidFinishPlaying(_ p: AVAudioPlayer, successfully: Bool) {
        Task { @MainActor in self.finished() }
    }

    /// Ends the duck, so the other app's music comes back to full volume, and frees the player and the speech engine.
    private func finished() {
        speakingText = nil
        player = nil
        synth = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// The Frizi speaker button: an ice circle with a speaker that waves while speaking.
struct SpeakButton: View {
    let text: String
    let language: Language
    var size: CGFloat = 30
    @ObservedObject private var speaker = Speaker.shared

    var body: some View {
        let speaking = speaker.speakingText == text
        Image(systemName: "speaker.wave.2.fill")
            .font(.system(size: size * 0.45, weight: .bold))
            .foregroundStyle(Color(hex: 0x1F45C9))
            .symbolEffect(.variableColor.iterative, isActive: speaking)
            .frame(width: size, height: size)
            .background(Color(hex: 0xE8F0FF), in: Circle())
            .contentShape(Circle())
            .onTapGesture { speaker.tap(text, language) }
            .onLongPressGesture(minimumDuration: 0.4) { speaker.speak(text, language, slow: true) }
            .accessibilityElement()
            .accessibilityLabel("Speak \(text)")
            .accessibilityValue(speaker.lastRequest)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { speaker.tap(text, language) }
            .accessibilityIdentifier("speak")
    }
}
