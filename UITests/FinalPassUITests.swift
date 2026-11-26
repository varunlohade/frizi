import XCTest

/// Section H: every design screen, and one quiz per language from the words the keyboard lessons saved.
final class FinalPassUITests: XCTestCase {
    private let shotDir = ProcessInfo.processInfo.environment["SHOT_DIR"]

    override func setUp() { continueAfterFailure = true }

    private func shot(_ name: String) {
        guard let dir = shotDir else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    private func launch(_ args: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = args + ["-fzMuteSpeech", "1"]
        if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
        app.launch()
        return app
    }

    /// Onboarding 01-13 and the consent screen (20), then Home, Deck, Progress, Profile and the Tutor log.
    func testScreens() throws {
        for n in [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 20, 14, 17, 18, 19, 21] {
            let app = launch(["-fzScreen", "\(n)", "-fzLanguage", "es"])
            Thread.sleep(forTimeInterval: n == 1 ? 2.5 : 1.8)
            shot(String(format: "screen-%02d", n))
            app.terminate()
        }
    }

    /// One quiz per language: the agent plans it from that language's saved words; then a right answer is checked.
    func testQuizEachLanguage() throws {
        for (i, code) in ["es", "ko", "zh", "ja"].enumerated() {
            // Gemini's free tier allows 15 requests a minute; one planning run uses about 5.
            if i > 0 { Thread.sleep(forTimeInterval: 20) }
            var app = launch(["-fzScreen", "15", "-fzLanguage", code])
            XCTAssertTrue(el(app, "quiz.check").waitForExistence(timeout: 120), "\(code): no quiz")
            Thread.sleep(forTimeInterval: 0.8)
            shot("quiz-\(code)-1-question")
            app.terminate()
            app = launch(["-fzScreen", "15", "-fzLanguage", code, "-fzAutoCheck"])
            XCTAssertTrue(el(app, "grade.continue").waitForExistence(timeout: 120), "\(code): no grade")
            Thread.sleep(forTimeInterval: 1.2)
            shot("quiz-\(code)-2-graded")
            app.terminate()
        }
        let app = launch(["-fzScreen", "21", "-fzLanguage", "ja"])
        Thread.sleep(forTimeInterval: 1.5)
        shot("tutor-log-ja")
    }

    /// B on real data: the deck the keyboard lessons saved. A wrong answer; the agent explains it (explainMistake).
    func testRealDeckMistake() throws {
        let code = ProcessInfo.processInfo.environment["FZ_LANG"] ?? "es"
        var app = launch(["-fzScreen", "15", "-fzLanguage", code])
        let check = el(app, "quiz.check")
        XCTAssertTrue(check.waitForExistence(timeout: 120), "no quiz")
        let keys = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'key.'"))
        keys.element(boundBy: keys.count - 1).tap()
        check.tap()
        XCTAssertTrue(el(app, "grade.continue").waitForExistence(timeout: 60), "no grade")
        XCTAssertTrue(el(app, "grade.tutor").waitForExistence(timeout: 60), "no tutor note")
        Thread.sleep(forTimeInterval: 1)
        shot("real-\(code)-explain")
        app.terminate()
        app = launch(["-fzScreen", "21", "-fzLanguage", code])
        Thread.sleep(forTimeInterval: 1.5)
        shot("real-\(code)-tutor-log")
    }
}
