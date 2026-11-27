import Foundation
import NaturalLanguage
import UIKit

/// Plain-code checks on what a model wrote: is a word in the target language, is it spelled right, does a grade
/// agree with itself. The small on-device model gets these wrong sometimes (demo/night/ondevice/README.md).
enum OutputGuard {
    // MARK: Script and language

    private static func isHangul(_ v: UInt32) -> Bool { (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) || (0x3130...0x318F).contains(v) }
    private static func isKana(_ v: UInt32) -> Bool { (0x3040...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) || (0xFF66...0xFF9D).contains(v) }
    private static func isHan(_ v: UInt32) -> Bool { (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) || (0xF900...0xFAFF).contains(v) }
    private static func isLatin(_ s: Unicode.Scalar) -> Bool { s.properties.isAlphabetic && s.value < 0x0250 }

    /// Nil when `text` is written in `lang`; else a short reason. Script check for ko/zh/ja, recognizer and
    /// dictionary for Spanish.
    static func languageProblem(_ text: String, _ lang: Language) -> String? {
        let letters = text.unicodeScalars.filter { $0.properties.isAlphabetic }
        guard !letters.isEmpty else { return "no letters" }
        let latin = letters.filter(isLatin).count
        let hangul = letters.filter { isHangul($0.value) }.count
        let kana = letters.filter { isKana($0.value) }.count
        let han = letters.filter { isHan($0.value) }.count
        switch lang.code {
        case "ko":
            return hangul > 0 && latin + kana + han == 0 ? nil : "not written in Hangul"
        case "zh":
            return han > 0 && latin + kana + hangul == 0 ? nil : "not written in Chinese characters"
        case "ja":
            return kana + han > 0 && latin + hangul == 0 ? nil : "not written in Japanese kana or kanji"
        default:
            guard latin == letters.count else { return "not written in Latin letters" }
            let r = NLLanguageRecognizer()
            r.languageConstraints = [.spanish, .english, .french, .italian, .portuguese]
            r.processString(text)
            let h = r.languageHypotheses(withMaximum: 5)
            let es = h[.spanish] ?? 0, en = h[.english] ?? 0
            let unknown = misspelled(text, lang)
            if !unknown.isEmpty { return "not in the Spanish dictionary (\(unknown.joined(separator: ", ")))" }
            if en > 0.8, es < 0.1 { return "reads as English" }
            return nil
        }
    }

    // MARK: Spelling

    /// The spell checker's Spanish dictionary on this device, if any.
    static let spanishChecker: String? = UITextChecker.availableLanguages.first { $0 == "es" } ?? UITextChecker.availableLanguages.first { $0.hasPrefix("es") }

    /// Words of `text` that look wrong: Spanish words the dictionary does not know; for ko/zh/ja, tokens that are
    /// empty, broken or in the wrong script.
    static func misspelled(_ text: String, _ lang: Language) -> [String] {
        if lang.code == "es" {
            guard let dict = spanishChecker else { return [] }
            let checker = UITextChecker()
            let ns = text as NSString
            var out: [String] = []
            var start = 0
            while start < ns.length {
                let r = checker.rangeOfMisspelledWord(in: text, range: NSRange(location: 0, length: ns.length), startingAt: start, wrap: false, language: dict)
                guard r.location != NSNotFound else { break }
                let word = ns.substring(with: r)
                // A capitalised word inside the line is most likely a name.
                if !(r.location > 0 && word.first?.isUppercase == true) { out.append(word) }
                start = r.location + r.length
            }
            return out
        }
        if text.unicodeScalars.contains(where: { $0.value == 0xFFFD }) { return [text] }
        let tokens = lang.tokens(text)
        guard !tokens.isEmpty else { return [text] }
        return tokens.filter { t in
            t.unicodeScalars.contains { $0.properties.isAlphabetic } && languageProblem(t, lang) != nil
        }
    }

    /// The word to teach: `preferred` when it is spelled right, else the longest word that is.
    static func safeIndex(words: [String], preferred: Int?, bad: [String]) -> Int? {
        let wrong = Set(bad.map { $0.lowercased() })
        func ok(_ i: Int) -> Bool { !wrong.contains(Lesson.strip(words[i]).lowercased()) }
        if let p = preferred, words.indices.contains(p), ok(p) { return p }
        if wrong.isEmpty { return preferred }
        return words.indices.filter(ok).max { words[$0].count < words[$1].count } ?? preferred
    }

    // MARK: Tense

    /// English future by rule: "I'll", "will", "won't", "gonna", or "going to" + a verb.
    static func englishIsFuture(_ english: String) -> Bool {
        let s = english.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        if s.range(of: #"\b(will|won't|gonna|shall)\b|[a-z]'ll\b"#, options: .regularExpression) != nil { return true }
        guard let r = s.range(of: #"\bgoing to ([a-z]+)"#, options: .regularExpression) else { return false }
        let next = s[r].split(separator: " ").last.map(String.init) ?? ""
        let notVerbs: Set = ["the", "a", "an", "my", "your", "his", "her", "our", "their", "this", "that", "school", "work",
                             "bed", "church", "town"]
        return !notVerbs.contains(next)
    }

    private static let esFutureEndings = ["ré", "rás", "rá", "remos", "réis", "rán"]
    private static let esIrA: Set = ["voy", "vas", "va", "vamos", "vais", "van", "iré", "irás", "irá"]
    private static let infinitive = #"(ar|er|ir|ír)(me|te|se|lo|la|le|nos|los|las|les)?$"#

    /// Nil when the line keeps an English future; else a short reason. Spanish needs a future verb (-ré, -rás…) or
    /// ir a + infinitive. Korean, Chinese and Japanese pass with a future marker or a future time word; Japanese
    /// also passes with any non-past ending.
    static func tenseProblem(english: String, line: String, _ lang: Language) -> String? {
        guard englishIsFuture(english) else { return nil }
        switch lang.code {
        case "es":
            let w = line.lowercased().split { !$0.isLetter }.map(String.init)
            if w.contains(where: { word in word.count >= 3 && esFutureEndings.contains { word.hasSuffix($0) } }) { return nil }
            for i in w.indices.dropLast(2) where esIrA.contains(w[i]) && w[i + 1] == "a"
                && w[i + 2].range(of: infinitive, options: .regularExpression) != nil { return nil }
            return "has no future verb (like \"estaré\" or \"voy a estar\")"
        case "ko":
            if ["겠", "거예요", "거에요", "거야", "건데", "께", "내일", "모레", "다음", "이따", "나중", "곧", "주말", "오늘 밤"].contains(where: line.contains) { return nil }
            // ㄹ/을 + 게 or 거: 할게요, 갈 거예요.
            let chars = Array(line)
            for (i, c) in chars.enumerated() where hasRieul(c) {
                let rest = chars.dropFirst(i + 1).drop { $0 == " " }
                if let n = rest.first, n == "게" || n == "거" { return nil }
            }
            return "has no future ending (like 할게요 or 갈 거예요) or time word"
        case "zh":
            if ["会", "要", "将", "打算", "准备", "明天", "后天", "下周", "下个", "明年", "今晚", "待会", "一会儿", "马上"].contains(where: line.contains) { return nil }
            return "has no future word (like 会 or 要) or time word"
        case "ja":
            if ["明日", "あした", "あす", "来週", "来年", "今夜", "今晩", "あとで", "後で", "つもり", "予定", "でしょう"].contains(where: line.contains) { return nil }
            let end = line.trimmingCharacters(in: CharacterSet(charactersIn: "。！？!?.、 ").union(.whitespaces))
            if ["た", "んだ"].contains(where: end.hasSuffix) { return "ends in the past tense" }
            return nil
        default:
            return nil
        }
    }

    /// Nil when the line is long enough to carry the whole English sentence; else a short reason. Catches a reply that
    /// is only the verb or one word.
    static func meaningProblem(english: String, line: String, _ lang: Language) -> String? {
        let en = english.split { !$0.isLetter && $0 != "'" }.count
        let need: Int
        let have: Int
        switch lang.code {
        case "es": (need, have) = (max(2, en / 2), lang.tokens(line).count)
        case "ko": (need, have) = (max(1, en / 3), lang.tokens(line).count)
        default: (need, have) = (max(2, en - 1), line.unicodeScalars.filter { $0.properties.isAlphabetic }.count)
        }
        return have < need ? "is too short to say the whole sentence" : nil
    }

    /// A Hangul syllable whose final consonant is ㄹ.
    private static func hasRieul(_ c: Character) -> Bool {
        guard let v = c.unicodeScalars.first?.value, (0xAC00...0xD7A3).contains(v) else { return false }
        return (v - 0xAC00) % 28 == 8
    }

    // MARK: Grades

    /// What to do with a model's grade.
    enum GradeCheck: Equatable {
        case ok
        /// Plain code is sure: use this verdict instead.
        case corrected(correct: Bool, note: String)
        /// Something is off but code cannot tell which side is right: ask again.
        case unsure(String)
    }

    private static let wrongWords = ["wrong", "incorrect", "not correct", "isn't correct", "is not correct", "missing", "should be",
                                     "should say", "instead of", "doesn't mean", "does not mean", "not the same", "try again", "mistake"]

    private static func words(_ s: String, _ lang: Language, target: Bool) -> [String] {
        if target, lang.code != "es" { return lang.tokens(s.lowercased()) }
        return s.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { !$0.isEmpty }
    }

    /// 2 * longest common subsequence / total length, over words: 1 is the same words in the same order.
    static func similarity(_ a: [String], _ b: [String]) -> Double {
        guard !a.isEmpty || !b.isEmpty else { return 1 }
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        var row = Array(repeating: 0, count: b.count + 1)
        for x in a {
            var prev = 0
            for j in 1...b.count {
                let keep = row[j]
                row[j] = x == b[j - 1] ? prev + 1 : max(row[j], row[j - 1])
                prev = keep
            }
        }
        return 2 * Double(row[b.count]) / Double(a.count + b.count)
    }

    /// Checks a verdict against its own reason and against the expected answer. `target` is true when the
    /// learner answered in the target language (a build exercise).
    static func checkGrade(correct: Bool, why: String, expected: String, answer: String, language: Language, target: Bool) -> GradeCheck {
        let e = words(expected, language, target: target), a = words(answer, language, target: target)
        let sim = similarity(e, a)
        if sim == 1 { return correct ? .ok : .corrected(correct: true, note: "the answer matches the expected one word for word") }
        guard correct else { return .ok }
        let reason = why.lowercased()
        let saysWrong = wrongWords.first { reason.contains($0) }
        if sim < 0.5 { return .corrected(correct: false, note: "said yes, but the answer shares little with the expected one (similarity \(String(format: "%.2f", sim)))") }
        if let w = saysWrong { return .unsure("said yes, but its reason says \"\(w)\"") }
        return .ok
    }
}
