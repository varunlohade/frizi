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
