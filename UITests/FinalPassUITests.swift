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
        let langs = (ProcessInfo.processInfo.environment["FZ_LANGS"] ?? "es,ko,zh,ja").split(separator: ",").map(String.init)
        for (i, code) in langs.enumerated() {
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

    /// Home "Type anything to learn it": the agent saves the key word (saveWord).
    func testHomeLearn() throws {
        let app = launch(["-fzScreen", "14", "-fzLanguage", "es"])
        let field = el(app, "home.prompt")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("I need coffee before the meeting")
        el(app, "home.send").tap()
        let learned = el(app, "home.learned")
        XCTAssertTrue(learned.waitForExistence(timeout: 90), "no answer from the agent")
        print("LINGO learned: \(learned.label)")
        Thread.sleep(forTimeInterval: 1)
        shot("home-learn")
    }

    /// Profile nudge toggle: permission, then the daily nudge is scheduled (read back with -fzDumpNudge).
    func testNudge() throws {
        var app = launch(["-fzScreen", "19", "-fzLanguage", "es"])
        let toggle = el(app, "profile.nudge")
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { shot("nudge-1-permission"); allow.tap() }
        Thread.sleep(forTimeInterval: 2)
        shot("nudge-2-on")
        app.terminate()
        app = launch(["-fzScreen", "19", "-fzLanguage", "es", "-fzDumpNudge"])
        Thread.sleep(forTimeInterval: 2)
    }

    /// Accessibility XL text on Home, quiz and Profile.
    func testLargeType() throws {
        for n in [14, 15, 19] {
            let app = launch(["-fzScreen", "\(n)", "-fzLanguage", "es", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
            if n == 15 { _ = el(app, "quiz.check").waitForExistence(timeout: 60) }
            Thread.sleep(forTimeInterval: 2)
            shot("axl-\(n)")
            app.terminate()
        }
    }
}
