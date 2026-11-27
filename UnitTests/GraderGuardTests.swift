import XCTest
@testable import HybridLingo

/// The exact-match guard: an answer with the expected words is right with no model call, in every language.
final class GraderGuardTests: XCTestCase {
    func testSameWordsAreRightWithoutAModel() async {
        let zh = await QuizGrader.grade(spanish: "我明天去公园", expected: "我 明天 去 公园", answer: "我 明天 去 公园",
                                        language: Language(code: "zh"), english: "I'll go to the park tomorrow")
        XCTAssertTrue(zh.correct)
        XCTAssertEqual(zh.source, .basicCheck)
        XCTAssertTrue(QuizGrader.basic(expected: "我明天去公园", answer: "我 明天 去 公园", language: Language(code: "zh")).correct)
        XCTAssertTrue(QuizGrader.basic(expected: "明日公園に行きます", answer: "明日 公園 に 行きます", language: Language(code: "ja")).correct)
        XCTAssertFalse(QuizGrader.basic(expected: "我喝咖啡", answer: "咖啡 我 喝", language: Language(code: "zh")).correct)
    }
}
