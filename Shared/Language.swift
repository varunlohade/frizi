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
        case "ko":
            return Self.koreanRR(s)
        case "zh":
            return Self.latin(s)
        case "ja":
            return Self.japaneseKana(s)
        default:
            return nil
        }
    }


    // MARK: Pronunciation in English letters (script never assumed)

    /// Show the English-letter pronunciation under (zh: above) this word. Settings: All words (default) or New words only.
    func showsSound(_ word: String) -> Bool {
        guard hasReading else { return false }
        if SharedFlags.pronunciationAll { return true }
        return MasteryStore.stage(word, code) < .recognized
    }

    /// The pronunciation in English letters: Revised Romanization (ko), Hepburn romaji (ja), pinyin with tone marks (zh).
    func soundLine(_ word: String, reading given: String?) -> String? {
        guard hasReading else { return nil }
        let g = given.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        switch code {
        case "ko":
            // A word in Hangul is romanized here, the same way everywhere; a letter keeps its hand-written sound.
            return word.unicodeScalars.contains { (0xAC00...0xD7A3).contains($0.value) } ? Self.koreanRR(word) : g
        case "ja":
            return Self.latin(g ?? Self.japaneseKana(word))
        default:
            return g ?? Self.latin(word)
        }
    }

    /// The INTRODUCE breakdown: each syllable (ko), kana (ja) or hanzi (zh) with its sound. Empty for one unit or Spanish.
    func syllables(_ word: String, reading given: String?) -> [(text: String, sound: String)] {
        let w = word.trimmingCharacters(in: .whitespacesAndNewlines)
        var units: [(String, String)] = []
        switch code {
        case "ko":
            units = w.filter { ("\u{AC00}"..."\u{D7A3}").contains($0) }.map { (String($0), Self.koreanRR(String($0))) }
        case "zh":
            let chars = w.filter { $0.unicodeScalars.first.map { (0x3400...0x9FFF).contains($0.value) } ?? false }.map(String.init)
            // The lesson's pinyin, one syllable per hanzi, when it lines up; else each hanzi on its own.
            let parts = (given ?? "").split(separator: " ").map(String.init)
            units = chars.enumerated().map { i, c in (c, parts.count == chars.count ? parts[i] : Self.latin(c)) }
        case "ja":
            let isKana: (Unicode.Scalar) -> Bool = { (0x3040...0x30FF).contains($0.value) }
            let kana = w.unicodeScalars.allSatisfy(isKana) ? w
                : (given.map { $0.unicodeScalars.contains(where: isKana) } == true ? given! : Self.japaneseKana(w))
            // Small kana and ー join the one before; っ joins the one after (きょ kyo, って tte).
            var groups: [String] = []
            var carry = ""
            for ch in kana where ch != " " {
                if "ゃゅょぁぃぅぇぉャュョァィゥェォー".contains(ch), !groups.isEmpty { groups[groups.count - 1].append(ch); continue }
                if "っッ".contains(ch) { carry.append(ch); continue }
                groups.append(carry + String(ch))
                carry = ""
            }
            if !carry.isEmpty { groups.append(carry) }
            units = groups.map { ($0, Self.latin($0)) }
        default:
            return []
        }
        return units.count >= 2 ? units.map { (text: $0.0, sound: $0.1) } : []
    }

    /// Any script to Latin letters (pinyin with tone marks, kana to Hepburn romaji).
    static func latin(_ s: String) -> String {
        let m = NSMutableString(string: s)
        CFStringTransform(m, nil, kCFStringTransformToLatin, false)
        return (m as String).trimmingCharacters(in: .whitespaces)
    }

    /// Revised Romanization of Korean with the common sound rules: a final consonant moves onto a silent ㅇ
    /// (있을 isseul), ㄹ+ㄹ is ll, and k/t/p before ㄴ/ㅁ turn to ng/n/m (합니다 hamnida).
    static func koreanRR(_ s: String) -> String {
        let onset = ["g", "kk", "n", "d", "tt", "r", "m", "b", "pp", "s", "ss", "", "j", "jj", "ch", "k", "t", "p", "h"]
        let vowel = ["a", "ae", "ya", "yae", "eo", "e", "yeo", "ye", "o", "wa", "wae", "oe", "yo", "u", "wo", "we", "wi", "yu", "eu", "ui", "i"]
        let coda = ["", "k", "k", "k", "n", "n", "n", "t", "l", "k", "m", "l", "l", "l", "p", "l", "m", "p", "p", "t", "t", "ng", "t", "t", "k", "t", "p", "t"]
        // Before a silent ㅇ: what stays, and what becomes the next initial.
        let moves: [(String, String)?] = [nil, ("", "g"), ("", "kk"), ("k", "s"), ("", "n"), ("n", "j"), ("", "n"), ("", "d"), ("", "r"), ("l", "g"),
                                          ("l", "m"), ("l", "b"), ("l", "s"), ("l", "t"), ("l", "p"), ("", "r"), ("", "m"), ("", "b"), ("p", "s"),
                                          ("", "s"), ("", "ss"), nil, ("", "j"), ("", "ch"), ("", "k"), ("", "t"), ("", "p"), ("", "")]
        let scalars = Array(s.unicodeScalars)
        func parts(_ c: Unicode.Scalar) -> (Int, Int, Int)? {
            guard (0xAC00...0xD7A3).contains(c.value) else { return nil }
            let i = Int(c.value) - 0xAC00
            return (i / 588, (i % 588) / 28, i % 28)
        }
        var out = ""
        var carried: String?
        for (n, c) in scalars.enumerated() {
            guard let (l, v, t) = parts(c) else { out.unicodeScalars.append(c); carried = nil; continue }
            out += carried ?? onset[l]
            out += vowel[v]
            carried = nil
            guard t != 0 else { continue }
            if n + 1 < scalars.count, let (nl, _, _) = parts(scalars[n + 1]) {
                if nl == 11, let m = moves[t] { out += m.0; carried = m.1; continue }
                let end = coda[t]
                if nl == 5, end == "l" || end == "n" { out += "l"; carried = "l"; continue }
                if nl == 2 || nl == 6 {
                    out += ["k": "ng", "t": "n", "p": "m"][end] ?? end
                    continue
                }
                out += end
            } else {
                out += coda[t]
            }
        }
        return out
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
