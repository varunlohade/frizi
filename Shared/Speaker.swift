import AVFoundation
import SwiftUI

/// Speaks a target-language word or line with the system voice (offline). Tap = normal, a second tap on the
/// same text within 2 s or a long press = slow. Uses the ambient audio session, so the silent switch mutes it.
/// Tests set `SharedFlags.muteSpeech`: the request is logged and shown, never played.
@MainActor
final class Speaker: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = Speaker()

    @Published private(set) var speakingText: String?
    /// The last request, e.g. "ko-KR slow", for tests and the log.
    @Published private(set) var lastRequest = ""

    private let synth = AVSpeechSynthesizer()
    private var lastTap: (text: String, at: Date)?

    override init() {
        super.init()
        synth.delegate = self
    }

    static func voiceLanguage(_ lang: Language) -> String {
        switch lang.code { case "ko": "ko-KR"; case "zh": "zh-CN"; case "ja": "ja-JP"; default: "es-ES" }
    }

    func tap(_ text: String, _ lang: Language) {
        let slow = lastTap.map { $0.text == text && Date().timeIntervalSince($0.at) < 2 } ?? false
        speak(text, lang, slow: slow)
    }

    func speak(_ text: String, _ lang: Language, slow: Bool) {
        lastTap = (text, Date())
        let voice = Self.voiceLanguage(lang)
        lastRequest = "\(voice) \(slow ? "slow" : "normal")"
        lingoLog.notice("LINGO speak voice=\(voice, privacy: .public) slow=\(slow, privacy: .public) muted=\(SharedFlags.muteSpeech, privacy: .public)")
        guard !SharedFlags.muteSpeech else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        synth.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: voice)
        u.rate = slow ? 0.35 : AVSpeechUtteranceDefaultSpeechRate
        speakingText = text
        synth.speak(u)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {
        Task { @MainActor in self.speakingText = nil }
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
