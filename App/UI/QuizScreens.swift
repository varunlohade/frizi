import SwiftUI

/// 15 daily quiz, the grading sheet, then 16 streak.
struct QuizFlow: View {
    @EnvironmentObject var app: AppState
    let close: () -> Void
    var questions: [DemoData.Question] = DemoData.quiz

    @State private var index = 0
    @State private var picked: [Int] = []
    @State private var grading = false
    @State private var grade: Grade?
    @State private var correctCount = 0
    @State private var started = Date()
    @State private var finished = false
    @State private var shiver = 0
    @State private var hint = false

    private var q: DemoData.Question { questions[index] }
    private var answer: String { picked.map { q.keys[$0] }.joined(separator: " ") }

    var body: some View {
        if finished {
            StreakScreen(streak: app.streak, xp: 20, accuracy: Double(correctCount) / Double(questions.count),
                         seconds: Int(Date().timeIntervalSince(started)), done: close)
        } else {
            question
        }
    }

    private var question: some View {
        ZStack(alignment: .bottom) {
            StepScaffold(navSpace: 0) {
                TopNav(progress: Double(index) / Double(questions.count) + (grade != nil ? 1 / Double(questions.count) : 0), close: true, back: close) {
                    HStack(spacing: 4) {
                        FZIcon(name: "flame", variant: "tang", size: 22)
                        Text("\(app.streak)").font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(FZ.C.tangerine).monospacedDigit()
                    }
                }
                .padding(.horizontal, -FZ.gutter)
                HStack(spacing: 10) {
                    Text("Translate this").fzTitle()
                    if let g = grade { SourceBadge(source: g.source).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                }
                .padding(.top, 18)
                HStack(alignment: .top, spacing: 4) {
                    TildeView(mood: grade.map { $0.correct ? .cheer : .sulk } ?? .think, cut: .full, size: 112, droop: grade?.correct == false)
                        .padding(.top, 30).padding(.leading, -10)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(q.spanish).font(.system(size: 17, weight: .heavy, design: .rounded)).foregroundStyle(FZ.C.ink)
                            .lineSpacing(10)
                            .underline(pattern: .dot, color: FZ.C.ink3.opacity(0.6))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(q.context).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(FZ.C.frost, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 6, bottomTrailingRadius: 22, topTrailingRadius: 22, style: .continuous))
                }
                .padding(.top, 8)
                Text("Your answer").font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(FZ.C.ink3).padding(.leading, 4).padding(.top, 2)
                answerBox.padding(.top, 8)
                tray.padding(.top, 18)
                HStack(spacing: 8) {
                    Image("art.tilde-glyph").resizable().scaledToFit().frame(width: 26)
                    Text("Stuck?").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                    Button(hint ? q.english.split(separator: " ").first.map(String.init) ?? "" : "Show the first word") { hint = true }
                        .font(.system(size: 14, weight: .heavy, design: .rounded)).foregroundStyle(FZ.C.cobalt)
                }
                .frame(maxWidth: .infinity).padding(.top, 18)
            } cta: {
                Button(grading ? "Checking…" : "Check") { check() }
                    .buttonStyle(PillButtonStyle(kind: picked.isEmpty ? .off : .primary))
                    .disabled(picked.isEmpty || grading)
                    .accessibilityIdentifier("quiz.check")
            }
            if let g = grade {
                GradeSheet(grade: g, expected: q.english, deckCount: app.deck.count, last: index + 1 == questions.count, next: advance)
                    .transition(.move(edge: .bottom))
            }
        }
        .background(Color.white.ignoresSafeArea())
        .animation(.spring(response: 0.5, dampingFraction: 0.86), value: grade)
        .onAppear {
            let args = ProcessInfo.processInfo.arguments
            if args.contains("-fzQuizPicked") { picked = [1, 2] }
            if args.contains("-fzAutoCheck") { picked = [0, 1, 2, 3, 4, 5]; check() }
        }
    }

    private var answerBox: some View {
        let wrong = grade?.correct == false
        return VStack(alignment: .leading, spacing: 14) {
            FlowLayout(spacing: 10) {
                ForEach(Array(picked.enumerated()), id: \.offset) { pos, k in
                    Button { if grade == nil { _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked.remove(at: pos) } } } label: {
                        KeyTile(word: q.keys[k], state: .on)
                    }
                    .buttonStyle(SquashStyle())
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
                RoundedRectangle(cornerRadius: 1.5).fill(FZ.C.cobalt).frame(width: 3, height: 28).frame(height: 52)
            }
            Text("Tap keys below to add words").font(FZ.T.caption).foregroundStyle(FZ.C.ink3.opacity(0.7))
        }
        .padding(.horizontal, 18).padding(.vertical, 16)
        .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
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
                    _ = withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { picked.append(i) }
                } label: { KeyTile(word: q.keys[i], state: used ? .used : .normal) }
                    .buttonStyle(SquashStyle())
                    .accessibilityIdentifier("key.\(q.keys[i])")
            }
        }
        .padding(.vertical, 14).padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .background(FZ.C.tray, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func check() {
        grading = true
        let spanish = q.spanish, expected = q.english, given = answer
        Task {
            let g = await QuizGrader.grade(spanish: spanish, expected: expected, answer: given)
            grading = false
            if g.correct { correctCount += 1 } else { shiver += 1 }
            grade = g
        }
    }

    private func advance() {
        if index + 1 == questions.count {
            app.finishQuiz(xp: 20)
            withAnimation(.easeOut(duration: 0.3)) { finished = true }
            return
        }
        grade = nil; picked = []; hint = false
        index += 1
    }
}

/// Correct: ice sheet with a tilde-wave top edge; Tilde rises and puffs. Wrong: soft coral sheet.
struct GradeSheet: View {
    let grade: Grade
    let expected: String
    let deckCount: Int
    let last: Bool
    let next: () -> Void
    @State private var risen = false
    @State private var puff = 0

    var body: some View {
        let tint = grade.correct ? FZ.C.iceSheet : FZ.C.coralTint
        let ink = grade.correct ? FZ.C.cobaltDeep : FZ.C.coral
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(grade.correct ? "¡Muy bien!" : "Not quite").font(FZ.T.title).foregroundStyle(ink)
                SourceBadge(source: grade.source)
                Spacer()
            }
            if !grade.correct {
                Text(expected).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink)
            }
            Text(grade.why).font(FZ.T.body).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("grade.why")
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
        .overlay(alignment: .topTrailing) {
            if grade.correct {
                TildeView(mood: .cheer, cut: .up, size: 120, puff: puff)
                    .offset(x: -16, y: risen ? -84 : 0)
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

struct StreakScreen: View {
    let streak: Int
    let xp: Int
    let accuracy: Double
    let seconds: Int
    let done: () -> Void

    @State private var rolled = false
    @State private var flameWarm = false
    @State private var tildeIn = false
    @State private var stats: [Double] = [0, 0, 0]
    @State private var popped = [false, false, false]
    @State private var puff = 0
    @State private var skip = false

    private let letters: [(String, CGFloat, CGFloat, Color)] = [("é", 205, 80, Color(hex: 0x4EB8FF)), ("ñ", 55, 140, FZ.C.cobalt), ("¡", 340, 130, FZ.C.tangerine),
                                                                ("á", 330, 240, FZ.C.tangerine), ("¿", 70, 250, Color(hex: 0x7A6CF0))]

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: 0xE8F0FF), .white], startPoint: .top, endPoint: .bottom).frame(height: 420).ignoresSafeArea(edges: .top)
            ForEach(Array(letters.enumerated()), id: \.offset) { i, l in
                Text(l.0).font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(l.3)
                    .position(x: l.1, y: l.2)
                    .phaseAnimator([0.0, 1.0]) { c, p in
                        c.offset(x: CGFloat(p) * (i.isMultiple(of: 2) ? 6 : -6), y: CGFloat(p) * 10).rotationEffect(.degrees(p * (i.isMultiple(of: 2) ? 8 : -8)))
                    } animation: { _ in .easeInOut(duration: 1.9) }
            }
            .frame(maxWidth: .infinity, maxHeight: 400, alignment: .topLeading)
            VStack(spacing: 0) {
                TildeView(mood: .cheer, cut: .full, size: 250, puff: puff)
                    .scaleEffect(tildeIn ? 1 : 0.6, anchor: .bottom).opacity(tildeIn ? 1 : 0)
                    .padding(.top, 10)
                StreakHill().stroke(FZ.C.iceLine, lineWidth: 2).frame(height: 40).padding(.top, -14)
                HStack(alignment: .center, spacing: 8) {
                    Text("\(rolled ? streak : streak - 1)")
                        .font(.system(size: 104, weight: .black, design: .rounded)).monospacedDigit()
                        .foregroundStyle(FZ.C.tangerine)
                        .contentTransition(.numericText(value: Double(rolled ? streak : streak - 1)))
                    FZIcon(name: "flame", variant: flameWarm ? "tang" : "", size: 72)
                        .scaleEffect(flameWarm ? 1 : 0.85)
                }
                .padding(.top, -24)
                Text("day streak!").font(.system(size: 32, weight: .heavy, design: .rounded)).foregroundStyle(FZ.C.tangerine).padding(.top, -12)
                Text("Quiz done. You learned 3 new words.").font(FZ.T.body).foregroundStyle(FZ.C.ink3).padding(.top, 4)
                WeekRow(doneToday: true, size: 32, popIn: true)
                    .padding(16)
                    .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.top, 34)
                HStack(spacing: 10) {
                    statTile(0, "gem", "", "+\(Int(stats[0]))", "XP earned")
                    statTile(1, "target", "", "\(Int(stats[1]))%", "Accuracy")
                    statTile(2, "clock", "tang", String(format: "%d:%02d", Int(stats[2]) / 60, Int(stats[2]) % 60), "Time")
                }
                .padding(.top, 22)
                Spacer(minLength: 0)
                PillButton(title: "Continue", id: "streak.continue", action: done)
                    .padding(.bottom, 6)
            }
            .padding(.horizontal, FZ.gutter)
        }
        .background(Color.white.ignoresSafeArea())
        .contentShape(Rectangle())
        .onTapGesture { skipToEnd() }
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
