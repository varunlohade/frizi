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
    }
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
}
