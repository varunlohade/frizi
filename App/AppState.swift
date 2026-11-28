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

    /// Asks for notification permission and schedules the daily nudge.
    func turnOnNudges() async {
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        nudgesOn = granted
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = "Frizi"
        content.body = nudgeCopy
        var when = DateComponents(); when.hour = typeTime.nudge / 60; when.minute = typeTime.nudge % 60
        let request = UNNotificationRequest(identifier: "fz.nudge", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        try? await center.add(request)
    }

    /// Profile toggle off: the daily nudge is removed.
    func turnOffNudges() {
        nudgesOn = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["fz.nudge"])
    }

    #if DEBUG
    /// Launch argument "-fzDumpNudge": writes the pending nudge (time and text) to nudge-pending.txt in the App Group.
    static func dumpNudge() async {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        let lines = pending.map { r in
            let t = (r.trigger as? UNCalendarNotificationTrigger)?.dateComponents
            return "\(r.identifier) at \(t?.hour ?? -1):\(String(format: "%02d", t?.minute ?? 0)) body=\(r.content.body)"
        }
        let url = DeckStore.url.deletingLastPathComponent().appendingPathComponent("nudge-pending.txt")
        try? (lines.isEmpty ? "none" : lines.joined(separator: "\n")).write(to: url, atomically: true, encoding: .utf8)
    }
    #endif

    /// Nudge text: the Tutor agent's line for today, else one built from the real deck.
    var nudgeCopy: String {
        if let n = DailyPlan.load(language: language.code)?.nudge, !n.isEmpty { return n }
        if let w = words.first(where: { $0.strength < 4 }) ?? words.first {
            let more = max(0, words.filter { $0.strength < 4 }.count - 1)
            return "Review “\(w.es)”\(more > 0 ? " and \(more) more" : ""). \(goalMinutes) minutes is enough."
        }
        return "\(goalMinutes) minutes today. Type in any app and tap the orange flame."
    }

    /// Plan screen projection, from the daily goal (about 0.8 new words per minute a day) over 30 days.
    var projectedWords: Int { max(10, Int((Double(goalMinutes) * 0.8 * 30 / 5).rounded()) * 5) }

    func resetOnboarding() { step = 1; onboarded = false }
}
