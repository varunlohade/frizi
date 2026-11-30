import Foundation

/// TEACH → ASK, short (it runs mid-chat): a new word gets its card, then two checks in different ways
/// (pick the meaning, then pick the word).
extension LessonFlow {
    /// Cards before the send card, at most. One missed check may come back on top of this.
    static let maxCards = 4

    /// The steps for this learner: pick the most useful word they do not know yet (a picture first, then sentence order).
    /// Beginner, or more than one unknown word: teach only that word, no build. Every word known: recall one, then the build.
    static func steps(for l: Lesson, mastery: [String: MasteryEntry]) -> (steps: [LadderStep], beginner: Bool) {
        let lang = l.language.code
        let beginner = MasteryStore.isBeginner(lang, in: mastery)
        func stage(_ w: String) -> Stage { MasteryStore.stage(w, lang, in: mastery) }
        let unknown = l.words.filter { stage($0) < .recognized }
        let unknownKeys = l.keyWords.filter { stage($0.word) < .recognized }
        let pick = unknownKeys.first { $0.symbol != "star" } ?? unknownKeys.first
        let pool = mastery.values.filter { $0.lang == lang && $0.kind == "word" }.compactMap(\.gloss)
        var steps: [LadderStep] = []
        if let k = pick {
            let item = k.item
            if stage(k.word) == .new { steps.append(.introduce(item)) }
            let others = l.keyWords.filter { $0.word != k.word }.map(\.gloss)
            steps.append(.recognize(item, Ladder.recognizeOptions(item, pool: k.wrongMeanings + others + pool.shuffled())))
            let words = recallPool(k, l, mastery)
            if !words.isEmpty { steps.append(.recall(item, Ladder.recallOptions(item, pool: words))) }
        } else if let k = l.keyWords.first(where: { mastery[MasteryStore.key($0.word, lang)]?.isDue ?? false }) ?? l.keyWords.first {
            // Nothing new to teach: recall a known word (the one due for review first).
            steps.append(.recall(k.item, Ladder.recallOptions(k.item, pool: recallPool(k, l, mastery))))
        }
        let canBuild = l.lineChecked && (unknown.isEmpty || (!beginner && unknown.count == 1 && pick.map { unknown.contains($0.word) } == true))
        steps = Array(steps.prefix(canBuild ? maxCards - 1 : maxCards))
        if canBuild { steps += [.build, .final] }
        return (steps, beginner)
    }

    /// Wrong choices for RECALL: the line's other key words, then words already seen, then the line's other words.
    /// Never a decoy the learner has not met.
    private static func recallPool(_ k: Lesson.KeyWord, _ l: Lesson, _ mastery: [String: MasteryEntry]) -> [LadderItem] {
        let lang = l.language.code
        let target = Lesson.strip(k.word).lowercased()
        let keys = l.keyWords.filter { Lesson.strip($0.word).lowercased() != target }.map(\.item)
        let seen = mastery.values.filter { $0.lang == lang && $0.kind == "word" && $0.stage >= .seen && Lesson.strip($0.word).lowercased() != target }
            .map { LadderItem(word: $0.word, reading: $0.reading ?? l.language.reading($0.word), meaning: $0.gloss ?? $0.word, symbol: "star") }
        let line = l.words.map(Lesson.strip).filter { !$0.isEmpty && $0.lowercased() != target }
            .map { LadderItem(word: $0, reading: l.language.reading($0), meaning: $0, symbol: "star") }
        return keys.shuffled() + seen.shuffled() + line.shuffled()
    }

    /// A missed check comes back once, after the last check (before the build and the send card).
    /// Never more than one card over the cap: then the steps stay as they are.
    static func requeue(_ steps: [LadderStep], card: Int) -> [LadderStep] {
        guard steps.filter({ $0 != .final }).count <= maxCards else { return steps }
        var out = steps
        let end = steps.firstIndex { $0 == .build || $0 == .final } ?? steps.count
        out.insert(steps[card], at: max(end, card + 1))
        return out
    }
}
