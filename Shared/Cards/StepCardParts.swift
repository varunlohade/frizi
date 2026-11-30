import SwiftUI

// Style B ("your own sentence"): a white card with a small step label and Frizi's badge,
// outlined answer chips, and a small blue Next. Used by the keyboard panel and the app Path.

extension LadderStep {
    /// Recognize and recall show their own Next inside the card, so no result bar slides up.
    var asksInCard: Bool {
        switch self {
        case .recognize, .recall: true
        default: false
        }
    }
}

/// The white card: "teach 1/3" or "ask 2/3" top left, Frizi top right, then the content.
/// Compact (keyboard): the card fills the panel. Otherwise (Path): it takes its content's height, at the top.
struct StepCard<Content: View>: View {
    let kind: String
    var progress: (Int, Int)?
    var compact = false
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: compact ? 6 : 12) {
            HStack {
                Text(progress.map { "\(kind) \($0.0 + 1)/\($0.1)" } ?? kind)
                    .font(Theme.Font.rounded(13, .bold)).foregroundStyle(Theme.Color.ink2).monospacedDigit()
                    .accessibilityIdentifier("card.step")
                Spacer(minLength: 0)
                TildeBadge(size: compact ? 24 : 30, animated: false)
                    .accessibilityHidden(true)
            }
            content
        }
        .padding(compact ? 12 : 16)
        .frame(maxWidth: .infinity, maxHeight: compact ? .infinity : nil, alignment: .topLeading)
        .background(Theme.Color.card, in: shape)
        .overlay(shape.strokeBorder(Theme.Color.slot, lineWidth: 1))
        .padding(.bottom, compact ? 8 : 0)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// The one blue button. Full width on the teach card; small, right-aligned after an answer.
struct BlueButton: View {
    let title: String
    var full = false
    let id: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(Theme.Font.rounded(full ? 17 : 15, .heavy)).foregroundStyle(.white)
                .padding(.horizontal, 22)
                .frame(maxWidth: full ? .infinity : nil, minHeight: full ? 44 : 36)
                .background(Theme.Color.chili, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// An answer: outlined, rounded 8, white. Right: blue-filled with a check. Wrong: shakes once and goes muted.
struct AnswerChip: View {
    enum State { case plain, right, wrong }
    let text: String
    var reading: String? = nil
    var readingAbove = false
    let state: State

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let line = reading.map { Text($0).font(Theme.Font.rounded(13, .bold)).opacity(0.75) }
        HStack(spacing: 6) {
            if state == .right { Image(systemName: "checkmark").font(.system(size: 13, weight: .heavy)) }
            VStack(spacing: 0) {
                if readingAbove, let line { line }
                Text(text).font(Theme.Font.rounded(17, .semibold))
                if !readingAbove, let line { line }
            }
        }
        .lineLimit(1)
        .foregroundStyle(state == .right ? .white : state == .wrong ? Theme.Color.ink2 : Theme.Color.ink)
        .padding(.horizontal, 14).padding(.vertical, 4)
        .frame(minHeight: 40)
        .background(state == .right ? Theme.Color.chili : Theme.Color.card, in: shape)
        .overlay(shape.strokeBorder(state == .right ? Theme.Color.chili : Theme.Color.cardEdge.opacity(0.6), lineWidth: 1.5))
        .opacity(state == .wrong ? 0.45 : 1)
        .modifier(Shake(animatableData: state == .wrong ? 1 : 0))
        .animation(.linear(duration: 0.45), value: state == .wrong)
        .animation(Theme.Motion.squash, value: state == .right)
        .contentShape(Rectangle())
    }
}

/// The learner's own sentence with their English word in a soft mint pill: "let's get [sushi] tonight".
struct TypedLine: View {
    let text: String
    let word: String
    var compact = false

    /// The words before the match, the match, the words after. No match: all words, no pill.
    static func split(_ text: String, _ word: String) -> (before: [String], hit: String?, after: [String]) {
        let words = { (s: Substring) in s.split(separator: " ").map(String.init) }
        let tries = [word] + word.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        for t in tries where !t.isEmpty {
            if let r = text.range(of: t, options: [.caseInsensitive, .diacriticInsensitive]) {
                return (words(text[..<r.lowerBound]), String(text[r]), words(text[r.upperBound...]))
            }
        }
        return (words(text[...]), nil, [])
    }

    var body: some View {
        let parts = Self.split(text, word)
        // A long message keeps only a few words around the highlight.
        let before = parts.before.suffix(parts.hit == nil ? 14 : 6), after = parts.after.prefix(6)
        let font = Theme.Font.rounded(compact ? 15 : 17, .medium)
        WrapLayout(spacing: 4) {
            Text("You typed:").font(Theme.Font.rounded(compact ? 14 : 15, .semibold)).foregroundStyle(Theme.Color.ink2)
            if before.count < parts.before.count { Text("…").font(font).foregroundStyle(Theme.Color.ink2) }
            ForEach(Array(before.enumerated()), id: \.offset) { _, w in Text(w).font(font).foregroundStyle(Theme.Color.ink) }
            if let hit = parts.hit {
                Text(hit).font(Theme.Font.rounded(compact ? 15 : 17, .bold)).foregroundStyle(Theme.Color.ink)
                    .padding(.horizontal, 7).padding(.vertical, 1)
                    .background(Theme.Color.mint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityIdentifier("introduce.typed.word")
            }
            ForEach(Array(after.enumerated()), id: \.offset) { _, w in Text(w).font(font).foregroundStyle(Theme.Color.ink) }
            if after.count < parts.after.count { Text("…").font(font).foregroundStyle(Theme.Color.ink2) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You typed: \(text)")
        .accessibilityIdentifier("introduce.typed")
    }
}

enum CardText {
    /// Where the item's word sits in the target sentence, if it is there.
    static func index(of word: String, in sentence: [String]?) -> Int? {
        sentence?.firstIndex { Lesson.strip($0).lowercased() == Lesson.strip(word).lowercased() }
    }

    /// The target sentence with the item's word in bold blue (RECOGNIZE's sentence frame).
    static func framed(_ sentence: [String], at hit: Int, language: Language, size: CGFloat) -> AttributedString {
        var out = AttributedString()
        for (i, w) in sentence.enumerated() {
            if i > 0, language.usesSpaces { out += AttributedString(" ") }
            var run = AttributedString(w)
            if i == hit {
                run.foregroundColor = Theme.Color.chili
                run.font = Theme.Font.rounded(size, .heavy)
                run.underlineStyle = .single
            }
            out += run
        }
        return out
    }
}
