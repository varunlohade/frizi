import XCTest
@testable import HybridLingo

/// TEACH → ASK keyboard lessons: one card, two checks in different ways, at most 4 cards, a miss comes back once.
@MainActor
final class LessonPlanTests: XCTestCase {
    private var savedMastery: [String: MasteryEntry] = [:]
    private var savedDeck: [SavedWord] = []
    private var savedMute = false

    override func setUp() {
        savedMastery = MasteryStore.load()
        savedDeck = DeckStore.load()
        savedMute = SharedFlags.muteSpeech
        SharedFlags.muteSpeech = true
    }

    override func tearDown() {
        MasteryStore.save(savedMastery)
        DeckStore.save(savedDeck)
        SharedFlags.muteSpeech = savedMute
    }

    private func lesson() -> Lesson {
        Lesson(english: "I go to the beach", spanish: "Yo voy a la playa", index: 4, gloss: "beach", picture: "beach",
               keys: [Lesson.KeyInput(word: "playa", gloss: "beach", reading: nil, picture: "beach", wrongMeanings: ["house", "city"]),
                      Lesson.KeyInput(word: "voy", gloss: "I go", reading: nil, picture: nil, wrongMeanings: ["I eat", "I sleep"])])
    }

    private func entry(_ w: String, _ stage: Stage, gloss: String) -> (String, MasteryEntry) {
        (MasteryStore.key(w, "es"), MasteryEntry(lang: "es", word: w, stage: stage, nextReview: .distantFuture, gloss: gloss))
    }

    private func kinds(_ steps: [LadderStep]) -> [String] { steps.map { $0.exercise?.rawValue ?? "final" } }

    func testNewWordIsTaughtThenAskedTwoWays() {
        let l = lesson()
        let p = LessonFlow.steps(for: l, mastery: [:])
        XCTAssertEqual(kinds(p.steps), ["introduce", "recognize", "recall"])
        XCTAssertEqual(Set(p.steps.compactMap(\.item?.word)).count, 1, "one word, taught then asked")
        guard case .recall(_, let options) = p.steps[2] else { return XCTFail("no recall") }
        let line = Set(l.words.map(Lesson.strip))
        XCTAssertTrue(options.allSatisfy { line.contains($0.word) }, "wrong choices only from the line: \(options.map(\.word))")
        XCTAssertGreaterThanOrEqual(options.count, 2)
    }

    func testRecallChoicesAreSeenOrFromTheLine() {
        let l = lesson()
        let m = Dictionary(uniqueKeysWithValues: [entry("agua", .seen, gloss: "water"), entry("casa", .new, gloss: "house")])
        for _ in 0..<20 {
            for s in LessonFlow.steps(for: l, mastery: m).steps {
                guard case .recall(_, let options) = s else { continue }
                XCTAssertFalse(options.contains { $0.word == "casa" }, "an unseen word is never a choice")
            }
        }
    }

    func testNeverMoreThanFourCardsBeforeTheSend() {
        let l = lesson()
        let known = ["hola", "sí", "no", "agua", "casa"].map { entry($0, .recognized, gloss: $0) }
        let cases: [[String: MasteryEntry]] = [
            [:],
            Dictionary(uniqueKeysWithValues: known),
            Dictionary(uniqueKeysWithValues: known + ["Yo", "voy", "a", "la"].map { entry($0, .recognized, gloss: $0) }),
            Dictionary(uniqueKeysWithValues: known + ["Yo", "voy", "a", "la", "playa"].map { entry($0, .recalled, gloss: $0) }),
            Dictionary(uniqueKeysWithValues: known + [entry("playa", .seen, gloss: "beach")]),
        ]
        for m in cases {
            let steps = LessonFlow.steps(for: l, mastery: m).steps
            XCTAssertLessThanOrEqual(steps.filter { $0 != .final }.count, LessonFlow.maxCards, "\(kinds(steps))")
        }
        // One unknown word, not a beginner: teach, two asks, then the build.
        XCTAssertEqual(kinds(LessonFlow.steps(for: l, mastery: cases[2]).steps), ["introduce", "recognize", "recall", "sentence", "final"])
        // Every word known: one ask, then the build.
        XCTAssertEqual(kinds(LessonFlow.steps(for: l, mastery: cases[3]).steps), ["recall", "sentence", "final"])
    }

    func testRequeueComesBackOnceBeforeTheBuild() {
        let i = LadderItem(word: "playa", reading: nil, meaning: "beach", symbol: "star")
        let steps: [LadderStep] = [.introduce(i), .recognize(i, ["beach", "house"]), .recall(i, [i]), .build, .final]
        let once = LessonFlow.requeue(steps, card: 1)
        XCTAssertEqual(once, [.introduce(i), .recognize(i, ["beach", "house"]), .recall(i, [i]), .recognize(i, ["beach", "house"]), .build, .final])
        XCTAssertEqual(LessonFlow.requeue(once, card: 2), once, "never more than one card over the cap")
    }

    func testAMissInTheLessonComesBackOnce() {
        MasteryStore.save([:])
        let flow = LessonFlow(english: "I go to the beach", tailLength: 0)
        flow.lesson = lesson()
        XCTAssertEqual(kinds(flow.steps), ["introduce", "recognize", "recall"])
        flow.continueIntro()
        guard case .recognize(let item, let options) = flow.step else { return XCTFail("no recognize") }
        let wrong = options.first { $0 != item.check }!
        flow.pick(wrong)
        XCTAssertEqual(kinds(flow.steps), ["introduce", "recognize", "recall", "recognize"])
        flow.pick(options.first { $0 != item.check && $0 != wrong }!)
        XCTAssertEqual(flow.steps.count, 4, "a second miss on the same card does not queue it again")
        flow.pick(item.check)
        flow.next()
        flow.next()
        XCTAssertEqual(flow.card, 3)
        flow.pick(wrong)
        XCTAssertEqual(flow.steps.count, 4, "the card that came back never comes back twice")
    }
}
