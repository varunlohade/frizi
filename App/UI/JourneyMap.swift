import SwiftUI

/// The look of one region of the map: dawn (letters), evening (trip), night (your words, Frizi's A4 sky).
enum JourneyMood {
    case dawn, evening, night

    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color { Theme.Color.dynamic(light, dark) }

    var top: Color {
        switch self { case .dawn: Self.dyn(0xDDE8FF, 0x1A2444); case .evening: Self.dyn(0xFFF0E6, 0x2E2433); case .night: Self.dyn(0x3A3F8F, 0x262A66) }
    }
    var bottom: Color {
        switch self { case .dawn: Self.dyn(0xF3F6FC, 0x1F2235); case .evening: Self.dyn(0xF0EEFF, 0x262645); case .night: Self.dyn(0x1B1F4B, 0x12142F) }
    }
    var road: Color {
        switch self { case .dawn, .evening: Theme.Color.card; case .night: .white.opacity(0.13) }
    }
    var roadEdge: Color {
        switch self { case .dawn: Self.dyn(0xC9D9FF, 0x14161D); case .evening: Self.dyn(0xEBD7E0, 0x1B1722); case .night: .black.opacity(0.18) }
    }
    var dash: Color {
        switch self { case .dawn: Self.dyn(0xA9BDF5, 0x46527A); case .evening: Self.dyn(0xD9B8CC, 0x5E4E70); case .night: FZ.C.glow.opacity(0.45) }
    }
    var landmark: Color {
        switch self { case .dawn: Theme.Color.chili.opacity(0.22); case .evening: FZ.C.cloudInk.opacity(0.24); case .night: FZ.C.glow.opacity(0.3) }
    }
    var star: Color { self == .night ? FZ.C.glow : Theme.Color.chili }
    var starOff: Color { self == .night ? .white.opacity(0.2) : Theme.Color.slot }
    func caption(_ s: StopState) -> Color {
        let base = self == .night ? Color.white : Theme.Color.ink2
        return base.opacity(s == .locked ? 0.55 : 0.95)
    }
    var landmarks: [String] {
        switch self {
        case .dawn: ["textformat", "character.book.closed", "pencil.and.scribble"]
        case .evening: ["airplane", "building.2", "cup.and.saucer"]
        case .night: ["moon.stars", "sparkles", "star"]
        }
    }
}

/// One unit of the Path, as a region of the map.
struct JourneyRegion: Identifiable {
    let number: Int
    let unit: PathUnit
    let locked: Bool
    let mood: JourneyMood
    var id: Int { number }
    var done: Int { locked ? 0 : min(PathProgress.done(unit.lang, unit.unit), unit.lessons.count) }

    func state(_ i: Int) -> StopState { locked ? .locked : i < done ? .done : i == done ? .current : .locked }

    var note: String {
        if locked { return "Finish Unit \(number - 1) to open" }
        if unit.lessons.isEmpty { return "Save words from the keyboard to build this unit." }
        return "\(done) of \(unit.lessons.count) done"
    }
}

/// "Your path" as a winding road: each unit a region with a signpost, each lesson a round stop. The map scrolls to the
/// stop to do next, where Frizi sits. A tap on an open stop opens the start sheet; a locked stop wiggles.
struct JourneyMap: View {
    let regions: [JourneyRegion]
    let language: Language
    let letters: PathUnit?
    let openLetters: () -> Void
    let start: (PathUnit, Int) -> Void
    @State private var picked: Picked?
    @State private var pending: Picked?
    @State private var wiggles: [String: Int] = [:]
    @State private var scroll = ScrollPosition(edge: .top)
    @State private var headerHeight: CGFloat = 0

    struct Picked: Identifiable {
        let region: JourneyRegion
        let index: Int
        var id: String { "\(region.number).\(index)" }
    }

    /// The one stop to do next: the latest open unit with progress, else the first open unit.
    private var focus: String? {
        let open = regions.filter { !$0.locked && $0.done < $0.unit.lessons.count }
        return (open.last { $0.done > 0 } ?? open.first).map { "\($0.number).\($0.done)" }
    }

    var body: some View {
        VStack(spacing: 0) {
            PlainNav().background(regions.first?.mood.top ?? Theme.Color.cream)
            GeometryReader { geo in
                let layout = JourneyLayout(regions: regions, width: geo.size.width)
                ScrollView {
                    VStack(spacing: 0) {
                        header.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
                        map(layout)
                    }
                }
                .scrollPosition($scroll)
                // The units load after the first frame: scroll once the stop to do next and the header's height are known.
                .onChange(of: "\(focus ?? "-") \(headerHeight)", initial: true) {
                    guard let focus, headerHeight > 0, let at = layout.stops.first(where: { $0.key == focus })?.at else { return }
                    let most = max(0, headerHeight + layout.height - geo.size.height)
                    scroll.scrollTo(y: min(most, max(0, headerHeight + at.y - geo.size.height / 2)))
                }
            }
        }
        .background {
            VStack(spacing: 0) { regions.first?.mood.top ?? .clear; regions.last?.mood.bottom ?? .clear }.ignoresSafeArea()
        }
        .sheet(item: $picked, onDismiss: {
            if let p = pending { pending = nil; start(p.region.unit, p.index) }
        }) { p in
            JourneyStartSheet(unitLabel: "Unit \(p.region.number) · lesson \(p.index + 1)", lesson: p.region.unit.lessons[p.index]) {
                pending = p
                picked = nil
            }
        }
        .modifier(DebugDark())
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Your path").font(FZ.T.display).tracking(-0.6).foregroundStyle(Theme.Color.ink)
            Text("\(language.name) · one small lesson at a time").font(FZ.T.body).foregroundStyle(Theme.Color.ink2)
            if let letters {
                Button(action: openLetters) { LettersEntry(unit: letters) }
                    .buttonStyle(SquashStyle())
                    .accessibilityIdentifier("path.letters")
                    .padding(.top, 16)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, FZ.gutter).padding(.bottom, 8)
        .background(regions.first?.mood.top ?? .clear)
    }

    private func map(_ l: JourneyLayout) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(l.bands, id: \.region.id) { b in
                LinearGradient(colors: [b.region.mood.top, b.region.mood.bottom], startPoint: .top, endPoint: .bottom)
                    .frame(width: l.width, height: b.bottom - b.top)
                    .offset(y: b.top)
            }
            ForEach(l.bands, id: \.region.id) { b in
                let road = RoadShape(points: b.road)
                road.stroke(b.region.mood.roadEdge, style: StrokeStyle(lineWidth: 46, lineCap: .round, lineJoin: .round))
                road.stroke(b.region.mood.road, style: StrokeStyle(lineWidth: 38, lineCap: .round, lineJoin: .round))
                road.stroke(b.region.mood.dash, style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [10, 12]))
            }
            ForEach(Array(l.landmarks.enumerated()), id: \.offset) { _, m in
                Image(systemName: m.symbol).font(.system(size: 40, weight: .semibold)).foregroundStyle(m.mood.landmark)
                    .position(m.at).accessibilityHidden(true)
            }
            ForEach(l.bands, id: \.region.id) { b in
                Signpost(region: b.region).position(b.banner)
            }
            ForEach(l.stops, id: \.key) { s in stop(s) }
        }
        .frame(width: l.width, height: l.height, alignment: .topLeading)
    }

    private func stop(_ s: JourneyLayout.Stop) -> some View {
        let r = s.region, state = r.state(s.index), key = "\(r.number).\(s.index)"
        let stars = state == .done ? PathProgress.stars(r.unit.lang, r.unit.unit, lesson: s.index) : 0
        let lesson = r.unit.lessons[s.index]
        return Button { picked = Picked(region: r, index: s.index) } label: {
            JourneyStop(lesson: lesson, state: state, stars: stars, mood: r.mood, tilde: key == focus, wiggles: wiggles[key] ?? 0)
                .frame(width: 130, height: 112, alignment: .top)
                .contentShape(Rectangle())
        }
        .buttonStyle(SquashStyle())
        .disabled(state == .locked)
        .accessibilityLabel("Lesson \(s.index + 1), \(lesson.title), \(state == .done ? "done, \(plural(stars, "star"))" : state == .current ? "next" : "locked")")
        .accessibilityIdentifier("path.lesson.\(r.number).\(s.index + 1)")
        // A locked stop is a disabled button; the tap falls through to here and wiggles it.
        .contentShape(Rectangle())
        .onTapGesture {
            guard state == .locked else { return }
            withAnimation(.linear(duration: 0.45)) { wiggles[key, default: 0] += 1 }
        }
        .id("stop.\(key)")
        .position(x: s.at.x, y: s.at.y - (state == .current ? 38 : 32) + 56)
    }
}

/// Where everything sits on the map, for a screen `width`.
struct JourneyLayout {
    struct Band { let region: JourneyRegion; let top: CGFloat; let bottom: CGFloat; let banner: CGPoint; let road: [CGPoint] }
    struct Stop { let region: JourneyRegion; let index: Int; let at: CGPoint; var key: String { "\(region.number).\(index)" } }
    struct Landmark { let symbol: String; let at: CGPoint; let mood: JourneyMood }

    let width: CGFloat
    private(set) var bands: [Band] = []
    private(set) var stops: [Stop] = []
    private(set) var landmarks: [Landmark] = []
    private(set) var height: CGFloat = 0

    static let firstStop: CGFloat = 176, gap: CGFloat = 124, tail: CGFloat = 96
    /// The road's side-to-side swing per stop: left, middle, right, middle.
    static let weave: [CGFloat] = [-1, 0, 1, 0]

    init(regions: [JourneyRegion], width: CGFloat) {
        self.width = width
        let mid = width / 2, swing = width * 0.22
        var y: CGFloat = 0
        for (n, r) in regions.enumerated() {
            let top = y, banner = CGPoint(x: mid, y: top + 60)
            var road = [banner]
            var marks = 0
            for i in r.unit.lessons.indices {
                let w = Self.weave[i % 4]
                let at = CGPoint(x: mid + w * swing, y: top + Self.firstStop + CGFloat(i) * Self.gap)
                stops.append(Stop(region: r, index: i, at: at))
                road.append(at)
                // A landmark on the open side of a stop that leans left or right.
                if w != 0 && marks < 3 {
                    landmarks.append(Landmark(symbol: r.mood.landmarks[marks], at: CGPoint(x: mid - w * width * 0.33, y: at.y + 14), mood: r.mood))
                    marks += 1
                }
            }
            if r.unit.lessons.isEmpty {
                for (k, x) in [0.18, 0.82].enumerated() {
                    landmarks.append(Landmark(symbol: r.mood.landmarks[k], at: CGPoint(x: width * x, y: top + 150), mood: r.mood))
                }
            }
            let bottom = (road.last?.y ?? top) + (r.unit.lessons.isEmpty ? 140 : Self.tail)
            if n + 1 < regions.count { road.append(CGPoint(x: mid, y: bottom + 60)) }
            bands.append(Band(region: r, top: top, bottom: bottom, banner: banner, road: road))
            y = bottom
        }
        height = y + 24
        if let last = bands.indices.last {
            let b = bands[last]
            bands[last] = Band(region: b.region, top: b.top, bottom: height, banner: b.banner, road: b.road)
        }
    }
}

/// A smooth road through `points`: each leg leaves straight down and arrives straight down.
struct RoadShape: Shape {
    let points: [CGPoint]
    func path(in rect: CGRect) -> Path {
        var p = Path()
        guard let first = points.first else { return p }
        p.move(to: first)
        for (a, b) in zip(points, points.dropFirst()) {
            let dy = (b.y - a.y) / 2
            p.addCurve(to: b, control1: CGPoint(x: a.x, y: a.y + dy), control2: CGPoint(x: b.x, y: b.y - dy))
        }
        return p
    }
}

/// The region's signpost: "Unit 2 · Trip", "2 of 6 done".
private struct Signpost: View {
    let region: JourneyRegion
    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(region.mood == .night ? Color(hex: 0x1B1F4B) : Theme.Color.ice)
                Image(systemName: region.locked ? "lock.fill" : "signpost.right.fill").font(.system(size: 18, weight: .bold))
                    .foregroundStyle(region.mood == .night ? FZ.C.glow : Theme.Color.chili)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Unit \(region.number) · \(region.unit.unit)").font(FZ.T.bodyHeavy).foregroundStyle(Theme.Color.ink).lineLimit(1)
                Text(region.note).font(FZ.T.caption).foregroundStyle(Theme.Color.ink2).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: 300)
        .background {
            RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.Color.card)
                .shadow(color: .black.opacity(0.12), radius: 0, y: 3)
        }
        .padding(.horizontal, FZ.gutter)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("path.unit.\(region.number)")
    }
}

/// Debug builds: `-fzDark` shows the map in dark mode (the app itself is light-only).
private struct DebugDark: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-fzDark") { content.environment(\.colorScheme, .dark) } else { content }
        #else
        content
        #endif
    }
}
