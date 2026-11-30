import UserNotifications
import XCTest
@testable import HybridLingo

/// Tilde's nudge ladder: the planner, the cancel on practice, and the line filter of the scheduleNudges tool.
final class NudgeLadderTests: XCTestCase {
    final class FakeCenter: NudgeCenter, @unchecked Sendable {
        var requests: [String: NudgeRequest] = [:]
        var categories: [String: [String]] = [:]
        var posted: [String] = []
        func pendingIds() async -> [String] { Array(requests.keys) }
        func setCategories(_ rs: [NudgeRequest]) async {
            categories = Dictionary(rs.compactMap { r in r.category.map { ($0, r.quiz!.choices) } }, uniquingKeysWith: { a, _ in a })
        }
        func post(_ body: String) async { posted.append(body) }
        func add(_ r: NudgeRequest) async { requests[r.id] = r }
        func remove(_ ids: [String]) { ids.forEach { requests[$0] = nil } }
    }

    private let cal = Calendar.current
    private let ladder = NudgeLadder(written: "2026-11-30", source: "template", language: "es", lines: (1...10).map { "line \($0)" })
    private var saved: (events: [ProgressEvent], ladder: Data?, on: Bool, minutes: Int, center: NudgeCenter)!
    private var savedDeck: [SavedWord] = []
    private var savedMastery: [String: MasteryEntry] = [:]
    private let deck = [SavedWord(es: "mañana", en: "tomorrow", picture: nil, strength: 2, savedAt: Date(timeIntervalSince1970: 1), lang: "es"),
                        SavedWord(es: "el agua", en: "water", picture: nil, strength: 1, savedAt: Date(timeIntervalSince1970: 2), lang: "es"),
                        SavedWord(es: "gracias", en: "thank you", picture: nil, strength: 3, savedAt: Date(timeIntervalSince1970: 3), lang: "es")]

    override func setUp() {
        saved = (ProgressStore.load(), try? Data(contentsOf: NudgeLadder.url), SharedFlags.nudgesOn, SharedFlags.nudgeMinutes, NudgeScheduler.center)
        savedDeck = DeckStore.load()
        savedMastery = MasteryStore.load()
    }

    override func tearDown() {
        DeckStore.save(savedDeck)
        MasteryStore.save(savedMastery)
        ProgressStore.save(saved.events)
        if let d = saved.ladder { try? d.write(to: NudgeLadder.url) } else { try? FileManager.default.removeItem(at: NudgeLadder.url) }
        SharedFlags.nudgesOn = saved.on
        SharedFlags.nudgeMinutes = saved.minutes
        NudgeScheduler.center = saved.center
    }

    private func at(_ day: Date, _ hour: Int, _ minute: Int = 0) -> Date { cal.date(bySettingHour: hour, minute: minute, second: 0, of: day)! }
    private func date(_ r: NudgeRequest) -> Date { cal.date(from: r.at)! }

    func testPlanFromTenAmNotPractised() {
        let now = at(Date(), 10)
        let plan = NudgeLadder.plan(ladder, lastPractised: nil, nudgeMinutes: 18 * 60, now: now)
        XCTAssertEqual(plan.count, 10)
        XCTAssertEqual(date(plan[0]), at(now, 18))
        XCTAssertEqual(plan[0].body, "line 1")
        XCTAssertEqual(date(plan[1]), at(now, 21))
        let perDay = Dictionary(grouping: plan) { cal.startOfDay(for: date($0)) }
        XCTAssertTrue(perDay.values.allSatisfy { $0.count <= 2 })
        XCTAssertEqual(cal.startOfDay(for: date(plan[9])), cal.date(byAdding: .day, value: 7, to: cal.startOfDay(for: now)))
        XCTAssertEqual(plan[9].body, "line 10")
        XCTAssertEqual(Set(plan.map(\.id)).count, 10)
    }

    func testPastSlotsDropped() {
        let now = at(Date(), 19)
        let plan = NudgeLadder.plan(ladder, lastPractised: nil, nudgeMinutes: 18 * 60, now: now)
        XCTAssertEqual(plan.count, 9)
        XCTAssertEqual(plan[0].id, "fz.nudge.d0.1")
        XCTAssertEqual(plan[0].body, "line 2")
        XCTAssertTrue(plan.allSatisfy { date($0) > now })
        // An evening nudge: the late line is at 9:45 pm at most.
        let late = NudgeLadder.plan(ladder, lastPractised: nil, nudgeMinutes: 20 * 60 + 30, now: at(Date(), 10))
        XCTAssertEqual(date(late[1]), at(Date(), 21, 45))
    }

    func testPractiseCancelsToday() async {
        let center = FakeCenter()
        NudgeScheduler.center = center
        SharedFlags.nudgesOn = true
        SharedFlags.nudgeMinutes = 18 * 60
        ladder.save()
        ProgressStore.save([])
        await NudgeScheduler.reschedule().value
        XCTAssertFalse(center.requests.isEmpty)

        ProgressStore.append(ProgressEvent(kind: .lessonDone, date: Date(), xp: 5, seconds: 60))
        await NudgeScheduler.last?.value
        let all = center.requests.values.sorted { date($0) < date($1) }
        XCTAssertEqual(all.count, 10)
        XCTAssertFalse(all.contains { cal.isDateInToday(date($0)) })
        let tomorrow = cal.date(byAdding: .day, value: 1, to: Date())!
        XCTAssertEqual(all[0].body, "line 1")
        XCTAssertEqual(date(all[0]), at(tomorrow, 18))
    }

    func testNudgesOffAddsNothing() async {
        let center = FakeCenter()
        center.requests["fz.nudge.d0.0"] = NudgeRequest(id: "fz.nudge.d0.0", at: DateComponents(), body: "old")
        NudgeScheduler.center = center
        SharedFlags.nudgesOn = false
        ladder.save()
        ProgressStore.save([])
        ProgressStore.append(ProgressEvent(kind: .quizDone, date: Date(), xp: 10))
        await NudgeScheduler.last?.value
        XCTAssertTrue(center.requests.isEmpty)
    }

    func testToolFilterSwapsBadLines() {
        DeckStore.save(deck)
        MasteryStore.set(deck.map(\.es), "es", .seen)
        ProgressStore.save([])
        let fallback = NudgeLadder.template(language: "es", minutes: 2)
        var lines = (1...10).map { "“gracias” = thank you, line \($0)" }
        lines[0] = "mañana one two three four five six seven eight nine ten eleven twelve thirteen fourteen"
        lines[1] = "what's “el agua”? tap to answer"
        lines[2] = "am i ugly? el agua = water"
        lines[3] = "you are so lazy, gracias"
        lines[4] = "no recent mistakes."
        lines[6] = "am i ugly? mañana = tomorrow"
        lines[7] = "what's gracias? I'll count it as love"
        lines[8] = lines[7]
        lines[9] = "gracias"
        lines[5] = "what's gracias? tap to answer"
        let (out, quizzes, swapped) = ScheduleNudgesTool.filter(lines, quizWords: ["el agua", "mañana", "gracias"], deck: deck, fallback: fallback)
        XCTAssertEqual(out[0], fallback.lines[0])
        XCTAssertEqual(ScheduleNudgesTool.filter(["  "] + lines.dropFirst(), quizWords: [], deck: deck, fallback: fallback).swapped.first, "line 1 (empty)")
        XCTAssertEqual(out[1], lines[1])
        XCTAssertEqual(out[2], lines[2])
        XCTAssertEqual(out[3], "“mañana” = tomorrow. I'll ask you soon.", "the slot before a quiz teaches its untaught word")
        XCTAssertEqual(out[4], fallback.lines[4], "no deck word, and a quiz slot without its word")
        XCTAssertEqual(out[5], fallback.lines[5], "a quiz with no answer buttons")
        XCTAssertEqual(out[6], fallback.lines[6], "a second ugly line")
        XCTAssertEqual(out[7], lines[7])
        XCTAssertEqual(out[8], fallback.lines[8], "a repeat")
        XCTAssertEqual(out[9], fallback.lines[9], "a bare word teaches nothing")
        XCTAssertEqual(swapped.count, 8)
        XCTAssertEqual(swapped.last, "line 4 (teach mañana)")
        XCTAssertEqual(NudgeLadder.untaught(out, quizzes), [])
        XCTAssertEqual(quizzes.map(\.slot), [1, 4, 7])
        XCTAssertEqual(quizzes[0].word, "el agua")
        XCTAssertEqual(quizzes[1], fallback.quiz(slot: 4))
        XCTAssertEqual(quizzes[2].word, "gracias")
        // An unseen deck word is never quizzed.
        MasteryStore.set(["gracias"], "es", .new)
        XCTAssertNil(NudgeLadder.quiz(slot: 7, word: "gracias", deck: NudgeLadder.deck("es")))
    }

    func testEveryTemplateLineTeachesADeckWord() {
        DeckStore.save(deck)
        MasteryStore.set(deck.map(\.es), "es", .seen)
        ProgressStore.save([ProgressEvent(kind: .answer, date: Date(), word: "el agua", correct: false)])
        let l = NudgeLadder.template(language: "es", minutes: 2)
        XCTAssertEqual(l.lines.count, 10)
        for line in l.lines {
            XCTAssertTrue(deck.contains { line.contains($0.es) }, "no deck word: \(line)")
            XCTAssertLessThanOrEqual(line.split(separator: " ").count, 14, line)
        }
        XCTAssertTrue(l.lines[3].contains("el agua") && l.lines[3].contains("mixed up"))
        XCTAssertEqual(l.lines.filter { $0.lowercased().contains("ugly") }.count, 1)
        XCTAssertEqual(ScheduleNudgesTool.filter(l.lines, quizWords: l.quizzes!.map(\.word), deck: deck, fallback: l).swapped, [])
        XCTAssertEqual(Set(l.quizzes!.map(\.word)).count, 3, "three different quiz words")
        // No deck: the language's hello is the word, and there are no quizzes.
        DeckStore.save([])
        let empty = NudgeLadder.template(language: "es", minutes: 2)
        XCTAssertTrue(empty.lines.allSatisfy { $0.contains("Hola") })
        XCTAssertEqual(empty.quizzes, [])
    }

    /// Teach, then ask: every quiz word is shown as "word = meaning" in an earlier line, in the template and after the tool.
    func testEveryQuizWordIsTaughtBeforeItIsAsked() {
        DeckStore.save(deck)
        MasteryStore.set(deck.map(\.es), "es", .seen)
        for events in [[], [ProgressEvent(kind: .answer, date: Date(), word: "mañana", correct: false)]] {
            ProgressStore.save(events)
            let l = NudgeLadder.template(language: "es", minutes: 2)
            XCTAssertEqual(l.quizzes?.count, 3)
            for q in l.quizzes! {
                XCTAssertTrue(l.lines.prefix(q.slot).contains { $0.contains("“\(q.word)” = \(q.answer)") }, "\(q.word) not taught before line \(q.slot + 1)")
            }
            XCTAssertEqual(NudgeLadder.untaught(l.lines, l.quizzes!), [])
        }
        // The agent quizzes words it never taught: the tool teaches each one in the slot before.
        let fallback = NudgeLadder.template(language: "es", minutes: 2)
        var lines = (1...10).map { "gracias is lovely, line \($0) of ten" }
        lines[1] = "what's “el agua”? tap to answer"
        lines[4] = "what's “mañana”? tap to answer"
        lines[7] = "what's “gracias”? tap to answer"
        let (out, quizzes, swapped) = ScheduleNudgesTool.filter(lines, quizWords: ["el agua", "mañana", "gracias"], deck: deck, fallback: fallback)
        XCTAssertEqual(quizzes.map(\.word), ["el agua", "mañana", "gracias"])
        XCTAssertEqual(out[0], "“el agua” = water. I'll ask you soon.")
        XCTAssertEqual(out[3], "“mañana” = tomorrow. I'll ask you soon.")
        XCTAssertEqual(out[6], "“gracias” = thank you. I'll ask you soon.")
        XCTAssertEqual(swapped, ["line 1 (teach el agua)", "line 4 (teach mañana)", "line 7 (teach gracias)"])
        XCTAssertEqual(NudgeLadder.untaught(out, quizzes), [])
        XCTAssertFalse(NudgeLadder.teaches("what's gracias?", word: "gracias", meaning: "thank you"))
    }

    func testQuizSlotsCarryTheRightAnswer() async {
        DeckStore.save(deck)
        MasteryStore.set(deck.map(\.es), "es", .seen)
        ProgressStore.save([])
        let center = FakeCenter()
        NudgeScheduler.center = center
        SharedFlags.nudgesOn = true
        SharedFlags.nudgeMinutes = 18 * 60
        NudgeLadder.template(language: "es", minutes: 2).save()
        await NudgeScheduler.reschedule().value
        let quizzes = center.requests.values.filter { $0.quiz != nil }
        XCTAssertFalse(quizzes.isEmpty)
        for r in quizzes {
            let q = r.quiz!
            XCTAssertTrue(r.body.contains(q.word), r.body)
            XCTAssertEqual(center.categories[r.category!], q.choices)
            XCTAssertTrue((2...3).contains(q.choices.count))
            XCTAssertEqual(q.choices[q.actionIds.firstIndex(of: "fz.right")!], deck.first { $0.es == q.word }!.en)
        }
    }

    func testAnswerUpdatesTheWord() async {
        DeckStore.save(deck)
        MasteryStore.set(deck.map(\.es), "es", .seen)
        ProgressStore.save([])
        let center = FakeCenter()
        NudgeScheduler.center = center
        let q = NudgeLadder.quiz(slot: 1, word: "mañana", deck: deck)!
        let info: [AnyHashable: Any] = ["word": "mañana", "answer": q.answer, "choices": q.choices, "lang": "es"]

        let reply = await NudgeAnswers.handle(action: "fz.right", info: info)
        XCTAssertEqual(reply, "¡Muy bien! mañana = tomorrow")
        XCTAssertEqual(center.posted, [reply!])
        XCTAssertEqual(DeckStore.load().first { $0.es == "mañana" }?.strength, 3)
        XCTAssertNotNil(MasteryStore.entry("mañana", "es"))
        XCTAssertEqual(ProgressStore.load().last?.correct, true)
        XCTAssertFalse(ProgressStats(events: ProgressStore.load()).quizDoneToday, "an answer is not today's practice")

        let wrong = q.actionIds.firstIndex { $0 != "fz.right" }!
        let reply2 = await NudgeAnswers.handle(action: q.actionIds[wrong], info: info)
        XCTAssertEqual(reply2, "Not quite. mañana = tomorrow. I'll ask again tomorrow.")
        XCTAssertEqual(DeckStore.load().first { $0.es == "mañana" }?.strength, 2)
        XCTAssertEqual(ProgressStore.load().last?.answer, q.choices[wrong])
        XCTAssertEqual(ProgressStats(events: ProgressStore.load()).recentMistakes.first, "mañana")
        let due = MasteryStore.entry("mañana", "es")!.nextReview
        XCTAssertTrue(Calendar.current.isDateInTomorrow(due))
        let tap = await NudgeAnswers.handle(action: UNNotificationDefaultActionIdentifier, info: info)
        XCTAssertNil(tap)
    }
}
