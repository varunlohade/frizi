import Foundation
import UserNotifications

/// Frizi's ten reminder lines, written once a day by the Tutor agent (or the template). `nudge-ladder.json` in the
/// App Group: the app writes it, and the app and the keyboard both schedule from it.
struct NudgeLadder: Codable, Equatable {
    var written: String
    /// "agent" or "template".
    var source: String
    var language: String
    var lines: [String]
    /// The quiz slots' questions (answer buttons on the notification). Nil in older files.
    var quizzes: [NudgeQuiz]? = nil

    static let count = 10
    /// Day after the anchor, and late (the evening line) or not. One line per slot, in order.
    static let slots: [(day: Int, late: Bool)] = [(0, false), (0, true), (1, false), (1, true), (2, false), (2, true), (3, false), (4, false), (5, false), (7, false)]
    /// Slots whose line is a quiz question: tonight, day 2 and day 4.
    static let quizSlots = [1, 4, 7]

    static var url: URL { DeckStore.url.deletingLastPathComponent().appendingPathComponent("nudge-ladder.json") }

    static func load() -> NudgeLadder? {
        guard let d = try? Data(contentsOf: url), let l = try? JSONDecoder().decode(NudgeLadder.self, from: d), l.lines.count == count else { return nil }
        return l
    }

    func save() { if let d = try? JSONEncoder().encode(self) { try? d.write(to: Self.url, options: .atomic) } }

    func quiz(slot: Int) -> NudgeQuiz? { quizzes?.first { $0.slot == slot } }

    /// "yyyy-MM-dd" in the local calendar.
    static func dayKey(_ d: Date = Date(), calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Deck words in this language the learner has seen (never an unseen word), weakest first (then oldest).
    static func deck(_ language: String) -> [SavedWord] {
        MasteryStore.quizzable(DeckStore.load(), language).sorted { ($0.strength, $0.savedAt) < ($1.strength, $1.savedAt) }
    }

    /// The fallback lines. Every line teaches a word: the words go round the deck, weakest first, and the
    /// three quiz lines take words 1, 2 and 3. Teach before ask: lines 1, 3 and 6 show those words as "word = meaning".
    /// `mistake` is a recent wrong word; with an empty deck the language's "hello" is the word.
    static func templateLines(words: [(word: String, meaning: String)], mistake: (word: String, meaning: String)?, minutes: Int) -> [String] {
        func w(_ i: Int) -> String { "“\(words[i % words.count].word)”" }
        func m(_ i: Int) -> String { words[i % words.count].meaning }
        func q(_ k: Int) -> String { "“\(words[k % words.count].word)”" }
        return [
            "\(w(0)) = \(m(0)). \(minutes) minutes with me? I'll be right here.",
            "Still here. Still blue. Quick one: what's \(q(0))?",
            "You didn't type to me yesterday. Am I ugly? \(w(1)) = \(m(1)).",
            mistake.map { "You mixed up “\($0.word)” (\($0.meaning)) last time. Fix it with me?" } ?? "I practised \(w(3)) (\(m(3))) alone. It was not the same.",
            "Day two. I talk to the space bar now. What's \(q(1))?",
            "Is it my fur? \(w(2)) = \(m(2)). Text it to someone.",
            "I told \(w(6)) (\(m(6))) you'd be back. Don't make me a liar.",
            "One word. Just one. What's \(q(2))? I'll count it as love.",
            "Fine. I'll stop asking. (I won't.) \(w(8)) = \(m(8)).",
            "These aren't working. I'll stop for now. \(w(9)) = \(m(9)). Door's open.",
        ]
    }

    /// The template ladder from the real deck and the recent mistakes.
    static func template(language: String, minutes: Int, now: Date = Date()) -> NudgeLadder {
        let deck = deck(language)
        let mine = Set(deck.map(\.es))
        let mistake = ProgressStats(events: ProgressStore.load()).recentMistakes.first { mine.contains($0) }
            .flatMap { m in deck.first { $0.es == m } }.map { (word: $0.es, meaning: $0.en) }
        let hello = Language(code: language).hello.trimmingCharacters(in: .punctuationCharacters)
        let words: [(word: String, meaning: String)] = deck.isEmpty ? [(hello, "hello")] : deck.map { ($0.es, $0.en) }
        let quizzes = quizSlots.enumerated().compactMap { k, slot in quiz(slot: slot, word: words[k % words.count].word, deck: deck) }
        return NudgeLadder(written: dayKey(now), source: "template", language: language,
                           lines: templateLines(words: words, mistake: mistake, minutes: minutes), quizzes: quizzes)
    }

    /// Everyday meanings that fill the wrong answers when the deck is too small (a new learner has 1-2 words).
    static let commonMeanings = ["water", "thank you", "hello", "goodbye", "yesterday", "food", "friend", "sorry"]

    /// True when the line teaches this word: it names the word and its meaning ("みず = water").
    static func teaches(_ line: String, word: String, meaning: String) -> Bool {
        let low = line.lowercased()
        let m = NSRegularExpression.escapedPattern(for: meaning.lowercased())
        return low.contains(word.lowercased()) && low.range(of: "(?<![\\p{L}\\p{N}])\(m)(?![\\p{L}\\p{N}])", options: .regularExpression) != nil
    }

    /// The quizzes whose word no earlier line teaches.
    static func untaught(_ lines: [String], _ quizzes: [NudgeQuiz]) -> [NudgeQuiz] {
        quizzes.filter { q in !lines.prefix(q.slot).contains { teaches($0, word: q.word, meaning: q.answer) } }
    }

    /// A quiz on a deck word: its meaning and 2 other meanings (deck first, then common ones), in A-Z order.
    static func quiz(slot: Int, word: String, deck: [SavedWord]) -> NudgeQuiz? {
        guard let answer = deck.first(where: { $0.es == word })?.en else { return nil }
        var decoys: [String] = []
        for m in deck.filter({ $0.es != word }).map(\.en) + commonMeanings {
            if m.lowercased() != answer.lowercased(), !decoys.contains(where: { $0.lowercased() == m.lowercased() }) { decoys.append(m) }
            if decoys.count == 2 { break }
        }
        guard !decoys.isEmpty else { return nil }
        return NudgeQuiz(slot: slot, word: word, answer: answer, choices: (decoys + [answer]).sorted())
    }
}

/// A question in a notification: "what's this word?", answered with the buttons under it.
struct NudgeQuiz: Codable, Equatable {
    var slot: Int
    var word: String
    var answer: String
    var choices: [String]

    /// Action ids: "fz.right" for the meaning, "fz.wrong.<index>" for a decoy.
    var actionIds: [String] { choices.enumerated().map { $1 == answer ? "fz.right" : "fz.wrong.\($0)" } }
}

/// One notification to schedule: fires once, at `at`.
struct NudgeRequest: Equatable {
    let id: String
    let at: DateComponents
    let body: String
    var quiz: NudgeQuiz? = nil
    var language = "es"

    /// The notification category of a quiz slot: its own answer buttons.
    var category: String? { quiz.map { "fz.quiz.\($0.slot)" } }
}

extension NudgeLadder {
    /// The requests for this ladder. The ladder starts today, or tomorrow if the learner already practised today.
    /// The early line is at the nudge time, the late one 3 hours later (at most 9:45 pm). Slots already past are left out.
    static func plan(_ ladder: NudgeLadder, lastPractised: Date?, nudgeMinutes: Int, now: Date, calendar: Calendar = .current) -> [NudgeRequest] {
        let today = calendar.startOfDay(for: now)
        let practisedToday = lastPractised.map { calendar.isDate($0, inSameDayAs: now) } ?? false
        let anchor = practisedToday ? calendar.date(byAdding: .day, value: 1, to: today)! : today
        let late = min(nudgeMinutes + 180, 21 * 60 + 45)
        return zip(slots, ladder.lines).enumerated().compactMap { i, pair in
            let (slot, line) = pair
            let minutes = slot.late ? late : nudgeMinutes
            guard let day = calendar.date(byAdding: .day, value: slot.day, to: anchor),
                  let at = calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day), at > now else { return nil }
            return NudgeRequest(id: "fz.nudge.d\(slot.day).\(slot.late ? 1 : 0)",
                                at: calendar.dateComponents([.year, .month, .day, .hour, .minute], from: at), body: line,
                                quiz: ladder.quiz(slot: i), language: ladder.language)
        }
    }
}

/// Where the requests go: the real notification center, or a fake in tests.
protocol NudgeCenter {
    func pendingIds() async -> [String]
    /// Registers the quiz categories of these requests (and drops older quiz categories).
    func setCategories(_ requests: [NudgeRequest]) async
    func add(_ r: NudgeRequest) async
    func remove(_ ids: [String])
    /// Shows a line now: the reply to a quiz answer.
    func post(_ body: String) async
}

struct SystemNudgeCenter: NudgeCenter {
    private var center: UNUserNotificationCenter { .current() }
    func pendingIds() async -> [String] { await center.pendingNotificationRequests().map(\.identifier) }
    func setCategories(_ requests: [NudgeRequest]) async {
        let old = await center.notificationCategories().filter { !$0.identifier.hasPrefix("fz.quiz.") }
        let quiz = requests.compactMap { r -> UNNotificationCategory? in
            guard let q = r.quiz, let id = r.category else { return nil }
            let actions = zip(q.actionIds, q.choices).map { UNNotificationAction(identifier: $0, title: $1, options: []) }
            return UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [])
        }
        center.setNotificationCategories(old.union(quiz))
    }
    func add(_ r: NudgeRequest) async {
        let content = UNMutableNotificationContent()
        content.title = "Frizi"
        content.body = r.body
        if let q = r.quiz, let c = r.category {
            content.categoryIdentifier = c
            content.userInfo = ["word": q.word, "answer": q.answer, "choices": q.choices, "lang": r.language]
        }
        try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: r.at, repeats: false)))
    }
    func remove(_ ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }
    func post(_ body: String) async {
        let content = UNMutableNotificationContent()
        content.title = "Frizi"
        content.body = body
        try? await center.add(UNNotificationRequest(identifier: "fz.reply.\(UUID().uuidString.prefix(6))", content: content,
                                                    trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
    }
}

/// Puts the ladder on the notification center. Runs one at a time; the app calls it on open, and
/// `ProgressStore.append` calls it after a lesson or quiz (also in the keyboard), so today's lines go away.
enum NudgeScheduler {
    nonisolated(unsafe) static var center: NudgeCenter = SystemNudgeCenter()
    private static let lock = NSLock()
    nonisolated(unsafe) private static var queue: Task<Void, Never>?

    /// The last reschedule started; tests wait for it.
    static var last: Task<Void, Never>? { lock.withLock { queue } }

    @discardableResult
    static func reschedule() -> Task<Void, Never> {
        lock.withLock {
            let previous = queue
            let t = Task { await previous?.value; await apply(now: Date()) }
            queue = t
            return t
        }
    }

    private static func apply(now: Date) async {
        let old = await center.pendingIds().filter { $0.hasPrefix("fz.nudge") }
        if !old.isEmpty { center.remove(old) }
        guard SharedFlags.nudgesOn, let ladder = NudgeLadder.load() else { return }
        let last = ProgressStore.load().filter { $0.kind == .lessonDone || $0.kind == .quizDone }.map(\.date).max()
        let plan = NudgeLadder.plan(ladder, lastPractised: last, nudgeMinutes: SharedFlags.nudgeMinutes, now: now)
        await center.setCategories(plan)
        for r in plan { await center.add(r) }
    }
}
