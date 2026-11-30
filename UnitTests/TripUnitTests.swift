import XCTest
import UIKit
@testable import HybridLingo

/// The traveller unit: one per language, about six short word lessons, and it opens like the rest of the Path.
@MainActor
final class TripUnitTests: XCTestCase {
    private let langs = ["es", "ja", "ko", "zh"]

    func testEveryLanguageHasATripUnit() throws {
        for code in langs {
            let trip = try XCTUnwrap(PathUnit.trip(Language(code: code)), "no trip unit for \(code)")
            XCTAssertEqual(trip.lang, code)
            XCTAssertEqual(trip.lessons.map(\.title), ["Hello and sorry", "Money", "Food", "Getting around", "Hotel", "Help"], code)
            let items = trip.lessons.flatMap(\.items)
            for l in trip.lessons { XCTAssertTrue((3...5).contains(l.items.count), "\(code) \(l.title)") }
            XCTAssertTrue(items.allSatisfy { $0.kind == "word" }, code)
            // The loader swaps a bad symbol for "star": no item may need that.
            for i in items { XCTAssertNotNil(UIImage(systemName: i.symbol), "\(code) \(i.word): \(i.symbol)") }
            XCTAssertEqual(Set(items.map(\.word)).count, items.count, "\(code): a word twice")
            XCTAssertEqual(Set(items.map(\.meaning)).count, items.count, "\(code): a meaning twice")
            XCTAssertTrue(items.allSatisfy { !($0.reading ?? "").isEmpty }, "\(code): a word with no reading")
            // The starter unit still loads next to it.
            XCTAssertNotNil(PathUnit.starter(Language(code: code)), code)
        }
    }

    func testTripOpensAfterTheStarterForABeginner() throws {
        PathProgress.reset()
        defer { PathProgress.reset() }
        let starter = try XCTUnwrap(PathUnit.starter(Language(code: "ja")))
        XCTAssertFalse(PathUnit.tripOpen(starter: starter, level: .new))
        XCTAssertTrue(PathUnit.tripOpen(starter: starter, level: .someWords))
        for i in 0..<starter.lessons.count - 1 { PathProgress.finish(starter.lang, starter.unit, lesson: i) }
        XCTAssertFalse(PathUnit.tripOpen(starter: starter, level: .new))
        PathProgress.finish(starter.lang, starter.unit, lesson: starter.lessons.count - 1)
        XCTAssertTrue(PathUnit.tripOpen(starter: starter, level: .new))
    }
}
