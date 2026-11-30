import SwiftUI
import UserNotifications

enum Level: String, CaseIterable, Identifiable {
    case new, someWords, basicChats, mostTopics
    var id: String { rawValue }
    var title: String {
        switch self {
        case .new: "I'm new to Spanish"
        case .someWords: "I know some common words"
        case .basicChats: "I can have basic chats"
        case .mostTopics: "I can talk about most topics"
        }
    }
    var short: String {
        switch self {
        case .new: "New"
        case .someWords: "Some words"
        case .basicChats: "Basic chats"
        case .mostTopics: "Most topics"
        }
    }
    var bars: Int { (Level.allCases.firstIndex(of: self) ?? 0) + 1 }
}

enum TypeTime: String, CaseIterable, Identifiable {
    case morning, lunch, evening, allDay
    var id: String { rawValue }
    var title: String { switch self { case .morning: "Morning"; case .lunch: "Lunch"; case .evening: "Evening"; case .allDay: "All day" } }
    var range: String { switch self { case .morning: "7 – 10 am"; case .lunch: "12 – 2 pm"; case .evening: "6 – 10 pm"; case .allDay: "Any time" } }
    var icon: String { switch self { case .morning: "sunrise"; case .lunch: "sun"; case .evening: "moon"; case .allDay: "chat" } }
    /// Nudge time, minutes after midnight.
    var nudge: Int { switch self { case .morning: 8 * 60 + 30; case .lunch: 12 * 60 + 30; case .evening: 20 * 60 + 30; case .allDay: 18 * 60 } }
}

/// The user's choices and progress. Persisted in UserDefaults.
@MainActor
final class AppState: ObservableObject {
    @AppStorage("fz.step") var step = 1
    @AppStorage("fz.onboarded") var onboarded = false
    @AppStorage("fz.level") private var levelRaw = Level.someWords.rawValue
    @AppStorage("fz.goal") var goalMinutes = 2
    @AppStorage("fz.typeTime") private var typeTimeRaw = TypeTime.evening.rawValue
    @AppStorage("fz.nudges") var nudgesOn = false
    @AppStorage("fz.onDeviceFirst") var onDeviceFirst = true
    /// "Try the demo": seeded words and a few days of events, clearly labelled. Off for real use.
    @AppStorage("fz.demoMode") var demoMode = false

    @Published var deck: [SavedWord] = []
    @Published private(set) var events: [ProgressEvent] = []

    var level: Level { get { Level(rawValue: levelRaw) ?? .someWords } set { levelRaw = newValue.rawValue; objectWillChange.send() } }
    /// The target language, shared with the keyboard through the App Group.
    var language: Language { get { Language.current } set { Language.current = newValue; objectWillChange.send() } }
    var typeTime: TypeTime { get { TypeTime(rawValue: typeTimeRaw) ?? .evening } set { typeTimeRaw = newValue.rawValue; objectWillChange.send() } }

    init() { reload() }

    /// Today as "yyyy-MM-dd" in the local calendar (the daily plan is valid for this day only).
    nonisolated static func dayKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Reads the deck and the event log again (the keyboard writes to both).
    func reload() {
        deck = DeckStore.load()
        events = ProgressStore.load()
        MasteryStore.migrate(deck)
    }

    func reloadDeck() { reload() }

    var stats: ProgressStats { ProgressStats(events: events) }
    /// The one source of the numbers every screen shows.
    var snapshot: StatsSnapshot { stats.snapshot(words: words.count) }

    /// The deck in the chosen language (the store keeps every language).
    var words: [SavedWord] { deck.filter { ($0.lang ?? "es") == language.code } }
    var quizDoneToday: Bool { stats.quizDoneToday }
    var streak: Int { stats.streak }

    func record(_ e: ProgressEvent) {
        ProgressStore.append(e)
        events.append(e)
    }

    /// One answer: an event, and the word's strength moves up or down.
    func recordAnswer(word: String?, correct: Bool, given: String? = nil) {
        record(ProgressEvent(kind: .answer, date: Date(), word: word, correct: correct, xp: correct ? XPRule.rightAnswer : 0, answer: given))
        if let word {
            DeckStore.update(word) { w in w.strength = max(1, min(4, w.strength + (correct ? 1 : -1))) }
            deck = DeckStore.load()
            // A quiz answer is a recall from memory: it moves the word's mastery and its next review.
            let saved = deck.first { $0.es == word }
            MasteryStore.record(word, saved?.lang ?? language.code, .recall, correct: correct, gloss: saved?.en, reading: saved?.reading)
        }
    }

    func finishQuiz(seconds: Int) {
        record(ProgressEvent(kind: .quizDone, date: Date(), xp: XPRule.quizDone, seconds: seconds))
    }

    func startDemo() {
        DemoData.seed()
        demoMode = true
        reload()
    }

    func endDemo() {
        DemoData.clear()
        demoMode = false
        reload()
    }

    var nudgeLabel: String {
        let m = typeTime.nudge
        var c = DateComponents(); c.hour = m / 60; c.minute = m % 60
        let d = Calendar.current.date(from: c) ?? Date()
        let f = DateFormatter(); f.dateFormat = "h:mm a"; f.amSymbol = "am"; f.pmSymbol = "pm"
        return f.string(from: d)
    }

    /// Asks for notification permission, schedules Frizi's ladder (template lines now), then lets the agent write today's lines.
    func turnOnNudges() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        nudgesOn = granted
        syncNudgeFlags()
        guard granted else { return }
        if let l = NudgeLadder.load(), l.written == NudgeLadder.dayKey(), l.language == language.code {} else {
            NudgeLadder.template(language: language.code, minutes: goalMinutes).save()
        }
        await NudgeScheduler.reschedule().value
        let (lang, minutes) = (language, goalMinutes)
        Task { await TutorAgent.writeNudges(language: lang, minutes: minutes) }
    }

    /// Profile toggle off: every nudge is removed.
    func turnOffNudges() {
        nudgesOn = false
        syncNudgeFlags()
        NudgeScheduler.reschedule()
    }

    /// The keyboard reschedules too, so it reads the setting and the time from the App Group.
    /// The single repeating "fz.nudge" of older builds goes away.
    func syncNudgeFlags() {
        SharedFlags.nudgesOn = nudgesOn
        SharedFlags.nudgeMinutes = typeTime.nudge
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["fz.nudge"])
    }

    /// App open: the ladder again from the events (template lines if there is none for this language).
    func refreshNudges() async {
        syncNudgeFlags()
        if nudgesOn, NudgeLadder.load()?.language != language.code { NudgeLadder.template(language: language.code, minutes: goalMinutes).save() }
        await NudgeScheduler.reschedule().value
    }

    #if DEBUG
    /// Launch argument "-fzDumpNudge": writes the pending nudges (date, time, text) to nudge-pending.txt in the App Group.
    static func dumpNudge() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().sorted { $0.identifier < $1.identifier }
        let categories = await center.notificationCategories()
        let lines = pending.map { r in
            let t = (r.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            let when = String(format: "%04d-%02d-%02d %02d:%02d", t?.year ?? 0, t?.month ?? 0, t?.day ?? 0, t?.hour ?? -1, t?.minute ?? 0)
            let cat = r.content.categoryIdentifier
            let actions = categories.first { $0.identifier == cat }?.actions.map { "\($0.identifier)=\($0.title)" }.joined(separator: ", ") ?? "none registered"
            return "\(r.identifier) \(when) body=\(r.content.body)" + (cat.isEmpty ? "" : "\n    category=\(cat) actions=[\(actions)]")
        }
        let l = NudgeLadder.load()
        let shown = await center.deliveredNotifications().map { "\($0.request.identifier): \($0.request.content.body)" }
        let head = "ladder source=\(l?.source ?? "none") written=\(l?.written ?? "-") language=\(l?.language ?? "-") delivered=\(shown)"
        let url = DeckStore.url.deletingLastPathComponent().appendingPathComponent("nudge-pending.txt")
        try? ([head] + (lines.isEmpty ? ["none"] : lines)).joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Launch argument "-fzQuizSoon": the ladder's first quiz request, due in 5 seconds (id fz.quiztest).
    static func quizSoon() async {
        await NudgeScheduler.reschedule().value
        // No ladder yet (nudges never turned on): use the template, so the flag always shows a quiz.
        guard let l = NudgeLadder.load() ?? NudgeLadder.template(language: Language.current.code, minutes: 5) as NudgeLadder?,
              let q = l.quizzes?.first else { print("FRIZI_NUDGE quizSoon: no quiz in ladder"); return }
        let soon = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date().addingTimeInterval(5))
        let r = NudgeRequest(id: "fz.quiztest", at: soon, body: l.lines[q.slot], quiz: q, language: l.language)
        await NudgeScheduler.center.setCategories([r])
        await NudgeScheduler.center.add(r)
        print("FRIZI_NUDGE quizSoon added word=\(q.word) choices=\(q.choices)")
    }
    #endif

    /// Nudge text: line 1 of Frizi's ladder (the agent's, else the template from the real deck).
    var nudgeCopy: String {
        if let l = NudgeLadder.load(), l.language == language.code { return l.lines[0] }
        return NudgeLadder.template(language: language.code, minutes: goalMinutes).lines[0]
    }

    /// Plan screen projection, from the daily goal (about 0.8 new words per minute a day) over 30 days.
    var projectedWords: Int { max(10, Int((Double(goalMinutes) * 0.8 * 30 / 5).rounded()) * 5) }

    func resetOnboarding() { step = 1; onboarded = false }
}
