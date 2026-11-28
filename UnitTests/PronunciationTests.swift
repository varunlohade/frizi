import XCTest
@testable import HybridLingo

/// Script never assumed: every ko/ja/zh word gets its sound in English letters.
final class PronunciationTests: XCTestCase {
    func testKoreanRevisedRomanization() {
        let cases = ["내일": "naeil", "있을게요": "isseulgeyo", "안녕하세요": "annyeonghaseyo", "감사합니다": "gamsahamnida",
                     "한국말": "hangungmal", "좋아요": "joayo", "읽어요": "ilgeoyo", "물": "mul"]
        for (k, v) in cases { XCTAssertEqual(Language.koreanRR(k), v, k) }
    }

    func testSyllableBreakdown() {
        let ko = Language(code: "ko").syllables("내일", reading: nil)
        XCTAssertEqual(ko.map(\.text), ["내", "일"])
        XCTAssertEqual(ko.map(\.sound), ["nae", "il"])
        let zh = Language(code: "zh").syllables("明天", reading: "míng tiān")
        XCTAssertEqual(zh.map(\.sound), ["míng", "tiān"])
        let ja = Language(code: "ja").syllables("明日", reading: "あした")
        XCTAssertEqual(ja.map(\.text), ["あ", "し", "た"])
        XCTAssertEqual(ja.map(\.sound), ["a", "shi", "ta"])
        XCTAssertEqual(Language(code: "ja").syllables("きょう", reading: nil).map(\.text), ["きょ", "う"])
        XCTAssertTrue(Language(code: "ko").syllables("물", reading: nil).isEmpty)
        XCTAssertTrue(Language(code: "es").syllables("hola", reading: nil).isEmpty)
    }

    func testSoundLineIsLatin() {
        XCTAssertEqual(Language(code: "ja").soundLine("明日", reading: "あした"), "ashita")
        XCTAssertEqual(Language(code: "zh").soundLine("你好", reading: "nǐ hǎo"), "nǐ hǎo")
        XCTAssertEqual(Language(code: "ko").soundLine("내일", reading: "naeil?"), "naeil")
        XCTAssertEqual(Language(code: "ko").soundLine("ㄱ", reading: "g / k"), "g / k")
        XCTAssertNil(Language(code: "es").soundLine("hola", reading: nil))
    }
}
