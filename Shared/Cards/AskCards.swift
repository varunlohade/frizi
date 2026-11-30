import SwiftUI

/// RECOGNIZE (style B): the word in its sentence (or alone), then three meaning chips. A right pick fills the
/// chip blue with a check, a wrong one shakes and fades; then a small Next appears.
struct RecognizeCard: View {
    let item: LadderItem
    let options: [String]
    let language: Language
    let picked: String?
    let wrongPicks: Set<String>
    let onPick: (String) -> Void
    var compact = false
    /// The target-language sentence the word comes from (keyboard lessons).
    var sentence: [String]? = nil
    var progress: (Int, Int)? = nil
    var onNext: (() -> Void)? = nil

    var body: some View {
        StepCard(kind: "ask", progress: progress, compact: compact) {
            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                Text(item.kind == "letter" ? "What sound does this make?" : "What does it mean?")
                    .font(Theme.Font.rounded(14, .semibold)).foregroundStyle(Theme.Color.ink2)
                HStack(spacing: 10) {
                    word
                    SpeakButton(text: item.spoken, language: language, size: compact ? 28 : 34)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("card.word")
                WrapLayout(spacing: 8) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        AnswerChip(text: o, state: picked == o ? .right : wrongPicks.contains(o) ? .wrong : .plain)
                            .onTapGesture { onPick(o) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(o)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier(TestID.option(o == item.check, i))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AskNext(shown: picked != nil, compact: compact, onNext: onNext)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.recognize")
    }

    @ViewBuilder private var word: some View {
        let size: CGFloat = compact ? 22 : 26
        if let sentence, let hit = CardText.index(of: item.word, in: sentence) {
            Text(CardText.framed(sentence, at: hit, language: language, size: size))
                .font(Theme.Font.rounded(size - 2, .medium)).foregroundStyle(Theme.Color.ink)
                .lineLimit(2).minimumScaleFactor(0.6)
                .accessibilityLabel(item.word)
                .accessibilityIdentifier("card.word.text")
        } else if item.kind == "letter" {
            // The letter alone; its sound is the question, so no sound line here.
            Text(item.word).font(Theme.Font.rounded(compact ? 40 : 52, .heavy)).foregroundStyle(Theme.Color.ink)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("card.word.text")
        } else {
            ScriptWord(word: item.word, language: language, reading: item.reading, size: compact ? 32 : 40, weight: .heavy)
                .accessibilityIdentifier("card.word.text")
        }
    }
}

/// RECALL (style B): fill the gap. The target sentence with a dashed blue blank where the word goes
/// ("___ = sushi" with no sentence); the chips hold the words, and the right one fills the blank.
struct RecallCard: View {
    let item: LadderItem
    let options: [LadderItem]
    let language: Language
    let showReading: Bool
    let picked: String?
    let wrongPicks: Set<String>
    let onPick: (String) -> Void
    var compact = false
    var sentence: [String]? = nil
    var progress: (Int, Int)? = nil
    var onNext: (() -> Void)? = nil

    var body: some View {
        StepCard(kind: "ask", progress: progress, compact: compact) {
            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                Text(item.kind == "letter" ? "Which one makes this sound?" : "Fill the gap: “\(item.meaning)”")
                    .font(Theme.Font.rounded(14, .semibold)).foregroundStyle(Theme.Color.ink2)
                    .lineLimit(2)
                    .accessibilityIdentifier("recall.meaning")
                gapLine
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("card.word")
                WrapLayout(spacing: 8) {
                    ForEach(Array(options.enumerated()), id: \.offset) { i, o in
                        // A letter's sound is the question, so letter chips show only the letter.
                        let r = showReading && o.kind != "letter" && language.showsSound(o.word) ? language.soundLine(o.word, reading: o.reading) : nil
                        AnswerChip(text: o.word, reading: r, readingAbove: language.code == "zh",
                                   state: picked == o.word ? .right : wrongPicks.contains(o.word) ? .wrong : .plain)
                            .onTapGesture { onPick(o.word) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(o.word)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier(TestID.option(o.word == item.word, i))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AskNext(shown: picked != nil, compact: compact, onNext: onNext)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.recall")
    }

    @ViewBuilder private var gapLine: some View {
        let size: CGFloat = compact ? 20 : 24
        let blank = GapBlank(filled: picked, size: size)
        if let sentence, let hit = CardText.index(of: item.word, in: sentence) {
            WrapLayout(spacing: language.usesSpaces ? 6 : 1) {
                ForEach(Array(sentence.enumerated()), id: \.offset) { i, w in
                    if i == hit { blank } else {
                        Text(w).font(Theme.Font.rounded(size, .semibold)).foregroundStyle(Theme.Color.ink)
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                blank
                Text("= \(item.check)").font(Theme.Font.rounded(size, .bold)).foregroundStyle(Theme.Color.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
            }
        }
    }
}

/// The dashed blue blank; it shows the word once the right chip is picked.
struct GapBlank: View {
    let filled: String?
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Text(filled ?? "　　")
            .font(Theme.Font.rounded(size, .heavy)).foregroundStyle(Theme.Color.chili)
            .padding(.horizontal, 10).frame(minWidth: 64, minHeight: size + 12)
            .background(filled == nil ? Color.clear : Theme.Color.ice, in: shape)
            .overlay(shape.strokeBorder(Theme.Color.chili, style: StrokeStyle(lineWidth: 1.5, dash: filled == nil ? [5, 4] : [])))
            .animation(Theme.Motion.squash, value: filled)
            .accessibilityIdentifier("recall.blank")
    }
}

/// The small Next under the chips, once the right answer is in. Keeps the "result.continue" id for the tests.
struct AskNext: View {
    let shown: Bool
    let compact: Bool
    let onNext: (() -> Void)?

    var body: some View {
        if compact { Spacer(minLength: 0) }
        if shown, let onNext {
            HStack {
                Spacer(minLength: 0)
                BlueButton(title: "Next", id: "result.continue", action: onNext)
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}
