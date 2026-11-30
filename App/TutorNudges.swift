import Foundation
import FoundationModels

/// The nudge run: once a day the Tutor agent writes Frizi's ten reminder lines with `scheduleNudges`.
extension TutorAgent {
    static let nudgeInstructions = """
    You are Frizi, a blue furry mascot who texts the learner like a clingy, funny friend. Every text teaches one thing.
    Call getDeck, getRecentMistakes and getStreak, then call scheduleNudges once with exactly 10 lines and 3 quizWords.
    Each line names one deck word, exactly as getDeck writes it, and teaches it in one of these ways:
    - the word and its meaning: "みず = water. Frizi is thirsty for you."
    - a quiz question: "What's 'mañana'? Tap to answer."
    - a recent mistake coming back: "You mixed up おちゃ and みず. Fix it with me?"
    - use it: "Try 'see you tomorrow' in your next text: hasta mañana."
    Lines 2, 5 and 8 are quiz questions; quizWords are their 3 words, in order. The app adds the answer buttons.
    Teach a word before you quiz it: an earlier line shows the word and its meaning ("みず = water").
    Line 1 teaches quizWord 1, line 3 or 4 teaches quizWord 2, line 6 or 7 teaches quizWord 3.
    Order and mood: 1 today's reminder; 2 tonight, still waiting; 3-4 next day, clingy; 5-6 day 2, dramatic;
    7 day 3, guilt trip; 8 day 4, bargaining; 9 day 5, "I'll stop asking (I won't)"; 10 day 7, calm goodbye: you'll stop for now.
    4 to 14 words a line. Use different words where you can. Lowercase texting is fine. One line may mention the streak
    if it is 2 or more. Self-pity about yourself is fine once ("am i ugly?"), and that line still names a word.
    Never insult the learner, their looks or their intelligence. Write your own lines: do not copy the examples or tool results.
    """

    private static var nudgeTask: Task<Void, Never>?

    /// Writes today's ladder for this language (once a day), then puts it on the notification center.
    /// The template ladder stays if the run fails; the next try waits 15 minutes.
    static func writeNudges(language: Language, minutes: Int) async {
        let today = NudgeLadder.dayKey()
        if let l = NudgeLadder.load(), l.source == "agent", l.written == today, l.language == language.code { return }
        if let t = nudgeTask { return await t.value }
        let failedKey = "fz.nudgeFailedAt"
        if Date().timeIntervalSince1970 - UserDefaults.standard.double(forKey: failedKey) < 15 * 60 { return }
        let t = Task {
            let tools: [any FoundationModels.Tool] = [GetDeckTool(language: language.code), GetRecentMistakesTool(language: language.code),
                                                       GetStreakTool(), ScheduleNudgesTool(language: language.code, minutes: minutes)]
            let prompt = "Write today's 10 reminder lines. The learner is learning \(language.name). Today is \(today)."
            _ = try? await run("nudge", prompt: prompt, instructions: nudgeInstructions, tools: tools)
            if let l = NudgeLadder.load(), l.source == "agent", l.written == today {
                UserDefaults.standard.removeObject(forKey: failedKey)
            } else {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: failedKey)
                TutorLog.add(TutorLogEntry(run: currentRun, tool: "note", args: "", result: "No nudge lines saved; the template lines stay. Next try in 15 minutes."))
            }
            await NudgeScheduler.reschedule().value
        }
        nudgeTask = t
        await t.value
        nudgeTask = nil
    }
}

struct GetStreakTool: FoundationModels.Tool {
    let name = "getStreak"
    let description = "Returns the learner's streak (days in a row with a finished quiz), best streak and days since the last practice."
    @Generable struct Arguments {}
    func call(arguments: Arguments) async throws -> String {
        let events = ProgressStore.load()
        let stats = ProgressStats(events: events)
        let last = events.filter { $0.kind == .lessonDone || $0.kind == .quizDone }.map(\.date).max()
        let since = last.map { Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: $0), to: Calendar.current.startOfDay(for: Date())).day ?? 0 }
        let out = "streak \(stats.streak), best \(stats.bestStreak), " + (since.map { "days since last practice \($0)" } ?? "never practised")
        return await TutorAgent.log(name, "", out)
    }
}

struct ScheduleNudgesTool: FoundationModels.Tool {
    let language: String
    let minutes: Int
    let name = "scheduleNudges"
    let description = "Saves and schedules the 10 reminder lines, in ladder order (line 1 today, line 10 on day 7). Lines 2, 5 and 8 are quiz questions on the 3 quizWords; an earlier line must teach each quiz word as word = meaning."
    @Generable struct Arguments {
        @Guide(description: "Exactly 10 lines, 4 to 14 words each, each naming a deck word", .count(10)) var lines: [String]
        @Guide(description: "The wordIds from getDeck that lines 2, 5 and 8 ask about, in order", .count(3)) var quizWords: [String]
    }

    /// "you … ugly" only within one sentence: "You didn't type. Am I ugly?" is Frizi's self-pity, not an insult.
    static let banned = try! NSRegularExpression(pattern: #"\b(stupid|dumb|lazy|fat|loser|idiot|hate you)\b|\byou\b[^.?!]*\bugly\b"#, options: .caseInsensitive)

    /// Each line that is empty, under 4 or over 14 words (a bare word teaches nothing), unkind, names no deck word, repeats a line or is a second "ugly" line becomes
    /// the template line in its place. A quiz slot keeps the agent's line only if it names its quiz word and that word can be quizzed.
    /// Teach before ask: a quiz word that no earlier line teaches gets a "word = meaning" line in the slot before its quiz.
    static func filter(_ lines: [String], quizWords: [String], deck: [SavedWord], fallback: NudgeLadder) -> (lines: [String], quizzes: [NudgeQuiz], swapped: [String]) {
        var out: [String] = [], quizzes: [NudgeQuiz] = [], swapped: [String] = []
        var ugly = false
        for (i, raw) in lines.prefix(NudgeLadder.count).enumerated() {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            let low = line.lowercased()
            let words = line.split(whereSeparator: \.isWhitespace).count
            var quiz: NudgeQuiz?
            if let k = NudgeLadder.quizSlots.firstIndex(of: i), k < quizWords.count, low.contains(quizWords[k].lowercased()) {
                quiz = NudgeLadder.quiz(slot: i, word: quizWords[k], deck: deck)
            }
            let why: String? = line.isEmpty ? "empty" : words > 14 || words < 4 ? "\(words) words"
                : banned.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)) != nil ? "unkind"
                : !deck.contains(where: { low.contains($0.es.lowercased()) }) ? "no deck word"
                : out.contains(where: { $0.lowercased() == low }) ? "repeat"
                : ugly && low.contains("ugly") ? "second ugly"
                : NudgeLadder.quizSlots.contains(i) && quiz == nil ? "quiz word"
                : !NudgeLadder.quizSlots.contains(i) && low.contains("tap to answer") ? "no answer buttons here" : nil
            if let why {
                swapped.append("line \(i + 1) (\(why))")
                out.append(fallback.lines[i])
                if let q = fallback.quiz(slot: i) { quizzes.append(q) }
            } else {
                out.append(line)
                if let quiz { quizzes.append(quiz) }
            }
            ugly = ugly || out[i].lowercased().contains("ugly")
        }
        for q in quizzes where !NudgeLadder.untaught(out, [q]).isEmpty {
            out[q.slot - 1] = "“\(q.word)” = \(q.answer). I'll ask you soon."
            swapped.append("line \(q.slot) (teach \(q.word))")
        }
        return (out, quizzes, swapped)
    }

    func call(arguments: Arguments) async throws -> String {
        let args = arguments.lines.enumerated().map { "\($0 + 1). \($1)" }.joined(separator: " | ") + " quizWords=\(arguments.quizWords.joined(separator: ","))"
        guard arguments.lines.count == NudgeLadder.count else {
            return await TutorAgent.reject(name, args, "\(arguments.lines.count) lines, not \(NudgeLadder.count)",
                                           fix: "Call scheduleNudges again with exactly \(NudgeLadder.count) lines.")
        }
        let fallback = NudgeLadder.template(language: language, minutes: minutes)
        let (lines, quizzes, swapped) = Self.filter(arguments.lines, quizWords: arguments.quizWords, deck: NudgeLadder.deck(language), fallback: fallback)
        NudgeLadder(written: NudgeLadder.dayKey(), source: "agent", language: language, lines: lines, quizzes: quizzes).save()
        await NudgeScheduler.reschedule().value
        return await TutorAgent.log(name, args, "Scheduled 10 lines." + (swapped.isEmpty ? "" : " Swapped for the template: \(swapped.joined(separator: ", "))."))
    }
}
