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

    /// A whole quiz on the demo deck (graded on-device), right answers, then the streak screen, Home, Progress and Profile.
    func testQuizStreakNumbers() throws {
        var app = launch(["-fzScreen", "14", "-forceOnDevice", "-fzLanguage", "es", "-fzAutoRight"])
        let demo = el(app, "deck.trydemo")
        if demo.waitForExistence(timeout: 3) { for _ in 0..<4 where !demo.isHittable { app.swipeUp() }; demo.tap(); app.swipeDown() }
        XCTAssertTrue(el(app, "home.startquiz").waitForExistence(timeout: 10))
        el(app, "home.startquiz").tap()
        let check = el(app, "quiz.check")
        XCTAssertTrue(check.waitForExistence(timeout: 180), "no quiz")
        for _ in 0..<8 {
            if el(app, "streak.continue").exists { break }
            guard check.waitForExistence(timeout: 60) else { break }
            check.tap()
            let cont = el(app, "grade.continue")
            XCTAssertTrue(cont.waitForExistence(timeout: 120), "no grade")
            if !el(app, "grade.check").exists { _ = el(app, "grade.tutor").waitForExistence(timeout: 60) }
            if cont.exists { cont.tap() }
        }
        XCTAssertTrue(el(app, "streak.continue").waitForExistence(timeout: 30), "no streak screen")
        Thread.sleep(forTimeInterval: 4)
        shot("streak-after-quiz")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "practised 0 words")).firstMatch.exists, "streak screen shows 0 words")
        el(app, "streak.continue").tap()
        Thread.sleep(forTimeInterval: 1.5)
        shot("home-after-quiz")
        app.terminate()
        for (n, name) in [(18, "progress-after-quiz"), (19, "profile-after-quiz")] {
            app = launch(["-fzScreen", "\(n)", "-fzLanguage", "es"])
            Thread.sleep(forTimeInterval: 1.8)
            shot(name)
            app.terminate()
        }
    }

    /// Proof shots for the night fixes. The deck holds one long saved phrase per language (seeded by the runner).
    /// Long ja and zh prompts (tray, Stuck? and Check in view), then each graded with right answers; screen 10 with
    /// the keyboard open. FZ_GLANCE=1 also shoots Progress scrolled to "At a glance".
    func testProofShots() throws {
        let langs = (ProcessInfo.processInfo.environment["FZ_LANGS"] ?? "ja,zh").split(separator: ",").map(String.init)
        for code in langs {
            var app = launch(["-fzScreen", "15", "-fzLanguage", code, "-forceOnDevice"])
            XCTAssertTrue(el(app, "quiz.check").waitForExistence(timeout: 600), "\(code): no quiz")
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(el(app, "quiz.stuck").isHittable, "\(code): Stuck? not in view")
            shot("quiz-\(code)")
            app.terminate()
            app = launch(["-fzScreen", "15", "-fzLanguage", code, "-forceOnDevice", "-fzAutoRight"])
            let check = el(app, "quiz.check")
            XCTAssertTrue(check.waitForExistence(timeout: 600), "\(code): no quiz")
            check.tap()
            XCTAssertTrue(el(app, "grade.continue").waitForExistence(timeout: 300), "\(code): no grade")
            Thread.sleep(forTimeInterval: 1.5)
            XCTAssertTrue(el(app, "grade.check").exists, "\(code): right answer graded wrong")
            print("LINGO \(code) grade: \(el(app, "grade.why").label)")
            shot("quiz-\(code)-graded")
            app.terminate()
        }
        let app = launch(["-fzScreen", "10", "-fzEmptyTry", "-fzLanguage", "es"])
        let field = el(app, "tryit.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        // The field may already have focus; a second tap would open the Paste menu over the hint.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 2) { field.tap() }
        // iOS shows a one-time "slide to type" tip over the keyboard; close it first.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 3) { tip.tap() }
        Thread.sleep(forTimeInterval: 1.5)
        shot("screen-10-keyboard")
        app.terminate()
        if ProcessInfo.processInfo.environment["FZ_GLANCE"] == "1" {
            let p = launch(["-fzScreen", "18", "-fzLanguage", "es"])
            Thread.sleep(forTimeInterval: 1.8)
            p.swipeUp()
            Thread.sleep(forTimeInterval: 1)
            shot("progress-after-quiz-glance")
        }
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
        let sw = toggle.switches.firstMatch.exists ? toggle.switches.firstMatch : toggle
        if (sw.value as? String) != "1" { sw.tap() }
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { shot("nudge-1-permission"); allow.tap() }
        Thread.sleep(forTimeInterval: 2)
        shot("nudge-2-on")
        app.terminate()
        app = launch(["-fzScreen", "19", "-fzLanguage", "es", "-fzDumpNudge"])
        Thread.sleep(forTimeInterval: 2)
        // A finished lesson: today's lines go, and line 1 moves to tomorrow (read nudge-pending.txt in the App Group).
        app.terminate()
        app = launch(["-fzScreen", "19", "-fzLanguage", "es", "-fzLessonDone", "-fzDumpNudge"])
        Thread.sleep(forTimeInterval: 2)
    }

    /// A quiz notification in 5 seconds (nudges on); its right-answer button is tapped from the banner, app closed.
    /// The app's delegate records the answer and posts Tilde's reply (check events.json and deck.json).
    func testNudgeQuizAnswer() throws {
        let answer = ProcessInfo.processInfo.environment["FZ_QUIZ_ANSWER"] ?? "water"
        let app = launch(["-fzScreen", "19", "-fzLanguage", "es", "-fzQuizSoon"])
        Thread.sleep(forTimeInterval: 1.5)
        app.terminate()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Frizi' AND label CONTAINS '?'")).firstMatch
        if !banner.waitForExistence(timeout: 20) { print("FZTREE \(springboard.debugDescription)") }
        XCTAssertTrue(banner.exists, "no quiz banner")
        shot("quiz-nudge-1-banner")
        banner.press(forDuration: 1.5)
        let button = springboard.buttons[answer]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "no answer button \(answer): \(springboard.debugDescription)")
        shot("quiz-nudge-2-actions")
        button.tap()
        let reply = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", "= \(answer)")).firstMatch
        XCTAssertTrue(reply.waitForExistence(timeout: 20), "no reply banner")
        shot("quiz-nudge-3-reply")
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
