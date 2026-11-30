import SwiftUI

/// 15 daily quiz, the grading sheet, then 16 streak.
struct QuizFlow: View {
    @EnvironmentObject var app: AppState
    let close: () -> Void
    /// Made from the owner's deck when the quiz opens (route 4).
    @State private var questions: [QuizQuestion] = []
    @State private var loaded = false

    @State private var index = 0
    @State private var picked: [Int] = []
    @State private var grading = false
    @State private var grade: Grade?
    @State private var correctCount = 0
    @State private var started = Date()
    @State private var finished = false
    @State private var shiver = 0
    @State private var hint = false
    @State private var planning = true
    /// The Tutor agent's note after a wrong answer (explainMistake + scheduleReview), with its real source.
    @State private var tutorNote: AIAnswer?
    @State private var explaining = false

    private var q: QuizQuestion { questions[index] }
    private var answer: String { picked.map { q.keys[$0] }.joined(separator: " ") }
    private var prompt: String { q.isBuild ? q.english : q.target }
    /// A long sentence (CJK counts double): the card gets the full width, and the tray is pinned above Check while
    /// the prompt scrolls, so the keys never fall below the fold (#45).
    private var long: Bool { prompt.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x2E80 ? 2 : 1) } > 32 }
    /// Short phones (SE).
    private var short: Bool { UIScreen.main.bounds.height < 760 }
    /// The tray, the "Stuck?" hint and Check stay pinned at the bottom while the prompt scrolls: long sentences on
    /// every phone, every question on SE (#45).
    private var pinned: Bool { long || short }
    /// Long sentence on a short phone (SE): no Frizi above the card, and compact tiles.
    private var tight: Bool { long && short }

    var body: some View {
        Group {
            if finished {
                // The streak, the week row and the numbers all come from the same events (finishQuiz just wrote them).
                StreakScreen(stats: app.snapshot, done: close)
            } else if !loaded {
                QuizWaiting(text: planning ? "Frizi is planning today's quiz…" : "Making today's quiz from your words…", close: close)
            } else if questions.isEmpty {
                QuizWaiting(text: "No saved words yet. Type in any app, tap Frizi on the bar, then come back.", close: close, empty: true)
            } else {
                question
            }
        }
        .task {
            guard !loaded else { return }
            let plan = await TutorAgent.ensurePlan(language: app.language, deckEmpty: app.words.isEmpty)
            planning = false
            app.reloadDeck()
            questions = await QuizMaker.questions(deck: app.words, mistakes: app.stats.recentMistakes, plan: plan)
            started = Date()
            loaded = true
            if ProcessInfo.processInfo.arguments.contains("-fzQuizPicked"), !questions.isEmpty { picked = [0, 1].filter { $0 < q.keys.count } }
            autoRight()
            if ProcessInfo.processInfo.arguments.contains("-fzAutoCheck"), !questions.isEmpty {
                picked = q.answerTiles.compactMap { w in q.keys.firstIndex(of: w) }
                check()
            }
        }
    }


    private var question: some View {
        ScrollViewReader { scroll in
        ZStack(alignment: .bottom) {
            StepScaffold {
                HStack(spacing: 10) {
                    Text(q.isBuild ? "Say it in \(Language(code: q.lang).name)" : "Translate this").fzTitle()
                        .accessibilityIdentifier("quiz.title")
                    // Before grading: where the question came from (route 4). After grading the sheet shows where
                    // the grade came from (route 5), so the badge appears once.
                    if grade == nil, let s = q.source { SourceBadge(source: s).transition(.opacity) }
                }
                .padding(.top, 18)
                // A long sentence gets the full width: Frizi shrinks and sits above the card.
                let layout = long ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .top, spacing: 4))
                layout {
                    if !tight {
                        TildeView(mood: grade.map { $0.correct ? .cheer : .sulk } ?? .think, cut: .full, size: long ? 72 : short ? 88 : 112, droop: grade?.correct == false)
                            .padding(.top, long ? 0 : 30).padding(.leading, long ? 4 : -10)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(prompt).font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink)
                            .lineSpacing(6)
                            .underline(pattern: .dot, color: FZ.C.ink3.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("quiz.target")
                        if !q.isBuild { SpeakButton(text: q.target, language: Language(code: q.lang), size: 28) }
                        // The pronunciation in English letters, never only the script (ja: romaji, not kana).
                        if !q.isBuild, let r = Language(code: q.lang).soundLine(q.target, reading: q.reading) {
                            Text(r).font(FZ.font(16, .heavy)).foregroundStyle(FZ.C.iceInk).fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("quiz.reading")
                        }
                        Text(q.context).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FZ.C.frost, in: UnevenRoundedRectangle(topLeadingRadius: long ? 6 : 22, bottomLeadingRadius: long ? 22 : 6, bottomTrailingRadius: 22, topTrailingRadius: 22, style: .continuous))
                }
                .padding(.top, 8)
                // Frizi stands beside the card (short prompts): room under his feet before the label.
                Text("Your answer").font(FZ.font(14, .bold)).foregroundStyle(FZ.C.ink3).padding(.leading, 4).padding(.top, long ? 2 : short ? 8 : 16)
                answerBox.padding(.top, 8).id("quiz.answerbox")
                // Under the grade sheet the tray fades out, so no half-hidden keys peek over the wave.
                if !pinned {
                    tray.padding(.top, 18).opacity(grade == nil ? 1 : 0)
                    stuck.padding(.top, 18)
                }
                // SE: room to scroll the answer box up above the grade sheet, so every answer row stays in view (N4).
                if short && grade != nil { Color.clear.frame(height: 320) }
            } cta: {
                if pinned {
                    tray.opacity(grade == nil ? 1 : 0)
                    stuck.padding(.vertical, 2)
                }
                Button(grading ? "Checking…" : "Check") { check() }
                    .buttonStyle(PillButtonStyle(kind: picked.isEmpty ? .off : .primary))
                    .disabled(picked.isEmpty || grading)
                    .accessibilityIdentifier("quiz.check")
            }
            if let g = grade {
                GradeSheet(grade: g, expected: q.isBuild ? q.target : q.english, deckCount: app.deck.count, last: index + 1 == questions.count,
                           tutorNote: tutorNote, explaining: explaining, language: Language(code: q.lang),
                           saved: app.deck.first { $0.es == q.word }, next: advance)
                    .transition(.move(edge: .bottom))
            }
        }
        .onChange(of: grade) { _, g in
            guard short, g != nil else { return }
            withAnimation(.easeOut(duration: 0.35)) { scroll.scrollTo("quiz.answerbox", anchor: .center) }
        }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            // Question 1 already shows some progress, as in the design.
            TopNav(progress: Double(index + 1 + (grade != nil ? 1 : 0)) / Double(questions.count + 2), close: true, back: close) {
                HStack(spacing: 4) {
                    FZIcon(name: "flame", variant: "tang", size: 22)
                    Text("\(app.streak)").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.tangerine).monospacedDigit()
                }
            }
            .background(Color.white)
        }
        .background(Color.white.ignoresSafeArea())
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: grade)
    }

    private var stuck: some View {
        HStack(spacing: 8) {
            Image("art.tilde-glyph").resizable().scaledToFit().frame(width: 26)
            Text("Stuck?").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
            Button(hint ? q.answerTiles.first ?? "" : "Show the first word") { hint = true }
                .font(FZ.font(14, .heavy)).foregroundStyle(FZ.C.cobalt)
        }
        .frame(maxWidth: .infinity)
        // After grading the hint is moot, and on a right answer Frizi rises over this row.
        .opacity(grade == nil ? 1 : 0)
        .accessibilityIdentifier("quiz.stuck")
    }

    private var answerBox: some View {
        let wrong = grade?.correct == false
        return VStack(alignment: .leading, spacing: 14) {
            FlowLayout(spacing: 10) {
                ForEach(Array(picked.enumerated()), id: \.offset) { pos, k in
                    Button { if grade == nil { _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked.remove(at: pos) } } } label: {
                        KeyTile(word: q.keys[k], state: .on, compact: tight, sound: keySound(q.keys[k]))
                    }
                    .buttonStyle(SquashStyle())
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                RoundedRectangle(cornerRadius: 1.5).fill(FZ.C.cobalt).frame(width: 3, height: 28).frame(height: tight ? 40 : 52)
            }
            Text("Tap keys below to add words").font(FZ.T.caption).foregroundStyle(FZ.C.ink3.opacity(0.7))
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: short ? 104 : 130, alignment: .topLeading)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(wrong ? FZ.C.coral : FZ.C.iceLine, lineWidth: 2).animation(.easeOut(duration: 0.35), value: wrong))
        .padding(5)
        .background((wrong ? FZ.C.coralTint : FZ.C.ice.opacity(0.7)), in: RoundedRectangle(cornerRadius: 27, style: .continuous))
        .padding(.horizontal, -5)
        .keyframeAnimator(initialValue: CGSize.zero, trigger: shiver) { content, v in
            content.offset(x: v.width).rotationEffect(.degrees(v.height))
        } keyframes: { _ in
            KeyframeTrack(\.width) {
                SpringKeyframe(3, duration: 0.07); SpringKeyframe(-3, duration: 0.07); SpringKeyframe(2, duration: 0.07); SpringKeyframe(-1, duration: 0.07); SpringKeyframe(0, duration: 0.07)
            }
            KeyframeTrack(\.height) {
                LinearKeyframe(1, duration: 0.09); LinearKeyframe(-1, duration: 0.09); LinearKeyframe(0.5, duration: 0.09); LinearKeyframe(0, duration: 0.08)
            }
        }
        .accessibilityIdentifier("quiz.answer")
    }

    private var tray: some View {
        FlowLayout(spacing: 8, lineSpacing: 10, center: true) {
            ForEach(q.keys.indices, id: \.self) { i in
                let used = picked.contains(i)
                Button {
                    guard !used, grade == nil else { return }
                    // A target-language key says itself as it goes in.
                    if q.isBuild { Speaker.shared.tap(q.keys[i], Language(code: q.lang)) }
                    _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked.append(i) }
                } label: { KeyTile(word: q.keys[i], state: used ? .used : .normal, compact: tight, sound: keySound(q.keys[i])) }
                    .buttonStyle(SquashStyle())
                    .accessibilityIdentifier("key.\(q.keys[i])")
            }
        }
        .padding(.vertical, tight ? 10 : 14).padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(FZ.C.tray, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    /// The pronunciation line on a target-language key (build questions in ko/zh/ja).
    private func keySound(_ key: String) -> String? {
        let lang = Language(code: q.lang)
        return q.isBuild && lang.showsSound(key) ? lang.soundLine(key, reading: nil) : nil
    }

    private func check() {
        grading = true
        let target = q.target, expected = q.expected, given = answer, word = q.word, lang = Language(code: q.lang)
        let english = q.isBuild ? q.english : nil
        Task {
            let g = await QuizGrader.grade(spanish: target, expected: expected, answer: given, language: lang, english: english)
            grading = false
            if g.correct {
                correctCount += 1
                // A right answer says the target line.
                lingoLog.notice("LINGO correct quiz speak=\(target, privacy: .public)")
                Speaker.shared.speak(target, lang, slow: false)
            } else { shiver += 1 }
            app.recordAnswer(word: word, correct: g.correct, given: given)
            grade = g
            guard !g.correct else { return }
            explaining = true
            let shown = index
            let note = await TutorAgent.explain(word: word, target: english ?? target, expected: english == nil ? expected : target, given: given, language: lang, build: english != nil)
            explaining = false
            if shown == index { tutorNote = note }
        }
    }

    private func advance() {
        if index + 1 == questions.count {
            app.finishQuiz(seconds: Int(Date().timeIntervalSince(started)))
            withAnimation(.easeOut(duration: 0.3)) { finished = true }
            return
        }
        grade = nil; picked = []; hint = false; tutorNote = nil
        index += 1
        autoRight()
    }

    /// Debug "-fzAutoRight" (UI tests): the right tiles are placed on every question; the test still taps Check.
    private func autoRight() {
        guard ProcessInfo.processInfo.arguments.contains("-fzAutoRight"), !questions.isEmpty else { return }
        picked = q.answerTiles.compactMap { w in q.keys.firstIndex(of: w) }
    }
}

/// Correct: ice sheet with a tilde-wave top edge; Frizi rises and puffs. Wrong: soft coral sheet.
struct GradeSheet: View {
    let grade: Grade
    let expected: String
    let deckCount: Int
    let last: Bool
    var tutorNote: AIAnswer? = nil
    var explaining = false
    var language = Language(code: "es")
    /// The deck word this question practised; shown on a right answer, as in the design.
    var saved: SavedWord? = nil
    let next: () -> Void
    @State private var risen = false
    @State private var puff = 0

    var body: some View {
        let tint = grade.correct ? FZ.C.iceSheet : FZ.C.coralTint
        let ink = grade.correct ? FZ.C.cobaltDeep : FZ.C.coral
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if grade.correct {
                    Image(systemName: "checkmark").font(FZ.sfFont(15, .black)).foregroundStyle(.white)
                        .frame(width: 30, height: 30).background(FZ.C.cobalt, in: Circle())
                        .accessibilityIdentifier("grade.check")
                }
                // One line, so the sheet stays low enough to show the answer rows on SE (N4).
                Text(grade.correct ? language.praise : "Not quite").font(FZ.T.title).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.45).layoutPriority(1)
                SourceBadge(source: grade.source)
                Spacer()
                if grade.correct {
                    // The XP this answer really added to the event log.
                    HStack(spacing: 4) {
                        FZIcon(name: "gem", size: 20)
                        Text("+\(XPRule.rightAnswer)").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.cobalt).monospacedDigit()
                    }
                    .fixedSize()
                    .accessibilityIdentifier("grade.xp")
                }
            }
            if !grade.correct {
                Text(expected).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink)
            } else if let w = saved {
                HStack(spacing: 12) {
                    Group {
                        if let p = w.picture { Image("word.\(p)").resizable().scaledToFit().padding(6) }
                        else { Image(systemName: LessonPictures.symbol(gloss: w.en, pick: "")).font(.system(size: 22, weight: .semibold)).foregroundStyle(FZ.C.cobalt) }
                    }
                    .frame(width: 44, height: 44).background(FZ.C.ice, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(w.es).font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink).lineLimit(1)
                        Text(w.en).font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text("In your deck").font(FZ.T.micro).foregroundStyle(FZ.C.iceInk)
                        .padding(.horizontal, 10).frame(height: 26).background(FZ.C.ice, in: Capsule()).fixedSize()
                }
                .padding(10)
                .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .accessibilityIdentifier("grade.saved")
            }
            Text(grade.why).font(FZ.T.body).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("grade.why")
            if let n = tutorNote {
                HStack(alignment: .top, spacing: 8) {
                    Image("art.tilde-glyph").resizable().scaledToFit().frame(width: 24)
                    Text(n.text).font(FZ.T.caption).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
                    SourceBadge(source: n.source)
                }
                .accessibilityIdentifier("grade.tutor")
            } else if explaining {
                Text("Frizi is looking at your mistake…").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
            }
            if let r = grade.fallbackReason {
                Text("Cloud not used: \(r)").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                    .accessibilityIdentifier("grade.fallback")
            }
            PillButton(title: last ? "Finish" : "Continue", id: "grade.continue", action: next).padding(.top, 8)
        }
        .padding(.horizontal, FZ.gutter).padding(.top, 26).padding(.bottom, 6)
        .background(alignment: .top) {
            ZStack(alignment: .top) {
                tint.padding(.top, 8)
                TildeWave(amplitude: 2.8, period: 20, inset: 0).stroke(tint, lineWidth: 16).frame(height: 16)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .background(alignment: .topTrailing) {
            // Behind the sheet: Frizi rises over its wave edge, his cut-off bottom stays hidden.
            // On short screens (SE) he would cover the answer box, so he stays out.
            if grade.correct && UIScreen.main.bounds.height > 700 {
                TildeView(mood: .cheer, cut: .up, size: 120, puff: puff)
                    .offset(x: -16, y: risen ? -78 : 10)
                    .opacity(risen ? 1 : 0)
                    .allowsHitTesting(false)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.86).delay(0.15)) { risen = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { puff += 1 }
        }
    }
}

// MARK: - 16 Streak

/// -fzScreen 16: the streak screen from the stored events, exactly as after a quiz.
struct StreakFromEvents: View {
    @EnvironmentObject var app: AppState
    var body: some View { StreakScreen(stats: app.snapshot, done: {}) }
}

struct StreakScreen: View {
    let streak: Int
    let xp: Int
    let accuracy: Double
    let seconds: Int
    var practised = 0
    let done: () -> Void

    init(stats: StatsSnapshot, done: @escaping () -> Void) {
        let quiz = stats.lastQuiz ?? .init()
        streak = stats.streak
        xp = quiz.xp
        accuracy = Double(stats.accuracy ?? 0) / 100
        seconds = quiz.seconds
        practised = quiz.practised
        self.done = done
    }

    @State private var rolled = false
    @State private var flameWarm = false
    @State private var tildeIn = false
    @State private var stats: [Double] = [0, 0, 0]
    @State private var popped = [false, false, false]
    @State private var puff = 0
    @State private var skip = false

    /// x from Frizi's centre (scaled with Frizi, so the letters stay clear of him on every phone), y in the 300 pt box.
    private let letters: [(String, CGFloat, CGFloat, Color)] = [("é", -104, 18, Color(hex: 0x4EB8FF)), ("ñ", -141, 100, FZ.C.cobalt), ("¡", 143, 70, FZ.C.tangerine),
                                                                ("á", 133, 200, FZ.C.tangerine), ("¿", -126, 220, Color(hex: 0x7A6CF0))]

    /// Snow dots: x, y in the same 393 x 300 box, and size.
    private let snow: [(CGFloat, CGFloat, CGFloat)] = [(44, 34, 8), (152, 18, 5), (232, 4, 6), (333, 24, 7), (92, 124, 5),
                                                       (302, 114, 5), (27, 226, 6), (364, 216, 8), (72, 292, 5), (342, 292, 4)]

    var body: some View {
        let k = FZ.heightScale
        let tildeSize = 220 * k
        ScrollView {
            VStack(spacing: 0) {
                // Frizi and the drifting letters share one box, so the letters stay around him on every width.
                ZStack {
                    GeometryReader { g in
                        // Snow dots and the spark strokes by Frizi's feet (#57), as in the design.
                        ForEach(Array(snow.enumerated()), id: \.offset) { _, d in
                            Circle().fill(Color(hex: 0xC9D7FF)).frame(width: d.2, height: d.2)
                                .position(x: g.size.width * d.0 / 393, y: g.size.height * d.1 / 300)
                        }
                        StreakSparks(scale: tildeSize / 220)
                            .stroke(Color(hex: 0x9DBBFF), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                            .opacity(tildeIn ? 1 : 0)
                        ForEach(Array(letters.enumerated()), id: \.offset) { i, l in
                            Text(l.0).font(FZ.font(28, .heavy)).foregroundStyle(l.3)
                                .position(x: g.size.width / 2 + l.1 * tildeSize / 220, y: g.size.height * l.2 / 300)
                                .phaseAnimator([0.0, 1.0]) { c, p in
                                    c.offset(x: CGFloat(p) * (i.isMultiple(of: 2) ? 6 : -6), y: CGFloat(p) * 10).rotationEffect(.degrees(p * (i.isMultiple(of: 2) ? 8 : -8)))
                                } animation: { _ in .easeInOut(duration: 1.9) }
                        }
                    }
                    TildeView(mood: .cheer, cut: .full, size: tildeSize, puff: puff)
                        .scaleEffect(tildeIn ? 1 : 0.6, anchor: .bottom).opacity(tildeIn ? 1 : 0)
                }
                .frame(height: tildeSize + 20)
                StreakHill().stroke(FZ.C.iceLine, lineWidth: 2).frame(height: 32).padding(.top, -14)
                HStack(alignment: .center, spacing: 8) {
                    Text("\(rolled ? streak : streak - 1)")
                        .font(FZ.font(104 * k, .black)).monospacedDigit()
                        .foregroundStyle(FZ.C.tangerine)
                        .contentTransition(.numericText(value: Double(rolled ? streak : streak - 1)))
                    FZIcon(name: "flame", variant: flameWarm ? "tang" : "", size: 64 * k)
                        .scaleEffect(flameWarm ? 1 : 0.85)
                }
                .padding(.top, -20)
                Text("day streak!").font(FZ.T.title).foregroundStyle(FZ.C.tangerine).padding(.top, -10)
                Text("Quiz done. You practised \(plural(practised, "word")).").font(FZ.T.body).foregroundStyle(FZ.C.ink3).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                WeekRow(doneToday: false, size: 32, popIn: true)  // today's tick comes from the quizDone event, like the numbers
                    .padding(16)
                    .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.top, 24 * k)
                HStack(spacing: 10) {
                    statTile(0, "gem", "", "+\(Int(stats[0]))", "XP earned")
                    statTile(1, "target", "", "\(Int(stats[1]))%", "Accuracy")
                    statTile(2, "clock", "tang", String(format: "%d:%02d", Int(stats[2]) / 60, Int(stats[2]) % 60), "Time")
                }
                .padding(.top, 16)
            }
            .padding(.horizontal, FZ.gutter)
            .padding(.bottom, 16)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0xE8F0FF), .white], startPoint: .top, endPoint: .bottom).frame(height: 420 * k).ignoresSafeArea(edges: .top)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            PillButton(title: "Continue", id: "streak.continue", action: done)
                .padding(.horizontal, FZ.gutter).padding(.top, 8).padding(.bottom, FZ.ctaBottom)
                .background(Color.white.ignoresSafeArea(edges: .bottom))
        }
        .background(Color.white.ignoresSafeArea())
        .simultaneousGesture(TapGesture().onEnded { skipToEnd() })
        .task { await play() }
    }

    private func statTile(_ i: Int, _ icon: String, _ v: String, _ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            FZIcon(name: icon, variant: v, size: 26)
            Text(value).font(FZ.T.title).monospacedDigit().foregroundStyle(FZ.C.ink)
                .contentTransition(.numericText(value: stats[i]))
                .padding(.top, 8)
            Text(label).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .scaleEffect(popped[i] ? 1.06 : 1)
    }

    private func play() async {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) { tildeIn = true }
        try? await Task.sleep(for: .milliseconds(300)); if skip { return }
        withAnimation(.timingCurve(0.77, 0, 0.175, 1, duration: 0.36)) { rolled = true }
        withAnimation(.easeInOut(duration: 0.52)) { flameWarm = true }
        try? await Task.sleep(for: .milliseconds(900)); if skip { return }
        let targets = [Double(xp), (accuracy * 100).rounded(), Double(seconds)]
        for i in 0..<3 {
            withAnimation(.easeOut(duration: 0.38)) { stats[i] = targets[i] }
            try? await Task.sleep(for: .milliseconds(380)); if skip { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { popped[i] = true }
            puff += 1
            try? await Task.sleep(for: .milliseconds(120))
            withAnimation(.spring(response: 0.3, dampingFraction: 0.5)) { popped[i] = false }
            try? await Task.sleep(for: .milliseconds(40))
        }
    }

    private func skipToEnd() {
        skip = true
        tildeIn = true; rolled = true; flameWarm = true
        stats = [Double(xp), (accuracy * 100).rounded(), Double(seconds)]
    }
}

private struct StreakHill: Shape {
    func path(in r: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: r.minX - 20, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX + 20, y: r.maxY - 4), control: CGPoint(x: r.midX, y: r.minY - 20))
        }
    }
}

// MARK: - Flow layout for key tiles

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 10
    var center = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let h = rows.reduce(0) { $0 + $1.height } + CGFloat(max(0, rows.count - 1)) * lineSpacing
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = center ? bounds.minX + (bounds.width - row.width) / 2 : bounds.minX
            for i in row.items {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - s.height) / 2), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let s = subviews[i].sizeThatFits(.unspecified)
            let add = (rows[rows.count - 1].items.isEmpty ? 0 : spacing) + s.width
            if rows[rows.count - 1].width + add > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let gap = rows[rows.count - 1].items.isEmpty ? 0 : spacing
            rows[rows.count - 1].items.append(i)
            rows[rows.count - 1].width += gap + s.width
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, s.height)
        }
        return rows
    }
}

/// While the quiz is being made, or when there are no saved words yet.
struct QuizWaiting: View {
    let text: String
    let close: () -> Void
    var empty = false
    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            TildeView(mood: .think, cut: .full, size: 150)
            Text(text).font(FZ.T.body).foregroundStyle(FZ.C.ink2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 32)
                .accessibilityIdentifier(empty ? "quiz.empty" : "quiz.loading")
            if !empty { Spinner() }
            Spacer()
            if empty { PillButton(title: "OK", action: close).padding(.horizontal, FZ.gutter).padding(.bottom, 6) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack { Button(action: close) { FZIcon(name: "x", size: 24).frame(width: 30, height: 30) }.accessibilityLabel("Close"); Spacer() }
                .padding(.horizontal, FZ.gutter).frame(height: 44)
        }
        .background(Color.white.ignoresSafeArea())
    }
}

/// Two short spark strokes on each side of Frizi's feet: a diagonal one and a flat one, mirrored.
private struct StreakSparks: Shape {
    var scale: CGFloat = 1
    func path(in r: CGRect) -> Path {
        Path { p in
            for side in [-1.0, 1.0] as [CGFloat] {
                func pt(_ dx: CGFloat, _ dy: CGFloat) -> CGPoint { CGPoint(x: r.midX + side * dx * scale, y: r.maxY + dy * scale) }
                p.move(to: pt(94, -62)); p.addLine(to: pt(82, -50))
                p.move(to: pt(100, -36)); p.addLine(to: pt(86, -36))
            }
        }
    }
}
