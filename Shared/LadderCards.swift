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

// MARK: - Cards (keyboard Theme tokens; the app uses them too)

/// INTRODUCE: picture, the big word, its reading, its meaning and the speaker. No question, only Continue.
struct IntroduceCard: View {
    let item: LadderItem
    let language: Language
    let onContinue: () -> Void
    var compact = false

    private var sound: String? { language.soundLine(item.word, reading: item.reading) }
    private var parts: [(text: String, sound: String)] { item.kind == "letter" ? [] : language.syllables(item.word, reading: item.reading) }

    private func soundText(_ r: String) -> some View {
        Text(r).font(Theme.Font.rounded(compact ? 19 : 22, .heavy)).foregroundStyle(Theme.Color.iceInk)
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityIdentifier("introduce.reading")
    }

    var body: some View {
        VStack(spacing: compact ? 8 : 14) {
            Text(item.kind == "letter" ? "New sound" : "New word")
                .font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .center, spacing: 16) {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.Color.ice)
                    .overlay {
                        // A letter's picture is the letter itself, drawn large.
                        if item.kind == "letter" {
                            Text(item.word).font(Theme.Font.rounded(compact ? 40 : 54, .heavy)).foregroundStyle(Theme.Color.chili)
                                .minimumScaleFactor(0.5).padding(6)
                        } else {
                            Image(systemName: item.symbol).font(.system(size: compact ? 38 : 48, weight: .semibold)).foregroundStyle(Theme.Color.chili)
                        }
                    }
                    .frame(width: compact ? 78 : 104, height: compact ? 78 : 104)
                    .accessibilityIdentifier("introduce.picture")
                VStack(alignment: .leading, spacing: 4) {
                    // Pinyin sits above the hanzi; romanization and romaji sit under the word.
                    if language.code == "zh", let r = sound { soundText(r) }
                    HStack(spacing: 10) {
                        Text(item.word).font(Theme.Font.rounded(compact ? 34 : 48, .heavy)).foregroundStyle(Theme.Color.ink)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .accessibilityIdentifier("introduce.word")
                        SpeakButton(text: item.spoken, language: language, size: compact ? 32 : 40)
                    }
                    if language.code != "zh", let r = sound { soundText(r) }
                    if !parts.isEmpty {
                        // One chip per syllable, kana or hanzi: 내 nae · 일 il.
                        HStack(spacing: 6) {
                            ForEach(Array(parts.enumerated()), id: \.offset) { _, p in
                                HStack(spacing: 3) {
                                    Text(p.text).font(Theme.Font.rounded(compact ? 15 : 17, .heavy)).foregroundStyle(Theme.Color.ink)
                                    Text(p.sound).font(Theme.Font.rounded(compact ? 13 : 15, .bold)).foregroundStyle(Theme.Color.iceInk)
                                }
                                .padding(.horizontal, 7).frame(height: compact ? 24 : 28)
                                .background(Theme.Color.ice, in: Capsule())
                            }
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(parts.map { "\($0.text) \($0.sound)" }.joined(separator: ", "))
                        .accessibilityIdentifier("introduce.syllables")
                    }
                    Text(item.meaning).font(Theme.Font.rounded(compact ? 16 : 19, .semibold)).foregroundStyle(Theme.Color.ink)
                        .lineLimit(3).fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("introduce.meaning")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Spacer(minLength: 0)
            Button(action: onContinue) {
                Text("Continue").font(Theme.Font.rounded(17, .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background { FurPill() }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("introduce.continue")
            .padding(.bottom, compact ? 8 : 4)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.introduce")
        .onAppear { Speaker.shared.speak(item.spoken, language, slow: false) }
    }
}

/// RECOGNIZE: the word (with reading and speaker); pick its meaning out of three.
struct RecognizeCard: View {
    let item: LadderItem
    let options: [String]
    let language: Language
    let picked: String?
    let wrongPicks: Set<String>
    let onPick: (String) -> Void
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 10 : 16) {
            Text(item.kind == "letter" ? "What sound does this make?" : "What does it mean?")
                .font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                if item.kind == "letter" {
                    // The letter big in a coloured tile; its sound is the question, so no sound line here.
                    Text(item.word).font(Theme.Font.rounded(compact ? 40 : 56, .heavy)).foregroundStyle(.white)
                        .minimumScaleFactor(0.5).padding(8)
                        .frame(width: compact ? 72 : 104, height: compact ? 72 : 104)
                        .background { FurPill(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                        .accessibilityIdentifier("card.word.text")
                } else {
                    ScriptWord(word: item.word, language: language, reading: item.reading, size: compact ? 32 : 44, weight: .heavy)
                        .accessibilityIdentifier("card.word.text")
                }
                SpeakButton(text: item.spoken, language: language, size: compact ? 30 : 38)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("card.word")
            WrapLayout(spacing: 10) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                    TileView(word: o, tone: picked == o ? .right : wrongPicks.contains(o) ? .wrong : .plain)
                        .onTapGesture { onPick(o) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(o)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(TestID.option(o == item.check, i))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.recognize")
    }
}

/// RECALL: the meaning (and picture); pick the word. Tiles show the reading under the word for ko/zh/ja.
struct RecallCard: View {
    let item: LadderItem
    let options: [LadderItem]
    let language: Language
    let showReading: Bool
    let picked: String?
    let wrongPicks: Set<String>
    let onPick: (String) -> Void
    var compact = false

    var body: some View {
        VStack(spacing: compact ? 10 : 16) {
            Text(item.kind == "letter" ? "Which one makes this sound?" : "Which word is it?")
                .font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.Color.ice)
                    .overlay { Image(systemName: item.kind == "letter" ? "ear" : item.symbol).font(.system(size: 30, weight: .semibold)).foregroundStyle(Theme.Color.chili) }
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.kind == "letter" ? item.check : "“\(item.meaning)”").font(Theme.Font.rounded(compact ? 20 : 24, .heavy))
                        .foregroundStyle(Theme.Color.ink).lineLimit(3).minimumScaleFactor(0.7)
                    if item.kind == "letter" {
                        Text(item.meaning).font(Theme.Font.rounded(14, .semibold)).foregroundStyle(Theme.Color.ink2).lineLimit(2)
                    }
                }
                .accessibilityIdentifier("recall.meaning")
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("card.word")
            WrapLayout(spacing: 10) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                    // A letter's sound is the question, so letter tiles show only the letter.
                    ReadingTile(word: o.word, language: showReading && o.kind != "letter" ? language : nil, reading: o.reading,
                                tone: picked == o.word ? .right : wrongPicks.contains(o.word) ? .wrong : .plain)
                        .onTapGesture { onPick(o.word) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(o.word)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(TestID.option(o.word == item.word, i))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.recall")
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
