import XCTest
@testable import HybridLingo

/// The compact word model (sorted words, sparse letter counts) answers as the dictionary version did.
final class WordModelTests: XCTestCase {
    private static let model: LanguageModel = {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Shared/Typing/en-words.txt")
        return LanguageModel(text: try! String(contentsOf: url, encoding: .utf8))
    }()

    func testLookups() {
        let m = Self.model
        XCTAssertEqual(m.sorted.count, 60_000)
        XCTAssertTrue(m.contains("coffee"))
        XCTAssertFalse(m.contains("cofee"))
        XCTAssertGreaterThan(m.logFreq("the")!, m.logFreq("coffee")!)
        XCTAssertTrue(m.completions("cof", limit: 3).contains("coffee"))
        XCTAssertTrue(m.hasPrefix("statio"))
    }

    /// P(next letter | context) sums to 1 over the 27 letters, for short and long contexts: the sparse counts are complete.
    func testLetterProbabilitiesSumToOne() {
        let m = Self.model
        for ctx in ["", "t", "th", "the", "coff", "xq", "station"] {
            let sum = LanguageModel.letters.reduce(0.0) { $0 + exp(m.logP($1, after: ctx)) }
            XCTAssertEqual(sum, 1, accuracy: 1e-3, "context \(ctx)")
        }
        XCTAssertGreaterThan(m.logP("h", after: "t"), m.logP("q", after: "t"))
    }
}
