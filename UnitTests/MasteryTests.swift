import XCTest
@testable import HybridLingo

final class MasteryTests: XCTestCase {
    override func setUp() { MasteryStore.reset() }
    override func tearDown() { MasteryStore.reset() }

    func testLadderMovesOneStageAndSchedulesReview() {
        XCTAssertEqual(MasteryStore.stage("내일", "ko"), .new)
        XCTAssertEqual(MasteryStore.record("내일", "ko", .introduce, correct: true, gloss: "tomorrow"), .seen)
        // A check right after the card does not count as memory.
        XCTAssertEqual(MasteryStore.record("내일", "ko", .recognize, correct: true, introducedNow: true), .seen)
        XCTAssertEqual(MasteryStore.record("내일", "ko", .recognize, correct: true), .recognized)
        XCTAssertEqual(MasteryStore.record("내일", "ko", .recall, correct: true), .recalled)
        XCTAssertEqual(MasteryStore.record("내일", "ko", .recall, correct: true), .mastered)
        let e = MasteryStore.entry("내일", "ko")!
        let days = Calendar.current.dateComponents([.day], from: Date(), to: e.nextReview).day ?? 0
        XCTAssertEqual(days, 13, accuracy: 1)
        XCTAssertEqual(MasteryStore.record("내일", "ko", .recall, correct: false), .recalled)
    }

    func testNewWordsAreNeverDueAndDeckMigratesToSeen() {
        MasteryStore.migrate([SavedWord(es: "mañana", en: "tomorrow", picture: nil, strength: 1, savedAt: Date(), lang: "es")])
        XCTAssertEqual(MasteryStore.stage("mañana", "es"), .seen)
        XCTAssertEqual(MasteryStore.due("es").map(\.word), ["mañana"])
        XCTAssertTrue(MasteryStore.isBeginner("es"))
        MasteryStore.set(["hola", "sí", "no", "agua", "casa"], "es", .recognized)
        XCTAssertFalse(MasteryStore.isBeginner("es"))
    }
}
