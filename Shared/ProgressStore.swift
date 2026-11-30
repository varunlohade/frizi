import Foundation

/// One thing the owner did. Streak, XP, accuracy, time and the charts are all computed from these.
struct ProgressEvent: Codable, Equatable {
    enum Kind: String, Codable { case answer, quizDone, wordSaved, lessonDone }
    var kind: Kind
    var date: Date
    var word: String? = nil
    var correct: Bool? = nil
    var xp: Int = 0
    var seconds: Int = 0
    /// What the learner answered (quiz answers only), for the tutor's explainMistake tool.
    var answer: String? = nil
}

/// `events.json` in the App Group, next to `deck.json`. The app and the keyboard both append to it.
enum ProgressStore {
    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("events.json") }

    static func load() -> [ProgressEvent] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return (try? d.decode([ProgressEvent].self, from: data)) ?? []
    }

    static func save(_ events: [ProgressEvent]) {
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        guard let data = try? e.encode(events) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func append(_ event: ProgressEvent) {
        save(load() + [event])
        // Practised: today's nudges go, and the ladder starts again tomorrow.
        if event.kind == .lessonDone || event.kind == .quizDone { NudgeScheduler.reschedule() }
    }
}

/// XP rules, in one place: the app writes these into the event log, and every screen reads the totals back.
enum XPRule {
    static let rightAnswer = 5
    static let quizDone = 10
}

/// The numbers Streak, Home, Progress, Profile and the quiz show, from one event log and one deck.
struct StatsSnapshot: Equatable {
    var streak = 0
    var bestStreak = 0
    var totalXP = 0
    var words = 0
    /// Percent right in the last finished quiz; nil before the first quiz.
    var accuracy: Int?
    var lastQuiz: ProgressStats.QuizSummary?
}

/// Numbers for the screens, from the event log.
struct ProgressStats {
    let events: [ProgressEvent]
    var calendar = Calendar(identifier: .iso8601)
    var now = Date()

    private func day(_ d: Date) -> Date { calendar.startOfDay(for: d) }
    private var quizDays: Set<Date> { Set(events.filter { $0.kind == .quizDone }.map { day($0.date) }) }

    var quizDoneToday: Bool { quizDays.contains(day(now)) }

    /// Consecutive days with a finished quiz, ending today (or yesterday, if today is not done yet).
    var streak: Int {
        var d = day(now)
        if !quizDays.contains(d) { d = calendar.date(byAdding: .day, value: -1, to: d)! }
        var n = 0
        while quizDays.contains(d) { n += 1; d = calendar.date(byAdding: .day, value: -1, to: d)! }
        return n
    }

    var bestStreak: Int {
        let days = quizDays.sorted()
        var best = 0, run = 0
        var prev: Date?
        for d in days {
            run = (prev.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) } == d) ? run + 1 : 1
            best = max(best, run); prev = d
        }
        return best
    }

    /// Monday-first days of this week.
    var weekDays: [Date] {
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? day(now)
        return (0..<7).map { calendar.date(byAdding: .day, value: $0, to: start)! }
    }

    func xp(on d: Date) -> Int { events.filter { day($0.date) == day(d) }.reduce(0) { $0 + $1.xp } }
    func quizDone(on d: Date) -> Bool { quizDays.contains(day(d)) }
    var weekXP: [Int] { weekDays.map { xp(on: $0) } }
    var xpThisWeek: Int { weekXP.reduce(0, +) }
    var totalXP: Int { events.reduce(0) { $0 + $1.xp } }
    var todayIndex: Int { weekDays.firstIndex { day($0) == day(now) } ?? 0 }

    var secondsToday: Int { events.filter { day($0.date) == day(now) }.reduce(0) { $0 + $1.seconds } }
    var minutesThisWeek: Int {
        let start = weekDays.first ?? day(now)
        return events.filter { $0.date >= start }.reduce(0) { $0 + $1.seconds } / 60
    }

    var accuracy: Double? {
        let answers = events.filter { $0.kind == .answer }
        guard !answers.isEmpty else { return nil }
        return Double(answers.filter { $0.correct == true }.count) / Double(answers.count)
    }

    /// Words answered wrong lately, newest first: the tutor quizzes these sooner.
    var recentMistakes: [String] {
        events.filter { $0.kind == .answer && $0.correct == false }.sorted { $0.date > $1.date }.compactMap(\.word)
    }

    var firstDay: Date? { events.map(\.date).min() }

    func snapshot(words: Int) -> StatsSnapshot {
        let quiz = lastQuiz
        return StatsSnapshot(streak: streak, bestStreak: bestStreak, totalXP: totalXP, words: words,
                             accuracy: quiz.map { Int(($0.accuracy * 100).rounded()) }, lastQuiz: quiz)
    }

    /// One finished quiz, from the events: the streak screen shows only these numbers.
    struct QuizSummary: Equatable {
        var practised = 0
        var correct = 0
        var xp = 0
        var seconds = 0
        var accuracy: Double { practised == 0 ? 0 : Double(correct) / Double(practised) }
    }

    /// The last finished quiz: the answers given that day since the quiz before it, plus its own XP and time.
    var lastQuiz: QuizSummary? {
        let sorted = events.sorted { $0.date < $1.date }
        guard let i = sorted.lastIndex(where: { $0.kind == .quizDone }) else { return nil }
        let quiz = sorted[i]
        let from = sorted[..<i].lastIndex { $0.kind == .quizDone }.map { $0 + 1 } ?? 0
        let answers = sorted[from..<i].filter { $0.kind == .answer && day($0.date) == day(quiz.date) }
        return QuizSummary(practised: answers.count, correct: answers.filter { $0.correct == true }.count,
                           xp: quiz.xp + answers.reduce(0) { $0 + $1.xp }, seconds: quiz.seconds)
    }

    struct Bar { let label: String; let xp: Int; let current: Bool; let future: Bool }

    /// Chart bars for the Progress tabs: 0 = this week by day, 1 = this month by week, 2 = the last 6 months.
    func bars(_ range: Int) -> [Bar] {
        switch range {
        case 1:
            guard let month = calendar.dateInterval(of: .month, for: now) else { return [] }
            var out: [Bar] = []
            var start = calendar.dateInterval(of: .weekOfYear, for: month.start)?.start ?? month.start
            var n = 1
            while start < month.end {
                let end = calendar.date(byAdding: .day, value: 7, to: start)!
                let xp = events.filter { $0.date >= max(start, month.start) && $0.date < min(end, month.end) }.reduce(0) { $0 + $1.xp }
                out.append(Bar(label: "W\(n)", xp: xp, current: now >= start && now < end, future: start > now))
                start = end; n += 1
            }
            return out
        case 2:
            let thisMonth = calendar.dateInterval(of: .month, for: now)?.start ?? day(now)
            let f = DateFormatter(); f.dateFormat = "MMM"
            return (0..<6).reversed().map { back in
                let start = calendar.date(byAdding: .month, value: -back, to: thisMonth)!
                let end = calendar.date(byAdding: .month, value: 1, to: start)!
                let xp = events.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.xp }
                return Bar(label: f.string(from: start), xp: xp, current: back == 0, future: false)
            }
        default:
            return weekDays.enumerated().map { i, d in
                Bar(label: ["M", "T", "W", "T", "F", "S", "S"][i], xp: xp(on: d), current: i == todayIndex, future: i > todayIndex)
            }
        }
    }
}
