import SwiftUI

/// One thing to teach: a word, a letter, a syllable or a tone.
struct LadderItem: Equatable, Identifiable, Codable {
    var id: String { word }
    let word: String
    /// Romanization, pinyin or kana; the sound for a letter.
    let reading: String?
    /// The English meaning; for a letter, how it sounds.
    let meaning: String
    /// SF Symbol for the picture.
    let symbol: String
    /// What the speaker says (a letter speaks as a syllable, e.g. ㄱ says 가). Nil: the word itself.
    var say: String? = nil
    /// "word" or "letter".
    var kind: String = "word"
    /// A short example line in the target language, shown on the teach card when there is no typed sentence.
    var example: String? = nil

    var spoken: String { say ?? word }
    /// What RECOGNIZE asks for: the meaning of a word, the sound (reading) of a letter.
    var check: String { kind == "letter" ? (reading ?? meaning) : meaning }
}

/// The steps of the ladder. `build` and `final` belong to keyboard lessons (the phrase or sentence, then send).
enum LadderStep: Equatable {
    case introduce(LadderItem)
    case recognize(LadderItem, [String])
    case recall(LadderItem, [LadderItem])
    /// Path only (ko): hear a syllable, build it from letter tiles already taught.
    case compose(LadderItem, [String])
    /// Path only: hear the word, pick its picture (word picture keys, see `WordPictures`).
    case picture(LadderItem, [String])
    case build
    case final

    var exercise: Exercise? {
        switch self {
        case .introduce: .introduce
        case .recognize: .recognize
        case .recall, .compose: .recall
        case .picture: .recognize
        case .build: .sentence
        case .final: nil
        }
    }
    var item: LadderItem? {
        switch self {
        case .introduce(let i), .recognize(let i, _), .recall(let i, _), .compose(let i, _), .picture(let i, _): i
        default: nil
        }
    }
    /// The right answer of a check.
    var answer: String? {
        switch self {
        case .recognize(let i, _): i.check
        case .recall(let i, _), .compose(let i, _): i.word
        case .picture(let i, _): WordPictures.key(i.meaning)
        default: nil
        }
    }
}

enum Ladder {
    /// Common English meanings for wrong options when nothing better is at hand.
    static let fallbackMeanings = ["water", "house", "thank you", "goodbye", "coffee", "friend", "morning", "book", "today", "food"]

    /// The meaning and two wrong ones from the pool, shuffled.
    /// Letters never get made-up wrong sounds: only sounds already in the pool.
    static func recognizeOptions(_ item: LadderItem, pool: [String]) -> [String] {
        let low = item.check.lowercased()
        var wrong: [String] = []
        for m in pool + (item.kind == "letter" ? [] : fallbackMeanings.shuffled()) where !m.isEmpty && m.lowercased() != low && !wrong.contains(where: { $0.lowercased() == m.lowercased() }) {
            wrong.append(m)
            if wrong.count == 2 { break }
        }
        return ([item.check] + wrong).shuffled()
    }

    /// The item and two other items from the pool, shuffled.
    static func recallOptions(_ item: LadderItem, pool: [LadderItem]) -> [LadderItem] {
        var others: [LadderItem] = []
        for p in pool where p.word != item.word && !others.contains(where: { $0.word == p.word }) {
            others.append(p)
            if others.count == 2 { break }
        }
        return ([item] + others).shuffled()
    }

    /// Introduce → recognize for each item, then recall for each: never a check before its card.
    /// Items in `known` (already seen) skip the card.
    static func lesson(_ items: [LadderItem], pool: [LadderItem], known: Set<String> = []) -> [LadderStep] {
        var steps: [LadderStep] = []
        for i in items {
            if !known.contains(i.word) { steps.append(.introduce(i)) }
            let checks = (items + pool).filter { $0.kind == i.kind }.map(\.check)
            steps.append(.recognize(i, recognizeOptions(i, pool: checks.shuffled())))
        }
        // Wrong choices of the same kind: a tone or letter never stands among words.
        for i in items { steps.append(.recall(i, recallOptions(i, pool: (items + pool).filter { $0.kind == i.kind }.shuffled()))) }
        return steps
    }
}

/// A word key with its reading in small type under it (beginners read ko/zh/ja by sound).
struct ReadingTile: View {
    let word: String
    /// Nil: no pronunciation line (Spanish, or a letter whose sound is the question).
    let language: Language?
    var reading: String? = nil
    let tone: TileView.Tone

    var body: some View {
        if let language, language.showsSound(word), let sound = language.soundLine(word, reading: reading), !sound.isEmpty {
            let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
            let line = Text(sound).font(Theme.Font.rounded(14, .heavy)).opacity(tone == .right ? 0.9 : 0.8)
            VStack(spacing: 0) {
                if language.code == "zh" { line }
                Text(word).font(Theme.Font.rounded(18))
                if language.code != "zh" { line }
            }
            .padding(.vertical, 3)
            .foregroundStyle(tone == .right ? .white : tone == .wrong ? Theme.Color.berry : Theme.Color.ink)
            .padding(.horizontal, 14).frame(minHeight: 48)
            .background {
                if tone == .right { FurPill(shape: shape) } else {
                    shape.fill(tone == .wrong ? Theme.Color.wrongBar : Theme.Color.card)
                        .shadow(color: Theme.Color.cardEdge, radius: 0, y: 1.5)
                }
            }
            .opacity(tone == .ghost ? 0 : 1)
            .contentShape(Rectangle())
        } else {
            TileView(word: word, tone: tone)
        }
    }
}

// MARK: - Tap any word: its meaning, and it speaks

/// Meanings the current lesson knows (its key words); a tapped word not in here is looked up in mastery, then the deck.
private struct GlossaryKey: EnvironmentKey { static let defaultValue: [String: String] = [:] }
extension EnvironmentValues {
    var glossary: [String: String] {
        get { self[GlossaryKey.self] }
        set { self[GlossaryKey.self] = newValue }
    }
}

enum Glossary {
    static func meaning(_ word: String, _ lang: Language, lesson: [String: String]) -> String? {
        let w = Lesson.strip(word)
        if let m = lesson[w] ?? lesson[w.lowercased()] { return m }
        if let g = MasteryStore.entry(w, lang.code)?.gloss { return g }
        return DeckStore.load().first { Lesson.strip($0.es).lowercased() == w.lowercased() && ($0.lang ?? "es") == lang.code }?.en
    }
}

/// A target-language word: a tap speaks it and shows its meaning in a small bubble above it.
struct PeekWord: View {
    let text: String
    let language: Language
    let font: Font
    var reading: String? = nil
    @Environment(\.glossary) private var glossary
    @State private var meaning: String?
    @State private var shown = false

    var body: some View {
        let sound = language.showsSound(text) ? language.soundLine(Lesson.strip(text), reading: reading) : nil
        VStack(spacing: 0) {
            if language.code == "zh", let sound { Text(sound).font(Theme.Font.rounded(13, .heavy)).foregroundStyle(Theme.Color.iceInk) }
            Text(text).font(font).foregroundStyle(Theme.Color.ink)
            if language.code != "zh", let sound { Text(sound).font(Theme.Font.rounded(13, .heavy)).foregroundStyle(Theme.Color.iceInk) }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            Speaker.shared.tap(Lesson.strip(text), language)
            meaning = Glossary.meaning(text, language, lesson: glossary) ?? "not taught yet"
            withAnimation(Theme.Motion.squash) { shown = true }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2.5))
                withAnimation(.easeOut(duration: 0.2)) { shown = false }
            }
        }
        .overlay(alignment: .top) {
            if shown, let meaning {
                Text(meaning).font(Theme.Font.rounded(13, .bold)).foregroundStyle(.white)
                    .lineLimit(1).fixedSize()
                    .padding(.horizontal, 10).frame(height: 26)
                    .background(Theme.Color.chiliDeep, in: Capsule())
                    .offset(y: -30)
                    .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("peek.meaning")
                    .zIndex(10)
            }
        }
        .zIndex(shown ? 10 : 0)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("peek.\(Lesson.strip(text))")
    }
}

/// A target word with its pronunciation in English letters: under it (ko, ja), above it (zh, pinyin over the hanzi).
struct ScriptWord: View {
    let word: String
    let language: Language
    var reading: String? = nil
    var size: CGFloat = 18
    var weight: Font.Weight = .semibold

    var body: some View {
        let sound = language.showsSound(word) ? language.soundLine(word, reading: reading) : nil
        let line = sound.map {
            Text($0).font(Theme.Font.rounded(max(14, size * 0.45), .heavy)).foregroundStyle(Theme.Color.iceInk)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        VStack(alignment: .leading, spacing: 0) {
            if language.code == "zh", let line { line }
            Text(word).font(Theme.Font.rounded(size, weight)).foregroundStyle(Theme.Color.ink).lineLimit(1).minimumScaleFactor(0.5)
            if language.code != "zh", let line { line }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(sound.map { "\(word), \($0)" } ?? word)
    }
}
