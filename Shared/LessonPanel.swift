import SwiftUI

/// The lesson in place of the keys: progress, one card at a time, and the result bar that slides up on a right answer.
struct LessonPanel: View {
    @ObservedObject var flow: LessonFlow
    let close: () -> Void
    @Namespace private var ns

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack {
                if let l = flow.lesson {
                    Group {
                        if let k = flow.keyWord {
                            wordCard(l, k)
                        } else if flow.card == flow.wordCards {
                            buildCard(l)
                        } else {
                            finalCard(l)
                        }
                    }
                    .id(flow.card)
                    .onAppear { flow.mark("card") }
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .move(edge: .leading).combined(with: .opacity)))
                } else if flow.failed {
                    FailedCard(reason: flow.failReason, close: close)
                } else {
                    ThinkingView(failed: false).onAppear { flow.mark("panel") }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
        }
        .overlay(alignment: .bottom) {
            if case .right(let tip) = flow.result {
                ResultBar(tip: tip, word: flow.resultWord, language: flow.lesson?.language ?? Language(code: "es"), next: flow.next)
                    .transition(.move(edge: .bottom))
            }
        }
        .clipped()
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button(action: close) {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.Color.ink2)
                    .frame(width: 32, height: 32).background(Theme.Color.card, in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close lesson")
            .accessibilityIdentifier("lesson.close")
            if flow.failed { Spacer() } else {
            GeometryReader { g in
                let style = StrokeStyle(lineWidth: 5, lineCap: .round)
                ZStack(alignment: .leading) {
                    KeyboardWave().stroke(Theme.Color.slot, style: style)
                    KeyboardWave().stroke(LinearGradient(colors: [Theme.Color.chili, Color(hex: 0x4EB8FF)], startPoint: .leading, endPoint: .trailing), style: style)
                        .mask(alignment: .leading) { Rectangle().frame(width: max(14, g.size.width * CGFloat(flow.card + 1) / CGFloat(max(1, flow.totalCards)))) }
                }
            }
            .frame(height: 14)
            .animation(Theme.Motion.bar, value: flow.card)
            Text("\(flow.card + 1)/\(flow.lesson == nil ? 3 : flow.totalCards)").font(Theme.Font.rounded(14)).foregroundStyle(Theme.Color.ink2).monospacedDigit()
                .accessibilityIdentifier("lesson.progress")
            }
            if let l = flow.lesson { LessonSourceBadge(source: l.source) }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .padding(.top, 6)
    }

    // MARK: Word cards: one key word at a time, with a quick check

    private func wordCard(_ l: Lesson, _ k: Lesson.KeyWord) -> some View {
        VStack(spacing: 10) {
            Text(k.asksMeaning ? "New word: what does it mean?" : k.gloss.isEmpty ? "New word: find it below" : "Which word is it?")
                .font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(alignment: .center, spacing: 14) {
                RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.Color.ice)
                    .overlay { Image(systemName: k.symbol).font(.system(size: 42, weight: .semibold)).foregroundStyle(Theme.Color.chili) }
                    .overlay(alignment: .bottomTrailing) { Mascot(mood: flow.mood, size: 40).offset(x: 14, y: 12) }
                    .frame(width: 84, height: 84)
                    .accessibilityIdentifier("card.word")
                VStack(alignment: .leading, spacing: 4) {
                    if k.asksMeaning || flow.picked != nil || k.gloss.isEmpty {
                        HStack(spacing: 8) {
                            SpokenWord(text: k.word, language: l.language, font: Theme.Font.rounded(28, .heavy))
                                .accessibilityIdentifier("card.word.text")
                            SpeakButton(text: k.word, language: l.language, size: 30)
                        }
                        if let r = k.reading { Text(r).font(Theme.Font.rounded(15, .semibold)).foregroundStyle(Theme.Color.iceInk) }
                    } else {
                        Text("“\(k.gloss)”").font(Theme.Font.rounded(24, .heavy)).foregroundStyle(Theme.Color.ink)
                            .lineLimit(2).minimumScaleFactor(0.7)
                    }
                    Text("in “\(l.english)”").font(Theme.Font.rounded(13, .medium)).foregroundStyle(Theme.Color.ink2).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay { SparkleBurst(trigger: flow.sparkles) }
            }
            WrapLayout(spacing: 10) {
                ForEach(Array(k.options.enumerated()), id: \.offset) { i, o in
                    let wrong = flow.wrongPicks.contains(o)
                    TileView(word: o, tone: flow.picked == o ? .right : wrong ? .wrong : .plain)
                        .onTapGesture { flow.pick(o) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(o)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(TestID.option(o == k.answer, i))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(Shake(animatableData: CGFloat(flow.shakes)))
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
    }

    // MARK: Card b: build the sentence from tiles

    private func buildCard(_ l: Lesson) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Mascot(mood: flow.mood, size: 36)
                Text("Build: “\(l.english)”").font(Theme.Font.rounded(16)).foregroundStyle(Theme.Color.ink)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Spacer(minLength: 0)
            }
            ZStack(alignment: .topLeading) {
                VStack(spacing: 46) {
                    Rectangle().fill(Theme.Color.cardEdge).frame(height: 2)
                    Rectangle().fill(Theme.Color.cardEdge).frame(height: 2)
                }
                .padding(.top, 44)
                WrapLayout(spacing: 8) {
                    ForEach(flow.placed, id: \.self) { id in
                        let t = l.tiles.first { $0.id == id }!
                        TileView(word: t.word, tone: .plain)
                            .matchedGeometryEffect(id: id, in: ns)
                            .onTapGesture { flow.tapTile(id) }
                            .accessibilityIdentifier("slot.\(id)")
                    }
                }
                .padding(.top, 2)
            }
            .frame(height: 88)
            .modifier(Shake(animatableData: CGFloat(flow.shakes)))
            .overlay { SparkleBurst(trigger: flow.sparkles) }
            WrapLayout(spacing: 8) {
                ForEach(l.tiles) { t in
                    if flow.placed.contains(t.id) {
                        TileView(word: t.word, tone: .ghost)
                    } else {
                        TileView(word: t.word, tone: .plain)
                            .matchedGeometryEffect(id: t.id, in: ns)
                            .onTapGesture { flow.tapTile(t.id) }
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(t.word)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier(TestID.tile(t.id))
                    }
                }
            }
            .frame(maxWidth: .infinity)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    // MARK: Card c: the Spanish line, then send

    private func finalCard(_ l: Lesson) -> some View {
        VStack(spacing: 10) {
            Mascot(mood: .dance, size: 52).padding(.top, 6)
            HStack(spacing: 8) {
                // Each word speaks on a tap; the speaker button says the whole line.
                WrapLayout(spacing: l.language.code == "zh" || l.language.code == "ja" ? 2 : 6) {
                    ForEach(Array(l.words.enumerated()), id: \.offset) { _, w in
                        SpokenWord(text: w, language: l.language, font: Theme.Font.rounded(22, .bold))
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(l.spanish)
                .accessibilityIdentifier("final.spanish")
                SpeakButton(text: l.spanish, language: l.language)
            }
            if let r = l.reading { Text(r).font(Theme.Font.rounded(14, .semibold)).foregroundStyle(Theme.Color.iceInk).multilineTextAlignment(.center) }
            Text("“\(l.english)”").font(Theme.Font.rounded(15, .medium)).foregroundStyle(Theme.Color.ink2)
            Label(l.finalTip, systemImage: "lightbulb.fill")
                .font(Theme.Font.rounded(14, .medium)).foregroundStyle(Theme.Color.ink)
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(Theme.Color.rightBar, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Button { flow.onFinish(nil) } label: {
                    Text("Send in English").font(Theme.Font.rounded(16)).foregroundStyle(Theme.Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Theme.Color.card, in: Capsule())
                        .overlay(Capsule().strokeBorder(Theme.Color.cardEdge, lineWidth: 2))
                }
                .accessibilityIdentifier("send.english")
                Button { flow.onFinish(l.spanish) } label: {
                    Text("Send in \(l.language.name)").font(Theme.Font.rounded(16, .heavy)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background { FurPill() }
                }
                .accessibilityIdentifier("send.spanish")
            }
            .buttonStyle(.plain)
            .padding(.bottom, 10)
        }
    }
}

/// Debug builds tag the right option and each tile's place, so the UI test can answer wrong on purpose and then right.
enum TestID {
    static func option(_ right: Bool, _ i: Int) -> String {
        #if DEBUG
        right ? "option.right" : "option.wrong.\(i)"
        #else
        "option.\(i)"
        #endif
    }
    static func tile(_ id: Int) -> String {
        #if DEBUG
        "tile.\(id)"
        #else
        "tile"
        #endif
    }
}

/// A target-language word that speaks when tapped (a Gemini clip if one is ready, else the best Apple voice).
struct SpokenWord: View {
    let text: String
    let language: Language
    let font: Font

    var body: some View {
        Text(text).font(font).foregroundStyle(Theme.Color.ink)
            .contentShape(Rectangle())
            .onTapGesture { Speaker.shared.tap(Lesson.strip(text), language) }
    }
}

struct TileView: View {
    enum Tone { case plain, right, wrong, ghost }
    let word: String
    let tone: Tone

    var body: some View {
        // Word tiles are keyboard keys: white with a 1.5 pt key shadow; right = cobalt fur key; wrong = soft coral ring.
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Text(word)
            .font(Theme.Font.rounded(18))
            .foregroundStyle(tone == .right ? .white : tone == .wrong ? Theme.Color.berry : Theme.Color.ink)
            .padding(.horizontal, 14).frame(height: 40)
            .background {
                if tone == .right {
                    FurPill(shape: shape)
                } else {
                    shape.fill(tone == .wrong ? Theme.Color.wrongBar : Theme.Color.card)
                        .shadow(color: Theme.Color.cardEdge, radius: 0, y: 1.5)
                        .overlay { if tone == .wrong { shape.strokeBorder(Theme.Color.berry.opacity(0.6), lineWidth: 1.5) } }
                }
            }
            .opacity(tone == .ghost ? 0 : 1)
            .background {
                if tone == .ghost { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.Color.slot) }
            }
            .contentShape(Rectangle())
    }
}

struct ResultBar: View {
    let tip: String
    var word: String? = nil
    var language = Language(code: "es")
    let next: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                Mascot(mood: .cheer, size: 52)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("¡Bien!").font(Theme.Font.rounded(21, .heavy)).foregroundStyle(Theme.Color.chiliDeep)
                        if let word { SpeakButton(text: word, language: language, size: 26) }
                    }
                    Text(tip).font(Theme.Font.rounded(14, .medium)).foregroundStyle(Theme.Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Button(action: next) {
                Text("Continue").font(Theme.Font.rounded(17, .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background { FurPill() }
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("result.continue")
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 12)
        .background(Theme.Color.rightBar, in: UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("result.bar")
    }
}

/// The lesson could not be made (N8): one compact card in the middle, not a big empty panel.
struct FailedCard: View {
    let reason: String
    let close: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Mascot(mood: .sulk, size: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Couldn't make this lesson").font(Theme.Font.rounded(17, .heavy)).foregroundStyle(Theme.Color.ink)
                    Text("Close, then tap the chip to try again.").font(Theme.Font.rounded(14, .medium)).foregroundStyle(Theme.Color.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(reason.isEmpty ? "unknown" : reason).font(.system(size: 12, weight: .medium)).foregroundStyle(.gray)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityIdentifier("lesson.failed.reason")
                }
                Spacer(minLength: 0)
            }
            Button(action: close) {
                Text("Close").font(Theme.Font.rounded(16, .heavy)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 44).background(Theme.Color.chili, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("lesson.failed.close")
        }
        .padding(16)
        .background(Theme.Color.card, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lesson.thinking")
    }
}

/// While the lesson is still on its way: Tilde thinks, and three lines shimmer.
struct ThinkingView: View {
    let failed: Bool

    var body: some View {
        VStack(spacing: 18) {
            Mascot(mood: .think, size: 64)
            Text(failed ? "Couldn't make this lesson. Close and tap the chip to retry." : "Tilde is making your lesson…")
                .font(Theme.Font.rounded(16)).foregroundStyle(Theme.Color.ink2)
            if !failed {
                VStack(spacing: 10) {
                    ForEach([1.0, 0.8, 0.6], id: \.self) { f in
                        GeometryReader { g in ShimmerBar().frame(width: g.size.width * f) }.frame(height: 16)
                    }
                }
                .padding(.horizontal, 30)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lesson.thinking")
    }
}

struct ShimmerBar: View {
    var body: some View {
        PhaseAnimator([false, true]) { on in
            Capsule().fill(Theme.Color.slot)
                .overlay {
                    GeometryReader { g in
                        LinearGradient(colors: [.clear, Theme.Color.sunshine.opacity(0.8), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(width: g.size.width * 0.45)
                            .offset(x: on ? g.size.width : -g.size.width * 0.45)
                    }
                }
                .clipShape(Capsule())
        } animation: { on in on ? .linear(duration: 1.1) : .linear(duration: 0) }
    }
}

struct Shake: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(animatableData * .pi * 6), y: 0))
    }
}

struct SparkleBurst: View {
    let trigger: Int

    var body: some View {
        ZStack {
            ForEach(0..<14, id: \.self) { i in
                let angle = Double(i) / 14 * 2 * .pi
                let colors = [Theme.Color.sunshine, Theme.Color.tangerine, Theme.Color.chili]
                Image(systemName: i % 2 == 0 ? "sparkle" : "circle.fill")
                    .font(.system(size: i % 2 == 0 ? 18 : 7, weight: .bold))
                    .foregroundStyle(colors[i % 3])
                    .keyframeAnimator(initialValue: 0.0, trigger: trigger) { v, t in
                        v.offset(x: cos(angle) * t * 90, y: sin(angle) * t * 60)
                            .scaleEffect(0.4 + t)
                            .opacity(t == 0 ? 0 : 1 - t * t)
                    } keyframes: { _ in
                        LinearKeyframe(0.02, duration: 0.01)
                        CubicKeyframe(1.0, duration: 0.75)
                    }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Lays words out in lines, left to right, wrapping when a line is full.
struct WrapLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews)
        let h = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let w = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? w, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews) {
            var x = bounds.minX
            for i in row.items {
                let s = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y + (row.height - s.height) / 2), proposal: ProposedViewSize(s))
                x += s.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, _ subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (i, v) in subviews.enumerated() {
            let s = v.sizeThatFits(.unspecified)
            if !rows[rows.count - 1].items.isEmpty, rows[rows.count - 1].width + spacing + s.width > width { rows.append(Row()) }
            var r = rows[rows.count - 1]
            r.width += (r.items.isEmpty ? 0 : spacing) + s.width
            r.height = max(r.height, s.height)
            r.items.append(i)
            rows[rows.count - 1] = r
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

/// Where this lesson was made. Set from the reply, never from the route asked for.
struct LessonSourceBadge: View {
    let source: LessonSource
    var body: some View {
        let cloud = source == .cloud
        HStack(spacing: 3) {
            Image(systemName: cloud ? "cloud" : "iphone").font(.system(size: 10, weight: .bold))
            Text(cloud ? "cloud" : "on-device").font(Theme.Font.rounded(12, .bold))
        }
        .foregroundStyle(cloud ? Color(hex: 0x5B4FD9) : Color(hex: 0x1F45C9))
        .padding(.horizontal, 7).frame(height: 22)
        .background(cloud ? Color(hex: 0xF0EEFF) : Color(hex: 0xE8F0FF), in: Capsule())
        .accessibilityIdentifier(cloud ? "lesson.badge.cloud" : "lesson.badge.ondevice")
    }
}

/// The ñ-tilde wave (period 20, amplitude 2.8), as in the app's progress bar.
struct KeyboardWave: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = r.minX + 3
        p.move(to: CGPoint(x: x, y: r.midY))
        while x < r.maxX - 3 {
            x += 1
            p.addLine(to: CGPoint(x: x, y: r.midY + 2.8 * sin((x - r.minX) / 20 * 2 * .pi)))
        }
        return p
    }
}

/// Cobalt fur glow: the Frizi primary surface.
struct FurPill<S: Shape>: View {
    var shape: S
    var body: some View {
        shape.fill(LinearGradient(colors: [Color(hex: 0x3563F5), Color(hex: 0x2B57EE), Color(hex: 0x2850E3)], startPoint: .top, endPoint: .bottom))
            .overlay(shape.fill(EllipticalGradient(colors: [Color(hex: 0x63E1FF), Color(hex: 0x63E1FF).opacity(0)], center: UnitPoint(x: 0.5, y: -0.2),
                                                   startRadiusFraction: 0, endRadiusFraction: 0.62)))
            .shadow(color: Color(hex: 0x1C2F9C), radius: 0, y: 2)
    }
}

extension FurPill where S == Capsule {
    init() { self.init(shape: Capsule()) }
}
