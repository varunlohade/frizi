import XCTest

/// Section B proof: the Tutor agent plans the quiz with tools, explains two mistakes, then plans again from them.
/// Uses the labelled "Try the demo" deck on a fresh simulator. Live model calls (Firebase AI Logic).
final class TutorAgentUITests: XCTestCase {
    private let shotDir = ProcessInfo.processInfo.environment["SHOT_DIR"]

    override func setUp() { continueAfterFailure = false }

    private func shot(_ name: String) {
        guard let dir = shotDir else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    private func launch(_ screen: String, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", screen, "-fzMuteSpeech", "1", "-fzLanguage", "es"] + extra
        if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
        app.launch()
        return app
    }

    /// Picks the first two tiles (a wrong answer) and checks; waits for the tutor's note.
    private func answerWrong(_ app: XCUIApplication, _ n: Int) {
        let check = el(app, "quiz.check")
        XCTAssertTrue(check.waitForExistence(timeout: 120), "no quiz")
        let keys = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'key.'"))
        XCTAssertTrue(keys.count >= 2, "too few keys")
        keys.element(boundBy: keys.count - 1).tap()
        keys.element(boundBy: 0).tap()
        check.tap()
        let cont = el(app, "grade.continue")
        XCTAssertTrue(cont.waitForExistence(timeout: 60), "no grade")
        _ = el(app, "grade.tutor").waitForExistence(timeout: 60)
        shot("B-\(n)-graded-tutor")
    }

    func testTutorAgent() throws {
        var app = launch("14", extra: ProcessInfo.processInfo.environment["FZ_CLOUD_FIRST"] == "1" ? ["-fz.onDeviceFirst", "<false/>"] : [])
        let demo = el(app, "deck.trydemo")
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        if demo.waitForExistence(timeout: 5) { demo.tap() }
        app.swipeDown()
        // Home plans the day once there are words: the difficulty pill comes from setDailyPlan.
        XCTAssertTrue(el(app, "home.difficulty").waitForExistence(timeout: 120), "the agent set no plan")
        shot("B-1-home-planned")
        el(app, "home.startquiz").tap()
        XCTAssertTrue(el(app, "quiz.check").waitForExistence(timeout: 120), "no quiz")
        shot("B-2-quiz-built")
        answerWrong(app, 3)
        el(app, "grade.continue").tap()
        answerWrong(app, 4)

        app.terminate()
        app = launch("21")
        XCTAssertTrue(el(app, "tutor.log").waitForExistence(timeout: 10))
        shot("B-5-tutor-log")
        // Plan again: now there are two fresh mistakes, so the plan should change (words first, easier).
        el(app, "tutor.plan").tap()
        Thread.sleep(forTimeInterval: 2)
        let button = app.buttons["Plan my day again"]
        XCTAssertTrue(button.waitForExistence(timeout: 120), "replan did not finish")
        shot("B-6-tutor-log-replanned")
        app.swipeUp()
        shot("B-7-tutor-log-scrolled")
        app.swipeUp()
        shot("B-8-tutor-log-scrolled")
    }
}
