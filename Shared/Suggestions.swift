import SwiftUI
import UIKit

/// One slot in the suggestion bar.
struct Suggestion: Equatable, Identifiable {
    enum Kind: Equatable {
        /// What the owner typed, in quotes: keeps it as it is.
        case typed
        /// A completion or a correction of the word being typed.
        case word
        /// The word as typed before autocorrect changed it: tapping puts it back.
        case revert
    }
    let text: String
    let kind: Kind
    var id: String { "\(kind)-\(text)" }
}

/// The default SuggestionEngine: Apple's UITextChecker and UILexicon (contact names, text replacements) plus Pip's
/// English word model and next-word table (Shared/Typing). One checker for the keyboard's life; the lexicon and the
/// word list load once (the word list lazily, off the main thread).
@MainActor
final class AppleSuggestionEngine: SuggestionEngine {
    private let checker = UITextChecker()
    /// What the owner types -> what goes in. Text replacements ("omw" -> "On my way!") and contact names.
    private var lexicon: [(input: String, text: String)] = []
    /// Pip's English word model, once loaded.
    private(set) var words: LanguageModel?
    private var loading = false
    private var next = NextWord()
    /// The word model when the language is English, for the touch decoder.
    var englishModel: LanguageModel? { language.hasPrefix("en") ? words : nil }

    func setLexicon(_ entries: [(input: String, text: String)]) { lexicon = entries }

    /// One word model per process: the keyboard's view controller can be made again, the model is not.
    private static var shared: LanguageModel?
    private static var sharedLoad: Task<LanguageModel?, Never>?

    /// Loads Pip's word list once per process, off the main thread (about 60,000 words, memory-mapped).
    func prepare() {
        guard words == nil, !loading else { return }
        if let m = Self.shared { words = m; return }
        loading = true
        let before = physFootprintMB()
        let bundle = Bundle(for: AppleSuggestionEngine.self)
        let load = Self.sharedLoad ?? Task.detached(priority: .utility) { LanguageModel.bundled(bundle) }
        Self.sharedLoad = load
        Task { [weak self] in
            let m = await load.value
            Self.shared = m
            self?.words = m
            lingoLog.notice("LINGO words loaded=\(m != nil, privacy: .public) count=\(m?.sorted.count ?? 0, privacy: .public) memBeforeMB=\(before, privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
        }
    }

    func nextWords(after before: String) -> [String] { language.hasPrefix("en") ? next.guesses(before) : [] }
    func learn(_ before: String) { next.learn(before) }
    /// A UITextChecker language, e.g. "en_US".
    var language = "en_US"
    /// Words the owner kept on purpose (tapped the quoted word or reverted a correction): never corrected again.
    var kept: Set<String> = []

    /// The checker language for the keyboard's input language ("en-US" -> "en_US"); English when there is no match.
    static func checkerLanguage(_ primary: String?) -> String {
        let langs = UITextChecker.availableLanguages
        if let p = primary?.replacingOccurrences(of: "-", with: "_") {
            if langs.contains(p) { return p }
            if let m = langs.first(where: { $0.hasPrefix(String(p.prefix(2))) }) { return m }
        }
        return langs.first { $0.hasPrefix("en") } ?? "en_US"
    }

    private func isMisspelled(_ word: String) -> Bool {
        let r = checker.rangeOfMisspelledWord(in: word, range: NSRange(location: 0, length: (word as NSString).length),
                                              startingAt: 0, wrap: false, language: language)
        return r.location != NSNotFound
    }

    /// Edit distance (insert, delete, replace), for "is this guess close to what was typed".
    static func distance(_ a: String, _ b: String) -> Int {
        let a = Array(a), b = Array(b)
        guard !a.isEmpty else { return b.count }
        guard !b.isEmpty else { return a.count }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var prev = row[0]
            row[0] = i
            for j in 1...b.count {
                let keep = row[j]
                row[j] = min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1))
                prev = keep
            }
        }
        return row[b.count]
    }

    private static func matchCase(_ guess: String, like typed: String) -> String {
        guard typed.first?.isUppercase == true, typed.count > 1, typed.dropFirst().allSatisfy({ !$0.isUppercase }) else { return guess }
        return guess.prefix(1).uppercased() + guess.dropFirst()
    }

    private func replacement(for word: String) -> String? {
        lexicon.first { $0.input.caseInsensitiveCompare(word) == .orderedSame && $0.input != $0.text }?.text
    }

    /// The correction for a finished word, or nil to leave it. UITextChecker gates every fix (the word must be
    /// misspelled for iOS too, so names it knows stay). With Pip's English model, the touch decoder proposes:
    /// a same-length fix is a tap slip ("tge" -> "the") and wins; an unfinished word ("ther") takes the dictionary
    /// word that extends it ("there"); else the decoder's fix stands. Without the model, the checker's guess.
    func correction(for word: String, taps: [[TouchDecoder.Candidate]]?) -> String? {
        let model = words
        guard !word.isEmpty, word.allSatisfy({ $0.isLetter || $0 == "'" || $0 == "’" }), !kept.contains(word.lowercased()) else { return nil }
        if let r = replacement(for: word) { return r }
        // English "i" on its own is "I", as on Apple's keyboard.
        if word == "i", language.hasPrefix("en") { return "I" }
        guard word.count >= 2, isMisspelled(word) else { return nil }
        let lower = word.lowercased()
        let guesses = checker.guesses(forWordRange: NSRange(location: 0, length: (word as NSString).length), in: word, language: language) ?? []
        let close = guesses.filter { Self.distance($0.lowercased(), lower) <= max(1, lower.count / 4) }
        // A missing last letter is the likeliest slip ("wil", "ther"): prefer a guess that starts with what was typed.
        let extending = close.first { $0.lowercased().hasPrefix(lower) }
        if let model, language.hasPrefix("en") {
            guard !model.contains(lower) else { return nil }
            let decoded = TouchDecoder.correctWord(lower, taps: taps, model: model)
            if let d = decoded, d.count == lower.count { return Self.matchCase(d, like: word) }
            guard let pick = extending ?? decoded else { return nil }
            return Self.matchCase(pick, like: word)
        }
        guard let best = extending ?? close.first else { return nil }
        return Self.matchCase(best, like: word)
    }

    /// Up to three slots for the word being typed: the typed word in quotes, then the best correction or completion,
    /// then the next completion. Lexicon matches (names, replacements) come before dictionary completions.
    func suggestions(for word: String, taps: [[TouchDecoder.Candidate]]?) -> [Suggestion] {
        let model = words
        guard !word.isEmpty else { return [] }
        let range = NSRange(location: 0, length: (word as NSString).length)
        let lower = word.lowercased()
        let fromLexicon = lexicon.filter { $0.input.lowercased().hasPrefix(lower) }.map(\.text)
        // Pip's model ranks completions by how common the word is; the checker adds the ones it does not know.
        let english = language.hasPrefix("en") ? model : nil
        let completions = (english?.completions(lower, limit: 3) ?? []) + (checker.completions(forPartialWordRange: range, in: word, language: language) ?? [])
        // A correction that only adds letters ("wil" -> "will") leads; else words that start with what was typed
        // ("tomo" -> "tomorrow") come before a correction that changes it ("too").
        let fix = correction(for: word, taps: taps)
        let extends = fix.map { $0.lowercased().hasPrefix(lower) } ?? false
        var picks: [String] = []
        for w in (extends ? [fix!] : []) + fromLexicon + completions.map({ Self.matchCase($0, like: word) }) + (extends ? [] : fix.map { [$0] } ?? [])
        where picks.count < 2 {
            if w.lowercased() != lower, !picks.contains(where: { $0.caseInsensitiveCompare(w) == .orderedSame }) { picks.append(w) }
        }
        return [Suggestion(text: word, kind: .typed)] + picks.map { Suggestion(text: $0, kind: .word) }
    }
}

/// The three-slot bar above the keys, as on Apple's keyboard: thin dividers, the best pick in the middle.
struct SuggestionBar: View {
    let items: [Suggestion]
    let dark: Bool
    let tap: (Suggestion) -> Void
    /// 3 on its own; 2 when the chip shares the bar (typed word and best pick).
    var slotCount = 3

    /// Apple's order: typed word (or the revert) left, best pick middle, next pick right. A lone item sits in the
    /// middle; next-word guesses fill the slots left to right.
    private var slots: [Suggestion?] {
        if items.count == 1 { return slotCount == 3 ? [nil, items[0], nil] : [items[0], nil] }
        let lead = items.first { $0.kind != .word }
        let words = items.filter { $0.kind == .word }
        let row: [Suggestion?] = lead == nil ? words.prefix(3).map { $0 } : [lead, words.first, words.dropFirst().first]
        return Array(row.prefix(slotCount))
    }

    var body: some View {
        let ink = dark ? Color.white : Color.black
        HStack(spacing: 0) {
            ForEach(Array(slots.enumerated()), id: \.offset) { i, s in
                if i > 0 { Rectangle().fill(ink.opacity(0.18)).frame(width: 1, height: 24) }
                Button { if let s { tap(s) } } label: {
                    Group {
                        if let s {
                            Text(s.kind == .typed ? "\u{201C}\(s.text)\u{201D}" : s.text)
                                .font(.system(size: slotCount == 3 ? 17 : 15, weight: i == 1 && s.kind != .typed ? .semibold : .regular))
                                .underline(s.kind == .revert)
                                .lineLimit(1).minimumScaleFactor(0.6)
                        } else {
                            Color.clear
                        }
                    }
                    .foregroundStyle(ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(s == nil)
                .accessibilityIdentifier("suggest.\(i)")
                .accessibilityLabel(s?.text ?? "")
            }
        }
        .padding(.horizontal, 6)
    }
}
