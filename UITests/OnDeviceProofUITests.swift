import XCTest

/// On-device proof in the app process: with "-forceOnDevice" every route uses Apple's on-device model only.
/// Plans the day with the Tutor agent (tool calling), grades one quiz answer, and learns one typed line on Home.
final class OnDeviceProofUITests: XCTestCase {
    private let shotDir = ProcessInfo.processInfo.environment["SHOT_DIR"]

    override func setUp() { continueAfterFailure = false }

    private func shot(_ name: String) {
        guard let dir = shotDir else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    private func launch(_ screen: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", screen, "-fzMuteSpeech", "1", "-fzLanguage", "es", "-forceOnDevice"]
        if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
        app.launch()
        return app
    }

    func testOnDevicePaths() throws {
        var app = launch("14")
        let demo = el(app, "deck.trydemo")
        for _ in 0..<4 where !demo.isHittable { app.swipeUp() }
        if demo.waitForExistence(timeout: 5) { demo.tap() }
        app.swipeDown()
        XCTAssertTrue(el(app, "home.difficulty").waitForExistence(timeout: 180), "the agent set no plan")
        shot("od-1-home-planned")

        // (c) An in-app translation: the Tutor saves the key word of a typed line.
        let prompt = el(app, "home.prompt")
        prompt.tap()
        prompt.typeText("I want a coffee with milk")
        el(app, "home.send").tap()
        XCTAssertTrue(el(app, "home.learned").waitForExistence(timeout: 120), "no learn answer")
        shot("od-2-home-learned")

        // (b) Quiz grading: a wrong answer, graded on-device.
        el(app, "home.startquiz").tap()
        let check = el(app, "quiz.check")
        XCTAssertTrue(check.waitForExistence(timeout: 120), "no quiz")
        shot("od-3-quiz")
        let keys = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'key.'"))
        XCTAssertTrue(keys.count >= 2, "too few keys")
        keys.element(boundBy: keys.count - 1).tap()
        keys.element(boundBy: 0).tap()
        check.tap()
        XCTAssertTrue(el(app, "grade.continue").waitForExistence(timeout: 120), "no grade")
        _ = el(app, "grade.tutor").waitForExistence(timeout: 90)
        shot("od-4-graded")

        // (a) The Tutor log: every tool call of the runs, with the source badge.
        app.terminate()
        app = launch("21")
        XCTAssertTrue(el(app, "tutor.log").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        shot("od-5-tutor-log")
        app.swipeUp()
        shot("od-6-tutor-log-scrolled")
        app.swipeUp()
        shot("od-7-tutor-log-scrolled")
    }
}
