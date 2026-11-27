import XCTest
@testable import HybridLingo

/// Voice choice, clip cache and muted speech. Nothing here plays audio.
@MainActor
final class SpeakerVoiceTests: XCTestCase {
    private typealias V = Speaker.Voice
    private let voices = [
        V(id: "es.default", language: "es-ES", quality: 1), V(id: "es.enhanced", language: "es-ES", quality: 2),
        V(id: "mx.premium", language: "es-MX", quality: 3), V(id: "ko.default", language: "ko-KR", quality: 1),
        V(id: "ko.premium", language: "ko-KR", quality: 3), V(id: "tw.premium", language: "zh-TW", quality: 3),
        V(id: "cn.default", language: "zh-CN", quality: 1), V(id: "ja.b", language: "ja-JP", quality: 2), V(id: "ja.a", language: "ja-JP", quality: 2),
    ]
    private var accent: String?

    override func setUp() { accent = UserDefaults(suiteName: DeckStore.appGroup)?.string(forKey: "fz.spanishAccent") }
    override func tearDown() { UserDefaults(suiteName: DeckStore.appGroup)?.set(accent, forKey: "fz.spanishAccent") }

    func testBestQualityInTheExactLocale() {
        SharedFlags.spanishAccent = "es-ES"
        XCTAssertEqual(Speaker.bestVoice(Language(code: "es"), among: voices)?.id, "es.enhanced")
        SharedFlags.spanishAccent = "es-MX"
        XCTAssertEqual(Speaker.bestVoice(Language(code: "es"), among: voices)?.id, "mx.premium")
        XCTAssertEqual(Speaker.bestVoice(Language(code: "ko"), among: voices)?.id, "ko.premium")
        // A Taiwan voice never reads Simplified Chinese.
        XCTAssertEqual(Speaker.bestVoice(Language(code: "zh"), among: voices)?.id, "cn.default")
        // Same quality: the first id, so the choice does not change between launches.
        XCTAssertEqual(Speaker.bestVoice(Language(code: "ja"), among: voices)?.id, "ja.a")
    }

    func testSpanishFallsBackToTheOtherAccent() {
        SharedFlags.spanishAccent = "es-MX"
        XCTAssertEqual(Speaker.bestVoice(Language(code: "es"), among: voices.filter { $0.language != "es-MX" })?.id, "es.enhanced")
    }

    func testVoiceTipOnlyWithDefaultVoices() {
        XCTAssertTrue(Speaker.needsBetterVoice(Language(code: "zh"), among: voices))
        XCTAssertFalse(Speaker.needsBetterVoice(Language(code: "ko"), among: voices))
        XCTAssertTrue(Speaker.needsBetterVoice(Language(code: "ko"), among: []))
    }

    func testRates() {
        XCTAssertEqual(Speaker.rate(Language(code: "zh"), slow: false), 0.42)
        XCTAssertEqual(Speaker.rate(Language(code: "es"), slow: false), 0.46)
        for l in Language.all { XCTAssertEqual(Speaker.rate(l, slow: true), 0.35) }
    }

    /// The voices this simulator really has; the ids go to the log for the report.
    func testInstalledVoices() {
        for l in Language.all {
            let plan = Speaker.plan("テスト\(UUID())", l, slow: false)
            print("FRIZI_VOICE \(l.code) \(plan.label) tip=\(Speaker.needsBetterVoice(l))")
            guard case .voice(let id, let lang, _) = plan else { return XCTFail("\(l.code): expected a voice") }
            XCTAssertNotNil(id, "\(l.code): no installed voice for \(lang)")
        }
    }

    func testCachedClipComesFirst() throws {
        let lang = Language(code: "ja"), text = "テスト\(UUID())"
        let url = VoiceClips.url(text, lang)
        try FileManager.default.createDirectory(at: VoiceClips.dir, withIntermediateDirectories: true)
        try Data("RIFF".utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertEqual(Speaker.plan(text, lang, slow: false), .clip(url, rate: 1))
        XCTAssertEqual(Speaker.plan(text, lang, slow: true), .clip(url, rate: 0.7))
        XCTAssertTrue(url.path.contains(DeckStore.appGroup) || url.path.contains("clips"), url.path)
    }

    func testMutedSpeechPlansButNeverPlays() {
        let was = SharedFlags.muteSpeech
        SharedFlags.muteSpeech = true
        defer { SharedFlags.muteSpeech = was }
        Speaker.shared.speak("안녕", Language(code: "ko"), slow: true)
        XCTAssertTrue(Speaker.shared.lastRequest.hasPrefix("voice "), Speaker.shared.lastRequest)
        XCTAssertTrue(Speaker.shared.lastRequest.hasSuffix(" slow"))
        XCTAssertNil(Speaker.shared.speakingText)
    }
}
