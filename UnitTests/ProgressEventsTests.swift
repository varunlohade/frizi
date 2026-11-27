import XCTest
@testable import HybridLingo

/// The event write/read path behind Streak, Home, Progress and Profile: a finished quiz must show the same
/// non-zero streak, XP, words and time on every screen, also after the app reads the store again.
@MainActor
final class ProgressEventsTests: XCTestCase {
    private var saved: [ProgressEvent] = []

    override func setUp() { saved = ProgressStore.load(); ProgressStore.save([]) }
    override func tearDown() { ProgressStore.save(saved) }

    func testFinishedQuizIsConsistentEverywhere() {
        let app = AppState()
        app.recordAnswer(word: nil, correct: true, given: "I'll be there")
        app.recordAnswer(word: nil, correct: false, given: "there be")
        app.finishQuiz(xp: 10, seconds: 75)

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
        XCTAssertEqual(again.totalXP, 15)
        XCTAssertEqual(again.xpToday, 15)
        XCTAssertEqual(again.weekXP, 15)
        XCTAssertEqual(again.stats.lastQuiz, quiz)
        XCTAssertEqual(again.stats.secondsToday, 75)
        XCTAssertEqual(again.stats.weekXP[again.stats.todayIndex], 15)
    }
}
