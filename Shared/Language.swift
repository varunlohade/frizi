import Foundation
import NaturalLanguage

/// The four target languages. UI chrome stays English; lessons, quiz, deck and nudges use the chosen one.
/// Tiles and readings come from Apple APIs offline (docs/CJK-NOTES.md): NLTokenizer for zh/ja/ko,
/// CFStringTransform ToLatin for pinyin and Korean romanization, CFStringTokenizer Latin transcription for Japanese.
struct Language: Equatable, Identifiable {
    let code: String
    var id: String { code }

    init(code: String?) { self.code = ["es", "ko", "zh", "ja"].contains(code ?? "") ? code! : "es" }

    static let all = [Language(code: "es"), Language(code: "ko"), Language(code: "zh"), Language(code: "ja")]

    /// The owner's current choice, shared with the keyboard through the App Group.
    static var current: Language {
        get { Language(code: UserDefaults(suiteName: DeckStore.appGroup)?.string(forKey: "fz.language")) }
        set { UserDefaults(suiteName: DeckStore.appGroup)?.set(newValue.code, forKey: "fz.language") }
    }

    var name: String {
        switch code { case "ko": "Korean"; case "zh": "Chinese"; case "ja": "Japanese"; default: "Spanish" }
    }
    /// The language's own name, shown under the English one.
    var nativeName: String {
        switch code { case "ko": "한국어"; case "zh": "中文（简体）"; case "ja": "日本語"; default: "Español" }
    }
    var hello: String {
        switch code { case "ko": "안녕!"; case "zh": "你好！"; case "ja": "こんにちは！"; default: "¡Hola!" }
    }
    /// The "I'm running late!" example in onboarding.
    var lateExample: String {
        switch code { case "ko": "늦을 것 같아요!"; case "zh": "我要迟到了！"; case "ja": "遅れそう！"; default: "¡Llego tarde!" }
    }
    /// The grade title for a right answer, in the target language.
    var praise: String {
        switch code { case "ko": "잘했어요!"; case "zh": "太棒了！"; case "ja": "よくできました！"; default: "¡Muy bien!" }
    }
    var nl: NLLanguage {
        switch code { case "ko": .korean; case "zh": .simplifiedChinese; case "ja": .japanese; default: .spanish }
    }
    var localeLanguage: Locale.Language {
        Locale.Language(identifier: code == "zh" ? "zh-Hans" : code)
    }
    var usesSpaces: Bool { code == "es" || code == "ko" }
    var hasReading: Bool { code != "es" }

    /// Word tiles: the tokenizer's words, punctuation dropped. Spanish and Korean split on spaces.
    func tokens(_ s: String) -> [String] {
        if code == "es" {
            return s.split(separator: " ").map { $0.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }.filter { !$0.isEmpty }
        }
        let t = NLTokenizer(unit: .word)
        t.setLanguage(nl)
        t.string = s
        return t.tokens(for: s.startIndex..<s.endIndex).map { String(s[$0]) }
            .map { $0.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces)) }.filter { !$0.isEmpty }
    }

    /// The reading line: pinyin (zh), hiragana (ja) or romanization (ko). Nil for Spanish.
    func reading(_ s: String) -> String? {
        switch code {
        case "zh", "ko":
            let m = NSMutableString(string: s)
            CFStringTransform(m, nil, kCFStringTransformToLatin, false)
            return (m as String).trimmingCharacters(in: .whitespaces)
        case "ja":
            return Self.japaneseKana(s)
        default:
            return nil
        }
    }

    /// Hiragana for each Japanese word, joined with spaces. A default; the model may correct the taught word.
    static func japaneseKana(_ s: String) -> String {
        var out: [String] = []
        let ns = s as NSString
        let tok = CFStringTokenizerCreate(nil, s as CFString, CFRangeMake(0, ns.length), kCFStringTokenizerUnitWord, Locale(identifier: "ja") as CFLocale)
        while CFStringTokenizerAdvanceToNextToken(tok) != [] {
            let r = CFStringTokenizerGetCurrentTokenRange(tok)
            let word = ns.substring(with: NSRange(location: r.location, length: r.length))
            guard let latin = CFStringTokenizerCopyCurrentTokenAttribute(tok, kCFStringTokenizerAttributeLatinTranscription) as? String else {
                out.append(word); continue
            }
            let kana = NSMutableString(string: latin)
            CFStringTransform(kana, nil, kCFStringTransformLatinHiragana, false)
            out.append(kana as String)
        }
        return out.joined(separator: " ")
    }
}
