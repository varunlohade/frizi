import SwiftUI

/// INTRODUCE (style B): the big word with its reading, the learner's own typed sentence with the English word
/// in a mint pill, then "sushi = すし (su-shi)", then one blue Next. Path lessons have no typed sentence:
/// they show the item's example line, if it has one, else only the meaning line.
struct IntroduceCard: View {
    let item: LadderItem
    let language: Language
    let onContinue: () -> Void
    var compact = false
    /// The English line the learner typed (keyboard lessons).
    var typed: String? = nil
    var progress: (Int, Int)? = nil

    private var sound: String? { language.soundLine(item.word, reading: item.reading) }
    private var parts: [(text: String, sound: String)] { item.kind == "letter" ? [] : language.syllables(item.word, reading: item.reading) }

    private func readingText(_ r: String) -> some View {
        Text(r).font(Theme.Font.rounded(compact ? 15 : 17, .semibold)).foregroundStyle(Theme.Color.ink2)
            .lineLimit(1).minimumScaleFactor(0.6)
            .accessibilityIdentifier("introduce.reading")
    }

    var body: some View {
        StepCard(kind: "teach", progress: progress, compact: compact) {
            VStack(alignment: .leading, spacing: compact ? 6 : 12) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        // Pinyin sits above the hanzi; romanization and romaji sit under the word.
                        if language.code == "zh", let r = sound { readingText(r) }
                        Text(item.word).font(Theme.Font.rounded(compact ? 32 : 44, .heavy)).foregroundStyle(Theme.Color.ink)
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .accessibilityIdentifier("introduce.word")
                        if language.code != "zh", let r = sound { readingText(r) }
                    }
                    SpeakButton(text: item.spoken, language: language, size: compact ? 28 : 34)
                    Spacer(minLength: 0)
                }
                if let typed, !typed.isEmpty, item.kind != "letter" {
                    TypedLine(text: typed, word: item.meaning, compact: compact)
                } else if let ex = item.example, !ex.isEmpty {
                    Text(ex).font(Theme.Font.rounded(compact ? 15 : 17, .medium)).foregroundStyle(Theme.Color.ink2)
                        .lineLimit(2).accessibilityIdentifier("introduce.example")
                }
                equation
                Spacer(minLength: 0)
                BlueButton(title: "Next", full: true, id: "introduce.continue", action: onContinue)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.introduce")
        .onAppear { Speaker.shared.speak(item.spoken, language, slow: false) }
    }

    /// "sushi = すし (su-shi)"; a letter: "ㄱ = g" and how it sounds.
    private var equation: some View {
        let size: CGFloat = compact ? 16 : 19
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            if item.kind == "letter" {
                Text("\(item.word) = \(item.check)").font(Theme.Font.rounded(size, .bold)).foregroundStyle(Theme.Color.ink)
                if item.meaning != item.check {
                    Text(item.meaning).font(Theme.Font.rounded(size - 2, .medium)).foregroundStyle(Theme.Color.ink2)
                        .accessibilityIdentifier("introduce.meaning")
                }
            } else {
                Text(item.meaning).font(Theme.Font.rounded(size, .bold)).foregroundStyle(Theme.Color.ink)
                    .accessibilityIdentifier("introduce.meaning")
                Text("=").font(Theme.Font.rounded(size, .medium)).foregroundStyle(Theme.Color.ink2)
                Text(item.word).font(Theme.Font.rounded(size, .bold)).foregroundStyle(Theme.Color.chili)
                if !parts.isEmpty {
                    // One sound per syllable, kana or hanzi: (su-shi).
                    Text("(\(parts.map(\.sound).joined(separator: "-")))").font(Theme.Font.rounded(size - 2, .medium))
                        .foregroundStyle(Theme.Color.ink2)
                        .accessibilityLabel(parts.map { "\($0.text) \($0.sound)" }.joined(separator: ", "))
                        .accessibilityIdentifier("introduce.syllables")
                }
            }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }
}
