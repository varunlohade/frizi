import XCTest

/// End to end in the simulator: enable the keyboard, type a sentence, take the lesson (one wrong pick first), send in Spanish.
/// Set TEST_RUNNER_SHOT_DIR to save the demo frames.
final class LessonFlowUITests: XCTestCase {
    private let shotDir = ProcessInfo.processInfo.environment["SHOT_DIR"]
    /// Called at each lesson step (chip, cards, final); the demo-video test writes a caption mark there.
    private var onStep: ((String) -> Void)?

    override func setUp() { continueAfterFailure = false }

    private func shot(_ name: String) {
        guard let dir = shotDir else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }

    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
    }

    /// A stop on the journey map opens the start sheet; Start opens the lesson.
    private func startLesson(_ app: XCUIApplication, _ stop: XCUIElement) {
        stop.tap()
        let start = el(app, "path.start")
        XCTAssertTrue(start.waitForExistence(timeout: 5), "no start sheet")
        start.tap()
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
    private func launchTryIt(forceNoAI: Bool, failCloud: Bool = false, consent: Bool = true, language: String = "es", extra: [String] = []) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "10", "-fzForceNoAI", forceNoAI ? "1" : "0", "-fzCloudConsent", consent ? "1" : "0", "-fzEmptyTry",
                               "-fzFailCloud", failCloud ? "1" : "0", "-fzChipsPerHour", "unlimited", "-fzLanguage", language, "-fzMuteSpeech", "1"] + extra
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

    /// Apple-keyboard basics in our keyboard: suggestions for a partial word, autocorrect on space, the chip after
    /// the pause, and suggestions back on the next keystroke.
    func testSuggestionsAndAutocorrect() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for _ in 0..<10 where !ours.waitForExistence(timeout: 2) {
            if app.buttons["Continue"].exists && app.staticTexts["Quickly Change Keyboards"].exists { app.buttons["Continue"].tap(); continue }
            if globe.exists { globe.tap() }
        }
        typeKeys(app, "I wil be ther tomo")
        let middle = el(app, "suggest.1")
        XCTAssertTrue(middle.waitForExistence(timeout: 3), "no suggestion bar while typing")
        let labels = (0..<3).map { el(app, "suggest.\($0)") }.filter(\.exists).map(\.label)
        print("LINGO suggestions for 'tomo': \(labels.joined(separator: " | "))")
        shot("suggest-1-partial-word")
        typeKeys(app, "row ")
        let text = (field.value as? String ?? "").trimmingCharacters(in: .whitespaces)
        print("LINGO field after autocorrect: \(text)")
        XCTAssertEqual(text, "I will be there tomorrow")
        shot("suggest-2-autocorrected")
        XCTAssertTrue(el(app, "chip.teach").waitForExistence(timeout: 8), "no chip after the pause")
        shot("suggest-3-chip")
        // The next keystroke brings suggestions back. (XCUITest taps slowly, so the pause rule may show the chip
        // again for the new sentence; mid-word it shares the bar and never hides the suggestions.)
        typeKeys(app, "a")
        XCTAssertTrue(el(app, "suggest.1").waitForExistence(timeout: 3), "suggestions did not come back after a keystroke")
        Thread.sleep(forTimeInterval: 0.6)
        shot("suggest-4-back-to-suggestions")
    }

    /// Pip's tap adjust: taps on key edges give the letter the word needs ("tge" taps give "The"), a sentence typed
    /// with deliberate edge taps comes out right, and "see you " offers next-word guesses.
    func testTapAdjust() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        switchToFrizi(app, field)
        /// A tap at a key's edge: dx 0 is its left edge, 1 its right edge.
        func edge(_ key: String, _ dx: CGFloat) { el(app, key).coordinate(withNormalizedOffset: CGVector(dx: dx, dy: 0.5)).tap() }
        // "the" aimed at, but the middle tap lands on g's right edge.
        edge("k.0.t", 0.5); edge("k.1.g", 0.95); edge("k.0.e", 0.5)
        let first = field.value as? String ?? ""
        print("LINGO edge taps t, g-right-edge, e -> \(first)")
        XCTAssertEqual(first, "The")
        shot("tap-1-tge-is-the")
        // "then see you ": the last e of "see" lands on w's right edge, the u of "you" on i's left edge.
        typeKeys(app, "n s"); edge("k.0.e", 0.5); edge("k.0.w", 0.95)
        typeKeys(app, " yo"); edge("k.0.i", 0.05); typeKeys(app, " ")
        let sentence = field.value as? String ?? ""
        print("LINGO edge-tapped sentence -> \(sentence)")
        XCTAssertEqual(sentence, "Then see you ")
        let slots = (0..<3).map { el(app, "suggest.\($0)") }
        XCTAssertTrue(slots[0].waitForExistence(timeout: 3), "no next-word guesses")
        let guesses = slots.filter(\.exists).map(\.label)
        print("LINGO next words after 'see you': \(guesses.joined(separator: " | "))")
        XCTAssertTrue(guesses.contains("tomorrow"), "no 'tomorrow' after 'see you'")
        shot("tap-2-next-words")
        slots.first { $0.label == "tomorrow" }?.tap()
        XCTAssertEqual(field.value as? String, "Then see you tomorrow ")
        Thread.sleep(forTimeInterval: 0.6)
        shot("tap-3-picked-next-word")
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

    /// Setup step 3: after the first lesson ends, the screen moves on by itself (no Continue tap).
    /// Shots: "step3-1-chip" shows the Tilde button on the bar, "step3-next" the screen after step 3.
    func testStep3AutoAdvance() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: false)
        switchToFrizi(app, field)
        typeKeys(app, "I'll be there tomorrow ")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "no Tilde button on the bar")
        Thread.sleep(forTimeInterval: 0.8)
        shot("step3-1-chip")
        chip.tap()
        // One tap must show the panel at once (Tilde thinking), not after the lesson loads.
        Thread.sleep(forTimeInterval: 0.4)
        shot("step3-1b-just-tapped")
        // Tap through whatever cards the lesson has; stop when step 3 leaves the screen.
        let tryField = el(app, "tryit.field")
        var lessonOver = false
        // One shot per card: "step3-card1-introduce", "step3-card2-recognize", …
        var cards = 0, built = false
        func cardShot(_ kind: String) { cards += 1; shot("step3-card\(cards)-\(kind)") }
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline && tryField.exists {
            if !lessonOver && el(app, "chip.teach").exists && !el(app, "card.word").exists && !el(app, "tile.0").exists { lessonOver = true; shot("step3-2-lesson-closed") }
            for id in ["introduce.continue", "option.right", "result.continue", "send.spanish"] where el(app, id).exists && el(app, id).isHittable {
                switch id {
                case "introduce.continue": cardShot("introduce")
                case "option.right": cardShot(el(app, "ladder.recall").exists ? "recall" : "recognize")
                case "send.spanish": cardShot("final")
                default: break
                }
                el(app, id).tap(); Thread.sleep(forTimeInterval: 0.7)
            }
            if !built && el(app, "tile.0").exists && el(app, "tile.0").isHittable { built = true; cardShot("build") }
            for k in 0..<20 { let t = el(app, "tile.\(k)"); if t.exists && t.isHittable { t.tap(); Thread.sleep(forTimeInterval: 0.4) } }
            Thread.sleep(forTimeInterval: 0.5)
        }
        // Never tapped Continue on step 3: the field must be gone by itself.
        XCTAssertFalse(tryField.exists, "step 3 did not move on after the lesson")
        Thread.sleep(forTimeInterval: 1.0)
        shot("step3-next")
    }

    /// Keyboard memory marks for an outside sampler (phys_footprint): idle, after a lesson with audio (speak taps,
    /// muted), then after 3 more sentences. Each mark holds still for 8 s.
    func testKeyboardMemory() throws {
        enableKeyboardInSettings()
        // FZ_EXTRA: extra launch arguments for a comparison run, e.g. "-fzKeyboardDirectFM 1".
        let extra = ProcessInfo.processInfo.environment["FZ_EXTRA"].map { $0.split(separator: " ").map(String.init) } ?? []
        let (app, field) = launchTryIt(forceNoAI: false, extra: extra)
        switchToFrizi(app, field)
        let mark: (String) -> Void = { name in
            Thread.sleep(forTimeInterval: 3)
            print("LINGO mem-mark \(name) at \(Int(Date().timeIntervalSince1970))")
            Thread.sleep(forTimeInterval: 8)
        }
        mark("idle")
        runLesson(app, field, prefix: nil, source: nil)
        mark("lesson")
        for line in ["  I need coffee now  ", "See you at the station  ", "The meeting is late  "] {
            typeKeys(app, line)
            Thread.sleep(forTimeInterval: 2.5)
        }
        mark("typed3")
    }

    /// Default keyboard (no debug flag): Spanish, Korean and Japanese lessons made on the phone, badge "on-device".
    func testOnDeviceDefault() throws {
        enableKeyboardInSettings()
        for code in ["es", "ko", "ja"] {
            let (app, field) = launchTryIt(forceNoAI: false, language: code)
            runLesson(app, field, prefix: "ondevice-\(code)-", source: "ondevice")
            app.terminate()
        }
    }

    /// Firebase's on-device engine fails (debug flag): FoundationModels directly makes the lesson, still "on-device".
    func testOnDeviceFallback() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: false, extra: ["-fzFailFirebaseOnDevice", "1"])
        runLesson(app, field, prefix: "fallback-es-", source: "ondevice")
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
        typeKeys(app, "I'll be there tomorrow ")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "no chip")
        chip.tap()
        let failedText = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Couldn'")).firstMatch
        XCTAssertTrue(failedText.waitForExistence(timeout: 30), "no calm failure state")
        XCTAssertEqual(el(app, "lesson.failed.reason").label, "debug: forced failure", "failed card has no reason code")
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
        XCTAssertTrue(el(app, "chip.failed").label.hasSuffix("debug: forced failure"), "failed chip has no reason code")
        Thread.sleep(forTimeInterval: 0.6)
        shot("fail-2-chip")
    }

    /// No Apple Intelligence (forced): one tapped sentence goes to Gemini, badge "cloud".
    func testCloudLesson() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        runLesson(app, field, prefix: "cloud-", source: "cloud")
    }

    /// Keyboard memory across fresh keyboards, no network: type, tap the chip (forced cloud failure), close, quit.
    /// The keyboard logs "LINGO keyboard appear memMB=…" for each one.
    func testKeyboardSessionsMemory() throws {
        enableKeyboardInSettings()
        for (i, line) in ["I'll be there tomorrow ", "We need more coffee ", "My dog loves the park ", "I am going home now ", "She reads a book tonight ", "See you at the cafe "].enumerated() {
            let (app, field) = launchTryIt(forceNoAI: true, failCloud: true)
            switchToFrizi(app, field)
            typeKeys(app, line)
            let chip = el(app, "chip.teach")
            XCTAssertTrue(chip.waitForExistence(timeout: 15), "no chip in run \(i)")
            chip.tap()
            XCTAssertTrue(el(app, "lesson.failed.close").waitForExistence(timeout: 10), "no failed card in run \(i)")
            el(app, "lesson.failed.close").tap()
            Thread.sleep(forTimeInterval: 1)
            app.terminate()
        }
    }

    /// One cloud lesson each in Korean, Chinese and Japanese on the word-first cards.
    func testCloudLessonAsian() throws {
        enableKeyboardInSettings()
        for lang in ["ko", "zh", "ja"] {
            let (app, field) = launchTryIt(forceNoAI: true, language: lang)
            runLesson(app, field, prefix: "cloud-\(lang)-", source: "cloud")
            app.terminate()
        }
    }

    /// Cloud path speed, five fresh keyboards: tap the chip, then the panel, the first card and the whole lesson.
    /// The app writes the exact "LINGO timing tap→…" lines; this test drives the taps and saves the frames.
    func testCloudTiming() throws {
        enableKeyboardInSettings()
        let lines = ["I'll be there tomorrow ", "We need more coffee ", "My dog loves the park ", "I am going home now ", "She reads a book tonight "]
        let firstCard = ProcessInfo.processInfo.environment["FIRST_CARD_ID"] ?? "card.word"
        for (i, line) in lines.enumerated() {
            // Run 0 also makes the Gemini voice clips (muted, never played), to time them.
            let (app, field) = launchTryIt(forceNoAI: true, extra: i == 0 ? ["-fzMakeClips"] : [])
            switchToFrizi(app, field)
            typeKeys(app, line)
            let chip = el(app, "chip.teach")
            XCTAssertTrue(chip.waitForExistence(timeout: 15), "no chip for \(line)")
            Thread.sleep(forTimeInterval: 1.5)
            chip.tap()
            let tapAt = Date()
            XCTAssertTrue(el(app, "lesson.close").waitForExistence(timeout: 5), "no panel")
            print("LINGO run \(i) testPanelMs=\(Int(Date().timeIntervalSince(tapAt) * 1000))")
            shot("timing-\(i)-a-panel")
            XCTAssertTrue(el(app, firstCard).waitForExistence(timeout: 30), "no first card")
            print("LINGO run \(i) testCardMs=\(Int(Date().timeIntervalSince(tapAt) * 1000))")
            Thread.sleep(forTimeInterval: 0.8)
            shot("timing-\(i)-b-card")
            if i == 0 { Thread.sleep(forTimeInterval: 8) }
            app.terminate()
        }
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

    /// Not annoying: no chip while typing; after a finished word and the pause a small circle joins the right end of the
    /// bar (suggestions stay on the left); typing on hides it.
    func testChipRules() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true)
        switchToFrizi(app, field)
        typeKeys(app, "see you soon ")
        XCTAssertFalse(el(app, "chip.teach").exists, "chip showed while typing")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 6), "no chip after the pause")
        Thread.sleep(forTimeInterval: 0.8)
        print("LINGO circle frame=\(chip.frame) label=\(chip.label) suggest0=\(el(app, "suggest.0").exists)")
        XCTAssertLessThanOrEqual(chip.frame.width, 50, "the chip is not a small circle")
        XCTAssertGreaterThanOrEqual(chip.frame.width, 44, "hit area under 44 pt")
        XCTAssertEqual(chip.label, "Teach me this — keep your streak")
        XCTAssertFalse(el(app, "chip.dismiss").exists, "the old ✕ is still there")
        shot("rules-1-chip")
        typeKeys(app, "and")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertFalse(el(app, "chip.teach").exists, "chip stayed while typing on")
        shot("rules-2-typing-on")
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
        typeKeys(app, "I'll be there tomorrow ")
        XCTAssertTrue(el(app, "chip.fullaccess").waitForExistence(timeout: 10), "no Full Access chip")
        XCTAssertFalse(el(app, "chip.teach").exists)
        XCTAssertFalse(el(app, "chip.failed").exists)
        Thread.sleep(forTimeInterval: 0.6)
        shot("access-1-fullaccess-chip")
        // The chip opens the app's Full Access help through a frizi:// link.
        el(app, "chip.fullaccess").tap()
        XCTAssertTrue(app.staticTexts["Allow Full Access"].waitForExistence(timeout: 8), "chip did not open the Full Access help")
        Thread.sleep(forTimeInterval: 0.8)
        shot("access-2-fullaccess-help")
        enableKeyboardInSettings(fullAccess: true)
    }

    /// No Apple Intelligence, Full Access on, no consent yet: the chip asks for consent (never a failure) and
    /// opens the app's consent screen.
    func testCloudNeedsConsent() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true, consent: false)
        switchToFrizi(app, field)
        typeKeys(app, "I'll be there tomorrow ")
        XCTAssertTrue(el(app, "chip.consent").waitForExistence(timeout: 10), "no consent chip")
        XCTAssertFalse(el(app, "chip.failed").exists)
        Thread.sleep(forTimeInterval: 0.6)
        shot("consent-1-chip")
        el(app, "chip.consent").tap()
        let allow = el(app, "consent.allow")
        XCTAssertTrue(allow.waitForExistence(timeout: 8), "chip did not open the consent screen")
        Thread.sleep(forTimeInterval: 0.8)
        shot("consent-2-screen")
        allow.tap()
        XCTAssertFalse(allow.waitForExistence(timeout: 2) && allow.isHittable, "consent sheet did not close")
    }

    /// Layout check for one simulator size and appearance (set by the runner): the keys and the chip bar, then the
    /// panel open (forced failure, no model call). SHOT_DIR gets one folder per size and mode.
    func testKeyboardLayoutShots() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true, failCloud: true)
        switchToFrizi(app, field)
        typeKeys(app, "I'll be there tomorrow ")
        Thread.sleep(forTimeInterval: 0.5)
        let p = el(app, "k.0.p"), q = el(app, "k.0.q"), ret = el(app, "return")
        let screenW = app.windows.firstMatch.frame.width
        print("LINGO layout screen=\(screenW) q=\(q.frame) p=\(p.frame) return=\(ret.frame)")
        XCTAssertLessThanOrEqual(p.frame.maxX, screenW, "p key is cut off")
        XCTAssertLessThanOrEqual(ret.frame.maxX, screenW, "return key is cut off")
        XCTAssertEqual(q.frame.minX, screenW - p.frame.maxX, accuracy: 1.5, "side insets differ")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "no chip")
        Thread.sleep(forTimeInterval: 0.6)
        shot("1-keys-and-chip")
        chip.tap()
        XCTAssertTrue(el(app, "lesson.failed.reason").waitForExistence(timeout: 15), "no failed panel")
        Thread.sleep(forTimeInterval: 0.8)
        shot("2-panel-open")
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

    /// fix11: dark appearance (set the simulator to dark first). The chip in Frizi's Try-it field (the app is light-only),
    /// then a lesson in Messages, which follows the system: keys, flame circle and lesson cards.
    func testDarkKeyboard() throws {
        let look = ProcessInfo.processInfo.environment["APPEARANCE"] ?? "dark"
        enableKeyboardInSettings()
        // On-device lessons (free in the simulator); the flags stay in the App Group for Messages too.
        let (app, field) = launchTryIt(forceNoAI: false)
        Thread.sleep(forTimeInterval: 1.5)
        // Before the switch: Apple's own keyboard in the light-only app, for comparison.
        shot("\(look)-0-tryit-apple-keyboard")
        switchToFrizi(app, field)
        typeKeys(app, "I'll be there tomorrow ")
        XCTAssertTrue(el(app, "chip.teach").waitForExistence(timeout: 10), "no chip in Try it")
        Thread.sleep(forTimeInterval: 0.8)
        shot("\(look)-1-tryit-chip")

        let msgs = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        msgs.launchArguments = []
        msgs.terminate()
        msgs.launch()
        for label in ["Continue", "Not Now", "OK", "Cancel"] where msgs.buttons[label].waitForExistence(timeout: 1) { msgs.buttons[label].tap() }
        // iOS 26.4 Messages shows no compose button on a fresh simulator: open the first conversation.
        let thread = msgs.cells.firstMatch
        XCTAssertTrue(thread.waitForExistence(timeout: 10), "no conversation in Messages")
        thread.tap()
        let body = msgs.descendants(matching: .any).matching(NSPredicate(format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 10), "no message field")
        body.tap()
        switchToFrizi(msgs, body)
        Thread.sleep(forTimeInterval: 0.8)
        shot("\(look)-2-messages-keys")
        typeKeys(msgs, "I'll be there tomorrow ")
        let chip = el(msgs, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "no chip in Messages")
        Thread.sleep(forTimeInterval: 0.8)
        shot("\(look)-3-messages-chip")
        chip.tap()
        let intro = el(msgs, "introduce.continue")
        let deadline = Date().addingTimeInterval(60)
        while Date() < deadline && !intro.exists && !el(msgs, "card.word").exists && !el(msgs, "lesson.failed.reason").exists { Thread.sleep(forTimeInterval: 0.5) }
        Thread.sleep(forTimeInterval: 0.8)
        shot("\(look)-4-messages-card")
        if intro.exists {
            intro.tap()
            XCTAssertTrue(el(msgs, "card.word").waitForExistence(timeout: 5), "no check card")
            Thread.sleep(forTimeInterval: 0.8)
            shot("\(look)-5-messages-check")
            el(msgs, "option.right").tap()
            XCTAssertTrue(el(msgs, "result.continue").waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.7)
            shot("\(look)-6-messages-right")
        }
    }

    /// The 90-second demo: run with "xcrun simctl io recordVideo"; each step writes "<epoch> <caption>" to
    /// SHOT_DIR/marks.txt, which the trim script uses to cut and caption the video.
    func testDemoVideo() throws {
        let marks = shotDir.map { URL(fileURLWithPath: $0).appendingPathComponent("marks.txt") }
        func mark(_ caption: String) {
            guard let marks else { return }
            let line = "\(Date().timeIntervalSince1970) \(caption)\n"
            if let h = try? FileHandle(forWritingTo: marks) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
            else { try? line.write(to: marks, atomically: true, encoding: .utf8) }
        }
        enableKeyboardInSettings()
        func launch(_ args: [String]) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = args + ["-fzMuteSpeech", "1", "-fzLanguage", "es"]
            if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
            app.launch()
            return app
        }

        // Onboarding, language pick, keyboard setup.
        var app = launch(["-fzScreen", "1"])
        Thread.sleep(forTimeInterval: 2)
        mark("Onboarding")
        Thread.sleep(forTimeInterval: 2)
        app.buttons["Get started"].tap()
        XCTAssertTrue(el(app, "lang.es").waitForExistence(timeout: 5))
        mark("Pick a language")
        Thread.sleep(forTimeInterval: 1)
        el(app, "lang.es").tap()
        Thread.sleep(forTimeInterval: 1.2)
        // Level, goal, time; screen 06 animates without end (XCTest never sees it idle), so the plan is shown from 07.
        for title in ["Continue", "Continue", "I'm committed"] { app.buttons[title].tap(); Thread.sleep(forTimeInterval: 1.2) }
        app.terminate()
        app = launch(["-fzScreen", "7"])
        Thread.sleep(forTimeInterval: 2)
        app.terminate()
        app = launch(["-fzScreen", "8"])
        mark("Keyboard setup")
        Thread.sleep(forTimeInterval: 2.5)
        app.terminate()
        app = launch(["-fzScreen", "9"])
        Thread.sleep(forTimeInterval: 2.5)
        app.terminate()

        // Try-it field with the Frizi keyboard: on-device fails in the keyboard here, so the cloud answers.
        let captions = ["1-chip": "Type in any app: chip appears", "2-picture-card": "Keyboard lesson: Cloud fallback",
                        "4-result": "¡Bien!", "5-final": "Send in Spanish"]
        onStep = { if let c = captions[$0] { mark(c) } }
        mark("Try it: type with the Frizi keyboard")
        let (tryApp, field) = launchTryIt(forceNoAI: false)
        runLesson(tryApp, field, prefix: nil, source: nil)
        onStep = nil
        tryApp.terminate()

        // Home, quiz from the deck, graded on-device, streak.
        app = launch(["-fzScreen", "14", "-forceOnDevice"])
        let demo = el(app, "deck.trydemo")
        if demo.waitForExistence(timeout: 3) { for _ in 0..<4 where !demo.isHittable { app.swipeUp() }; demo.tap(); app.swipeDown() }
        XCTAssertTrue(el(app, "home.startquiz").waitForExistence(timeout: 10))
        mark("Home")
        Thread.sleep(forTimeInterval: 2.5)
        el(app, "home.startquiz").tap()
        let check = el(app, "quiz.check")
        XCTAssertTrue(check.waitForExistence(timeout: 180), "no quiz")
        mark("Quiz from your deck: On-device")
        let keys = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'key.'"))
        for i in 0..<5 {
            if el(app, "streak.continue").exists { break }
            guard check.waitForExistence(timeout: 60) else { break }
            Thread.sleep(forTimeInterval: 1)
            keys.element(boundBy: 0).tap()
            Thread.sleep(forTimeInterval: 0.5)
            check.tap()
            let cont = el(app, "grade.continue")
            XCTAssertTrue(cont.waitForExistence(timeout: 120), "no grade")
            _ = el(app, "grade.tutor").waitForExistence(timeout: 60)
            if i == 0 { mark("Graded On-device, with an explanation") }
            Thread.sleep(forTimeInterval: 3)
            // The grade sheet sometimes moves on by itself (HANDOFF known item); tap only when it is still there.
            if cont.exists { cont.tap() }
        }
        XCTAssertTrue(el(app, "streak.continue").waitForExistence(timeout: 30), "no streak screen")
        mark("Streak")
        Thread.sleep(forTimeInterval: 3)
        app.terminate()

        // Tutor log.
        app = launch(["-fzScreen", "21"])
        XCTAssertTrue(el(app, "tutor.log").waitForExistence(timeout: 10))
        mark("Tutor agent: every tool call, On-device")
        Thread.sleep(forTimeInterval: 2.5)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        app.terminate()

        // A Korean keyboard lesson (cloud).
        onStep = { if $0 == "2-picture-card" { mark("Korean lesson: Cloud") } else if $0 == "5-final" { mark("Send in Korean") } }
        mark("Korean: type with the Frizi keyboard")
        let (koApp, koField) = launchTryIt(forceNoAI: true, language: "ko")
        runLesson(koApp, koField, prefix: nil, source: "cloud")
        onStep = nil
        mark("End")
    }

    /// The build-14 demo (90 s cut): Messages lessons (Korean on-device, Spanish cloud), the Path, the Tutor log,
    /// Japanese and Chinese cards. Each scene writes "<epoch> <id>" to SHOT_DIR/marks.txt for the cut script.
    /// DEMO_FROM=es starts at the Spanish scene, DEMO_FROM=path at the Path (for retakes).
    func testDemoVideo90() throws {
        let marks = shotDir.map { URL(fileURLWithPath: $0).appendingPathComponent("marks.txt") }
        func mark(_ id: String) {
            guard let marks else { return }
            let line = "\(Date().timeIntervalSince1970) \(id)\n"
            if let h = try? FileHandle(forWritingTo: marks) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
            else { try? line.write(to: marks, atomically: true, encoding: .utf8) }
        }
        func launch(_ args: [String], lang: String) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = args + ["-fzMuteSpeech", "1", "-fzLanguage", lang, "-fzChipsPerHour", "unlimited", "-fzCloudConsent", "1"]
            if let t = ProcessInfo.processInfo.environment["AppCheckDebugToken"] { app.launchEnvironment["AppCheckDebugToken"] = t }
            app.launch()
            return app
        }
        let from = ProcessInfo.processInfo.environment["DEMO_FROM"] ?? ""
        enableKeyboardInSettings()
        var app = XCUIApplication()
        let msgs = XCUIApplication(bundleIdentifier: "com.apple.MobileSMS")
        let body = msgs.descendants(matching: .any).matching(NSPredicate(format: "elementType == %d OR elementType == %d",
            XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue)).firstMatch
        func openThread() {
            msgs.activate()
            for label in ["Continue", "Not Now", "OK", "Cancel"] where msgs.buttons[label].waitForExistence(timeout: 1) { msgs.buttons[label].tap() }
            if !body.waitForExistence(timeout: 3) {
                let thread = msgs.cells.firstMatch
                XCTAssertTrue(thread.waitForExistence(timeout: 10), "no conversation in Messages")
                thread.tap()
            }
            XCTAssertTrue(body.waitForExistence(timeout: 10), "no message field")
            if !el(msgs, "k.0.q").waitForExistence(timeout: 2) { body.tap(); switchToFrizi(msgs, body) }
        }

        if from.isEmpty {
            // 1. Title over the welcome screen (Tilde).
            app = launch(["-fzScreen", "1"], lang: "ko")
            Thread.sleep(forTimeInterval: 1.5)
            mark("title")
            Thread.sleep(forTimeInterval: 8)
            app.terminate()

            // 2-4. Korean beginner in Messages, on-device. The app launch writes the flags to the App Group.
            app = launch(["-fzScreen", "14", "-fzForceNoAI", "0", "-fzMastery", "reset"], lang: "ko")
            Thread.sleep(forTimeInterval: 2)
            app.terminate()
            msgs.terminate()
            openThread()
            Thread.sleep(forTimeInterval: 1)
            mark("type")
            typeKeys(msgs, "I'll be there tomorrow ")
            let chip = el(msgs, "chip.teach")
            XCTAssertTrue(chip.waitForExistence(timeout: 30), "no chip in Messages")
            mark("chip")
            Thread.sleep(forTimeInterval: 2.5)
            chip.tap()
            mark("tap")
            let intro = el(msgs, "introduce.continue")
            XCTAssertTrue(intro.waitForExistence(timeout: 90), "no INTRODUCE card")
            Thread.sleep(forTimeInterval: 0.5)
            print("LINGO demo ko word=\(el(msgs, "introduce.word").label) ondevice=\(el(msgs, "lesson.badge.ondevice").exists) cloud=\(el(msgs, "lesson.badge.cloud").exists)")
            mark("introduce")
            Thread.sleep(forTimeInterval: 4.5)
            intro.tap()
            XCTAssertTrue(el(msgs, "ladder.recognize").waitForExistence(timeout: 5), "no RECOGNIZE")
            Thread.sleep(forTimeInterval: 0.5)
            mark("recognize")
            Thread.sleep(forTimeInterval: 2)
            el(msgs, "option.right").tap()
            XCTAssertTrue(el(msgs, "result.continue").waitForExistence(timeout: 5))
            mark("right")
            Thread.sleep(forTimeInterval: 3)
            el(msgs, "result.continue").tap()
            XCTAssertTrue(el(msgs, "k.0.q").waitForExistence(timeout: 10), "keys did not return")
        }

        if from.isEmpty || from == "es" {
            // 5. Spanish learner with known words, cloud after the tap: sentence tiles, Send in Spanish.
            let known = "es:estaré,allí,ahí,mañana,voy,estar,estoy,hola,gracias,sí,no,café,agua,casa,adiós,ahi,alli,estare,manana"
            app = launch(["-fzScreen", "14", "-fzForceNoAI", "1", "-fzMastery", "reset", "-fzKnown", known], lang: "es")
            Thread.sleep(forTimeInterval: 2)
            app.terminate()
            openThread()
            // Clear the line left by the Korean scene (cut from the video).
            for _ in 0..<26 { el(msgs, "delete").tap() }
            Thread.sleep(forTimeInterval: 0.8)
            typeKeys(msgs, "I'll be there tomorrow ")
            let esChip = el(msgs, "chip.teach")
            XCTAssertTrue(esChip.waitForExistence(timeout: 30), "no Spanish chip")
            Thread.sleep(forTimeInterval: 0.8)
            mark("es-chip")
            Thread.sleep(forTimeInterval: 1.2)
            esChip.tap()
            let next = el(msgs, "result.continue")
            let deadline = Date().addingTimeInterval(90)
            while Date() < deadline && !el(msgs, "tile.0").exists && !el(msgs, "card.word").exists && !el(msgs, "introduce.continue").exists { Thread.sleep(forTimeInterval: 0.3) }
            print("LINGO demo es ondevice=\(el(msgs, "lesson.badge.ondevice").exists) cloud=\(el(msgs, "lesson.badge.cloud").exists)")
            mark("es-card")
            for _ in 0..<4 {
                if el(msgs, "introduce.continue").exists { el(msgs, "introduce.continue").tap(); Thread.sleep(forTimeInterval: 0.6); continue }
                guard el(msgs, "card.word").exists else { break }
                Thread.sleep(forTimeInterval: 1.2)
                el(msgs, "option.right").tap()
                XCTAssertTrue(next.waitForExistence(timeout: 5))
                Thread.sleep(forTimeInterval: 0.5)
                next.tap()
                Thread.sleep(forTimeInterval: 0.6)
            }
            XCTAssertTrue(el(msgs, "tile.0").waitForExistence(timeout: 10), "no tiles")
            Thread.sleep(forTimeInterval: 0.5)
            mark("tiles")
            Thread.sleep(forTimeInterval: 1.5)
            for k in 0..<20 {
                if next.exists { break }
                let t = el(msgs, "tile.\(k)")
                guard t.exists else { break }
                t.tap()
                Thread.sleep(forTimeInterval: 0.45)
            }
            XCTAssertTrue(next.waitForExistence(timeout: 5), "tiles did not pass")
            Thread.sleep(forTimeInterval: 1)
            next.tap()
            XCTAssertTrue(el(msgs, "final.spanish").waitForExistence(timeout: 5))
            mark("final")
            Thread.sleep(forTimeInterval: 2)
            el(msgs, "send.spanish").tap()
            XCTAssertTrue(el(msgs, "k.0.q").waitForExistence(timeout: 5))
            mark("sent")
            Thread.sleep(forTimeInterval: 3)
            print("LINGO demo es field=\(body.value as? String ?? "")")
            msgs.terminate()
        }

        // 6. Path: Hangul letters, What sound, Build the character.
        app = launch(["-fzScreen", "22", "-fzMastery", "reset"], lang: "ko")
        XCTAssertTrue(el(app, "path.letters").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)
        mark("path")
        Thread.sleep(forTimeInterval: 1.8)
        el(app, "path.letters").tap()
        XCTAssertTrue(el(app, "letters.screen").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        mark("letters")
        Thread.sleep(forTimeInterval: 2.5)
        el(app, "letters.tile.ㄱ").tap()
        el(app, "letters.learn").tap()
        XCTAssertTrue(el(app, "introduce.continue").waitForExistence(timeout: 6))
        el(app, "introduce.continue").tap()
        XCTAssertTrue(el(app, "ladder.recognize").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        mark("whatsound")
        Thread.sleep(forTimeInterval: 1.6)
        el(app, "option.right").tap()
        Thread.sleep(forTimeInterval: 1.5)
        app.terminate()
        app = launch(["-fzScreen", "22", "-fzMastery", "reset", "-fzPathDone", "5"], lang: "ko")
        XCTAssertTrue(el(app, "path.lesson.1.6").waitForExistence(timeout: 10))
        startLesson(app, el(app, "path.lesson.1.6"))
        var found = false
        for _ in 0..<30 {
            Thread.sleep(forTimeInterval: 0.5)
            if el(app, "ladder.compose").exists {
                let sound = el(app, "compose.sound").label
                print("LINGO demo compose sound=\(sound)")
                if sound.lowercased().contains("meo") { found = true; break }
            }
            if el(app, "pathlesson.finished").exists { break }
            el(app, "lesson.skip").tap()
        }
        XCTAssertTrue(found, "no meo compose card")
        Thread.sleep(forTimeInterval: 0.4)
        mark("compose")
        Thread.sleep(forTimeInterval: 1.5)
        el(app, "compose.right.0").tap()
        Thread.sleep(forTimeInterval: 0.9)
        el(app, "compose.right.1").tap()
        _ = el(app, "result.continue").waitForExistence(timeout: 5)
        Thread.sleep(forTimeInterval: 2)
        app.terminate()

        // 7. Tutor agent: plan the day on-device (deck from the Spanish lesson), then the log in Profile.
        app = launch(["-fzScreen", "14", "-forceOnDevice"], lang: "es")
        Thread.sleep(forTimeInterval: 45)
        app.terminate()
        app = launch(["-fzScreen", "21", "-forceOnDevice"], lang: "es")
        XCTAssertTrue(el(app, "tutor.log").waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 0.8)
        mark("tutor")
        Thread.sleep(forTimeInterval: 2.5)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 2)
        app.terminate()

        // 8. Japanese and Chinese cards from the Path.
        for lang in ["ja", "zh"] {
            app = launch(["-fzScreen", "22", "-fzMastery", "reset"], lang: lang)
            XCTAssertTrue(el(app, "path.lesson.1.1").waitForExistence(timeout: 10))
            startLesson(app, el(app, "path.lesson.1.1"))
            XCTAssertTrue(el(app, "introduce.continue").waitForExistence(timeout: 6))
            Thread.sleep(forTimeInterval: 0.6)
            mark("\(lang)-introduce")
            Thread.sleep(forTimeInterval: 2.2)
            el(app, "introduce.continue").tap()
            _ = el(app, "option.right").waitForExistence(timeout: 5)
            Thread.sleep(forTimeInterval: 0.6)
            mark("\(lang)-check")
            Thread.sleep(forTimeInterval: 2)
            app.terminate()
        }
        mark("end")
    }

    /// Switch to our keyboard, type the sentence, take the lesson, send in Spanish, check the field.
    private func runLesson(_ app: XCUIApplication, _ field: XCUIElement, prefix: String?, source: String?) {
        let shot: (String) -> Void = { name in self.onStep?(name); if let prefix { self.shot(prefix + name) } }
        let ours = el(app, "k.0.q")
        let globe = app.buttons["Next keyboard"]
        for i in 0..<10 where !ours.waitForExistence(timeout: 2) {
            // iOS shows a one-time "Quickly Change Keyboards" tip on some phones (SE); it covers the keys.
            let tip = app.buttons["Continue"]
            if tip.exists && app.staticTexts["Quickly Change Keyboards"].exists { tip.tap(); continue }
            if globe.exists { globe.tap() } else if i % 3 == 2 { field.tap() }
        }
        XCTAssertTrue(ours.exists, "Frizi keyboard not shown")

        typeKeys(app, "I'll be there tomorrow ")
        XCTAssertTrue((field.value as? String ?? "").trimmingCharacters(in: .whitespaces).hasSuffix("I'll be there tomorrow"), "typed text: \(field.value ?? "")")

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

        // Ladder: an INTRODUCE card (new word) first if the learner does not know it, then the checks.
        let intro = el(app, "introduce.continue")
        let firstCard = Date().addingTimeInterval(90)
        while Date() < firstCard && !el(app, "card.word").exists && !intro.exists { Thread.sleep(forTimeInterval: 0.5) }
        if intro.exists {
            Thread.sleep(forTimeInterval: 0.8)
            shot("2-introduce")
            intro.tap()
        }
        // Word cards: one per key word. On the first, a wrong pick first, then the right one.
        XCTAssertTrue(el(app, "card.word").waitForExistence(timeout: 10), "no word card")
        print("LINGO chipToCardMs=\(Int(Date().timeIntervalSince(chipAt) * 1000))")
        Thread.sleep(forTimeInterval: 0.8)
        if let source { XCTAssertTrue(el(app, "lesson.badge.\(source)").exists, "badge is not \(source)") }
        print("LINGO lesson badge ondevice=\(el(app, "lesson.badge.ondevice").exists) cloud=\(el(app, "lesson.badge.cloud").exists)")
        shot("2-word-card")
        print("LINGO card tree: \(app.debugDescription)")
        let next = el(app, "result.continue")
        var cardNo = 0
        while el(app, "card.word").exists && cardNo < 3 {
            if cardNo == 0 {
                let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'option.wrong'")).firstMatch
                XCTAssertTrue(wrong.exists, "no wrong option")
                wrong.tap()
                Thread.sleep(forTimeInterval: 1.0)
                XCTAssertFalse(next.exists, "a wrong pick showed the result bar")
            }
            el(app, "option.right").tap()
            XCTAssertTrue(next.waitForExistence(timeout: 5), "no result bar after the right pick")
            Thread.sleep(forTimeInterval: 0.7)
            shot("4-result-\(cardNo)")
            // ¡Bien! speaks the word: a cached clip if one is ready (muted: planned and loaded, never played).
            let wordSpeak = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'speak'")).element(boundBy: 0)
            if wordSpeak.exists {
                wordSpeak.tap()
                Thread.sleep(forTimeInterval: 0.5)
                print("LINGO word speak label=\(wordSpeak.label) value=\(wordSpeak.value as? String ?? "")")
            }
            next.tap()
            Thread.sleep(forTimeInterval: 0.8)
            cardNo += 1
            if el(app, "card.word").exists { shot("2-word-card-\(cardNo)") }
        }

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
            // The plan: a cached clip, else an installed Apple voice id (never played in tests).
            XCTAssertTrue(v.hasSuffix("normal") && (v.hasPrefix("voice com.apple") || v.hasPrefix("clip ")), "speak request not recorded: \(v)")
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
        if (el(app, "lesson.badge.ondevice").exists || source == "ondevice") && line.range(of: "^[A-Za-zÁÉÍÓÚáéíóúñÑ¿¡ ,.!?]+$", options: .regularExpression) != nil {
            XCTAssertTrue(value.lowercased().range(of: "estar[ée]|voy a estar", options: .regularExpression) != nil, "expected the Spanish future, got \(value)")
        }
        Thread.sleep(forTimeInterval: 1.5)
    }

    // MARK: Progression (fix9): never tested on unseen material

    /// The Path: Home → Your path → Hangul basics lesson 1, every screen.
    func testPathKorean() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "14", "-fzLanguage", ProcessInfo.processInfo.environment["PATH_LANG"] ?? "ko", "-fzMastery", "reset", "-fzMuteSpeech", "1"]
        app.launch()
        let home = el(app, "home.path")
        XCTAssertTrue(home.waitForExistence(timeout: 10), "no Your path on Home")
        Thread.sleep(forTimeInterval: 1)
        shot("path-0-home")
        home.tap()
        let first = el(app, "path.lesson.1.1")
        XCTAssertTrue(first.waitForExistence(timeout: 5), "no lesson 1")
        XCTAssertFalse(el(app, "path.lesson.1.2").isEnabled, "lesson 2 is open before lesson 1")
        Thread.sleep(forTimeInterval: 0.8)
        shot("path-1-units")
        startLesson(app, first)
        let next = el(app, "result.continue")
        var n = 0
        while !el(app, "pathlesson.finished").exists && n < 20 {
            n += 1
            Thread.sleep(forTimeInterval: 0.9)
            if el(app, "introduce.continue").exists {
                shot("path-2-step\(n)-introduce")
                el(app, "introduce.continue").tap()
                continue
            }
            let kind = el(app, "ladder.recognize").exists ? "recognize" : "recall"
            shot("path-2-step\(n)-\(kind)")
            if n == 2 {
                let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'option.wrong'")).firstMatch
                XCTAssertTrue(wrong.exists, "no wrong option")
                wrong.tap()
                Thread.sleep(forTimeInterval: 0.8)
                shot("path-2-step\(n)-\(kind)-wrong")
            }
            el(app, "option.right").tap()
            XCTAssertTrue(next.waitForExistence(timeout: 5), "no result bar")
            Thread.sleep(forTimeInterval: 0.7)
            shot("path-2-step\(n)-\(kind)-right")
            next.tap()
        }
        XCTAssertTrue(el(app, "pathlesson.finished").waitForExistence(timeout: 5), "lesson did not finish")
        Thread.sleep(forTimeInterval: 0.8)
        shot("path-3-done")
        el(app, "pathlesson.done").tap()
        XCTAssertTrue(el(app, "path.lesson.1.2").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(el(app, "path.lesson.1.2").isEnabled, "lesson 2 did not open")
        shot("path-4-lesson2-open")
    }

    /// fix10: the Korean letters chart, "What sound does this make?" (a tap on a choice speaks), and Skip.
    func testPathLettersAndSkip() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "14", "-fzLanguage", "ko", "-fzMastery", "reset", "-fzMuteSpeech", "1"]
        app.launch()
        XCTAssertTrue(el(app, "home.path").waitForExistence(timeout: 10))
        el(app, "home.path").tap()
        let letters = el(app, "path.letters")
        XCTAssertTrue(letters.waitForExistence(timeout: 5), "no Letters row")
        letters.tap()
        XCTAssertTrue(el(app, "letters.screen").waitForExistence(timeout: 5), "no letters chart")
        Thread.sleep(forTimeInterval: 0.8)
        shot("path-letters-grid")
        el(app, "letters.tile.ㄱ").tap()
        el(app, "letters.learn").tap()
        let intro = el(app, "introduce.continue")
        XCTAssertTrue(intro.waitForExistence(timeout: 6), "Learn the letters did not open a lesson")
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(el(app, "lesson.skip").exists, "no Skip on INTRODUCE")
        shot("path-skip-introduce")
        intro.tap()
        XCTAssertTrue(el(app, "ladder.recognize").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        shot("path-what-sound")
        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'option.wrong'")).firstMatch
        wrong.tap()
        Thread.sleep(forTimeInterval: 0.6)
        el(app, "option.right").tap()
        XCTAssertTrue(el(app, "result.continue").waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.7)
        shot("path-what-sound-right")
        el(app, "result.continue").tap()
        // Skip the next card: the lesson moves on.
        let before = el(app, "pathlesson.progress").label
        el(app, "lesson.skip").tap()
        Thread.sleep(forTimeInterval: 0.8)
        print("LINGO skip progress \(before) -> \(el(app, "pathlesson.progress").label)")
        XCTAssertNotEqual(before, el(app, "pathlesson.progress").label, "Skip did not move on")
        shot("path-after-skip")
        // Skip to the end: the lesson ends cleanly.
        for _ in 0..<12 where !el(app, "pathlesson.finished").exists && el(app, "lesson.skip").exists {
            el(app, "lesson.skip").tap(); Thread.sleep(forTimeInterval: 0.6)
        }
        XCTAssertTrue(el(app, "pathlesson.finished").exists || el(app, "path.letters").exists, "skipping the last card did not end the lesson")
        shot("path-skip-end")
    }

    /// fix10: Chinese words in the Path: pinyin above the hanzi on the card and on every choice.
    func testPathChineseReadings() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "14", "-fzLanguage", "zh", "-fzMastery", "reset", "-fzMuteSpeech", "1"]
        app.launch()
        XCTAssertTrue(el(app, "home.path").waitForExistence(timeout: 10))
        el(app, "home.path").tap()
        for lesson in 1...3 {
            let node = el(app, "path.lesson.1.\(lesson)")
            XCTAssertTrue(node.waitForExistence(timeout: 5))
            startLesson(app, node)
            var n = 0
            while !el(app, "pathlesson.finished").exists && n < 20 {
                n += 1
                Thread.sleep(forTimeInterval: 0.8)
                if el(app, "introduce.continue").exists {
                    if lesson == 3 { shot("zh-introduce-\(n)") }
                    el(app, "introduce.continue").tap(); continue
                }
                if lesson == 3 { shot("zh-\(el(app, "ladder.recall").exists ? "recall" : "recognize")-\(n)") }
                el(app, "option.right").tap()
                XCTAssertTrue(el(app, "result.continue").waitForExistence(timeout: 5))
                el(app, "result.continue").tap()
            }
            XCTAssertTrue(el(app, "pathlesson.finished").waitForExistence(timeout: 5))
            el(app, "pathlesson.done").tap()
        }
    }

    /// fix11: one or more Path lessons in any language, every card kind (INTRODUCE, picture choices, "Build the character",
    /// RECOGNIZE, RECALL). PATH_LANG (ko), PATH_DONE (lessons already done, opens the next), PATH_LESSONS (1).
    /// The first picture and compose card get one wrong try first.
    /// The traveller unit: in ja and ko, open the Trip unit (Unit 2) and play its "Food" lesson to the end, a shot per card.
    func testPathTripFood() throws {
        for lang in ["ja", "ko"] {
            let app = XCUIApplication()
            app.launchArguments = ["-fzScreen", "22", "-fzLanguage", lang, "-fzMastery", "reset", "-fzTripDone", "2", "-fzMuteSpeech", "1"]
            app.launch()
            XCTAssertTrue(el(app, "path.unit.1").waitForExistence(timeout: 10), "\(lang): no Path")
            let food = el(app, "path.lesson.2.3")
            var swipes = 0
            while !(food.exists && food.isHittable) && swipes < 12 { app.swipeUp(velocity: .slow); swipes += 1 }
            XCTAssertTrue(food.isHittable, "\(lang): no Trip lesson 3")
            XCTAssertTrue(food.isEnabled, "\(lang): Food is locked")
            XCTAssertFalse(el(app, "path.lesson.2.4").isEnabled, "\(lang): lesson 4 is open before Food")
            Thread.sleep(forTimeInterval: 0.6)
            shot("trip-\(lang)-0-path")
            startLesson(app, food)
            var n = 0
            while !el(app, "pathlesson.finished").exists && n < 40 {
                n += 1
                Thread.sleep(forTimeInterval: 0.9)
                let tag = "trip-\(lang)-\(String(format: "%02d", n))"
                if el(app, "introduce.continue").exists {
                    shot("\(tag)-introduce")
                    el(app, "introduce.continue").tap(); continue
                }
                let kind = el(app, "ladder.picture").exists ? "picture" : el(app, "ladder.recall").exists ? "recall" : "recognize"
                shot("\(tag)-\(kind)")
                el(app, "option.right").tap()
                XCTAssertTrue(el(app, "result.continue").waitForExistence(timeout: 5), "no result bar at \(tag)")
                Thread.sleep(forTimeInterval: 0.6)
                shot("\(tag)-right")
                el(app, "result.continue").tap()
            }
            XCTAssertTrue(el(app, "pathlesson.finished").waitForExistence(timeout: 5), "\(lang): Food did not finish")
            Thread.sleep(forTimeInterval: 0.6)
            shot("trip-\(lang)-done")
            el(app, "pathlesson.done").tap()
            let hotel = el(app, "path.lesson.2.4")
            XCTAssertTrue(hotel.waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.8)
            XCTAssertTrue(hotel.isEnabled, "\(lang): lesson 4 did not open")
            shot("trip-\(lang)-next-open")
            app.terminate()
        }
    }

    func testPathAnyLesson() throws {
        let env = ProcessInfo.processInfo.environment
        let lang = env["PATH_LANG"] ?? "ko", done = Int(env["PATH_DONE"] ?? "0") ?? 0, count = Int(env["PATH_LESSONS"] ?? "1") ?? 1
        let app = XCUIApplication()
        app.launchArguments = ["-fzScreen", "22", "-fzLanguage", lang, "-fzMastery", "reset", "-fzPathDone", "\(done)", "-fzMuteSpeech", "1"]
        app.launch()
        var wrongTried: Set<String> = []
        for lesson in (done + 1)...(done + count) {
            let node = el(app, "path.lesson.1.\(lesson)")
            XCTAssertTrue(node.waitForExistence(timeout: 10), "no lesson \(lesson)")
            if lesson == done + 1 { Thread.sleep(forTimeInterval: 0.8); shot("\(lang)-path") }
            startLesson(app, node)
            var n = 0
            while !el(app, "pathlesson.finished").exists && n < 30 {
                n += 1
                Thread.sleep(forTimeInterval: 0.9)
                let tag = "\(lang)-l\(lesson)-\(String(format: "%02d", n))"
                if el(app, "introduce.continue").exists {
                    shot("\(tag)-introduce")
                    el(app, "introduce.continue").tap(); continue
                }
                if el(app, "ladder.compose").exists {
                    shot("\(tag)-compose")
                    if !wrongTried.contains("compose") {
                        wrongTried.insert("compose")
                        let wrong = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'compose.wrong'")).firstMatch
                        if wrong.exists {
                            // A wrong letter with the right partner: the box shows the wrong syllable, then shakes and empties.
                            wrong.tap()
                            el(app, wrong.label.unicodeScalars.first.map { (0x314F...0x3163).contains($0.value) } == true ? "compose.right.0" : "compose.right.1").tap()
                            Thread.sleep(forTimeInterval: 0.3)
                            shot("\(tag)-compose-wrong")
                            Thread.sleep(forTimeInterval: 0.8)
                        }
                    }
                    el(app, "compose.right.0").tap()
                    Thread.sleep(forTimeInterval: 0.4)
                    shot("\(tag)-compose-half")
                    el(app, "compose.right.1").tap()
                } else {
                    let kind = el(app, "ladder.picture").exists ? "picture" : el(app, "ladder.recall").exists ? "recall" : "recognize"
                    shot("\(tag)-\(kind)")
                    if kind == "picture" && !wrongTried.contains(kind) {
                        wrongTried.insert(kind)
                        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'option.wrong'")).firstMatch.tap()
                        Thread.sleep(forTimeInterval: 0.6)
                        shot("\(tag)-picture-wrong")
                    }
                    el(app, "option.right").tap()
                }
                XCTAssertTrue(el(app, "result.continue").waitForExistence(timeout: 5), "no result bar at \(tag)")
                Thread.sleep(forTimeInterval: 0.7)
                shot("\(tag)-right")
                el(app, "result.continue").tap()
            }
            XCTAssertTrue(el(app, "pathlesson.finished").waitForExistence(timeout: 5), "lesson \(lesson) did not finish")
            Thread.sleep(forTimeInterval: 0.6)
            shot("\(lang)-l\(lesson)-done")
            el(app, "pathlesson.done").tap()
        }
    }

    /// Korean beginner in the keyboard: "I'll be there tomorrow" teaches one word (INTRODUCE, then RECOGNIZE), no tiles.
    func testKoreanBeginnerLesson() throws {
        enableKeyboardInSettings()
        let (app, field) = launchTryIt(forceNoAI: true, language: "ko", extra: ["-fzMastery", "reset"])
        switchToFrizi(app, field)
        typeKeys(app, "I'll be there tomorrow ")
        let chip = el(app, "chip.teach")
        XCTAssertTrue(chip.waitForExistence(timeout: 20), "no chip")
        chip.tap()
        let intro = el(app, "introduce.continue")
        XCTAssertTrue(intro.waitForExistence(timeout: 90), "no INTRODUCE card")
        Thread.sleep(forTimeInterval: 1.0)
        print("LINGO introduce word=\(el(app, "introduce.word").label) reading=\(el(app, "introduce.reading").label) syllables=\(el(app, "introduce.syllables").label) meaning=\(el(app, "introduce.meaning").label)")
        XCTAssertTrue(el(app, "introduce.syllables").exists, "no syllable breakdown")
        XCTAssertTrue(el(app, "lesson.skip").exists, "no Skip in the keyboard lesson")
        shot("ko-1-introduce")
        intro.tap()
        XCTAssertTrue(el(app, "ladder.recognize").waitForExistence(timeout: 5), "no RECOGNIZE after INTRODUCE")
        Thread.sleep(forTimeInterval: 0.8)
        shot("ko-2-recognize")
        el(app, "option.right").tap()
        let next = el(app, "result.continue")
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        shot("ko-3-right")
        XCTAssertFalse(el(app, "tile.0").exists, "a beginner got the sentence tiles")
        next.tap()
        XCTAssertTrue(el(app, "k.0.q").waitForExistence(timeout: 5), "keys did not return after the one-word lesson")
        Thread.sleep(forTimeInterval: 0.8)
        shot("ko-4-back-to-keys")
    }

    /// Spanish intermediate (several words mastered): the lesson goes to the sentence build.
    func testSpanishIntermediateLesson() throws {
        enableKeyboardInSettings()
        let known = "es:estaré,allí,ahí,mañana,voy,estar,estoy,hola,gracias,sí,no,café,agua,casa,adiós,ahi,alli,estare,manana"
        let (app, field) = launchTryIt(forceNoAI: true, language: "es", extra: ["-fzMastery", "reset", "-fzKnown", known])
        runLesson(app, field, prefix: "es-", source: "cloud")
    }
}
