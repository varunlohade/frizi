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
    /// ISO day strings ("2026-11-28") on which a quiz was finished.
    @AppStorage("fz.quizDays") private var quizDaysRaw = ""
    @AppStorage("fz.xpToday") private var xpTodayRaw = ""

    @Published var deck: [SavedWord] = []

    var level: Level { get { Level(rawValue: levelRaw) ?? .someWords } set { levelRaw = newValue.rawValue; objectWillChange.send() } }
    var typeTime: TypeTime { get { TypeTime(rawValue: typeTimeRaw) ?? .evening } set { typeTimeRaw = newValue.rawValue; objectWillChange.send() } }

    init() {
        DemoData.seedDeckIfEmpty()
        deck = DeckStore.load()
    }

    func reloadDeck() { deck = DeckStore.load() }

    static func dayKey(_ d: Date = Date()) -> String {
        let f = DateFormatter(); f.calendar = Calendar(identifier: .gregorian); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    var quizDoneToday: Bool { quizDaysRaw.split(separator: ",").contains(Substring(Self.dayKey())) }
    var xpToday: Int {
        let parts = xpTodayRaw.split(separator: "=")
        return parts.count == 2 && parts[0] == Substring(Self.dayKey()) ? Int(parts[1]) ?? 0 : 0
    }
    /// Demo streak before today, plus today when a quiz is done.
    var streak: Int { DemoData.streakBeforeToday + (quizDoneToday ? 1 : 0) }
    var totalXP: Int { DemoData.totalXPBeforeThisWeek + DemoData.weekXP.reduce(0, +) + xpToday }
    var weekXP: Int { DemoData.weekXP.reduce(0, +) + xpToday }

    func finishQuiz(xp: Int) {
        if !quizDoneToday { quizDaysRaw = (quizDaysRaw.isEmpty ? "" : quizDaysRaw + ",") + Self.dayKey() }
        xpTodayRaw = "\(Self.dayKey())=\(xpToday + xp)"
        objectWillChange.send()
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
        content.body = "\(goalMinutes) minutes left today. Your \(streak)-day streak is waiting."
        var when = DateComponents(); when.hour = typeTime.nudge / 60; when.minute = typeTime.nudge % 60
        let request = UNNotificationRequest(identifier: "fz.nudge", content: content, trigger: UNCalendarNotificationTrigger(dateMatching: when, repeats: true))
        try? await center.add(request)
    }

    func resetOnboarding() { step = 1; onboarded = false }
}
