import SwiftUI

/// First run: 01-07, keyboard setup 08-10, notifications 13. Screens 11-12 (lesson in the keyboard) live in the keyboard.
struct OnboardingFlow: View {
    @EnvironmentObject var app: AppState
    /// 20 is the cloud consent step: only on phones without Apple Intelligence.
    static var order: [Int] { LessonGenerator.isAvailable ? [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 13] : [1, 2, 3, 4, 5, 6, 7, 8, 9, 20, 10, 13] }
    static let progress: [Int: Double] = [2: 0.08, 3: 0.16, 4: 0.24, 5: 0.32, 7: 0.40, 8: 0.50, 9: 0.60, 20: 0.65, 10: 0.70, 13: 1.0]
    @State private var forward = true

    var body: some View {
        ZStack(alignment: .top) {
            Color.white.ignoresSafeArea()
            Group {
                switch app.step {
                case 1: WelcomeScreen(next: next)
                case 2: LanguageScreen(next: next)
                case 3: LevelScreen(next: next)
                case 4: GoalScreen(next: next)
                case 5: TypeTimeScreen(next: next)
                case 6: PlanLoadingScreen(next: next)
                case 7: YourPlanScreen(next: next)
                case 8: KeyboardAddScreen(next: next)
                case 9: KeyboardFullAccessScreen(next: next)
                case 10: KeyboardTryScreen(next: next)
                case 20: CloudConsentScreen(next: next)
                default: NotificationsScreen(next: next)
                }
            }
            .id(app.step)
            .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                    removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
        }
        // The header sits below the status bar and Dynamic Island on every screen, keyboard or not.
        .safeAreaInset(edge: .top, spacing: 0) {
            if let p = Self.progress[app.step] { TopNav(progress: p, back: back).background(Color.white) }
        }
        .animation(.timingCurve(0.32, 0.72, 0, 1, duration: 0.42), value: app.step)
    }

    func next() {
        forward = true
        guard let i = Self.order.firstIndex(of: app.step), i + 1 < Self.order.count else { app.onboarded = true; return }
        app.step = Self.order[i + 1]
    }

    func back() {
        forward = false
        guard let i = Self.order.firstIndex(of: app.step), i > 0 else { return }
        app.step = Self.order[i - 1] == 6 ? 5 : Self.order[i - 1]
    }
}

/// Back arrow plus the tilde-wave progress bar. 44 pt tall.
struct TopNav<Extra: View>: View {
    let progress: Double
    var close = false
    let back: () -> Void
    @ViewBuilder var extra: Extra
    var body: some View {
        HStack(spacing: 12) {
            Button(action: back) { FZIcon(name: close ? "x" : "back", size: 24).frame(width: 30, height: 30) }
                .accessibilityLabel(close ? "Close" : "Back").accessibilityIdentifier("nav.back")
            WaveProgressBar(progress: progress)
            extra
        }
        .padding(.horizontal, FZ.gutter)
        .frame(height: 44)
        .background(Color.white.opacity(0.001))
    }
}

extension TopNav where Extra == EmptyView {
    init(progress: Double, close: Bool = false, back: @escaping () -> Void) {
        self.init(progress: progress, close: close, back: back, extra: { EmptyView() })
    }
}

/// Step content scrolls when it does not fit (iPhone SE, large text); the CTA stays pinned above the home indicator.
struct StepScaffold<Content: View, CTA: View>: View {
    var showCTA = true
    @ViewBuilder var content: Content
    @ViewBuilder var cta: CTA
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showCTA {
                VStack(spacing: 4) { cta }
                    .padding(.horizontal, FZ.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, FZ.ctaBottom)
                    .background(Color.white.ignoresSafeArea(edges: .bottom))
            }
        }
    }
}

// MARK: - 01 Welcome

struct WelcomeScreen: View {
    let next: () -> Void
    @EnvironmentObject var account: AccountStore
    private let glyphs: [(String, CGFloat, CGFloat, CGFloat, Double, Double)] = [
        ("ñ", 34, 98, 30, -12, 0.55), ("¿", 318, 160, 34, 10, 0.45), ("á", 62, 290, 26, 8, 0.4), ("¡", 336, 340, 30, -8, 0.5),
        ("é", 290, 110, 22, 14, 0.35), ("ü", 118, 190, 20, -6, 0.3), ("ó", 250, 250, 18, 0, 0.28), ("¿", 22, 400, 24, -10, 0.35), ("í", 350, 250, 22, 8, 0.4),
    ]
    @State private var appeared = false

    var body: some View {
        // The sky scene takes whatever height is left above the text and buttons, and everything in it scales
        // from the 393 x 540 pt design scene. No fixed y values, so SE and Pro Max both fit.
        VStack(spacing: 0) {
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                let kx = w / 393, ky = h / 540, ks = min(kx, ky)
                // The hills' lowest edge (150 in the design scene) stays above the scene's bottom, so the white front
                // hill always meets the white text block (N1: on SE the lavender hill was cut by the text block).
                let ground = min(420 * ky, h - 150 * ks - 2)
                let feet = ground + 86 * ks
                ZStack(alignment: .topLeading) {
                    LinearGradient(stops: [.init(color: Color(hex: 0x16207A), location: 0), .init(color: Color(hex: 0x2C3BD6), location: 0.48),
                                           .init(color: Color(hex: 0x7A73FF), location: 0.82), .init(color: Color(hex: 0xB9A8FF), location: 1)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: h * 1.2)
                    ForEach(Array(glyphs.enumerated()), id: \.offset) { i, g in
                        Text(g.0).font(.system(size: g.3 * ks, weight: .heavy, design: .rounded)).foregroundStyle(.white.opacity(g.5))
                            .rotationEffect(.degrees(g.4))
                            .position(x: g.1 * kx + g.3 / 3, y: g.2 * ky + g.3 / 2)
                            .offset(y: appeared ? 0 : -12)
                            .animation(.easeOut(duration: 1.2).delay(Double(i) * 0.05), value: appeared)
                    }
                    ForEach(Array(flakes.enumerated()), id: \.offset) { _, f in
                        Circle().fill(.white.opacity(f.3)).frame(width: f.2, height: f.2).position(x: f.0 * kx, y: f.1 * ky)
                    }
                    Hill(ys: ks).fill(Color(hex: 0xDCE4FF)).frame(width: w, height: h).offset(y: ground)
                    HillFront(ys: ks).fill(.white).frame(width: w, height: h).offset(y: ground)
                    Ellipse().fill(Color(hex: 0xDCE3FB)).frame(width: 160 * ks, height: 14 * ks).position(x: w / 2, y: feet)
                    TildeView(mood: .cheer, cut: .ns, size: 250 * ks)
                        .position(x: w / 2, y: feet - 125 * ks)
                    Text("Hi!").font(FZ.font(22, .heavy)).foregroundStyle(Color(hex: 0x141218))
                        .padding(.vertical, 8).padding(.horizontal, 14)
                        .background(Color.white, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 6, bottomTrailingRadius: 22, topTrailingRadius: 22, style: .continuous))
                        .shadow(color: Color(hex: 0x0A145A).opacity(0.3), radius: 10, y: 8)
                        .fixedSize()
                        .position(x: w / 2 + 125 * ks, y: feet - 235 * ks)
                        .accessibilityIdentifier("welcome.hola")
                    Wordmark(size: 34, color: .white)
                        .frame(width: w)
                        .padding(.top, Self.windowSafeTop + 10)
                }
                .frame(width: w, height: h, alignment: .top)
            }
            .ignoresSafeArea(edges: .top)
            .frame(minHeight: 240)
            VStack(spacing: 12) {
                Text("Learn a language from what you already type").fzDisplay().multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Tiny lessons made from your own messages. Two minutes a day.").font(FZ.T.body).foregroundStyle(FZ.C.ink2)
                    .multilineTextAlignment(.center).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
            .background(Color.white)
            VStack(spacing: 4) {
                PillButton(title: "Get started", action: next)
                // Google is optional: the anonymous account is linked, so nothing typed so far is lost.
                PillButton(title: account.busy ? "Opening Google…" : "Continue with Google", kind: .text, id: "welcome.google") {
                    Task {
                        await account.continueWithGoogle()
                        if account.signedInWithGoogle { next() }
                    }
                }
                if let m = account.message { Text(m).font(FZ.T.caption).foregroundStyle(FZ.C.ink3) }
            }
            .padding(.horizontal, FZ.gutter)
            .padding(.bottom, 6)
        }
        .background(Color.white.ignoresSafeArea())
        .onAppear { appeared = true }
    }

    /// The status bar height, read from the window (the scene ignores the top safe area).
    static var windowSafeTop: CGFloat {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return windows.first { $0.isKeyWindow }?.safeAreaInsets.top ?? windows.first?.safeAreaInsets.top ?? 47
    }

    private let flakes: [(CGFloat, CGFloat, CGFloat, Double)] = [(90, 120, 5, 0.5), (210, 96, 4, 0.4), (360, 160, 6, 0.45), (150, 300, 4, 0.35),
                                                                (40, 200, 3, 0.5), (300, 380, 5, 0.4), (20, 470, 4, 0.5), (372, 440, 3, 0.5), (250, 150, 3, 0.4)]
}

private struct Hill: Shape {
    var ys: CGFloat = 1
    func path(in r: CGRect) -> Path {
        let s = r.width / 393
        var p = Path()
        p.move(to: CGPoint(x: -20 * s, y: 120 * ys))
        p.addCurve(to: CGPoint(x: 230 * s, y: 44 * ys), control1: CGPoint(x: 70 * s, y: 40 * ys), control2: CGPoint(x: 170 * s, y: 20 * ys))
        p.addCurve(to: CGPoint(x: 420 * s, y: 30 * ys), control1: CGPoint(x: 300 * s, y: 70 * ys), control2: CGPoint(x: 340 * s, y: 60 * ys))
        p.addLine(to: CGPoint(x: 420 * s, y: 900)); p.addLine(to: CGPoint(x: -20 * s, y: 900)); p.closeSubpath()
        return p
    }
}

private struct HillFront: Shape {
    var ys: CGFloat = 1
    func path(in r: CGRect) -> Path {
        let s = r.width / 393
        var p = Path()
        p.move(to: CGPoint(x: -20 * s, y: 150 * ys))
        p.addCurve(to: CGPoint(x: 200 * s, y: 84 * ys), control1: CGPoint(x: 40 * s, y: 100 * ys), control2: CGPoint(x: 120 * s, y: 84 * ys))
        p.addCurve(to: CGPoint(x: 420 * s, y: 96 * ys), control1: CGPoint(x: 280 * s, y: 86 * ys), control2: CGPoint(x: 330 * s, y: 120 * ys))
        p.addLine(to: CGPoint(x: 420 * s, y: 900)); p.addLine(to: CGPoint(x: -20 * s, y: 900)); p.closeSubpath()
        return p
    }
}

// MARK: - 02 Language

struct SpainFlag: View {
    var body: some View {
        VStack(spacing: 0) {
            Color(hex: 0xE0262F).frame(height: 6.5)
            Color(hex: 0xFFC400)
            Color(hex: 0xE0262F).frame(height: 6.5)
        }
        .frame(width: 36, height: 26)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1.5))
    }
}

struct LanguageScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    var body: some View {
        StepScaffold {
            AskHeader(mood: .idle, reaction: "Hi! I'm Frizi.", title: "What would you like to learn?")
            SectionLabel(text: "For English speakers").padding(.bottom, 10)
            VStack(spacing: 10) {
                ForEach(Language.all) { l in
                    let on = app.language == l
                    ChoiceRow(title: l.name, subtitle: l.nativeName, selected: on) { LanguageBadge(language: l) } trailing: {
                        if on { Circle().fill(.white).frame(width: 28, height: 28).overlay(FZIcon(name: "check", size: 18)) }
                    } action: { app.language = l }
                        .accessibilityIdentifier("lang.\(l.code)")
                }
            }
            SectionLabel(text: "How you will learn it").padding(.top, 26).padding(.bottom, 8)
            VStack(spacing: 8) {
                Text("I'm running late!").font(FZ.sfFont(17)).foregroundStyle(.white)
                    .padding(.vertical, 8).padding(.horizontal, 13)
                    .background(Color(hex: 0x2B7CF6), in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                HStack(spacing: 8) {
                    Image("art.tilde-glyph").resizable().scaledToFit().frame(width: 28)
                    Text(app.language.lateExample).font(FZ.font(17, .heavy))
                    Text("saved to your deck").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                }
                .padding(.vertical, 8).padding(.leading, 8).padding(.trailing, 12)
                .background(.white, in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18))
                .background(UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18).fill(FZ.C.keyShadow).offset(y: 1.5))
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 14).padding(.horizontal, 16)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        } cta: {
            PillButton(title: "Continue", action: next)
        }
    }
}

// MARK: - 03 Level

struct LevelScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    var body: some View {
        StepScaffold {
            AskHeader(mood: .think, reaction: "Be honest. I won't tell.", title: "How much \(app.language.name) do you know?",
                      broken: "How much \(app.language.name)\ndo you know?")
            VStack(spacing: 10) {
                ForEach(Level.allCases) { l in
                    ChoiceRow(title: l.title, selected: app.level == l) {
                        StrengthBars(level: l.bars, on: app.level == l ? .white : FZ.C.cobalt, off: app.level == l ? .white.opacity(0.35) : Color(hex: 0xD3DDF5))
                    } action: { app.level = l }
                        .accessibilityIdentifier("level.\(l.rawValue)")
                }
            }
            HStack(spacing: 10) {
                FZIcon(name: "target", size: 22)
                Text("We start one small step above where you are.").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
            }
            .padding(.top, 22).padding(.leading, 2)
        } cta: {
            PillButton(title: "Continue", action: next)
        }
    }
}

// MARK: - 04 Daily goal

struct GoalScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    private let goals: [(Int, String)] = [(1, "Casual"), (2, "Regular"), (5, "Serious"), (10, "Intense")]
    var body: some View {
        StepScaffold {
            AskHeader(mood: .cheer, reaction: "Small steps win.", title: "What's your daily goal?")
            VStack(spacing: 10) {
                ForEach(goals, id: \.0) { g in
                    let on = app.goalMinutes == g.0
                    Button { app.goalMinutes = g.0 } label: {
                        HStack {
                            (Text("\(g.0) min").font(FZ.T.bodyBold) + Text(" a day").font(FZ.T.body).foregroundColor(on ? .white.opacity(0.85) : FZ.C.ink2))
                                .monospacedDigit()
                            Spacer()
                            Text(g.1).font(FZ.T.caption).foregroundStyle(on ? .white.opacity(0.85) : FZ.C.ink3)
                        }
                        .foregroundStyle(on ? .white : FZ.C.ink)
                        .padding(.horizontal, 18).frame(minHeight: 60)
                        .background { ChoiceBackground(selected: on) }
                    }
                    .buttonStyle(SquashStyle())
                    .accessibilityIdentifier("goal.\(g.0)")
                }
            }
            HStack(alignment: .top, spacing: 14) {
                IconBox(name: "clock", variant: "tang", box: 40, icon: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(app.goalMinutes) min is about \(app.goalMinutes * 3) lessons").font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink)
                    // One line on every phone (#13): the shorter copy where the full line would wrap.
                    ViewThatFits(in: .horizontal) {
                        Text("Each one comes from something you typed.").fixedSize()
                        Text("Each one comes from your typing.").fixedSize()
                        Text("Each one comes from something you typed.")
                    }
                    .font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FZ.C.tangerineTint.opacity(0.85), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 20)
        } cta: {
            PillButton(title: "I'm committed", action: next)
        }
    }
}

// MARK: - 05 When you type

struct TypeTimeScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    var body: some View {
        StepScaffold {
            AskHeader(mood: .think, reaction: "I'll time your nudges.", title: "When do you type the most?")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(TypeTime.allCases) { t in
                    let on = app.typeTime == t
                    Button { app.typeTime = t } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(alignment: .top) {
                                IconBox(name: t.icon, variant: on ? "white" : "", bg: on ? .white.opacity(0.18) : .white, box: 48, icon: 24, radius: 14)
                                Spacer()
                                if on { Circle().fill(.white).frame(width: 28, height: 28).overlay(FZIcon(name: "check", size: 18)) }
                            }
                            Spacer(minLength: 0)
                            Text(t.title).font(FZ.T.bodyBold)
                            Text(t.range).font(FZ.T.body).foregroundStyle(on ? .white.opacity(0.85) : FZ.C.ink2)
                        }
                        .foregroundStyle(on ? .white : FZ.C.ink)
                        .padding(16)
                        .frame(maxWidth: .infinity, minHeight: 132, alignment: .leading)
                        .background { ChoiceBackground(selected: on) }
                    }
                    .buttonStyle(SquashStyle())
                    .accessibilityIdentifier("time.\(t.rawValue)")
                }
            }
            NudgeRow(title: "Nudge at \(app.nudgeLabel)", subtitle: "Change it any time", action: "Edit").padding(.top, 16)
        } cta: {
            PillButton(title: "Continue", action: next)
        }
    }
}

struct NudgeRow: View {
    let title: String
    var subtitle: String? = nil
    let action: String
    var body: some View {
        HStack(spacing: 14) {
            IconBox(name: "bell", variant: "tang", bg: FZ.C.tangerineTint, box: 40, icon: 22)
            VStack(alignment: .leading, spacing: 2) {
                OneLineText(text: title, font: FZ.T.bodyBold, smaller: FZ.font(15, .bold), smallest: FZ.font(14, .bold)).monospacedDigit()
                if let subtitle { Text(subtitle).font(FZ.T.caption).foregroundStyle(FZ.C.ink3) }
            }
            Spacer(minLength: 4)
            Text(action).font(FZ.font(17, .bold)).foregroundStyle(FZ.C.cobalt).fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - 06 Plan loading

struct PlanLoadingScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    @State private var done = 0
    @State private var pct = 0.0

    var body: some View {
        let rows: [(String, String)] = [("globe", "\(app.language.name), from \(app.level == .new ? "the start" : "common words")"), ("clock", "\(app.goalMinutes) minutes a day"),
                                        ("moon", "\(app.typeTime.title) nudges at \(app.nudgeLabel)"), ("cards", "Your first 20 words")]
        let k = FZ.heightScale
        ScrollView {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(RadialGradient(colors: [FZ.C.ice, .white.opacity(0)], center: .center, startRadius: 0, endRadius: 115 * k)).frame(width: 230 * k, height: 230 * k)
                TildeView(mood: .think, cut: .full, size: 200 * k)
            }
            .padding(.top, 8)
            Text("Hang tight while we build your plan...").fzTitle().multilineTextAlignment(.center).padding(.horizontal, 40).padding(.top, 8)
            VStack(spacing: 22) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                    HStack(spacing: 14) {
                        IconBox(name: r.0, box: 34, icon: 22, radius: 10)
                        // One size for every row (15 on narrow phones), one line each (#19).
                        Text(r.1).font(UIScreen.main.bounds.width < 390 ? FZ.font(15, .bold) : FZ.T.bodyBold).foregroundStyle(FZ.C.ink)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        ZStack {
                            if i < done { Tick(size: 28).transition(.scale(scale: 0.6).combined(with: .opacity)) }
                            else if i == done { Spinner() }
                            else { Circle().stroke(FZ.C.track, lineWidth: 2).frame(width: 26, height: 26) }
                        }
                        .frame(width: 30)
                    }
                    .opacity(i <= done ? 1 : 0.4)
                }
            }
            .padding(16)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal, FZ.gutter).padding(.top, 24)
            HStack(spacing: 16) {
                WaveProgressBar(progress: pct)
                Text("\(Int(pct * 100))%").font(FZ.T.bodyBold).monospacedDigit().foregroundStyle(FZ.C.ink).contentTransition(.numericText(value: pct))
            }
            .padding(.horizontal, FZ.gutter).padding(.top, 22)
        }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                FZIcon(name: "lock", size: 18)
                Text("Your typing stays on this phone").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                InfoLabel(text: "on-device")
            }
            .padding(.vertical, 10).frame(maxWidth: .infinity).background(Color.white)
        }
        .task {
            if ProcessInfo.processInfo.arguments.contains("-fzFreeze") { done = 2; pct = 0.68; return }
            for i in 1...4 {
                guard (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
                withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { done = i }
                withAnimation(.easeOut(duration: 0.38)) { pct = Double(i) / 4 }
            }
            guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            next()
        }
    }
}

struct Spinner: View {
    @State private var spin = false
    var body: some View {
        Circle().trim(from: 0, to: 0.3).stroke(FZ.C.cobalt, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .background(Circle().stroke(FZ.C.track, lineWidth: 3))
            .frame(width: 24, height: 24)
            .rotationEffect(.degrees(spin ? 360 : 0))
            .animation(.linear(duration: 0.9).repeatForever(autoreverses: false), value: spin)
            .onAppear { spin = true }
    }
}

// MARK: - 07 Your plan

struct YourPlanScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    @State private var drawn: CGFloat = 0

    private var dates: (mid: String, end: String) {
        // A no-break space keeps "Dec 27" on one line.
        let f = DateFormatter(); f.dateFormat = "MMM\u{00A0}d"
        let now = Date()
        return (f.string(from: now.addingTimeInterval(14 * 86_400)), f.string(from: now.addingTimeInterval(30 * 86_400)))
    }

    /// SE: a two-line title, a shorter chart and rows, so the nudge row and Frizi's bubble fit above "Love it".
    private var short: Bool { UIScreen.main.bounds.height < 700 }

    var body: some View {
        StepScaffold {
            Text("You can know \(app.projectedWords) \(app.language.name) words by \(dates.end)").fzTitle().multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, short ? 4 : 16).padding(.horizontal, short ? 0 : 30)
            VStack(spacing: 0) {
                GeometryReader { g in
                    let w = g.size.width, h = g.size.height
                    // Points and grid scale with the chart height (150 pt in the design, less on SE).
                    let k = h / 150
                    let p0 = CGPoint(x: 28, y: h - 24 * k), p1 = CGPoint(x: w * 0.5, y: h - 82 * k), p2 = CGPoint(x: w - 28, y: 28 * k)
                    ZStack {
                        ForEach(0..<3) { i in
                            Path { p in p.move(to: CGPoint(x: 14, y: (14 + CGFloat(i) * 45) * k)); p.addLine(to: CGPoint(x: w - 14, y: (14 + CGFloat(i) * 45) * k)) }
                                .stroke(FZ.C.iceLine, style: StrokeStyle(lineWidth: 1.2, dash: [3, 4]))
                        }
                        PlanCurve(p0: p0, p1: p1, p2: p2, closed: true)
                            .fill(LinearGradient(colors: [FZ.C.cobalt.opacity(0.18), FZ.C.cobalt.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .mask(alignment: .leading) { Rectangle().frame(width: w * drawn) }
                        PlanCurve(p0: p0, p1: p1, p2: p2, closed: false).trim(from: 0, to: drawn)
                            .stroke(LinearGradient(colors: [FZ.C.cobalt, FZ.C.waveEnd], startPoint: .leading, endPoint: .trailing), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        Circle().fill(.white).frame(width: 18, height: 18).overlay(Circle().stroke(FZ.C.ink3.opacity(0.6), lineWidth: 4)).position(p0)
                        Circle().fill(.white).frame(width: 18, height: 18).overlay(Circle().stroke(FZ.C.cobalt, lineWidth: 4)).position(p1).opacity(drawn > 0.5 ? 1 : 0)
                        Text("\(app.projectedWords / 2)").font(FZ.T.caption).foregroundStyle(FZ.C.ink2).padding(.horizontal, 8).padding(.vertical, 3)
                            .background(.white, in: RoundedRectangle(cornerRadius: 8)).position(x: p1.x - 16, y: p1.y + 24).opacity(drawn > 0.5 ? 1 : 0)
                        Circle().fill(FZ.C.cobalt).frame(width: 18, height: 18).overlay(Circle().stroke(.white, lineWidth: 4)).position(p2).opacity(drawn > 0.95 ? 1 : 0)
                        Text("\(app.projectedWords) words").font(FZ.T.bodyBold).foregroundStyle(.white).padding(.horizontal, 12).padding(.vertical, 6)
                            .background(FZ.C.cobalt, in: UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12, bottomTrailingRadius: 4, topTrailingRadius: 12))
                            .position(x: p2.x - 42, y: p2.y + 30).opacity(drawn > 0.95 ? 1 : 0)
                            .scaleEffect(drawn > 0.95 ? 1 : 0.6)
                    }
                }
                .frame(height: short ? 112 : 150)
                HStack {
                    Text("Today"); Spacer(); Text(dates.mid); Spacer(); Text(dates.end)
                }
                .font(FZ.T.caption).foregroundStyle(FZ.C.ink3).padding(.horizontal, 18).padding(.top, short ? 4 : 8)
            }
            .padding(.vertical, short ? 10 : 16)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, short ? 12 : 20)
            VStack(spacing: 0) {
                planRow("globe", "Language", app.language.name)
                Divider().overlay(FZ.C.line)
                planRow("level", "Level", app.level.short)
                Divider().overlay(FZ.C.line)
                planRow("clock", "Daily goal", "\(app.goalMinutes) min")
                Divider().overlay(FZ.C.line)
                planRow("bell", "Nudge", app.nudgeLabel)
            }
            .padding(.horizontal, 16)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 12)
            HStack(alignment: .bottom, spacing: 4) {
                TildeView(mood: .idle, size: short ? 64 : 84).padding(.leading, -8)
                TildeBubble(text: "Every lesson comes from what you type. No textbook.", font: short ? FZ.T.caption : FZ.T.body,
                            padding: short ? EdgeInsets(top: 9, leading: 12, bottom: 9, trailing: 12) : EdgeInsets(top: 13, leading: 16, bottom: 13, trailing: 16))
                    .padding(.bottom, short ? 12 : 20)
            }
            .padding(.top, short ? 8 : 14)
        } cta: {
            PillButton(title: "Love it", action: next)
        }
        .onAppear { withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 1.2).delay(0.2)) { drawn = 1 } }
    }

    private func planRow(_ icon: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 14) {
            FZIcon(name: icon, size: 24)
            Text(label).font(FZ.T.body).foregroundStyle(FZ.C.ink2)
            Spacer()
            Text(value).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink).monospacedDigit()
        }
        .frame(minHeight: short ? 38 : 48)
    }
}

private struct PlanCurve: Shape {
    let p0: CGPoint, p1: CGPoint, p2: CGPoint
    let closed: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: p0)
        p.addCurve(to: p1, control1: CGPoint(x: p0.x + (p1.x - p0.x) * 0.5, y: p0.y - 4), control2: CGPoint(x: p1.x - (p1.x - p0.x) * 0.3, y: p1.y + 14))
        p.addCurve(to: p2, control1: CGPoint(x: p1.x + (p2.x - p1.x) * 0.35, y: p1.y - 18), control2: CGPoint(x: p2.x - (p2.x - p1.x) * 0.35, y: p2.y + 6))
        if closed { p.addLine(to: CGPoint(x: p2.x, y: rect.maxY)); p.addLine(to: CGPoint(x: p0.x, y: rect.maxY)); p.closeSubpath() }
        return p
    }
}

// MARK: - 13 Notifications pre-ask

struct NotificationsScreen: View {
    let next: () -> Void
    @EnvironmentObject var app: AppState
    var body: some View {
        StepScaffold {
            AskHeader(mood: .idle, reaction: "Fair warning: I get clingy.", title: "Want a nudge when it's time to practise?")
            LockScreenPreview(time: app.nudgeLabel, first: app.nudgeCopy, second: app.words.count > 1 && UIScreen.main.bounds.height >= 700 ? "New word: \(app.words[1].es) means “\(app.words[1].en)”." : nil)
            NudgeRow(title: "Every day at \(app.nudgeLabel)", action: "Change").padding(.top, 14)
        } cta: {
            PillButton(title: "Turn on nudges") { Task { await app.turnOnNudges(); next() } }
            PillButton(title: "Not now", kind: .text, action: next)
        }
    }
}

/// The nudge as it will look, with the real copy from the deck.
struct LockScreenPreview: View {
    let time: String
    let first: String
    let second: String?
    @State private var shown = false

    var body: some View {
        let parts = time.split(separator: " ")
        // Short phones (SE): a smaller clock and less padding, so the nudge row clears the buttons (N6).
        let k = min(1, FZ.heightScale / 0.92)
        VStack(spacing: 0) {
            // en-GB style, as in the design: "Saturday 28 November" (#37).
            Text(Self.dateLine(Date.now)).font(FZ.font(17, .bold)).foregroundStyle(.white.opacity(0.85))
                .padding(.top, 22 * k)
            Text(String(parts.first ?? "8:30")).font(FZ.font(70 * k, .regular)).foregroundStyle(.white).monospacedDigit()
            VStack(spacing: 10) {
                notif(first, "now", opacity: 1)
                if let second { notif(second, "1h ago", opacity: 0.85).scaleEffect(0.96) }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 44 * k * k)
        }
        .frame(maxWidth: .infinity)
        .background {
            // Snow dots over the night sky (#38), placed in a 0-1 box so they scale with the card.
            Canvas { ctx, size in
                for (x, y, d, a) in Self.snow {
                    ctx.fill(Path(ellipseIn: CGRect(x: x * size.width - d / 2, y: y * size.height - d / 2, width: d, height: d)), with: .color(.white.opacity(a)))
                }
            }
            .allowsHitTesting(false)
        }
        .background(LinearGradient(colors: [Color(hex: 0x16207A), Color(hex: 0x2C3BD6), Color(hex: 0x7A73FF)], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 34, style: .continuous))
    }

    static func dateLine(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f.string(from: d)
    }

    /// x, y (0-1), diameter, opacity.
    private static let snow: [(CGFloat, CGFloat, CGFloat, Double)] = [
        (0.08, 0.06, 5, 0.55), (0.22, 0.14, 3, 0.4), (0.86, 0.05, 4, 0.5), (0.93, 0.18, 6, 0.35), (0.12, 0.27, 4, 0.3),
        (0.78, 0.25, 3, 0.45), (0.05, 0.47, 3, 0.35), (0.95, 0.42, 4, 0.3), (0.10, 0.88, 5, 0.4), (0.30, 0.94, 3, 0.45),
        (0.62, 0.92, 4, 0.35), (0.88, 0.86, 6, 0.4), (0.70, 0.08, 3, 0.4), (0.38, 0.05, 4, 0.3),
    ]

    private func notif(_ body: String, _ when: String, opacity: Double) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AppGlyph(size: 38, radius: 9)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text("Frizi").font(FZ.sfFont(17, .semibold))
                    Spacer()
                    Text(when).font(FZ.sfFont(14)).foregroundStyle(FZ.C.ink3)
                }
                Text(body).font(FZ.sfFont(17)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(FZ.C.ink)
        .padding(12)
        .background(.white.opacity(0.82 * opacity), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}

// MARK: - Cloud consent (non-AI phones only)

struct CloudConsentScreen: View {
    let next: () -> Void
    var body: some View {
        StepScaffold {
            AskHeader(mood: .think, reaction: "Quick heads-up.", title: "Lessons will use the cloud")
            Text("Your phone can't run Apple's AI, so lessons use Gemini in the cloud. Only sentences you tap are sent.")
                .font(FZ.T.body).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("consent.text")
            VStack(alignment: .leading, spacing: 12) {
                row("Nothing is sent while you type")
                row("Tap Frizi to send that one sentence")
                row("Passwords, phone, email and web fields are never sent")
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.top, 18)
        } cta: {
            PillButton(title: "Allow cloud lessons", id: "consent.allow") { SharedFlags.cloudConsent = true; next() }
            PillButton(title: "Not now", kind: .text, id: "consent.no") { SharedFlags.cloudConsent = false; next() }
        }
    }

    private func row(_ t: String) -> some View {
        HStack(spacing: 10) { Tick(size: 22); Text(t).font(FZ.T.caption).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true) }
    }
}

/// A small badge for a language: the Spanish flag, or the language's first character.
struct LanguageBadge: View {
    let language: Language
    var body: some View {
        if language.code == "es" {
            SpainFlag()
        } else {
            Text(language.code == "ko" ? "한" : language.code == "zh" ? "中" : "日")
                .font(.system(size: 16, weight: .bold)).foregroundStyle(FZ.C.cobaltDeep)
                .frame(width: 36, height: 26)
                .background(.white, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(FZ.C.iceLine, lineWidth: 1.5))
        }
    }
}
