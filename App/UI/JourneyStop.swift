import SwiftUI

/// One stop on the journey map: done (Frizi blue, stars), current (a ring that pulses), or locked (grey, a lock).
enum StopState { case done, current, locked }

struct JourneyStop: View {
    let lesson: PathUnit.Lesson
    let state: StopState
    let stars: Int
    let mood: JourneyMood
    /// Frizi sits on this stop (the one lesson to do next).
    let tilde: Bool
    let wiggles: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false
    @State private var bounce = false

    static let size: CGFloat = 64
    private var diameter: CGFloat { state == .current ? 76 : Self.size }

    var body: some View {
        VStack(spacing: 6) {
            disc
                .modifier(Wiggle(animatableData: CGFloat(wiggles)))
                .overlay(alignment: .top) { if tilde { tildeOnTop } }
            if state == .done { starRow }
            Text(lesson.title).font(FZ.T.micro).foregroundStyle(mood.caption(state))
                .lineLimit(1).frame(maxWidth: 130)
        }
    }

    private var disc: some View {
        ZStack {
            // A darker disc underneath: the stop stands on the road.
            Circle().fill(state == .locked ? Theme.Color.cardEdge.opacity(0.55) : FZ.C.cobaltDeep).offset(y: 5)
            switch state {
            case .done:
                FurFill(shape: Circle())
                glyph.foregroundStyle(.white)
            case .current:
                Circle().fill(Theme.Color.card)
                Circle().strokeBorder(Theme.Color.chili, lineWidth: 6)
                glyph.foregroundStyle(Theme.Color.chili)
            case .locked:
                Circle().fill(Theme.Color.slot)
                Image(systemName: "lock.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.Color.ink2.opacity(0.7))
            }
        }
        .frame(width: diameter, height: diameter)
        .background {
            if state == .current {
                Circle().stroke(FZ.C.glow, lineWidth: 5)
                    .scaleEffect(pulse ? 1.32 : 1.06)
                    .opacity(pulse ? 0 : 0.9)
            }
        }
        .onAppear {
            guard state == .current, !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { pulse = true }
        }
    }

    /// The lesson's picture: a fixed symbol for the trip topics, the first letter for a letter lesson, else the first word's symbol.
    @ViewBuilder private var glyph: some View {
        if lesson.items.first?.kind == "letter", let first = lesson.items.first?.word {
            Text(first).font(FZ.font(state == .current ? 30 : 26, .heavy)).lineLimit(1).minimumScaleFactor(0.5).padding(8)
        } else {
            Image(systemName: Self.symbol(lesson)).font(.system(size: state == .current ? 28 : 24, weight: .bold))
        }
    }

    static func symbol(_ lesson: PathUnit.Lesson) -> String {
        let t = lesson.title.lowercased()
        let topics: [(String, String)] = [("money", "banknote"), ("food", "fork.knife"), ("getting around", "tram"),
                                          ("hotel", "bed.double"), ("help", "lifepreserver"), ("hello", "hand.wave")]
        return topics.first { t.contains($0.0) }?.1 ?? lesson.items.first?.symbol ?? "star"
    }

    private var starRow: some View {
        HStack(spacing: 2) {
            ForEach(0..<3, id: \.self) { i in
                Image(systemName: "star.fill").font(.system(size: 11, weight: .bold))
                    .foregroundStyle(i < stars ? mood.star : mood.starOff)
            }
        }
        .padding(.top, 2)
        .accessibilityHidden(true)
    }

    private var tildeOnTop: some View {
        TildeBadge(size: 44, animated: !reduceMotion)
            .overlay(Circle().stroke(.white, lineWidth: 2.5))
            .offset(y: -38 + (bounce ? -6 : 0))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true)) { bounce = true }
            }
    }
}

/// A side-to-side wiggle for a tapped locked stop.
struct Wiggle: GeometryEffect {
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 7 * sin(animatableData * .pi * 4), y: 0))
    }
}

// MARK: - Start sheet

/// A tapped open stop: the lesson's title, its words, and Start.
struct JourneyStartSheet: View {
    let unitLabel: String
    let lesson: PathUnit.Lesson
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    FurFill(shape: Circle())
                    if lesson.items.first?.kind == "letter", let first = lesson.items.first?.word {
                        Text(first).font(FZ.font(22, .heavy)).foregroundStyle(.white)
                    } else {
                        Image(systemName: JourneyStop.symbol(lesson)).font(.system(size: 20, weight: .bold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(unitLabel).font(FZ.T.micro).foregroundStyle(Theme.Color.ink2)
                    Text(lesson.title).font(FZ.T.title).foregroundStyle(Theme.Color.ink).lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            Text("You will learn").font(FZ.T.caption).foregroundStyle(Theme.Color.ink2)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(lesson.items) { i in
                        VStack(spacing: 0) {
                            Text(i.word).font(FZ.font(20, .heavy)).foregroundStyle(Theme.Color.ink)
                            if let r = i.reading, r != i.word { Text(r).font(FZ.T.micro).foregroundStyle(Theme.Color.iceInk) }
                        }
                        .fixedSize()
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .background(Theme.Color.ice, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .accessibilityIdentifier("path.sheet.words")
            Spacer(minLength: 0)
            PillButton(title: "Start", id: "path.start", action: start)
        }
        .padding(.horizontal, FZ.gutter).padding(.top, 24).padding(.bottom, 8)
        .presentationDetents([.height(300)])
        .presentationDragIndicator(.visible)
        .presentationBackground(Theme.Color.cream)
    }
}
