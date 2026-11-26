import XCTest

/// End to end in the simulator: enable the keyboard, type a sentence, take the lesson (one wrong pick first), send in Spanish.
/// Set TEST_RUNNER_SHOT_DIR to save the demo frames.
final class LessonFlowUITests: XCTestCase {
    private let shotDir = ProcessInfo.processInfo.environment["SHOT_DIR"]

    override func setUp() { continueAfterFailure = false }

    private func shot(_ name: String) {
        guard let dir = shotDir else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    /// Adds the Frizi keyboard if needed and sets Allow Full Access.
    private func enableKeyboardInSettings(fullAccess: Bool = true) {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.terminate()
        settings.launch()
        func tapCell(_ label: String) {
            let e = settings.staticTexts[label].firstMatch
            for _ in 0..<6 where !e.isHittable { settings.swipeUp() }
            XCTAssertTrue(e.waitForExistence(timeout: 5), "no \(label) in Settings")
            e.tap()
        }
        tapCell("General")
        tapCell("Keyboard")
        let kbCell = settings.cells["KEYBOARDS"].firstMatch
        XCTAssertTrue(kbCell.waitForExistence(timeout: 8), "no Keyboards cell")
        Thread.sleep(forTimeInterval: 1)
        for _ in 0..<6 where !kbCell.isHittable { settings.swipeDown() }
        kbCell.tap()
        if !settings.staticTexts["Frizi"].waitForExistence(timeout: 2) {
            settings.cells["AddNewKeyboard"].tap()
            settings.cells["com.hybridlingo.app"].tap()
            let sub = settings.cells.containing(NSPredicate(format: "label CONTAINS 'Frizi'")).firstMatch
            if sub.waitForExistence(timeout: 3) && settings.buttons["Done"].exists { sub.tap(); settings.buttons["Done"].tap() }
            XCTAssertTrue(settings.staticTexts["Frizi"].waitForExistence(timeout: 5), "keyboard not added")
        }
        let row = settings.cells["com.hybridlingo.app.keyboard"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "no Frizi row")
        Thread.sleep(forTimeInterval: 0.8)
        row.tap()
        Thread.sleep(forTimeInterval: 1)
        if row.exists && row.isHittable { row.tap() }
        let toggle = settings.switches.matching(NSPredicate(format: "label CONTAINS 'Full Access'")).firstMatch
        if !toggle.waitForExistence(timeout: 5) { print("LINGO settings tree: \(settings.debugDescription)") }
        XCTAssertTrue(toggle.exists, "no Allow Full Access switch")
        let isOn = (toggle.value as? String) == "1"
        if isOn != fullAccess {
            toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
            let allow = settings.alerts.buttons["Allow"]
            if allow.waitForExistence(timeout: 3) { allow.tap() }
        }
        XCTAssertEqual((toggle.value as? String) == "1", fullAccess, "Full Access not set")
        settings.terminate()
    }

    /// Switches the field to the Frizi keyboard with the globe key.
    private func switchToFrizi(_ app: XCUIApplication, _ field: XCUIElement) {
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for i in 0..<10 where !ours.waitForExistence(timeout: 2) {
            // iOS shows a one-time "Quickly Change Keyboards" tip on some phones (SE); it covers the keys.
            let tip = app.buttons["Continue"]
            if tip.exists && app.staticTexts["Quickly Change Keyboards"].exists { tip.tap(); continue }
            if globe.exists { globe.tap() } else if i % 3 == 2 { field.tap() }
        }
        if !ours.exists { print("LINGO switch tree: \(app.debugDescription)") }
        XCTAssertTrue(ours.exists, "Frizi keyboard not shown")
    }

    /// Launches the app on the Try-it screen with the cloud test flags.
    private func launchTryIt(forceNoAI: Bool, failCloud: Bool = false, language: String = "es") -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "10", "-fzForceNoAI", forceNoAI ? "1" : "0", "-fzCloudConsent", "1", "-fzEmptyTry",
                               "-fzFailCloud", failCloud ? "1" : "0", "-fzChipsPerHour", "unlimited", "-fzLanguage", language, "-fzMuteSpeech", "1"]
        if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
        app.launch()
        let field = el(app, "tryit.field")
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        return (app, field)
    }

    /// Taps the keyboard's own keys, so typing runs through the keyboard as it does for a person.
    private func typeKeys(_ app: XCUIApplication, _ text: String) {
        for ch in text {
            if ch == " " { el(app, "space").tap(); continue }
            if ch == "'" {
                el(app, "mode").tap()
                let apo = el(app, "k.2.'")
                XCTAssertTrue(apo.waitForExistence(timeout: 2), "no apostrophe key")
                apo.tap()
                continue
            }
            let key = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH 'k.' AND label ==[c] %@", String(ch))).firstMatch
            XCTAssertTrue(key.waitForExistence(timeout: 2), "no key \(ch)")
            key.tap()
        }
    }

    func testMascotSheet() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-mascotSheet"]
        app.launch()
        XCTAssertTrue(el(app, "mascot.idle").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.2)
        shot("mascot-states")
    }

    /// Apple Intelligence path: the lesson is made on the phone. If the on-device model fails (it does in this
    /// simulator's keyboard), the keyboard switches to the cloud by itself; the badge says which one answered.
    func testFullLesson() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: false)
        runLesson(app, field, prefix: "device-", source: nil)
    }

    /// Spanish, Korean, Chinese and Japanese: the same sentence, a cloud lesson each, with tiles and readings.
    func testLanguages() throws {
        enableKeyboardInSettings()
        for code in ["es", "ko", "zh", "ja"] {
            let (app, field) = launchTryIt(forceNoAI: true, language: code)
            runLesson(app, field, prefix: "lang-\(code)-", source: "cloud")
            app.terminate()
        }
    }

    /// A cloud lesson that fails (debug flag): the panel and the chip are calm and offer a retry.
    func testCloudLessonFails() throws {
        enableKeyboardInSettings()
        let (app, _) = launchTryIt(forceNoAI: true, failCloud: true)
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for _ in 0..<10 where !ours.waitForExistence(timeout: 2) {
            if app.buttons["Continue"].exists && app.staticTexts["Quickly Change Keyboards"].exists { app.buttons["Continue"].tap(); continue }
            if globe.exists { globe.tap() }
        }
        typeKeys(app, "I'll be there tomorrow")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "no chip")
        chip.tap()
        let failedText = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn'")).firstMatch
        XCTAssertTrue(failedText.waitForExistence(timeout: 30), "no calm failure state")
        Thread.sleep(forTimeInterval: 0.8)
        shot("fail-1-panel")
        let close = el(app, "lesson.close")
        print("LINGO close frame=\(close.frame) hittable=\(close.isHittable)")
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        Thread.sleep(forTimeInterval: 1)
        shot("fail-1b-after-first-tap")
        print("LINGO after first tap: panel=\(close.exists) chipFailed=\(el(app, "chip.failed").exists) chipTeach=\(el(app, "chip.teach").exists) keys=\(el(app, "k.0.q").exists)")
        if !el(app, "chip.failed").waitForExistence(timeout: 3) {
            print("LINGO close: top of the button ignored the tap; trying its bottom")
            close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)).tap()
            XCTFail("the top of the close button ignored the tap")
        }
        if !el(app, "chip.failed").waitForExistence(timeout: 5) { print("LINGO after-close tree: \(app.debugDescription)") }
        XCTAssertTrue(el(app, "chip.failed").exists, "no retry chip after closing")
        Thread.sleep(forTimeInterval: 0.6)
        shot("fail-2-chip")
    }

    /// No Apple Intelligence (forced): one tapped sentence goes to Gemini, badge "cloud".
    func testCloudLesson() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        runLesson(app, field, prefix: "cloud-", source: "cloud")
    }

    /// "Continue with Google" opens Google's sign-in page. The test stops there and never types credentials.
    func testGoogleSheetOpens() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "1"]
        if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
        app.launch()
        let google = el(app, "welcome.google")
        XCTAssertTrue(google.waitForExistence(timeout: 10))
        shot("google-0-welcome")
        google.tap()
        // iOS asks before a web sign-in sheet: "Frizi wants to use google.com to sign in". Not a credential.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let candidates = [app.alerts.buttons["Continue"], springboard.alerts.buttons["Continue"], springboard.buttons["Continue"], app.buttons["Continue"]]
        let deadline = Date().addingTimeInterval(8)
        var allow: XCUIElement?
        while allow == nil && Date() < deadline { allow = candidates.first { $0.exists }; if allow == nil { Thread.sleep(forTimeInterval: 0.5) } }
        if let allow {
            shot("google-1-ios-prompt")
            allow.tap()
            Thread.sleep(forTimeInterval: 1)
            if allow.exists { allow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }
        }
        Thread.sleep(forTimeInterval: 8)
        shot("google-2-sheet")
        let web = app.webViews.firstMatch
        print("LINGO google webview=\(web.exists)")
        XCTAssertTrue(web.waitForExistence(timeout: 10) || app.otherElements["SFSafariView"].exists, "no Google sign-in sheet")
    }

    /// Not annoying: no chip while typing; it shows after the pause; the ✕ hides it for good for that sentence.
    func testChipRules() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        switchToFrizi(app, field)
        typeKeys(app, "see you soon")
        XCTAssertFalse(el(app, "chip.teach").exists, "chip showed while typing")
        XCTAssertTrue(el(app, "chip.teach").waitForExistence(timeout: 6), "no chip after the pause")
        shot("rules-1-chip")
        el(app, "chip.dismiss").tap()
        Thread.sleep(forTimeInterval: 3)
        XCTAssertFalse(el(app, "chip.teach").exists, "chip came back after Not now")
        shot("rules-2-dismissed")
    }

    /// No Apple Intelligence and no Full Access: the chip asks for Full Access and sends nothing.
    func testCloudNeedsFullAccess() throws {
        enableKeyboardInSettings(fullAccess: false)
        let (app, _) = launchTryIt(forceNoAI: true)
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for _ in 0..<5 where !ours.waitForExistence(timeout: 2) {
            if app.buttons["Continue"].exists && app.staticTexts["Quickly Change Keyboards"].exists { app.buttons["Continue"].tap(); continue }
            if globe.exists { globe.tap() }
        }
        typeKeys(app, "I'll be there tomorrow")
        XCTAssertTrue(el(app, "chip.fullaccess").waitForExistence(timeout: 10), "no Full Access chip")
        XCTAssertFalse(el(app, "chip.teach").exists)
        enableKeyboardInSettings(fullAccess: true)
    }

    /// The owner's requirement: it works in any app. Messages is the stock app in the simulator.
    func testMessagesLesson() throws {
        enableKeyboardInSettings()
        let msgs = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        msgs.terminate()
        msgs.launch()
        for label in ["Continue", "Not Now", "OK", "Cancel"] where msgs.buttons[label].waitForExistence(timeout: 1) { msgs.buttons[label].tap() }
        let compose = msgs.buttons.matching(NSPredicate(format: "identifier == 'composeButton' OR label == 'Compose'")).firstMatch
        XCTAssertTrue(compose.waitForExistence(timeout: 10), "no compose button")
        compose.tap()
        let field = msgs.textViews.matching(NSPredicate(format: "identifier == 'messageBodyField'")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10), "no message field")
        field.tap()
        runLesson(msgs, field, prefix: nil, source: nil)
    }

    /// Switch to our keyboard, type the sentence, take the lesson, send in Spanish, check the field.
    private func runLesson(_ app: XCUIApplication, _ field: XCUIElement, prefix: String?, source: String?) {
        let shot: (String) -> Void = { name in if let prefix { self.shot(prefix + name) } }
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for i in 0..<10 where !ours.waitForExistence(timeout: 2) {
            // iOS shows a one-time "Quickly Change Keyboards" tip on some phones (SE); it covers the keys.
            let tip = app.buttons["Continue"]
            if tip.exists && app.staticTexts["Quickly Change Keyboards"].exists { tip.tap(); continue }
            if globe.exists { globe.tap() } else if i % 3 == 2 { field.tap() }
        }
        XCTAssertTrue(ours.exists, "Frizi keyboard not shown")

        typeKeys(app, "I'll be there tomorrow")
        XCTAssertTrue((field.value as? String ?? "").hasSuffix("I'll be there tomorrow"), "typed text: \(field.value ?? "")")

        let chip = el(app, "chip.teach")
        let failedChip = el(app, "chip.failed")
        let deadline = Date().addingTimeInterval(20)
        while Date() < deadline && !chip.exists && !failedChip.exists { Thread.sleep(forTimeInterval: 0.5) }
        if failedChip.exists {
            Thread.sleep(forTimeInterval: 0.6)
            shot("1-chip-failed")
            XCTFail("lesson failed before the tap; chip shows the retry state (see the keyboard log for the cause)")
            return
        }
        XCTAssertTrue(chip.exists, "no chip")
        let chipAt = Date()
        Thread.sleep(forTimeInterval: 0.6)
        shot("1-chip")
        if !chip.isHittable { print("LINGO tree: \(app.debugDescription)") }
        chip.tap()

        // Card a: picture + fill the blank. A wrong pick first, then the right one.
        XCTAssertTrue(el(app, "card.picture").waitForExistence(timeout: 90), "no picture card")
        print("LINGO chipToCardMs=\(Int(Date().timeIntervalSince(chipAt) * 1000))")
        Thread.sleep(forTimeInterval: 0.8)
        if let source { XCTAssertTrue(el(app, "lesson.badge.\(source)").exists, "badge is not \(source)") }
        print("LINGO lesson badge ondevice=\(el(app, "lesson.badge.ondevice").exists) cloud=\(el(app, "lesson.badge.cloud").exists)")
        shot("2-picture-card")
        print("LINGO card tree: \(app.debugDescription)")
        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'option.wrong'")).firstMatch
        XCTAssertTrue(wrong.exists, "no wrong option")
        wrong.tap()
        Thread.sleep(forTimeInterval: 1.0)
        XCTAssertFalse(el(app, "result.continue").exists, "a wrong pick showed the result bar")
        el(app, "option.right").tap()
        let next = el(app, "result.continue")
        XCTAssertTrue(next.waitForExistence(timeout: 5), "no result bar after the right pick")
        Thread.sleep(forTimeInterval: 0.7)
        shot("4-result")
        next.tap()

        // Card b: tiles in order.
        XCTAssertTrue(el(app, "tile.0").waitForExistence(timeout: 5), "no tiles")
        Thread.sleep(forTimeInterval: 0.6)
        for k in 0..<20 {
            if next.exists { break }
            let t = el(app, "tile.\(k)")
            guard t.exists else { break }
            print("LINGO tile.\(k) frame=\(t.frame) label=\(t.label)")
            t.tap()
            Thread.sleep(forTimeInterval: 0.5)
            if k == 0 { shot("3-tiles") }
        }
        if !next.waitForExistence(timeout: 5) { print("LINGO tiles tree: \(app.debugDescription)") }
        XCTAssertTrue(next.exists, "tiles in order did not pass")
        Thread.sleep(forTimeInterval: 1.0)
        next.tap()

        // Card c: send in Spanish.
        let spanish = el(app, "final.spanish")
        XCTAssertTrue(spanish.waitForExistence(timeout: 5))
        let line = spanish.label
        // Speak button: muted in tests, so assert the request (voice + speed), never play audio.
        let speak = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'speak' AND label BEGINSWITH 'Speak'")).element(boundBy: 0)
        if speak.exists {
            speak.tap()
            Thread.sleep(forTimeInterval: 0.5)
            let v = speak.value as? String ?? ""
            print("LINGO speak value=\(v)")
            XCTAssertTrue(v.hasSuffix("normal") && v.contains("-"), "speak request not recorded: \(v)")
            speak.tap()
            Thread.sleep(forTimeInterval: 0.5)
            print("LINGO speak value after second tap=\(speak.value as? String ?? "")")
        } else { XCTFail("no speak button on the final card") }
        Thread.sleep(forTimeInterval: 1.0)
        shot("5-final")
        el(app, "send.spanish").tap()
        XCTAssertTrue(ours.waitForExistence(timeout: 5), "keys did not return")
        let value = field.value as? String ?? ""
        print("LINGO field value: \(value) | spanish: \(line)")
        XCTAssertTrue(value.hasSuffix(line), "field \(value) does not end with \(line)")
        XCTAssertFalse(value.contains("tomorrow"))
        if el(app, "lesson.badge.ondevice").exists || source == "ondevice" {
            XCTAssertTrue(value.lowercased().contains("estaré"), "expected the Spanish future, got \(value)")
        }
        Thread.sleep(forTimeInterval: 1.5)
    }
}
