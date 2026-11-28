import SwiftUI

// MARK: - Your path (Home → "Your path")

/// The starter unit (bundled, hand-written) and then "Your words" (the learner's saved words), lessons in order.
struct PathScreen: View {
    @EnvironmentObject var app: AppState
    @State private var starter: PathUnit?
    @State private var open: OpenLesson?
    @State private var refresh = 0
    @State private var letters = false

    struct OpenLesson: Identifiable {
        let id = UUID()
        let unit: PathUnit
        let index: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            PlainNav()
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your path").fzDisplay()
                    Text("\(app.language.name) · one small lesson at a time").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                    if let starter {
                        if starter.lessons.contains(where: { $0.items.contains { $0.kind == "letter" } }) {
                            Button { letters = true } label: { LettersEntry(unit: starter) }
                                .buttonStyle(SquashStyle())
                                .accessibilityIdentifier("path.letters")
                                .padding(.top, 20)
                        }
                        unitSection(starter, number: 1).padding(.top, 20)
                    }
                    let mine = PathUnit.yourWords(app.deck, app.language)
                    if mine.lessons.isEmpty {
                        unitHeader("Unit 2", "Your words", "Save words from the keyboard to build this unit.").padding(.top, 28)
                    } else {
                        unitSection(mine, number: 2).padding(.top, 28)
                    }
                }
                .id(refresh)
                .padding(.horizontal, FZ.gutter)
                .padding(.bottom, 24)
            }
        }
        .background(Color.white.ignoresSafeArea())
        .onAppear { starter = PathUnit.starter(app.language) }
        .fullScreenCover(isPresented: $letters) {
            if let starter {
                LettersScreen(unit: starter, close: { letters = false; refresh += 1 }) {
                    letters = false
                    let next = min(PathProgress.done(starter.lang, starter.unit), starter.lessons.count - 1)
                    // The cover closes first; then the next lesson opens.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { open = OpenLesson(unit: starter, index: next) }
                }
            }
        }
        .fullScreenCover(item: $open) { o in
            PathLessonScreen(unit: o.unit, index: o.index) {
                open = nil
                app.reload()
                refresh += 1
            }
        }
    }

    private func unitHeader(_ label: String, _ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(FZ.T.micro).foregroundStyle(.white.opacity(0.85))
            Text(title).font(FZ.T.title).foregroundStyle(.white)
            Text(detail).font(FZ.T.caption).foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background { FurFill(shape: RoundedRectangle(cornerRadius: 22, style: .continuous)) }
    }

    private func unitSection(_ unit: PathUnit, number: Int) -> some View {
        let done = PathProgress.done(unit.lang, unit.unit)
        return VStack(alignment: .leading, spacing: 0) {
            unitHeader("Unit \(number)", unit.unit, "\(min(done, unit.lessons.count)) of \(unit.lessons.count) lessons done")
                .accessibilityIdentifier("path.unit.\(number)")
            VStack(spacing: 14) {
                ForEach(Array(unit.lessons.enumerated()), id: \.offset) { i, l in
                    let state: NodeState = i < done ? .done : i == done ? .current : .locked
                    Button { if state != .locked { open = OpenLesson(unit: unit, index: i) } } label: {
                        PathNode(number: i + 1, title: l.title, detail: l.items.map(\.word).joined(separator: "  "), state: state)
                    }
                    .buttonStyle(SquashStyle())
                    .disabled(state == .locked)
                    // Zigzag like a trail, never off screen.
                    .padding(.leading, [0, 36, 72, 36][i % 4])
                    .accessibilityIdentifier("path.lesson.\(number).\(i + 1)")
                }
            }
            .padding(.top, 16)
        }
    }
}

enum NodeState { case done, current, locked }

struct PathNode: View {
    let number: Int
    let title: String
    let detail: String
    let state: NodeState

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                if state == .locked {
                    Circle().fill(FZ.C.track)
                    Image(systemName: "lock.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(FZ.C.ink3)
                } else {
                    FurFill(shape: Circle())
                    if state == .done {
                        Image(systemName: "checkmark").font(.system(size: 22, weight: .heavy)).foregroundStyle(.white)
                    } else {
                        Text("\(number)").font(FZ.font(22, .heavy)).foregroundStyle(.white)
                    }
                }
            }
            .frame(width: 60, height: 60)
            .overlay { if state == .current { Circle().stroke(FZ.C.glow, lineWidth: 4).padding(-6) } }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FZ.T.bodyHeavy).foregroundStyle(state == .locked ? FZ.C.ink3 : FZ.C.ink).lineLimit(1)
                Text(state == .current ? "Start · \(detail)" : detail).font(FZ.T.caption)
                    .foregroundStyle(state == .current ? FZ.C.cobalt : FZ.C.ink3).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - One Path lesson

struct PathLessonScreen: View {
    let unit: PathUnit
    let index: Int
    let close: () -> Void
    @StateObject private var run: PathRun

    init(unit: PathUnit, index: Int, close: @escaping () -> Void) {
        self.unit = unit
        self.index = index
        self.close = close
        let lang = Language(code: unit.lang)
        let items = unit.lessons[index].items
        // Wrong options come only from this lesson and the ones before it: nothing the learner has not met.
        let pool = unit.lessons.prefix(index + 1).flatMap(\.items)
        // "Your words" items the learner has already seen skip the INTRODUCE card.
        let mastery = MasteryStore.load()
        let known = Set(items.filter { unit.unit == "Your words" && MasteryStore.stage($0.word, lang.code, in: mastery) >= .seen }.map(\.word))
        _run = StateObject(wrappedValue: PathRun(language: lang, items: items, pool: pool, known: known))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button(action: close) {
                    Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(FZ.C.ink2).frame(width: 36, height: 36)
                }
                .accessibilityLabel("Close lesson").accessibilityIdentifier("pathlesson.close")
                WaveProgressBar(progress: run.finished ? 1 : run.progress)
                Text("\(min(run.index + 1, run.steps.count))/\(run.steps.count)").font(FZ.T.caption).monospacedDigit().foregroundStyle(FZ.C.ink3)
                    .accessibilityIdentifier("pathlesson.progress")
                if !run.finished { SkipButton { if run.skip() { close() } } }
            }
            .padding(.horizontal, FZ.gutter).frame(height: 52)
            Text(unit.lessons[index].title).font(FZ.T.caption).foregroundStyle(FZ.C.ink3)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, FZ.gutter)
            ZStack {
                if run.finished {
                    done
                } else {
                    Group {
                        switch run.step {
                        case .introduce(let i):
                            IntroduceCard(item: i, language: run.language, onContinue: run.continueIntro)
                        case .recognize(let i, let o):
                            RecognizeCard(item: i, options: o, language: run.language, picked: run.picked, wrongPicks: run.wrongPicks, onPick: run.pick)
                                .modifier(Shake(animatableData: CGFloat(run.shakes)))
                        case .recall(let i, let o):
                            RecallCard(item: i, options: o, language: run.language, showReading: run.language.hasReading,
                                       picked: run.picked, wrongPicks: run.wrongPicks, onPick: run.pick)
                                .modifier(Shake(animatableData: CGFloat(run.shakes)))
                        case .picture(let i, let o):
                            PictureCard(item: i, options: o, language: run.language, picked: run.picked, wrongPicks: run.wrongPicks, onPick: run.pick)
                                .modifier(Shake(animatableData: CGFloat(run.shakes)))
                        case .compose(let i, let t):
                            ComposeCard(item: i, tiles: t, language: run.language, consonant: run.consonant, vowel: run.vowel, done: run.picked != nil,
                                        onTap: run.tapPart, onClear: run.clearPart)
                                .modifier(Shake(animatableData: CGFloat(run.shakes)))
                        default:
                            EmptyView()
                        }
                    }
                    .overlay { SparkleBurst(trigger: run.sparkles) }
                    .id(run.index)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity), removal: .move(edge: .leading).combined(with: .opacity)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, FZ.gutter).padding(.top, 12)
        }
        .overlay(alignment: .bottom) {
            if let tip = run.tip {
                ResultBar(tip: tip, word: run.step?.item?.spoken, language: run.language, next: run.next)
                    .transition(.move(edge: .bottom))
            }
        }
        .background(Color.white.ignoresSafeArea())
    }

    private var done: some View {
        VStack(spacing: 16) {
            Spacer()
            Mascot(mood: .dance, size: 110)
            Text("Lesson done!").fzTitle()
            Text(unit.lessons[index].items.map(\.word).joined(separator: "  ")).font(FZ.font(28, .heavy)).foregroundStyle(FZ.C.cobalt)
            Text("Tilde will bring these back for review.").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
            Spacer()
            PillButton(title: "Continue", id: "pathlesson.done") {
                PathProgress.finish(unit.lang, unit.unit, lesson: index)
                ProgressStore.append(ProgressEvent(kind: .lessonDone, date: Date(), word: unit.lessons[index].items.first?.word, xp: 5, seconds: 60))
                close()
            }
            .padding(.bottom, 12)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pathlesson.finished")
    }
}

/// Home's entry to the Path: the next lesson of the starter unit.
struct PathHomeCard: View {
    @EnvironmentObject var app: AppState
    let open: () -> Void

    var body: some View {
        let unit = PathUnit.starter(app.language)
        let done = unit.map { PathProgress.done($0.lang, $0.unit) } ?? 0
        let total = unit?.lessons.count ?? 0
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    FurFill(shape: Circle())
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Your path").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                    Text(unit.map { done >= total ? "\($0.unit) done · Your words next" : "\($0.unit) · lesson \(done + 1) of \(total)" } ?? "")
                        .font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(1)
                }
                Spacer(minLength: 0)
                FZIcon(name: "chev", variant: "grey", size: 18)
            }
            .padding(14)
            .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(SquashStyle())
        .accessibilityIdentifier("home.path")
    }
}

// MARK: - The script chapter: every letter of the starter unit, with its sound and mastery

extension PathUnit {
    /// The letters (letters, syllables, tones) by section: "Vowels ㅏ ㅓ ㅣ" goes under Vowels.
    var letterSections: [(name: String, items: [LadderItem])] {
        var out: [(name: String, items: [LadderItem])] = []
        for l in lessons {
            let first = String(l.title.split(separator: " ").first ?? "")
            let name = ["Vowels", "Consonants", "Syllables", "Tones"].contains(first) ? first : lang == "ja" ? "Hiragana" : "Letters"
            let items = l.items.filter { $0.kind == "letter" }
            guard !items.isEmpty else { continue }
            if let i = out.firstIndex(where: { $0.name == name }) {
                out[i].items += items.filter { it in !out[i].items.contains { $0.word == it.word } }
            } else { out.append((name, items)) }
        }
        return out
    }

    var scriptTitle: String {
        switch lang { case "ko": "Let's learn Hangul!"; case "ja": "Let's learn hiragana!"; case "zh": "Let's learn the tones!"; default: "Let's learn the sounds!" }
    }
}

/// The Path row that opens the letters chart.
struct LettersEntry: View {
    let unit: PathUnit
    var body: some View {
        let sample = unit.letterSections.flatMap(\.items).prefix(4).map(\.word).joined(separator: " ")
        HStack(spacing: 14) {
            Text(sample).font(FZ.font(22, .heavy)).foregroundStyle(FZ.C.cobalt).lineLimit(1).minimumScaleFactor(0.6)
                .frame(width: 96, height: 56).background(FZ.C.ice, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Letters").font(FZ.T.bodyHeavy).foregroundStyle(FZ.C.ink)
                Text("See every sound and how well you know it").font(FZ.T.caption).foregroundStyle(FZ.C.ink3).lineLimit(2)
            }
            Spacer(minLength: 0)
            FZIcon(name: "chev", variant: "grey", size: 18)
        }
        .padding(12)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// "Let's learn Hangul!": a grid of letter tiles by section (big letter, its sound in English letters, a thin mastery bar).
/// A tap says the letter. "Learn the letters" opens the next lesson of the unit.
struct LettersScreen: View {
    let unit: PathUnit
    let close: () -> Void
    let learn: () -> Void
    private let mastery = MasteryStore.load()

    var body: some View {
        let lang = Language(code: unit.lang)
        VStack(spacing: 0) {
            HStack {
                Button(action: close) { Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).foregroundStyle(FZ.C.ink2).frame(width: 44, height: 44) }
                    .accessibilityLabel("Close").accessibilityIdentifier("letters.close")
                Spacer()
            }
            .padding(.horizontal, FZ.gutter - 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    Text(unit.scriptTitle).fzDisplay()
                    Text("Tap a letter to hear it. Each bar fills as you learn it.").font(FZ.T.body).foregroundStyle(FZ.C.ink3)
                    ForEach(unit.letterSections, id: \.name) { sec in
                        Text(sec.name).font(FZ.T.title).foregroundStyle(FZ.C.ink).padding(.top, 18)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                            ForEach(sec.items) { i in
                                LetterTile(item: i, stage: MasteryStore.stage(i.word, unit.lang, in: mastery))
                                    .onTapGesture { Speaker.shared.tap(i.spoken, lang) }
                                    .accessibilityIdentifier("letters.tile.\(i.word)")
                            }
                        }
                    }
                }
                .padding(.horizontal, FZ.gutter).padding(.bottom, 24)
            }
            PillButton(title: "Learn the letters", id: "letters.learn", action: learn)
                .padding(.horizontal, FZ.gutter).padding(.bottom, 12)
        }
        .background(Color.white.ignoresSafeArea())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("letters.screen")
    }
}

struct LetterTile: View {
    let item: LadderItem
    let stage: Stage

    var body: some View {
        VStack(spacing: 4) {
            Text(item.word).font(FZ.font(28, .heavy)).foregroundStyle(FZ.C.ink).lineLimit(1).minimumScaleFactor(0.5)
            Text(item.reading ?? "").font(FZ.font(13, .heavy)).foregroundStyle(FZ.C.iceInk).lineLimit(1).minimumScaleFactor(0.6)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(FZ.C.track)
                    Capsule().fill(FZ.C.cobalt).frame(width: g.size.width * CGFloat(stage.rawValue) / 4)
                }
            }
            .frame(height: 4)
            .padding(.horizontal, 6)
        }
        .padding(.vertical, 10).padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(FZ.C.frost, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.word), \(item.reading ?? ""), \(stage.name)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Picture choices and "Build the character"

/// "Select the correct image": the word with its sound line and speaker, then four picture keys with English labels.
struct PictureCard: View {
    let item: LadderItem
    let options: [String]
    let language: Language
    let picked: String?
    let wrongPicks: Set<String>
    let onPick: (String) -> Void

    var body: some View {
        let answer = WordPictures.key(item.meaning)
        VStack(spacing: 16) {
            Text("Select the correct image").font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                SpeakButton(text: item.spoken, language: language, size: 40)
                ScriptWord(word: item.word, language: language, reading: item.reading, size: 40, weight: .heavy)
                    .accessibilityIdentifier("card.word.text")
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("card.word")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Array(options.enumerated()), id: \.offset) { i, key in
                    PictureKey(key: key, tone: picked == key ? .right : wrongPicks.contains(key) ? .wrong : .plain)
                        .onTapGesture { onPick(key) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(WordPictures.labels[key] ?? key)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(TestID.option(key == answer, i))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.picture")
        .onAppear { Speaker.shared.speak(item.spoken, language, slow: false) }
    }
}

/// A picture key: white, 16 pt corners, the key shadow. Right: cobalt ring on ice. Wrong: coral ring.
struct PictureKey: View {
    let key: String
    let tone: TileView.Tone

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(spacing: 6) {
            Image("word.\(key)").resizable().interpolation(.high).scaledToFit().frame(height: 92)
            Text(WordPictures.labels[key] ?? key).font(Theme.Font.rounded(17, .bold))
                .foregroundStyle(tone == .right ? Theme.Color.iceInk : tone == .wrong ? Theme.Color.berry : Theme.Color.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 12).padding(.horizontal, 8)
        .frame(maxWidth: .infinity)
        .background {
            shape.fill(tone == .right ? Theme.Color.ice : tone == .wrong ? Theme.Color.wrongBar : Theme.Color.card)
                .shadow(color: Theme.Color.cardEdge, radius: 0, y: 1.5)
        }
        .overlay {
            if tone != .plain { shape.strokeBorder(tone == .right ? Theme.Color.chili : Theme.Color.berry.opacity(0.6), lineWidth: tone == .right ? 3 : 1.5) }
        }
        .contentShape(shape)
    }
}

/// "Build the character": hear a syllable and see its sound (meo), then tap a consonant and a vowel to make it (ㅁ + ㅓ = 머).
/// The box shows what the tapped letters make as they go.
struct ComposeCard: View {
    let item: LadderItem
    let tiles: [String]
    let language: Language
    let consonant: String?
    let vowel: String?
    let done: Bool
    let onTap: (String) -> Void
    let onClear: (Bool) -> Void

    private var made: String? {
        if let c = consonant, let v = vowel { return Hangul.compose(c, v) }
        return consonant ?? vowel
    }

    private func slot(_ letter: String?, _ label: String, consonant isC: Bool) -> some View {
        VStack(spacing: 4) {
            Text(letter ?? " ").font(Theme.Font.rounded(30, .heavy)).foregroundStyle(Theme.Color.ink)
                .frame(width: 60, height: 60)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                    if letter == nil { shape.strokeBorder(Theme.Color.slot, style: StrokeStyle(lineWidth: 2, dash: [5, 4])) }
                    else { shape.fill(Theme.Color.card).shadow(color: Theme.Color.cardEdge, radius: 0, y: 1.5) }
                }
                .contentShape(Rectangle())
                .onTapGesture { if letter != nil { onClear(isC) } }
            Text(label).font(Theme.Font.rounded(12, .bold)).foregroundStyle(Theme.Color.ink2).fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(letter ?? "empty")")
        .accessibilityIdentifier(isC ? "compose.slot.consonant" : "compose.slot.vowel")
    }

    var body: some View {
        VStack(spacing: 16) {
            Text("Build the character").font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 12) {
                SpeakButton(text: item.spoken, language: language, size: 44)
                Text(item.reading ?? "").font(Theme.Font.rounded(34, .heavy)).foregroundStyle(Theme.Color.iceInk)
                    .accessibilityIdentifier("compose.sound")
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                slot(consonant, "consonant", consonant: true)
                Text("+").font(Theme.Font.rounded(24, .heavy)).foregroundStyle(Theme.Color.ink2).padding(.bottom, 18)
                slot(vowel, "vowel", consonant: false)
                Text("=").font(Theme.Font.rounded(24, .heavy)).foregroundStyle(Theme.Color.ink2).padding(.bottom, 18)
                // Both letters in and not right yet: a soft coral box until the slots empty.
                let wrong = !done && consonant != nil && vowel != nil
                Text(made ?? "?").font(Theme.Font.rounded(44, .heavy))
                    .foregroundStyle(done ? .white : wrong ? Theme.Color.berry : made == nil ? Theme.Color.ink2.opacity(0.4) : Theme.Color.ink)
                    .frame(width: 84, height: 84)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                        if done { FurPill(shape: shape) } else { shape.fill(wrong ? Theme.Color.wrongBar : Theme.Color.ice) }
                    }
                    .accessibilityIdentifier("compose.result")
                Spacer(minLength: 0)
            }
            WrapLayout(spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { i, t in
                    let used = t == consonant || t == vowel
                    Text(t).font(Theme.Font.rounded(28, .heavy)).foregroundStyle(Theme.Color.ink)
                        .frame(width: 52, height: 56)
                        .background {
                            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(used ? Theme.Color.slot : Theme.Color.card)
                                .shadow(color: used ? .clear : Theme.Color.cardEdge, radius: 0, y: 1.5)
                        }
                        .opacity(used ? 0.45 : 1)
                        .contentShape(Rectangle())
                        .onTapGesture { onTap(t) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(t)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityIdentifier(Self.tileID(t, item: item.word, i))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(.top, 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ladder.compose")
        .onAppear { Speaker.shared.speak(item.spoken, language, slow: false) }
    }

    /// Debug builds mark the two right letters for UI tests (compose.right.0 = consonant, .1 = vowel).
    static func tileID(_ t: String, item: String, _ i: Int) -> String {
        guard let (c, v) = Hangul.split(item) else { return TestID.option(false, i) }
        #if DEBUG
        return t == c ? "compose.right.0" : t == v ? "compose.right.1" : "compose.wrong.\(i)"
        #else
        return "compose.tile.\(i)"
        #endif
    }
}
