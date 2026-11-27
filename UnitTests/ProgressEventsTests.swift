import XCTest
@testable import HybridLingo

/// The event write/read path behind Streak, Home, Progress and Profile: a finished quiz must show the same
/// non-zero streak, XP, words and time on every screen, also after the app reads the store again.
@MainActor
final class ProgressEventsTests: XCTestCase {
    private var saved: [ProgressEvent] = []

    private var savedDeck: [SavedWord] = []

    override func setUp() { saved = ProgressStore.load(); ProgressStore.save([]); savedDeck = DeckStore.load() }
    override func tearDown() { ProgressStore.save(saved); DeckStore.save(savedDeck) }

    func testFinishedQuizIsConsistentEverywhere() {
        let app = AppState()
        app.recordAnswer(word: nil, correct: true, given: "I'll be there")
        app.recordAnswer(word: nil, correct: false, given: "there be")
        app.finishQuiz(seconds: 75)

        // What the streak screen shows right after the quiz.
        let quiz = app.stats.lastQuiz
        XCTAssertEqual(app.streak, 1)
        XCTAssertEqual(quiz?.practised, 2)
        XCTAssertEqual(quiz?.xp, 15)
        XCTAssertEqual(quiz?.seconds, 75)
        XCTAssertTrue(app.quizDoneToday)

        // A fresh read of the store (Home, Progress, Profile after a relaunch) gives the same numbers.
        let again = AppState()
        XCTAssertEqual(again.streak, app.streak)
        XCTAssertEqual(again.snapshot.totalXP, 15)
        XCTAssertEqual(again.stats.xp(on: Date()), 15)
        XCTAssertEqual(again.stats.xpThisWeek, 15)
        XCTAssertEqual(again.stats.lastQuiz, quiz)
        XCTAssertEqual(again.stats.secondsToday, 75)
        XCTAssertEqual(again.stats.weekXP[again.stats.todayIndex], 15)
    }

    /// Seeded history (two earlier quiz days and an old answer), then a real quiz: 2 right, 1 wrong.
    /// Streak, Home, Progress and Profile all read `StatsSnapshot`; each must get the same XP, words, accuracy and streak,
    /// whether it reads the live state (streak screen, Home) or the store again (Progress, Profile after a relaunch).
    func testOneStatsSourceForEveryScreen() {
        let cal = Calendar(identifier: .iso8601)
        let today = cal.startOfDay(for: Date())
        let lang = Language.current.code
        DeckStore.save(["uno", "dos", "tres"].map { SavedWord(es: $0, en: $0, picture: nil, strength: 1, savedAt: today, lang: lang) })
        ProgressStore.save([1, 2].flatMap { d -> [ProgressEvent] in
            let day = cal.date(byAdding: .day, value: -d, to: today)!.addingTimeInterval(9 * 3600)
            return [ProgressEvent(kind: .answer, date: day, word: "uno", correct: false),
                    ProgressEvent(kind: .quizDone, date: day.addingTimeInterval(60), xp: XPRule.quizDone, seconds: 60)]
        })

        let app = AppState()
        app.recordAnswer(word: "uno", correct: true, given: "one")
        app.recordAnswer(word: "dos", correct: true, given: "two")
        app.recordAnswer(word: "tres", correct: false, given: "four")
        app.finishQuiz(seconds: 90)

        let streakScreen = app.snapshot      // StreakScreen(stats:) right after the quiz
        let home = app.snapshot              // Home after Continue (same live state)
        let progress = AppState().snapshot   // Progress, read from the store
        let profile = AppState().snapshot    // Profile, read from the store

        for s in [home, progress, profile] { XCTAssertEqual(s, streakScreen) }
        XCTAssertEqual(streakScreen.streak, 3)
        XCTAssertEqual(streakScreen.words, 3)
        XCTAssertEqual(streakScreen.accuracy, 67)
        XCTAssertEqual(streakScreen.lastQuiz?.practised, 3)
        XCTAssertEqual(streakScreen.lastQuiz?.xp, XPRule.quizDone + 2 * XPRule.rightAnswer)
        XCTAssertEqual(streakScreen.totalXP, 3 * XPRule.quizDone + 2 * XPRule.rightAnswer)
    }
}
