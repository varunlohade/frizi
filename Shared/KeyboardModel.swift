import SwiftUI
import UIKit

/// What the keyboard needs from the text field. The extension's controller and the app's preview both provide it.
@MainActor
protocol TextHost: AnyObject {
    var contextBeforeInput: String? { get }
    var needsGlobeKey: Bool { get }
    /// False in secure, number, phone, email and URL fields: no chip there.
    var allowsLesson: Bool { get }
    var returnIsSend: Bool { get }
    /// The field wants the suggestion bar (autocorrectionType is not .no; not secure, URL, email or number).
    var suggestionsAllowed: Bool { get }
    /// The field also allows autocorrect (spellCheckingType is not .no).
    var autocorrectAllowed: Bool { get }
    var autocapitalization: UITextAutocapitalizationType { get }
    /// The keyboard's input language, e.g. "en-US".
    var inputLanguage: String? { get }
    func insert(_ text: String)
    func deleteBackward()
    func nextKeyboard()
    func playClick()
}

enum ShiftState { case off, once, locked }

/// An error that knows its own short reason code for the failed chip and card.
protocol ReasonCoded: Error { var reasonCode: String { get } }

/// The lesson for the sentence being typed.
enum LessonState: Equatable {
    case none
    /// No Apple Intelligence and no cloud path (e.g. the in-app preview).
    case unavailable
    /// No Apple Intelligence: the cloud lesson needs Full Access for the network.
    case needsFullAccess
    /// No Apple Intelligence: the owner has not said yes on the consent screen.
    case needsConsent
    /// No Apple Intelligence: a cloud lesson is ready to make, but only after a tap.
    case tapToTeach(String)
    case generating(String)
    case ready(Lesson)
    case failed(String)
}

@MainActor
final class KeyboardModel: ObservableObject {
    weak var host: TextHost?

    @Published var isDark = false
    @Published var layout: KeyLayout = .letters
    @Published var shift: ShiftState = .once
    @Published private(set) var pressedKeys: Set<String> = []
    @Published private(set) var calloutKeyID: String?
    @Published private(set) var lesson: LessonState = .none
    /// The open lesson; nil shows the keys.
    @Published var flow: LessonFlow?
    /// The suggestion bar for the word being typed (or the revert slot right after an autocorrect).
    @Published private(set) var suggestions: [Suggestion] = []
    /// The two typing seams (Shared/Typing/TypingSeams.swift); Pip + Apple by default.
    let speller: SuggestionEngine
    let touchDecoder: TouchDecoding
    /// The last autocorrect, while it is still right before the cursor: tapping its slot puts the typed word back.
    private var lastCorrection: (original: String, corrected: String, tail: String)?
    private var lastSpace = Date.distantPast
    private var lastShiftTap = Date.distantPast
    /// Each letter tap's likeliest keys in the word being typed, for the word decoder; nil once a letter came another way.
    private var wordTaps: [[TouchDecoder.Candidate]]? = []
    private var touchCandidates: [ObjectIdentifier: [TouchDecoder.Candidate]] = [:]
    /// The key under each finger by geometry when it went down: small finger moves keep the decoded key.
    private var touchOrigin: [ObjectIdentifier: String] = [:]
    let haptics: KeyHaptics = SystemHaptics()

    private var touches: [ObjectIdentifier: KeyCap] = [:]
    private var repeatTask: Task<Void, Never>?
    private var debounce: Task<Void, Never>?
    private var generation: Task<Void, Never>?
    /// A sentence the owner just finished a lesson for: no chip for it again.
    private var finished: Set<String> = []
    var isAvailable: () -> Bool = { LessonGenerator.isAvailable }

    init(speller: SuggestionEngine? = nil, touchDecoder: TouchDecoding? = nil) {
        let apple = AppleSuggestionEngine()
        self.speller = speller ?? apple
        self.touchDecoder = touchDecoder ?? PipTouchDecoder { [weak apple] in apple?.englishModel }
    }
    /// Set by the keyboard extension: one Gemini call through Firebase AI Logic. Nil in the app preview.
    var cloudLesson: ((String) async throws -> Lesson)?
    /// Set by the keyboard extension: the on-device lesson through Firebase AI Logic. Nil (app preview) uses
    /// Foundation Models directly.
    var onDeviceLesson: ((String) async throws -> Lesson)?
    /// On-device "worth a lesson?" decision (Apple Intelligence only, never the network). Nil: the rules decide.
    var worthLesson: ((String) async throws -> Bool)?
    /// Set by the keyboard extension: Gemini voice clips for a lesson the owner tapped (cloud path, consent given).
    var makeClips: ((Lesson) -> Void)?
    var hasFullAccess: () -> Bool = { false }
    var cloudConsent: () -> Bool = { SharedFlags.cloudConsent }
    /// Set by the keyboard extension: opens a frizi:// link in the app (consent or Full Access help).
    var openApp: ((URL) -> Void)?
    /// The input view's width inside its safe area, from the keyboard extension's layout pass. Nil in the app preview.
    @Published var inputWidth: CGFloat?
    /// Why the last lesson failed, as one short code for the grey line under the failure text.
    private(set) var failReason = ""

    func display(_ c: String) -> String { shift == .off ? c : c.uppercased() }

    // MARK: Sentence

    /// The sentence the chip is about, and how many characters to replace for it.
    /// If the text before the cursor ends in . ! or ? (spaces allowed), it is the sentence just finished;
    /// otherwise it is the sentence being typed.
    private var sentenceInfo: (text: String, length: Int, finished: Bool) {
        let before = host?.contextBeforeInput ?? ""
        var body = before
        while body.last == " " { body.removeLast() }
        let finished = body.last.map { ".!?".contains($0) } ?? false
        while let c = body.last, ".!?".contains(c) { body.removeLast() }
        let startOffset = body.lastIndex(where: { ".!?\n".contains($0) }).map { body.distance(from: body.startIndex, to: $0) + 1 } ?? 0
        let text = String(body.dropFirst(startOffset)).trimmingCharacters(in: .whitespaces)
        return (text, before.count - startOffset, finished)
    }

    var sentence: String { sentenceInfo.text }
    private var tailLength: Int { sentenceInfo.length }

    static func wordCount(_ s: String) -> Int { s.split { $0 == " " }.filter { $0.contains(where: \.isLetter) }.count }

    // MARK: Chip rules (not annoying)

    /// A chip appears only for a finished sentence: 3+ words, then end punctuation, or a space after the last word
    /// and a 1.2 s pause.
    static let minWords = 3
    static let pauseAfterTyping: Duration = .milliseconds(1200)
    static let pauseAfterPunctuation: Duration = .milliseconds(400)
    /// Sentences that already had a chip: never offered again (also failed and dismissed ones).
    private var offered: Set<String> = []
    /// The sentence the debounce cleared for a chip; the chip shows only for it.
    private var cleared: String?
    private var quietSkipped: String?

    /// Quiet mode: at most `SharedFlags.chipsPerHour` chips an hour (0 = no chips). Counted when a chip first shows.
    private func quotaLeft() -> Bool {
        let limit = SharedFlags.chipsPerHour
        if limit < 0 { return true }
        let hourAgo = Date().addingTimeInterval(-3600).timeIntervalSince1970
        return SharedFlags.chipTimes.filter { $0 > hourAgo }.count < limit
    }

    private func countChip(_ s: String) {
        guard !offered.contains(s) else { return }
        offered.insert(s)
        let hourAgo = Date().addingTimeInterval(-3600).timeIntervalSince1970
        SharedFlags.chipTimes = SharedFlags.chipTimes.filter { $0 > hourAgo } + [Date().timeIntervalSince1970]
    }

    /// Shown above the keys: the chip for the current sentence, once the rules allow it.
    var chipVisible: Bool {
        let s = sentence
        guard host?.allowsLesson != false, Self.wordCount(s) >= Self.minWords, !finished.contains(s), cleared == s else { return false }
        switch lesson {
        case .none: return false
        case .unavailable, .needsFullAccess, .needsConsent: return true
        case .tapToTeach(let t), .generating(let t), .failed(let t): return t == s
        case .ready(let l): return l.english == s
        }
    }

    // MARK: Text changes

    func textChanged() {
        updateAutoShift()
        refreshSuggestions()
        objectWillChange.send()
        debounce?.cancel()
        let info = sentenceInfo
        let s = info.text
        // Typing on hides the chip at once: it never shows while the owner types.
        if cleared != s { cleared = nil }
        // A new keystroke makes an in-flight lesson for an older sentence useless.
        if case .generating(let t) = lesson, t != s, flow == nil {
            generation?.cancel()
            lesson = .none
        }
        // The field is empty, e.g. the app sent and cleared it: start fresh.
        if s.isEmpty, (host?.contextBeforeInput ?? "").isEmpty {
            generation?.cancel()
            lesson = .none
            finished = []
            cleared = nil
            if flow != nil { closeLesson() }
            return
        }
        guard host?.allowsLesson != false else { return }
        if Self.wordCount(s) >= 1, onDeviceLesson == nil { LessonGenerator.prewarm() }
        guard Self.wordCount(s) >= Self.minWords, !finished.contains(s), cleared != s else { return }
        // The chip waits for a finished word (a space or punctuation after it); mid-word the bar is suggestions only.
        guard info.finished || !midWord else { return }
        // At most once per sentence: a sentence that already had its chip does not get another one.
        if offered.contains(s) { return }
        let wait = info.finished ? Self.pauseAfterPunctuation : Self.pauseAfterTyping
        debounce = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, let self, self.sentence == s, self.host?.allowsLesson != false else { return }
            guard self.quotaLeft() else {
                if self.quietSkipped != s { lingoLog.notice("LINGO chip skipped: quiet mode limit reached") }
                self.quietSkipped = s
                return
            }
            // Agentic gate: with Apple Intelligence, the on-device model decides if this sentence is worth a lesson.
            // Without it (or if it fails or takes over 3 s), the rules above decide. Never the cloud.
            if self.onDeviceUsable, let worth = self.worthLesson {
                let ok = await Self.decide(s, worth)
                guard !Task.isCancelled, self.sentence == s else { return }
                if !ok { self.finished.insert(s); return }
            } else {
                lingoLog.notice("LINGO worth=yes source=rules (no on-device model)")
            }
            self.cleared = s
            self.countChip(s)
            switch self.lesson {
            case .ready(let l) where l.english == s: break
            case .generating(let t) where t == s: break
            case .tapToTeach(let t) where t == s: break
            case .failed(let t) where t == s: break
            default: self.prefetch(s)
            }
            self.objectWillChange.send()
        }
    }

    private static func decide(_ s: String, _ worth: @escaping (String) async throws -> Bool) async -> Bool {
        await withTaskGroup(of: Bool?.self) { g in
            g.addTask { do { return try await worth(s) } catch { lingoLog.notice("LINGO worth=yes source=rules (on-device failed: \(String(describing: error), privacy: .public))"); return true } }
            g.addTask { try? await Task.sleep(for: .seconds(3)); return nil }
            let first = await g.next() ?? nil
            g.cancelAll()
            if first == nil { lingoLog.notice("LINGO worth=yes source=rules (on-device took over 3 s)") }
            return first ?? true
        }
    }

    /// Set once an on-device lesson fails or times out in this keyboard process: from then on the keyboard
    /// behaves like a phone without Apple Intelligence and uses the cloud path (tap-only, consent, Full Access).
    static var onDeviceFailed = false
    static let onDeviceTimeout: Duration = .seconds(20)

    private var onDeviceUsable: Bool { isAvailable() && !Self.onDeviceFailed }

    private func prefetch(_ s: String) {
        guard onDeviceUsable else { lesson = cloudState(s); return }
        generation?.cancel()
        lesson = .generating(s)
        let onDevice = onDeviceLesson
        let work = Task { [weak self] in
            do {
                let l: Lesson
                if let onDevice { l = try await onDevice(s) } else { l = try await LessonGenerator.generate(s) }
                guard !Task.isCancelled else { return }
                self?.lessonArrived(l)
            } catch {
                guard !Task.isCancelled else { return }
                self?.onDeviceFailed(s, cause: Self.failureCause(error), error: String(describing: error))
            }
        }
        generation = work
        Task { [weak self] in
            try? await Task.sleep(for: Self.onDeviceTimeout)
            guard let self, !work.isCancelled, case .generating(let t) = self.lesson, t == s else { return }
            work.cancel()
            self.onDeviceFailed(s, cause: "timeout after \(Self.onDeviceTimeout)", error: "-")
        }
    }

    /// Automatic switch to hybrid: an on-device failure never shows a retry chip when the cloud path is possible.
    private func onDeviceFailed(_ s: String, cause: String, error: String) {
        Self.onDeviceFailed = true
        let next = cloudState(s)
        if case .needsFullAccess = next, let f = flow, f.english == s { f.failReason = "no Full Access" }
        if case .needsConsent = next, let f = flow, f.english == s { f.failReason = "cloud consent not given" }
        lingoLog.error("LINGO on-device lesson failed cause=\(cause, privacy: .public); switching to cloud path, state=\(String(describing: next), privacy: .public) error=\(error, privacy: .public)")
        if case .unavailable = next {
            fail(s, "on-device unavailable")
            return
        }
        lesson = next
        // The owner already tapped (the lesson panel is open): send this one sentence now.
        if let f = flow, f.english == s, case .tapToTeach = next { startCloud(s) } else if let f = flow, f.english == s { f.failed = true }
    }

    /// No Apple Intelligence: nothing leaves the phone until the owner taps the chip.
    private func cloudState(_ s: String) -> LessonState {
        guard cloudLesson != nil else { return .unavailable }
        guard hasFullAccess() else { return .needsFullAccess }
        guard cloudConsent() else { return .needsConsent }
        return .tapToTeach(s)
    }

    static let cloudTimeout: Duration = .seconds(25)

    /// The tapped sentence, and only it, goes to Gemini.
    private func startCloud(_ s: String) {
        guard let cloudLesson, host?.allowsLesson != false else { return }
        guard hasFullAccess() else { fail(s, "no Full Access"); return }
        guard cloudConsent() else { fail(s, "cloud consent not given"); return }
        generation?.cancel()
        lesson = .generating(s)
        lingoLog.notice("LINGO cloud lesson requested after tap, words=\(Self.wordCount(s), privacy: .public)")
        generation = Task { [weak self] in
            do {
                let l = try await Self.withTimeout(Self.cloudTimeout) { try await cloudLesson(s) }
                guard !Task.isCancelled else { return }
                self?.lessonArrived(l)
            } catch {
                guard !Task.isCancelled else { return }
                lingoLog.error("LINGO cloud lesson failed cause=\(Self.failureCause(error), privacy: .public) error=\(String(describing: error), privacy: .public)")
                self?.fail(s, Self.failureCause(error))
            }
        }
    }

    /// The failed state, always with its reason code.
    private func fail(_ s: String, _ reason: String) {
        failReason = reason
        lesson = .failed(s)
        if let f = flow, f.english == s { f.failReason = reason; f.failed = true }
    }

    struct TimeoutError: ReasonCoded { var reasonCode: String { "timeout" } }

    static func withTimeout<T: Sendable>(_ limit: Duration, _ work: @escaping @Sendable () async throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { g in
            g.addTask { try await work() }
            g.addTask { try await Task.sleep(for: limit); throw TimeoutError() }
            defer { g.cancelAll() }
            return try await g.next()!
        }
    }

    /// One short reason code per failure, shown in grey under the failure text and written to the log.
    static func failureCause(_ error: Error) -> String {
        if let r = error as? ReasonCoded { return r.reasonCode }
        if let u = error as? URLError { return urlReason(u.code.rawValue) }
        let text = String(describing: error)
        if let r = text.range(of: "NSURLErrorDomain Code=") ?? text.range(of: "NSURLErrorDomain, code: ") {
            return urlReason(Int(text[r.upperBound...].prefix { $0 == "-" || $0.isNumber }) ?? 0)
        }
        if let r = text.range(of: "httpResponseCode: ") { return "Gemini error " + text[r.upperBound...].prefix { $0.isNumber } }
        if text.contains("ModelManagerError") || text.contains("FoundationModels") || text.contains("GenerationError") { return "on-device unavailable" }
        if text.contains("GenerateContentError") { return "Gemini error: " + text.prefix(40) }
        let ns = error as NSError
        return "error \(ns.domain.split(separator: ".").last ?? "") \(ns.code)"
    }

    private static func urlReason(_ code: Int) -> String {
        switch code {
        case URLError.notConnectedToInternet.rawValue, URLError.networkConnectionLost.rawValue, URLError.dataNotAllowed.rawValue,
             URLError.internationalRoamingOff.rawValue, URLError.cannotFindHost.rawValue: "network offline"
        case URLError.timedOut.rawValue: "timeout"
        default: "network error \(code)"
        }
    }

    private func lessonArrived(_ l: Lesson) {
        // The line failed the tense guard: the cloud only if the owner already tapped and the cloud rules allow it;
        // else the word card alone.
        if !l.lineChecked {
            let tapped = flow.map { $0.english == l.english && $0.lesson == nil } ?? false
            if tapped, case .tapToTeach = cloudState(l.english) {
                lingoLog.notice("LINGO tense guard failed twice; tapped and consented, asking the cloud")
                startCloud(l.english)
                return
            }
            lingoLog.notice("LINGO tense guard failed twice; word card only")
        }
        lesson = .ready(l)
        if let f = flow, f.lesson == nil, f.english == l.english { f.lesson = l; f.mark("full") }
        // Voice clips only for a tapped cloud lesson, under the same rules as the lesson itself.
        if l.source == .cloud, !onDeviceUsable, hasFullAccess(), cloudConsent() { makeClips?(l) }
    }

    // MARK: Lesson panel

    /// The chip fires on touch-down. A lesson already open (or loading in the open panel) ignores more taps.
    func tapChip() {
        guard flow == nil else {
            lingoLog.notice("LINGO chip: extra tap ignored, lesson already open")
            return
        }
        let s = sentence
        let cloud = !onDeviceUsable
        lingoLog.notice("LINGO chip down")
        var askCloud = false
        switch lesson {
        case .unavailable, .none: return
        case .needsFullAccess:
            lingoLog.notice("LINGO chip: opening the app for Full Access help")
            openApp?(URL(string: "frizi://fullaccess")!)
            return
        case .needsConsent:
            lingoLog.notice("LINGO chip: opening the app for cloud consent")
            openApp?(URL(string: "frizi://consent")!)
            return
        case .failed: if cloud { askCloud = true } else { prefetch(s); return }
        case .tapToTeach: askCloud = true
        case .ready(let l) where l.english == s && !l.lineChecked:
            if case .tapToTeach = cloudState(s) {
                lingoLog.notice("LINGO tense guard failed twice; tap with consent, asking the cloud")
                askCloud = true
            }
        default: break
        }
        // The panel opens first (Tilde thinks over skeleton cards); the network call starts after.
        let f = LessonFlow(english: s, tailLength: tailLength)
        if case .ready(let l) = lesson, l.english == s, !askCloud { f.lesson = l }
        if case .failed(let t) = lesson, t == s, !askCloud { f.failReason = failReason; f.failed = true }
        if case .generating(let t) = lesson, t != s { prefetch(s) }
        f.onFinish = { [weak self, weak f] spanish in if let f { self?.finish(f, spanish: spanish) } }
        withAnimation(Theme.Motion.panel) { flow = f }
        if askCloud { startCloud(s) }
    }

    func closeLesson() {
        lingoLog.notice("LINGO closeLesson")
        flow = nil
        // One frame later, say it again, so the keyboard redraws even if the first change was not flushed.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.flow == nil else { return }
            self.objectWillChange.send()
            self.afterClose?()
        }
    }

    /// Set by the keyboard controller: forces a layout pass after the panel hides.
    var afterClose: (() -> Void)?

    /// "Send in Spanish" swaps the typed sentence for the Spanish line; "Send in English" leaves it.
    private func finish(_ f: LessonFlow, spanish: String?) {
        // The taught word goes into the deck (App Group), and the lesson counts toward today's time.
        if let l = f.lesson {
            // Only the words this lesson showed go into the deck (INTRODUCE saved them): a word never on a card is never quizzed.
            let taught = f.steps.compactMap(\.item?.word).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
            ProgressStore.append(ProgressEvent(kind: .lessonDone, date: Date(), word: taught.first ?? l.answer, xp: 5, seconds: 60))
            lingoLog.notice("LINGO saved words lang=\(l.language.code, privacy: .public) words=\(taught.joined(separator: ","), privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
        }
        if let spanish, let host {
            for _ in 0..<f.tailLength { host.deleteBackward() }
            let before = host.contextBeforeInput ?? ""
            host.insert((before.isEmpty || before.hasSuffix(" ") || before.hasSuffix("\n") ? "" : " ") + spanish)
            finished.insert(sentence)
        }
        finished.insert(f.english)
        closeLesson()
        textChanged()
    }

    // MARK: Keys

    /// The key a touch means. Letters go through Pip's touch decoder: the inner 60% of a key always gives that key;
    /// near an edge, the letter model may pick the neighbour ("tge" taps give "the"). Keys never move on screen.
    func touchBegan(_ id: ObjectIdentifier, at p: CGPoint, keys: [KeyCap]) {
        guard let geo = KeyboardGeometry.key(at: p, in: keys) else { return }
        touchOrigin[id] = geo.id
        speller.prepare()
        guard layout == .letters, case .char = geo.kind else { touchBegan(id, geo); return }
        let letters = keys.compactMap { k -> TouchKey? in
            guard case .char(let c) = k.kind, c.count == 1, let ch = c.first, let r = Int(k.id.split(separator: ".")[1]) else { return nil }
            return TouchKey(letter: ch, frame: k.frame, row: r)
        }
        guard let r = touchDecoder.decode(p, keys: letters, word: currentWord.lowercased()),
              let key = keys.first(where: { $0.kind == .char(String(r.key.letter)) }) else { touchBegan(id, geo); return }
        touchCandidates[id] = r.candidates
        touchBegan(id, key)
    }

    func touchMoved(_ id: ObjectIdentifier, at p: CGPoint, keys: [KeyCap]) {
        guard let geo = KeyboardGeometry.key(at: p, in: keys), geo.id != touchOrigin[id] else { return }
        touchOrigin[id] = geo.id
        touchCandidates[id] = nil
        touchMoved(id, geo)
    }

    func touchBegan(_ id: ObjectIdentifier, _ key: KeyCap) {
        touches[id] = key
        if case .char = key.kind { haptics.tap(.light) } else { haptics.tap(.medium) }
        pressedKeys.insert(key.id)
        if case .char = key.kind { calloutKeyID = key.id }
        host?.playClick()
        if key.kind == .delete {
            activate(key)
            repeatTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                while !Task.isCancelled {
                    self?.activate(key)
                    try? await Task.sleep(for: .milliseconds(90))
                }
            }
        }
    }

    func touchMoved(_ id: ObjectIdentifier, _ key: KeyCap) {
        guard let old = touches[id], old.id != key.id, old.kind != .delete else { return }
        pressedKeys.remove(old.id)
        touches[id] = key
        pressedKeys.insert(key.id)
        if case .char = key.kind { calloutKeyID = key.id } else { calloutKeyID = nil }
    }

    func touchEnded(_ id: ObjectIdentifier) {
        touchOrigin[id] = nil
        let candidates = touchCandidates.removeValue(forKey: id)
        guard let key = touches.removeValue(forKey: id) else { return }
        release(key)
        if key.kind != .delete { activate(key, candidates: candidates) }
    }

    func touchCancelled(_ id: ObjectIdentifier) {
        touchOrigin[id] = nil
        touchCandidates[id] = nil
        if let key = touches.removeValue(forKey: id) { release(key) }
    }

    private func release(_ key: KeyCap) {
        pressedKeys.remove(key.id)
        if calloutKeyID == key.id { calloutKeyID = nil }
        if key.kind == .delete { repeatTask?.cancel(); repeatTask = nil }
    }

    func activate(_ key: KeyCap, candidates: [TouchDecoder.Candidate]? = nil) {
        guard let host else { return }
        switch key.kind {
        case .char(let c):
            // Punctuation ends a word: correct it first, as Apple's keyboard does.
            if c.count == 1, ".,!?;:".contains(c) { autocorrectWord(tail: c); wordTaps = [] }
            else {
                lastCorrection = nil
                if c.first?.isLetter == true || c == "'" {
                    if currentWord.isEmpty { wordTaps = [] }
                    if let candidates { wordTaps?.append(candidates) } else { wordTaps = nil }
                } else { wordTaps = [] }
            }
            host.insert(display(c))
            if shift == .once { shift = .off }
            if layout != .letters && c == "'" { layout = .letters }
        case .space:
            if !doubleSpacePeriod() {
                autocorrectWord(tail: " ")
                host.insert(" ")
                speller.learn(host.contextBeforeInput ?? "")
            }
            wordTaps = []
            lastSpace = Date()
            if layout != .letters { layout = .letters }
        case .ret: host.insert("\n")
        case .delete:
            host.deleteBackward()
            if wordTaps?.isEmpty == false { wordTaps?.removeLast() }
        case .shift:
            // A quick second tap locks caps; a tap on locked caps turns shift off.
            let now = Date()
            if shift == .once, now.timeIntervalSince(lastShiftTap) < 0.35 { shift = .locked }
            else { shift = shift == .off ? .once : .off }
            lastShiftTap = now
        case .mode(let l): layout = l
        case .globe: host.nextKeyboard()
        }
        textChanged()
    }

    private func updateAutoShift() {
        guard shift != .locked else { return }
        let before = host?.contextBeforeInput ?? ""
        let t = before.trimmingCharacters(in: .whitespaces)
        let start: Bool
        switch host?.autocapitalization ?? .sentences {
        case .none: if shift == .once { shift = .off }; return
        case .allCharacters: start = true
        case .words: start = before.isEmpty || before.hasSuffix(" ") || before.hasSuffix("\n")
        default: start = t.isEmpty || (before.hasSuffix(" ") && ".!?".contains(t.last!)) || before.hasSuffix("\n")
        }
        if start { shift = .once } else if shift == .once, !before.isEmpty, !before.hasSuffix(" ") { shift = .off }
    }

    // MARK: Suggestions and autocorrect

    /// The sentence ends in . ! or ?: then the chip may take the whole bar.
    var sentenceEnded: Bool { sentenceInfo.finished }
    /// The cursor sits right after a letter: the owner is mid-word.
    var midWord: Bool { !currentWord.isEmpty }

    /// The word right before the cursor (letters and apostrophes).
    private var currentWord: String {
        String((host?.contextBeforeInput ?? "").reversed().prefix { $0.isLetter || $0 == "'" || $0 == "’" }.reversed())
    }

    private func refreshSuggestions() {
        guard let host, host.suggestionsAllowed, flow == nil else { suggestions = []; return }
        speller.language = AppleSuggestionEngine.checkerLanguage(host.inputLanguage)
        let word = currentWord
        let before = host.contextBeforeInput ?? ""
        if word.isEmpty {
            var items: [Suggestion] = []
            if let c = lastCorrection, before.hasSuffix(c.corrected + c.tail) {
                items.append(Suggestion(text: c.original, kind: .revert))
            } else {
                lastCorrection = nil
            }
            // After a space: Pip's next-word guesses ("see you " -> soon, tomorrow, later), English only.
            items += speller.nextWords(after: before).map { Suggestion(text: $0, kind: .word) }
            suggestions = Array(items.prefix(3))
            return
        }
        suggestions = speller.suggestions(for: word, taps: tapsForWord(word))
    }

    /// On space or punctuation: swap a misspelled word for the checker's best guess, when the field allows it.
    private func autocorrectWord(tail: String) {
        lastCorrection = nil
        guard let host, host.autocorrectAllowed else { return }
        speller.language = AppleSuggestionEngine.checkerLanguage(host.inputLanguage)
        let word = currentWord
        guard let fix = speller.correction(for: word, taps: tapsForWord(word)), fix != word else { return }
        for _ in 0..<word.count { host.deleteBackward() }
        host.insert(fix)
        lastCorrection = (word, fix, tail)
        lingoLog.notice("LINGO autocorrect \(word, privacy: .private) -> \(fix, privacy: .private)")
    }

    /// The taps behind `word`, when every letter came from a decoded tap.
    private func tapsForWord(_ word: String) -> [[TouchDecoder.Candidate]]? {
        guard let t = wordTaps, t.count == word.count else { return nil }
        return t
    }

    /// Two quick spaces after a word: ". " and a capital next, as on Apple's keyboard.
    private func doubleSpacePeriod() -> Bool {
        guard let host, host.autocorrectAllowed, Date().timeIntervalSince(lastSpace) < 1 else { return false }
        let before = host.contextBeforeInput ?? ""
        guard before.hasSuffix(" "), let prev = before.dropLast().last, prev.isLetter || prev.isNumber else { return false }
        host.deleteBackward()
        host.insert(". ")
        lastCorrection = nil
        return true
    }

    /// A tap on the bar: the word goes in with a space; the quoted typed word and a revert are kept from then on.
    func tapSuggestion(_ s: Suggestion) {
        guard let host else { return }
        host.playClick()
        switch s.kind {
        case .revert:
            guard let c = lastCorrection, (host.contextBeforeInput ?? "").hasSuffix(c.corrected + c.tail) else { return }
            for _ in 0..<(c.corrected + c.tail).count { host.deleteBackward() }
            host.insert(c.original + c.tail)
            speller.kept.insert(c.original.lowercased())
            lastCorrection = nil
        case .typed, .word:
            let word = currentWord
            for _ in 0..<word.count { host.deleteBackward() }
            host.insert(s.text + " ")
            speller.learn(host.contextBeforeInput ?? "")
            wordTaps = []
            if s.kind == .typed { speller.kept.insert(s.text.lowercased()) }
            lastCorrection = nil
            lastSpace = .distantPast
        }
        textChanged()
    }
}

/// One open lesson: which card, what the owner picked, and how the mascot feels.
@MainActor
final class LessonFlow: ObservableObject, Identifiable {
    enum Result: Equatable { case right(String) }

    let english: String
    let tailLength: Int
    /// The ladder steps are planned from mastery the moment the lesson arrives.
    @Published var lesson: Lesson? { didSet { if let lesson, lesson != oldValue { plan(lesson) } } }
    @Published var failed = false
    /// Short reason code for the failed card.
    @Published var failReason = ""
    @Published var card = 0
    @Published var mood: MascotMood = .idle
    @Published var result: Result?
    /// Recognize and recall.
    @Published var picked: String?
    @Published var wrongPicks: Set<String> = []
    /// Build: tile ids in the slots, in order.
    @Published var placed: [Int] = []
    @Published var shakes = 0
    @Published var sparkles = 0
    /// Introduce → recognize for the one word to learn; recall, phrase or sentence only for words already known.
    @Published private(set) var steps: [LadderStep] = []
    /// Beginner in this language: romanization on every tile.
    @Published private(set) var beginner = true
    var onFinish: (String?) -> Void = { _ in }
    private let haptic = UINotificationFeedbackGenerator()
    /// The chip touch that opened this lesson, for the tap→panel / tap→card timing lines.
    let tappedAt = Date()
    private var logged: Set<String> = []
    /// Words introduced in this lesson (a check right after the card moves them at most to recognized).
    private var introduced: Set<String> = []

    /// One timing line per mark: "panel" (Tilde thinks), "card" (first card), "full" (whole lesson).
    func mark(_ what: String) {
        guard logged.insert(what).inserted else { return }
        lingoLog.notice("LINGO timing tap→\(what, privacy: .public) ms=\(Int(Date().timeIntervalSince(self.tappedAt) * 1000), privacy: .public)")
    }

    init(english: String, tailLength: Int) {
        self.english = english
        self.tailLength = tailLength
        haptic.prepare()
    }

    /// The steps for this learner: pick the most useful word they do not know yet (a picture first, then sentence order).
    /// Beginner, or more than one unknown word: teach only that word. Every word known: the phrase or sentence build.
    static func steps(for l: Lesson, mastery: [String: MasteryEntry]) -> (steps: [LadderStep], beginner: Bool) {
        let lang = l.language.code
        let beginner = MasteryStore.isBeginner(lang, in: mastery)
        func stage(_ w: String) -> Stage { MasteryStore.stage(w, lang, in: mastery) }
        let unknown = l.words.filter { stage($0) < .recognized }
        let unknownKeys = l.keyWords.filter { stage($0.word) < .recognized }
        let pick = unknownKeys.first { $0.symbol != "star" } ?? unknownKeys.first
        let pool = mastery.values.filter { $0.lang == lang && $0.kind == "word" }.compactMap(\.gloss)
        var steps: [LadderStep] = []
        if let k = pick {
            let item = k.item
            if stage(k.word) == .new { steps.append(.introduce(item)) }
            let others = l.keyWords.filter { $0.word != k.word }.map(\.gloss)
            steps.append(.recognize(item, Ladder.recognizeOptions(item, pool: k.wrongMeanings + others + pool.shuffled())))
        } else if let k = l.keyWords.first(where: { mastery[MasteryStore.key($0.word, lang)]?.isDue ?? false }) ?? l.keyWords.first {
            // Nothing new to teach: recall a known word (the one due for review first).
            // Wrong choices only from words already seen: never show a word the learner has not met.
            let fromLine = k.otherWords.filter { stage($0) >= .seen }.map { LadderItem(word: $0, reading: l.language.reading($0), meaning: $0, symbol: "star") }
            let seen = mastery.values.filter { $0.lang == lang && $0.kind == "word" && $0.stage >= .seen && $0.word != k.word }
                .map { LadderItem(word: $0.word, reading: $0.reading ?? l.language.reading($0.word), meaning: $0.gloss ?? $0.word, symbol: "star") }
            let words = fromLine + seen.shuffled()
            steps.append(.recall(k.item, Ladder.recallOptions(k.item, pool: words)))
        }
        let canBuild = l.lineChecked && (unknown.isEmpty || (!beginner && unknown.count == 1 && pick.map { unknown.contains($0.word) } == true))
        if canBuild { steps += [.build, .final] }
        return (steps, beginner)
    }

    private func plan(_ l: Lesson) {
        MasteryStore.migrate(DeckStore.load())
        let p = Self.steps(for: l, mastery: MasteryStore.load())
        steps = p.steps
        beginner = p.beginner
        card = 0
        lingoLog.notice("LINGO ladder lang=\(l.language.code, privacy: .public) beginner=\(p.beginner, privacy: .public) steps=\(p.steps.map { $0.exercise?.rawValue ?? "final" }.joined(separator: ","), privacy: .public) word=\(p.steps.first?.item?.word ?? "-", privacy: .public) memMB=\(physFootprintMB(), privacy: .public)")
    }

    var totalCards: Int { max(1, steps.count) }
    var step: LadderStep? { card < steps.count ? steps[card] : nil }
    /// The word the result bar speaks: the step's word, or the whole line after the tiles.
    var resultWord: String? { step?.item?.word ?? lesson?.spanish }
    /// Key-word meanings, for the tap-a-word bubble.
    var glossary: [String: String] {
        Dictionary((lesson?.keyWords ?? []).filter { !$0.gloss.isEmpty }.map { ($0.word, $0.gloss) }, uniquingKeysWith: { a, _ in a })
    }

    /// INTRODUCE's Continue: the word is now seen, and it goes into the deck.
    func continueIntro() {
        guard let l = lesson, case .introduce(let i) = step else { return }
        introduced.insert(i.word)
        MasteryStore.record(i.word, l.language.code, .introduce, correct: true, gloss: i.meaning, reading: i.reading)
        DeckStore.add(SavedWord(es: i.word, en: i.meaning, picture: nil, strength: 1, savedAt: Date(), lang: l.language.code, reading: i.reading))
        next()
    }

    func pick(_ option: String) {
        guard let l = lesson, let s = step, let answer = s.answer, let item = s.item, picked == nil else { return }
        // Every tap speaks, like Duolingo: a word choice says itself; a meaning choice says the card's word.
        let say: String = { if case .recall = s { return option } else { return item.spoken } }()
        Speaker.shared.tap(Lesson.strip(say), l.language)
        let firstTry = wrongPicks.isEmpty
        if option == answer {
            lingoLog.notice("LINGO correct pick speak=\(say, privacy: .public) word=\(item.word, privacy: .public)")
            if firstTry, let ex = s.exercise {
                MasteryStore.record(item.word, l.language.code, ex, correct: true, introducedNow: introduced.contains(item.word))
            }
            withAnimation(Theme.Motion.fly) { picked = option }
            let shown = item.reading.map { "\(item.word) (\($0))" } ?? item.word
            right(item.kind == "letter" ? "\(item.word) sounds like \(item.check)." : "\(shown) means “\(item.meaning)”.")
        } else {
            if firstTry, let ex = s.exercise { MasteryStore.record(item.word, l.language.code, ex, correct: false) }
            wrongPicks.insert(option)
            wrong()
        }
    }

    func tapTile(_ id: Int) {
        guard let l = lesson, result == nil else { return }
        if !placed.contains(id), let t = l.tiles.first(where: { $0.id == id }) { Speaker.shared.tap(Lesson.strip(t.word), l.language) }
        withAnimation(Theme.Motion.fly) {
            if let i = placed.firstIndex(of: id) { placed.remove(at: i) } else if placed.count < l.words.count { placed.append(id) }
        }
        guard placed.count == l.words.count else { return }
        let built = placed.compactMap { id in l.tiles.first { $0.id == id }?.word.lowercased() }
        if built == l.words.map({ $0.lowercased() }) {
            right(l.buildTip)
            // The built sentence is said once, after the last tile's own word.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(600))
                lingoLog.notice("LINGO correct build speak=\(l.spanish, privacy: .public)")
                Speaker.shared.speak(l.spanish, l.language, slow: false)
            }
        } else {
            wrong()
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(650))
                withAnimation(Theme.Motion.fly) { placed = [] }
            }
        }
    }

    private func right(_ tip: String) {
        if SharedFlags.keyHaptics { haptic.notificationOccurred(.success) }
        sparkles += 1
        mood = .cheer
        withAnimation(Theme.Motion.bar.delay(0.25)) { result = .right(tip) }
    }

    private func wrong() {
        if SharedFlags.keyHaptics { haptic.notificationOccurred(.error) }
        withAnimation(.linear(duration: 0.45)) { shakes += 1 }
        mood = .sulk
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1400))
            if mood == .sulk { mood = .idle }
        }
    }

    /// Skip: nothing is recorded, so the word keeps its stage (or stays new), and no XP is lost. A skipped INTRODUCE
    /// also drops that word's later checks. Skipping the last card ends the lesson, back to the keys.
    func skip() {
        guard let s = step else { return }
        lingoLog.notice("LINGO skip keyboard card=\(self.card, privacy: .public) kind=\(s.exercise?.rawValue ?? "-", privacy: .public) word=\(s.item?.word ?? "-", privacy: .public)")
        if case .introduce(let i) = s {
            steps = steps.enumerated().filter { $0.offset <= card || $0.element.item?.word != i.word }.map(\.element)
        }
        next()
    }

    func next() {
        // No build for this learner (or the line failed the tense guard): the lesson ends after the last step.
        if card + 1 >= steps.count { result = nil; onFinish(nil); return }
        withAnimation(Theme.Motion.bar) { result = nil }
        picked = nil
        wrongPicks = []
        withAnimation(Theme.Motion.panel) { card += 1 }
        mood = card == totalCards - 1 ? .dance : .idle
    }
}
