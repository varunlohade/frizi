import SwiftUI

enum MainRoute: Hashable { case deck, progress, profile, tutorLog, path }

/// After onboarding: Home with Deck, Progress and Profile pushed; the quiz in a full-screen cover.
struct MainView: View {
    @EnvironmentObject var app: AppState
    @State var path: [MainRoute] = []
    @State var quiz = false

    var body: some View {
        NavigationStack(path: $path) {
            HomeScreen(open: { path.append($0) }, startQuiz: { quiz = true })
                .navigationDestination(for: MainRoute.self) { r in
                    Group {
                        switch r {
                        case .deck: DeckScreen(startQuiz: { quiz = true })
                        case .progress: ProgressScreen()
                        case .profile: ProfileScreen()
                        case .tutorLog: TutorLogScreen()
                        case .path: PathScreen()
                        }
                    }
                    .toolbar(.hidden, for: .navigationBar)
                }
                .toolbar(.hidden, for: .navigationBar)
        }
        .fullScreenCover(isPresented: $quiz) { QuizFlow(close: { quiz = false; app.reloadDeck() }) }
    }
}

/// Back arrow and an optional trailing link, 44 pt tall.
struct PlainNav: View {
    var trailing: String? = nil
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        HStack {
            Button { dismiss() } label: { FZIcon(name: "back", size: 24).frame(width: 30, height: 30) }
                .accessibilityLabel("Back").accessibilityIdentifier("nav.back")
            Spacer()
            if let trailing { Text(trailing).font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.cobalt) }
        }
        .padding(.horizontal, FZ.gutter).frame(height: 44)
    }
}

// MARK: - 14 Home

struct HomeScreen: View {
    @EnvironmentObject var app: AppState
    let open: (MainRoute) -> Void
    let startQuiz: () -> Void
    @State private var typed = ""
    /// Today's plan from the Tutor agent; planned once a day when there are saved words.
    @State private var plan: DailyPlan?
    @State private var learning = false
    @State private var learned: LearnToast.Content?

    /// The prompt bar: the Tutor agent saves the key word of the typed line (saveWord tool).
    private func learn() {
        let line = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, !learning else { return }
        learning = true
        Task {
            let before = Set(app.words.map(\.es))
            let a = await TutorAgent.learn(line, language: app.language)
            learning = false
            if a != nil { typed = "" }
            app.reloadDeck()
            // The toast names the word that really reached the deck, not the model's claim.
            let new = app.words.first { !before.contains($0.es) }
            let said = a.flatMap { LearnToast.line($0.text) }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                learned = a == nil ? .init(title: "Frizi couldn't do that right now", detail: "Try again in a moment.", ok: false)
                    : new.map { .init(title: "Saved \($0.es)", meaning: $0.en, detail: said, ok: true) }
                    ?? .init(title: "Nothing new saved", detail: said, ok: false)
            }
        }
    }

    var body: some View {
        ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Button { open(.progress) } label: { statChip("flame", "tang", "\(app.streak)", FZ.C.tangerine, FZ.C.tangerineTint) }
                            .accessibilityIdentifier("home.streak")
                        statChip("gem", "", "\(app.snapshot.totalXP)", FZ.C.cobalt, FZ.C.ice)
                        Spacer()
                        Button { open(.profile) } label: {
                            // Big enough that Frizi's hand (lower right of the art) stays outside the circle.
                            Image("art.tilde-idle-head").resizable().scaledToFit().frame(width: 60).offset(y: 9)
                                .frame(width: 40, height: 40).background(FZ.C.cobaltDeep).clipShape(Circle())
                        }
                        .accessibilityLabel("Profile").accessibilityIdentifier("home.profile")
                    }
                    .padding(.top, 8)
                    Text("Today").fzDisplay().padding(.top, 18)
                    Text(Date.now, format: .dateTime.weekday(.wide).month(.abbreviated).day()).font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                    if app.demoMode {
                        Text("Demo data").font(FZ.T.micro).foregroundStyle(FZ.C.cloudInk)
                            .padding(.horizontal, 10).frame(minHeight: 24).background(FZ.C.cloudFill, in: Capsule()).padding(.top, 8)
                            .accessibilityIdentifier("home.demo")
                    }
                    QuizHeroCard(words: plan?.words.count ?? min(3, app.words.count), goal: app.goalMinutes, done: app.quizDoneToday,
                                 earnedXP: app.snapshot.lastQuiz?.xp, difficulty: plan?.difficulty, start: startQuiz).padding(.top, 16)
                    PathHomeCard { open(.path) }.padding(.top, 12)
                    // SE: the design order with a compact goal card, so the streak row is on the first screen (N12).
                    // Standard: the deck comes before the goal card, so the first word card is fully visible above
                    // the prompt bar without scrolling.
                    if UIScreen.main.bounds.height < 700 {
                        DailyCard(app: app, compact: true).padding(.top, 12)
                        deckSection
                    } else if Self.compact {
                        deckSection
                        DailyCard(app: app).padding(.top, 16)
                    } else {
                        DailyCard(app: app).padding(.top, 12)
                        deckSection
                    }
                }
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 12)
            }
            .scrollIndicators(.hidden)
        // The prompt bar is a bottom inset, so the deck row scrolls clear of it on every phone.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) {
                if let learned {
                    LearnToast(content: learned) { withAnimation { self.learned = nil } }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .accessibilityIdentifier("home.learned")
                }
                GlassPromptBar(text: $typed, busy: learning, send: learn)
            }
            .padding(.horizontal, 16).padding(.top, 18)
            // Sit the bar a little into the home-indicator area, so no tall empty strip shows under it.
            .padding(.bottom, FZ.ctaBottom)
            // Soft fade, not a hard band: cards scroll under it with no cut line.
            .background(
                LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white, location: 0.35)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            )
        }
        .background(Color.white.ignoresSafeArea())
        .task(id: "\(app.language.code)-\(app.words.count)") {
            plan = DailyPlan.load(language: app.language.code)
            guard plan == nil, !app.words.isEmpty else { return }
            plan = await TutorAgent.ensurePlan(language: app.language, deckEmpty: false)
            app.reloadDeck()
            if app.nudgesOn { await TutorAgent.writeNudges(language: app.language, minutes: app.goalMinutes) }
        }
    }

    static var compact: Bool { UIScreen.main.bounds.height < 900 }

    @ViewBuilder private var deckSection: some View {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Your deck").font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink)
                Text(plural(app.words.count, "word")).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                Spacer()
                Button("See all") { open(.deck) }.font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.cobalt)
                    .accessibilityIdentifier("home.seeall")
            }
            .padding(.top, 24)
            if app.words.isEmpty {
                EmptyDeck(tryDemo: app.startDemo).padding(.top, 10)
            } else {
                HStack(spacing: 10) {
                    ForEach(app.words.prefix(3)) { w in WordCard(word: w, compact: true) }
                }
                .padding(.top, 10)
            }
    }

    private func statChip(_ icon: String, _ variant: String, _ value: String, _ ink: Color, _ bg: Color) -> some View {
        HStack(spacing: 8) {
            FZIcon(name: icon, variant: variant, size: 22)
            Text(value).font(FZ.font(17, .heavy)).monospacedDigit().foregroundStyle(ink)
        }
        .padding(.horizontal, 14).frame(minHeight: 34)
        .background(bg, in: Capsule())
    }
}

struct QuizHeroCard: View {
    let words: Int
    let goal: Int
    let done: Bool
    /// After today's quiz: the XP it really earned (the streak screen shows the same number).
    var earnedXP: Int? = nil
    var difficulty: String? = nil
    let start: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ZStack(alignment: .bottomTrailing) {
            FurFill(shape: shape)
                .overlay(BottomShade(shape: shape, color: Color(red: 18 / 255, green: 34 / 255, blue: 150 / 255).opacity(0.45), height: 4))
            // At accessibility text sizes the words need the whole card, so Frizi steps out.
            if !typeSize.isAccessibilitySize {
                TildeView(mood: .cheer, cut: .up, size: 200)
                    .offset(x: 26, y: 24)
                    .clipShape(shape)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    Text(done ? "Quiz done today" : "Today's quiz")
                        .font(FZ.T.caption).foregroundStyle(.white.opacity(0.85))
                        .accessibilityIdentifier("home.quizlabel")
                    // The level the Tutor agent set for today, as a small pill.
                    if let d = difficulty {
                        Text(d.capitalized).font(FZ.T.micro).foregroundStyle(.white)
                            .padding(.horizontal, 8).frame(height: 20).background(.white.opacity(0.22), in: Capsule())
                            .accessibilityLabel("Level \(d)")
                            .accessibilityIdentifier("home.difficulty")
                    }
                }
                Text(words == 0 ? "Save your first words" : "\(plural(words, "word")) from your deck").font(FZ.T.title).foregroundStyle(.white)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 210, alignment: .leading).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
                HStack(spacing: 8) {
                    pill("\(goal) min"); pill(done ? "+\(earnedXP ?? 0) XP earned" : "+\(XPRule.quizDone + XPRule.rightAnswer * words) XP")
                }
                .padding(.top, 12)
                Button(done ? "Practise again" : "Start quiz", action: start)
                    .buttonStyle(PillButtonStyle(kind: .white, height: 44))
                    .fixedSize()
                    .padding(.top, 16)
                    .accessibilityIdentifier("home.startquiz")
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .frame(minHeight: UIScreen.main.bounds.height < 700 ? 196 : 218)
        .shadow(color: FZ.C.cobalt.opacity(0.25), radius: 8, y: 8)
    }
    private func pill(_ t: String) -> some View {
        Text(t).font(FZ.T.caption).foregroundStyle(.white).padding(.horizontal, 12).frame(height: 30).background(.white.opacity(0.2), in: Capsule())
    }
}

/// Goal ring, "1 min to go" and the week row.
struct DailyCard: View {
    @ObservedObject var app: AppState
    /// SE: a smaller ring and week row.
    var compact = false
    var body: some View {
        let doneMin = min(app.goalMinutes, app.stats.secondsToday / 60)
        VStack(spacing: compact ? 10 : 16) {
            HStack(spacing: 16) {
                ZStack {
                    Circle().stroke(FZ.C.tangerineTint, lineWidth: 8)
                    Circle().trim(from: 0, to: CGFloat(doneMin) / CGFloat(max(1, app.goalMinutes))).stroke(FZ.C.tangerine, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    Text("\(doneMin)/\(app.goalMinutes)").font(FZ.font(17, .heavy)).monospacedDigit().foregroundStyle(FZ.C.ink)
                }
                .frame(width: compact ? 46 : 54, height: compact ? 46 : 54)
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.quizDoneToday ? "Goal met today" : "\(app.goalMinutes - doneMin) min to go").font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink)
                    Text(app.streak == 0 ? "Start a streak today" : "Keep your \(app.streak)-day streak").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                }
                Spacer()
            }
            WeekRow(doneToday: app.quizDoneToday, size: compact ? 26 : 32)
        }
        .padding(compact ? 12 : 16)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// M to S. Monday to yesterday come from DemoData; today is real.
struct WeekRow: View {
    @EnvironmentObject var app: AppState
    let doneToday: Bool
    var size: CGFloat = 32
    var popIn = false
    @State private var shown = 7

    private var todayIndex: Int { (Calendar(identifier: .iso8601).component(.weekday, from: Date()) + 5) % 7 }

    var body: some View {
        let labels = ["M", "T", "W", "T", "F", "S", "S"]
        HStack {
            ForEach(0..<7, id: \.self) { i in
                let isToday = i == todayIndex
                let day = app.stats.weekDays[i]
                let done = i < todayIndex ? app.stats.quizDone(on: day) : (isToday && (doneToday || app.stats.quizDone(on: day)))
                VStack(spacing: 8) {
                    Text(labels[i]).font(FZ.T.caption).foregroundStyle(isToday ? FZ.C.tangerine : FZ.C.ink3)
                    ZStack {
                        if done {
                            Circle().fill(LinearGradient(colors: [Color(hex: 0xFF8A3D), FZ.C.tangerine], startPoint: .top, endPoint: .bottom))
                            FZIcon(name: "check", variant: "white", size: size * 0.55)
                        } else if isToday {
                            Circle().fill(.white).overlay(Circle().stroke(FZ.C.tangerine, lineWidth: 3))
                            FZIcon(name: "flame", variant: "tang", size: size * 0.5)
                        } else {
                            Circle().fill(FZ.C.track)
                        }
                    }
                    .frame(width: size, height: size)
                    .scaleEffect(i < shown ? (isToday && popIn ? 1.1 : 1) : 0.4)
                    .opacity(i < shown ? 1 : 0)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            guard popIn else { return }
            shown = 0
            for i in 0..<7 {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.55).delay(0.3 + Double(i) * 0.06 + (i == todayIndex ? 0.15 : 0))) { shown = i + 1 }
            }
        }
    }
}

struct WordCard: View {
    let word: SavedWord
    var compact = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white)
                if let p = word.picture {
                    Image("word.\(p)").resizable().scaledToFit().padding(compact ? 6 : 10)
                } else {
                    // No illustration for this word: the SF Symbol picked from its English meaning.
                    Image(systemName: LessonPictures.symbol(gloss: word.en, pick: "")).font(.system(size: compact ? 28 : 40, weight: .semibold))
                        .foregroundStyle(FZ.C.cobalt)
                }
            }
            .frame(height: compact ? 64 : 92)
            .padding(8)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(word.es).font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink).lineLimit(1).minimumScaleFactor(0.8)
                    if let r = word.reading { Text(r).font(FZ.T.micro).foregroundStyle(FZ.C.iceInk).lineLimit(1) }
                    Text(word.en).font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(1)
                }
                Spacer(minLength: 2)
                VStack(alignment: .trailing, spacing: 6) {
                    SpeakButton(text: word.es, language: Language(code: word.lang), size: compact ? 24 : 28)
                    StrengthBars(level: word.strength, size: 14)
                }
            }
            .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, 2)
        }
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct GlassPromptBar: View {
    @Binding var text: String
    var busy = false
    var send: () -> Void = {}
    var body: some View {
        HStack(spacing: 10) {
            Image("art.tilde-glyph").resizable().scaledToFit().frame(width: 36)
            TextField("Type anything to learn it…", text: $text).font(FZ.font(17, .semibold))
                .submitLabel(.send).onSubmit(send)
                .accessibilityIdentifier("home.prompt")
            Button(action: send) {
                FurFill(shape: Circle()).frame(width: 44, height: 44)
                    .overlay { if busy { ProgressView().tint(.white) } else { FZIcon(name: "send", variant: "white", size: 20) } }
            }
            .disabled(busy || text.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Learn it")
            .accessibilityIdentifier("home.send")
        }
        .padding(.leading, 10).padding(.trailing, 8)
        .frame(minHeight: 60)
        .background(.white, in: Capsule())
        .overlay(Capsule().stroke(Color.black.opacity(0.06), lineWidth: 1))
        .shadow(color: Color(hex: 0x141E5A).opacity(0.12), radius: 12, y: 8)
    }
}

// MARK: - 17 Deck

struct DeckScreen: View {
    @EnvironmentObject var app: AppState
    let startQuiz: () -> Void
    @State private var filter = 0

    private var learning: [SavedWord] { app.words.filter { $0.strength < 4 } }
    private var known: [SavedWord] { app.words.filter { $0.strength >= 4 } }
    private var shown: [SavedWord] { [app.words, learning, known][filter] }

    var body: some View {
            VStack(spacing: 0) {
                PlainNav(trailing: "Select")
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your deck").fzDisplay().padding(.top, 8)
                        Text("\(plural(app.words.count, "word")), all from your own messages").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                        Segmented(labels: ["All \(app.words.count)", "Learning \(learning.count)", "Known \(known.count)"], selection: $filter).padding(.top, 16)
                        HStack {
                            Text("This week").font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink)
                            Spacer()
                            Text("Strength").font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                            StrengthBars(level: 3, size: 16)
                        }
                        .padding(.top, 22).padding(.bottom, 10)
                        if app.words.isEmpty {
                            EmptyDeck(tryDemo: app.startDemo)
                        }
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(shown) { w in WordCard(word: w) }
                        }
                    }
                    .padding(.horizontal, FZ.gutter)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
            if !app.words.isEmpty {
            HStack {
                Text("\(plural(learning.count, "word")) to review").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Button(action: startQuiz) { Text("Review").fixedSize() }.buttonStyle(PillButtonStyle(kind: .primary, height: 44)).fixedSize()
            }
            .padding(.leading, 20).padding(.trailing, 10)
            .frame(minHeight: 60)
            .background(.white, in: Capsule())
            .overlay(Capsule().stroke(Color.black.opacity(0.06), lineWidth: 1))
            .shadow(color: Color(hex: 0x141E5A).opacity(0.12), radius: 12, y: 8)
            .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, FZ.ctaBottom)
            }
            }
        .background(Color.white.ignoresSafeArea())
        .onAppear { app.reloadDeck() }
    }
}

struct Segmented: View {
    let labels: [String]
    @Binding var selection: Int
    var track: Color = FZ.C.frost
    @Namespace private var ns
    var body: some View {
        HStack(spacing: 0) {
            ForEach(labels.indices, id: \.self) { i in
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = i } } label: {
                    Text(labels[i]).font(FZ.T.captionHeavy).lineLimit(1).minimumScaleFactor(0.8).foregroundStyle(selection == i ? FZ.C.ink : FZ.C.ink3)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background {
                            if selection == i {
                                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white)
                                    .shadow(color: .black.opacity(0.1), radius: 2, y: 2)
                                    .matchedGeometryEffect(id: "seg", in: ns)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(track, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

// MARK: - 18 Progress

struct ProgressScreen: View {
    @EnvironmentObject var app: AppState
    /// Debug "-fzRange 1" opens the Month tab (for screenshots).
    @State private var range = UserDefaults.standard.object(forKey: "fzRange").flatMap { Int("\($0)") } ?? 0
    @State private var grow = false

    var body: some View {
        let bars = app.stats.bars(range)
        // Goal line: 20 XP a day, 140 a week; no line for months.
        let goal = [20, 140, 0][range]
        let maxV = max(goal * 5 / 2, bars.map(\.xp).max() ?? 0, 10)
        let total = bars.reduce(0) { $0 + $1.xp }
        VStack(spacing: 0) {
            PlainNav()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Progress").fzDisplay().padding(.top, 8)
                    Segmented(labels: ["Week", "Month", "All time"], selection: $range, track: Color(hex: 0xE6E9F0)).padding(.top, 14)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(["XP this week", "XP this month", "XP, last 6 months"][range]).font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.ink)
                            Spacer()
                            Text("\(total) XP").font(FZ.font(17, .heavy)).foregroundStyle(FZ.C.cobalt).monospacedDigit()
                        }
                        HStack(spacing: 14) {
                            legend(FZ.C.cobalt, ["Today", "This week", "This month"][range]); legend(Color(hex: 0xC3D3FF), ["Past days", "Past weeks", "Past months"][range])
                            if goal > 0 {
                                HStack(spacing: 6) {
                                    // Dashed, like the goal line in the chart (#65).
                                    Path { p in p.move(to: CGPoint(x: 0, y: 1.25)); p.addLine(to: CGPoint(x: 18, y: 1.25)) }
                                        .stroke(FZ.C.tangerine, style: StrokeStyle(lineWidth: 2.5, dash: [5, 3]))
                                        .frame(width: 18, height: 2.5)
                                    Text(range == 0 ? "Daily goal 20 XP" : "Weekly goal 140 XP")
                                }
                            }
                        }
                        .font(FZ.T.caption).foregroundStyle(FZ.C.ink3).padding(.top, 4)
                        GeometryReader { g in
                            let h = g.size.height - 30
                            ZStack(alignment: .topLeading) {
                                HStack(alignment: .bottom) {
                                    ForEach(Array(bars.enumerated()), id: \.offset) { _, b in
                                        VStack(spacing: 10) {
                                            ZStack(alignment: .bottom) {
                                                Capsule().fill(FZ.C.frost)
                                                // No bar, not even the 26 pt dot, on a day with no XP.
                                                Capsule().fill(b.current ? FZ.C.cobalt : Color(hex: 0xC3D3FF))
                                                    .frame(height: grow ? max(26, h * CGFloat(b.xp) / CGFloat(maxV)) : 26)
                                                    .opacity(b.future || b.xp == 0 ? 0 : 1)
                                            }
                                            .frame(width: 26, height: h)
                                            Text(b.label).font(FZ.T.caption).foregroundStyle(b.current ? FZ.C.cobalt : FZ.C.ink3)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                }
                                if goal > 0 {
                                    Path { p in let y = h - h * CGFloat(goal) / CGFloat(maxV); p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: g.size.width, y: y)) }
                                        .stroke(FZ.C.tangerine, style: StrokeStyle(lineWidth: 2.5, dash: [8, 6]))
                                }
                            }
                        }
                        .frame(height: 190)
                        .padding(.top, 20)
                    }
                    .padding(16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.top, 18)
                    Text("At a glance").font(FZ.font(14, .bold)).foregroundStyle(FZ.C.ink3).padding(.top, 26).padding(.leading, 6).padding(.bottom, 8)
                    VStack(spacing: 0) {
                        GroupRow(icon: "flame", variant: "tang", tint: FZ.C.tangerineTint, label: "Streak", value: plural(app.snapshot.streak, "day"))
                        GroupRow(icon: "trophy", tint: FZ.C.ice, label: "Best streak", value: plural(app.snapshot.bestStreak, "day"))
                        GroupRow(icon: "cards", tint: FZ.C.ice, label: "Words saved", value: "\(app.snapshot.words)", chevron: true)
                        GroupRow(icon: "star", tint: FZ.C.ice, label: "Known", value: "\(app.words.filter { $0.strength >= 4 }.count)", chevron: true)
                        GroupRow(icon: "gem", tint: FZ.C.ice, label: "Total XP", value: "\(app.snapshot.totalXP)")
                        GroupRow(icon: "target", tint: FZ.C.ice, label: "Last quiz accuracy", value: app.snapshot.accuracy.map { "\($0)%" } ?? "No quiz yet")
                        GroupRow(icon: "clock", variant: "tang", tint: FZ.C.tangerineTint, label: "Time this week", value: "\(app.stats.minutesThisWeek) min", last: true)
                    }
                    .padding(.horizontal, 16)
                    .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 40)
            }
        }
        .background(FZ.C.groupedPage.ignoresSafeArea())
        .onAppear { withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) { grow = true } }
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(t) }
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}

struct GroupRow<Trailing: View>: View {
    let icon: String
    var variant = ""
    let tint: Color
    let label: String
    @ViewBuilder var trailing: Trailing
    var last = false
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        HStack(spacing: 14) {
            IconBox(name: icon, variant: variant, bg: tint, box: 40, icon: 22, radius: 12)
            // At accessibility text sizes the label and its value stack, so neither is cut.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    Text(label).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink).fixedSize(horizontal: false, vertical: true)
                    trailing
                }
                .padding(.vertical, 8)
                Spacer(minLength: 0)
            } else {
                Text(label).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink).lineLimit(1).minimumScaleFactor(0.85).layoutPriority(1)
                Spacer(minLength: 4)
                trailing
            }
        }
        .frame(minHeight: 54)
        .overlay(alignment: .bottom) { if !last { Rectangle().fill(Color(hex: 0xEEF0F5)).frame(height: 1).padding(.leading, 54) } }
    }
}

extension GroupRow where Trailing == AnyView {
    init(icon: String, variant: String = "", tint: Color, label: String, value: String, chevron: Bool = false, last: Bool = false) {
        self.init(icon: icon, variant: variant, tint: tint, label: label, trailing: {
            AnyView(HStack(spacing: 10) {
                Text(value).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink3).monospacedDigit().fixedSize()
                if chevron { FZIcon(name: "chev", size: 20) }
            })
        }, last: last)
    }
}

// MARK: - 19 Profile

struct ProfileScreen: View {
    @EnvironmentObject var app: AppState
    @EnvironmentObject var account: AccountStore
    @State private var keyboardOn = KeyboardStatus.isAdded
    @State private var chipsPerHour = SharedFlags.chipsPerHour
    @State private var pronunciationAll = SharedFlags.pronunciationAll
    @State private var keyHaptics = SharedFlags.keyHaptics
    @State private var accent = SharedFlags.spanishAccent
    /// One-time tip: only default-quality voices are installed for the language.
    @State private var voiceTip = !UserDefaults.standard.bool(forKey: "fz.voiceTipSeen")

    /// Quiet mode choices for the keyboard chip.
    static func chipLabel(_ n: Int) -> String {
        switch n { case 0: "Off"; case -1: "No limit"; default: "\(n) an hour" }
    }

    var body: some View {
        VStack(spacing: 0) {
            PlainNav(trailing: "Edit")
            ScrollView {
                VStack(spacing: 0) {
                    // Big enough that Frizi's hand (lower right of the art) stays outside the circle.
                    Image("art.tilde-idle-head").resizable().scaledToFit().frame(width: 144).offset(y: 22)
                        .frame(width: 96, height: 96).background(FZ.C.cobaltDeep).clipShape(Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 4)).padding(4)
                        .background(Circle().fill(Color(hex: 0xDCE6FF)))
                    Text(account.displayName).fzTitle().padding(.top, 10)
                    Text("Learning \(Language.current.name) since \((app.stats.firstDay ?? Date()).formatted(.dateTime.month(.wide)))").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                    HStack(spacing: 0) {
                        stat("flame", "tang", "\(app.snapshot.streak)", "Day streak")
                        Divider().frame(height: 44)
                        stat("cards", "", "\(app.snapshot.words)", "Words")
                        Divider().frame(height: 44)
                        stat("gem", "", "\(app.snapshot.totalXP)", "Total XP")
                    }
                    .padding(.vertical, 14)
                    .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .padding(.top, 18)
                    if voiceTip && Speaker.needsBetterVoice(app.language) { voiceTipCard.padding(.top, 18) }
                    group("Learning") {
                        GroupRow(icon: "clock", variant: "tang", tint: FZ.C.tangerineTint, label: "Daily goal", value: "\(app.goalMinutes) min", chevron: true)
                        GroupRow(icon: "bell", variant: "tang", tint: FZ.C.tangerineTint, label: "Nudge at \(app.nudgeLabel)") {
                            // On: asks for permission and schedules the nudge (the agent's line when there is a plan).
                            AnyView(Toggle("", isOn: Binding(get: { app.nudgesOn }, set: { on in
                                if on { Task { await app.turnOnNudges() } } else { app.turnOffNudges() }
                            })).labelsHidden().tint(FZ.C.cobalt).accessibilityIdentifier("profile.nudge"))
                        }
                        GroupRow(icon: "globe", tint: FZ.C.ice, label: "Language") {
                            AnyView(Menu {
                                ForEach(Language.all) { l in Button(l.name) { app.language = l } }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(app.language.name).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink3).fixedSize()
                                    FZIcon(name: "chev", size: 20)
                                }
                            }
                            .accessibilityIdentifier("profile.language"))
                        }
                        if app.language.code == "es" {
                            GroupRow(icon: "globe", tint: FZ.C.ice, label: "Spanish voice") {
                                AnyView(Menu {
                                    Button("Spain") { accent = "es-ES"; SharedFlags.spanishAccent = accent }
                                    Button("Mexico") { accent = "es-MX"; SharedFlags.spanishAccent = accent }
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(accent == "es-MX" ? "Mexico" : "Spain").font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink3).fixedSize()
                                        FZIcon(name: "chev", size: 20)
                                    }
                                }
                                .accessibilityIdentifier("profile.accent"))
                            }
                        }
                        GroupRow(icon: "level", tint: FZ.C.ice, label: "Level", value: app.level.short, chevron: true, last: !app.demoMode)
                        if app.demoMode {
                            GroupRow(icon: "star", tint: FZ.C.cloudFill, label: "Demo data") {
                                AnyView(Button("Remove") { app.endDemo() }.font(FZ.T.bodyBold).foregroundStyle(FZ.C.cobalt).fixedSize())
                            }
                        }
                    }
                    group("Account") {
                        if account.signedInWithGoogle {
                            GroupRow(icon: "shield", tint: FZ.C.ice, label: account.email ?? "Google") {
                                AnyView(Button("Sign out") { Task { await account.signOut() } }
                                    .font(FZ.T.bodyBold).foregroundStyle(FZ.C.cobalt).fixedSize()
                                    .accessibilityIdentifier("profile.signout"))
                            }
                        } else {
                            GroupRow(icon: "shield", tint: FZ.C.ice, label: "Account") {
                                // Not fixed size: on SE the button shrinks a little so "Account" is never cut.
                                AnyView(Button(account.busy ? "Opening…" : "Continue with Google") { Task { await account.continueWithGoogle() } }
                                    .font(FZ.T.bodyBold).foregroundStyle(FZ.C.cobalt).lineLimit(1).minimumScaleFactor(0.7)
                                    .accessibilityIdentifier("profile.google"))
                            }
                        }
                        if let m = account.message {
                            Text(m).font(FZ.T.caption).foregroundStyle(FZ.C.ink3).padding(.vertical, 8)
                        }
                    }
                    group("Keyboard and AI") {
                        GroupRow(icon: "keyboard", tint: FZ.C.ice, label: "Frizi keyboard") {
                            AnyView(Text(keyboardOn ? "Active" : "Off").font(FZ.T.bodyBold).foregroundStyle(keyboardOn ? FZ.C.iceInk : FZ.C.ink3)
                                .padding(.horizontal, 12).frame(height: 34).background(keyboardOn ? FZ.C.ice : FZ.C.track, in: RoundedRectangle(cornerRadius: 10)))
                        }
                        GroupRow(icon: "chat", tint: FZ.C.ice, label: "Lesson chips") {
                            AnyView(Menu {
                                ForEach([0, 6, 12, 20, -1], id: \.self) { n in
                                    Button(Self.chipLabel(n)) { chipsPerHour = n; SharedFlags.chipsPerHour = n }
                                }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(Self.chipLabel(chipsPerHour)).font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink3).fixedSize()
                                    FZIcon(name: "chev", size: 20)
                                }
                            }
                            .accessibilityIdentifier("profile.chips"))
                        }
                        GroupRow(icon: "globe", tint: FZ.C.ice, label: "Show pronunciation") {
                            AnyView(Menu {
                                Button("All words") { pronunciationAll = true; SharedFlags.pronunciationAll = true }
                                Button("New words only") { pronunciationAll = false; SharedFlags.pronunciationAll = false }
                            } label: {
                                HStack(spacing: 6) {
                                    Text(pronunciationAll ? "All words" : "New words only").font(FZ.T.bodyBold).foregroundStyle(FZ.C.ink3).fixedSize()
                                    FZIcon(name: "chev", size: 20)
                                }
                            }
                            .accessibilityIdentifier("profile.pronunciation"))
                        }
                        GroupRow(icon: "keyboard", tint: FZ.C.ice, label: "Key haptics") {
                            AnyView(Toggle("", isOn: Binding(get: { keyHaptics }, set: { keyHaptics = $0; SharedFlags.keyHaptics = $0 }))
                                .labelsHidden().tint(FZ.C.cobalt).accessibilityIdentifier("profile.haptics"))
                        }
                        GroupRow(icon: "phone", tint: FZ.C.ice, label: "On-device first") {
                            AnyView(Toggle("", isOn: $app.onDeviceFirst).labelsHidden().tint(FZ.C.cobalt))
                        }
                        GroupRow(icon: "cloud", variant: "cloud", tint: FZ.C.cloudFill, label: "Cloud explanations", value: "Ask first", chevron: true, last: true)
                    }
                    group("Tutor") {
                        NavigationLink(value: MainRoute.tutorLog) {
                            GroupRow(icon: "chat", tint: FZ.C.ice, label: "Tutor log", value: "\(TutorLog.load().filter { !["start", "done", "failed", "note"].contains($0.tool) }.count) calls", chevron: true, last: true)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profile.tutorlog")
                    }
                }
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 40)
            }
        }
        .background(FZ.C.groupedPage.ignoresSafeArea())
        .onAppear { keyboardOn = KeyboardStatus.isAdded }
    }

    private var voiceTipCard: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "speaker.wave.2.fill").font(FZ.sfFont(18, .bold)).foregroundStyle(FZ.C.cobalt)
                .frame(width: 40, height: 40).background(FZ.C.ice, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text("Get a better voice").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                Text("Download an Enhanced or Premium \(app.language.name) voice in Accessibility › Spoken Content › Voices.")
                    .font(FZ.T.caption).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
                Button("Open Settings") { dismissVoiceTip(); KeyboardStatus.openSettings() }
                    .font(FZ.T.captionHeavy).foregroundStyle(FZ.C.cobalt).padding(.top, 2)
                    .accessibilityIdentifier("profile.voicetip.open")
            }
            Spacer(minLength: 0)
            Button(action: dismissVoiceTip) { Image(systemName: "xmark").font(FZ.sfFont(13, .bold)).foregroundStyle(FZ.C.ink3).frame(width: 28, height: 28) }
                .accessibilityLabel("Close")
        }
        .padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityIdentifier("profile.voicetip")
    }

    private func dismissVoiceTip() {
        UserDefaults.standard.set(true, forKey: "fz.voiceTipSeen")
        withAnimation { voiceTip = false }
    }

    private func stat(_ icon: String, _ v: String, _ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 6) { FZIcon(name: icon, variant: v, size: 24); Text(value).font(FZ.T.title).monospacedDigit().foregroundStyle(FZ.C.ink) }
            Text(label).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
        }
        .frame(maxWidth: .infinity)
    }

    private func group<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(FZ.font(14, .bold)).foregroundStyle(FZ.C.ink3).padding(.leading, 6)
            VStack(spacing: 0) { c() }
                .padding(.horizontal, 16)
                .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .padding(.top, 24)
    }
}

/// No saved words yet: how to get some, and the labelled demo for judges.
struct EmptyDeck: View {
    let tryDemo: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your deck is empty").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
            Text("Type in any app and tap Frizi on the bar. The word you learn lands here.")
                .font(FZ.T.caption).foregroundStyle(FZ.C.ink2).fixedSize(horizontal: false, vertical: true)
            Button("Try the demo (sample words)", action: tryDemo).font(FZ.T.captionHeavy).foregroundStyle(FZ.C.cobalt)
                .accessibilityIdentifier("deck.trydemo")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The answer to "Type anything to learn it" (N7): a small card with a tick and the saved word, not a raw model line.
struct LearnToast: View {
    struct Content: Equatable {
        let title: String
        var meaning: String? = nil
        let detail: String?
        let ok: Bool
    }
    let content: Content
    let close: () -> Void

    /// The model's line without the " · saved: …" tail (the title already names the word).
    static func line(_ text: String) -> String? {
        let first = text.components(separatedBy: " · saved:").first ?? text
        let t = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if content.ok { Tick(size: 26) } else { IconBox(name: "chat", variant: "grey", bg: FZ.C.track, box: 26, icon: 16, radius: 13) }
            VStack(alignment: .leading, spacing: 2) {
                Text(content.title).font(FZ.T.bodyHeavy).foregroundStyle(content.ok ? FZ.C.iceInk : FZ.C.ink).lineLimit(1).minimumScaleFactor(0.8)
                if let m = content.meaning { Text(m).font(FZ.T.captionHeavy).foregroundStyle(FZ.C.iceInk.opacity(0.8)).lineLimit(1) }
                if let d = content.detail { Text(d).font(FZ.T.caption).foregroundStyle(FZ.C.ink2).lineLimit(2) }
            }
            Spacer(minLength: 0)
            Button(action: close) { Image(systemName: "xmark").font(FZ.sfFont(13, .bold)).foregroundStyle(FZ.C.ink3).frame(width: 28, height: 28) }
                .accessibilityLabel("Close")
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 10)
        .background(content.ok ? FZ.C.ice : FZ.C.frost, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
