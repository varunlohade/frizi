import SwiftUI

/// Frizi the yeti, cobalt. Four vector moods from design/mascot/final/export.py, animated with transforms only.
/// `dance` is the cheer pose hopping and swaying, for the final card.
enum MascotMood: String, CaseIterable, Equatable { case idle, think, cheer, sulk, dance }

struct Mascot: View {
    var mood: MascotMood
    var size: CGFloat = 64

    private struct Pose { var y: CGFloat = 0, tilt: Double = 0, sx: CGFloat = 1, sy: CGFloat = 1 }

    private var poses: [Pose] {
        let s = size
        switch mood {
        case .idle: return [Pose(), Pose(sx: 1.02, sy: 1.02)]
        case .think: return [Pose(tilt: -5), Pose(tilt: 3)]
        case .cheer: return [Pose(sx: 1.08, sy: 0.9), Pose(y: -s * 0.16, sx: 0.96, sy: 1.05), Pose(sx: 1.05, sy: 0.94), Pose()]
        case .sulk: return [Pose(sx: 1.05, sy: 0.92), Pose(sx: 1.06, sy: 0.9)]
        case .dance: return [Pose(tilt: -6), Pose(y: -s * 0.1, sx: 0.96, sy: 1.04), Pose(tilt: 6), Pose(y: -s * 0.1, sx: 0.96, sy: 1.04)]
        }
    }

    private var motion: Animation {
        switch mood {
        case .idle: .easeInOut(duration: 1.2)
        case .think: .easeInOut(duration: 0.9)
        case .cheer: .spring(response: 0.28, dampingFraction: 0.55)
        case .sulk: .easeInOut(duration: 1.6)
        case .dance: .spring(response: 0.3, dampingFraction: 0.6)
        }
    }

    private var asset: String { "tilde." + (mood == .dance ? "cheer" : mood.rawValue) }

    var body: some View {
        let s = size
        ZStack {
            Ellipse().fill(Color(hex: 0x141218).opacity(0.1))
                .frame(width: s * 0.62, height: s * 0.05)
                .position(x: s / 2, y: s * 0.975)
            Image(asset).resizable().interpolation(.high).scaledToFit()
                .frame(width: s, height: s)
                .phaseAnimator(Array(poses.indices)) { content, i in
                    let p = poses[min(i, poses.count - 1)]
                    content
                        .scaleEffect(x: p.sx, y: p.sy, anchor: .bottom)
                        .rotationEffect(.degrees(p.tilt), anchor: .bottom)
                        .offset(y: p.y)
                } animation: { _ in motion }
                .id(mood)
        }
        .frame(width: s, height: s)
        .accessibilityElement()
        .accessibilityLabel("Frizi, \(mood.rawValue)")
        .accessibilityIdentifier("mascot.\(mood.rawValue)")
    }
}

/// The 24 pt head glyph for the chip. It tilts while the lesson is on its way.
struct MascotGlyph: View {
    var thinking = false

    var body: some View {
        Image("tilde.glyph").resizable().interpolation(.high).frame(width: 24, height: 24)
            .phaseAnimator([false, true]) { content, on in
                content.rotationEffect(.degrees(thinking ? (on ? 8 : -8) : 0), anchor: .bottom)
            } animation: { _ in .easeInOut(duration: 0.5) }
            .frame(width: 30, height: 30)
            .background(.white, in: Circle())
    }
}

/// All four states side by side, for the mascot sheet.
struct MascotSheet: View {
    var body: some View {
        HStack(spacing: 20) {
            ForEach([MascotMood.idle, .think, .cheer, .sulk], id: \.self) { m in
                VStack(spacing: 14) {
                    Mascot(mood: m, size: 72)
                    Text(m.rawValue).font(Theme.Font.rounded(15)).foregroundStyle(Theme.Color.ink2)
                }
            }
        }
        .padding(.vertical, 36).padding(.horizontal, 20)
        .background(Theme.Color.cream, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// The streak flame from tildeflame/make.py, in its 66 x 96 design units: the outline, or the cream core.
struct FlameShape: Shape {
    var core = false

    func path(in rect: CGRect) -> Path {
        let k = rect.height / 96
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.midX + x * k, y: rect.minY + (y + 50) * k) }
        var path = Path()
        if core {
            path.move(to: p(0, 4))
            path.addCurve(to: p(10, 30), control1: p(9, 14), control2: p(12, 22))
            path.addCurve(to: p(0, 41), control1: p(8, 38), control2: p(3, 41))
            path.addCurve(to: p(-10, 30), control1: p(-3, 41), control2: p(-8, 38))
            path.addCurve(to: p(0, 4), control1: p(-12, 22), control2: p(-6, 14))
        } else {
            path.move(to: p(0, -50))
            path.addCurve(to: p(30, 12), control1: p(18, -28), control2: p(34, -12))
            path.addCurve(to: p(0, 46), control1: p(27, 34), control2: p(12, 46))
            path.addCurve(to: p(-30, 12), control1: p(-12, 46), control2: p(-27, 34))
            path.addCurve(to: p(-14, -30), control1: p(-33, -6), control2: p(-20, -14))
            path.addCurve(to: p(0, -12), control1: p(-10, -16), control2: p(-4, -12))
            path.addCurve(to: p(0, -50), control1: p(2, -24), control2: p(-4, -38))
        }
        path.closeSubpath()
        return path
    }
}

/// The flame, filled, stroked and cored, `height` tall.
struct Flame: View {
    var height: CGFloat

    var body: some View {
        ZStack {
            FlameShape()
                .fill(LinearGradient(stops: [.init(color: Color(hex: 0xE8530A), location: 0), .init(color: Color(hex: 0xFF8A3D), location: 0.55),
                                             .init(color: Color(hex: 0xFFD27A), location: 1)], startPoint: .bottom, endPoint: .top))
            FlameShape().stroke(Color(hex: 0xB33F00), lineWidth: max(0.8, height * 3 / 96))
            FlameShape(core: true).fill(Color(hex: 0xFFF3C4))
        }
        .frame(width: height * 0.7, height: height)
    }
}

/// The teach button's face: a night-blue circle, `size` across, with Frizi waist-up juggling the flame inside.
/// Frizi is drawn at 1.44x the circle and pushed down, so his paws, head and the flame's arc fill it.
struct TildeBadge: View {
    var size: CGFloat = 36
    var animated = true
    var fast = false

    var body: some View {
        TildeJuggle(size: size * 1.44, animated: animated, fast: fast)
            .offset(y: size / 6)
            .frame(width: size, height: size)
            .background(Circle().fill(LinearGradient(colors: [Color(hex: 0x3A3F8F), Color(hex: 0x1B1F4B)], startPoint: .top, endPoint: .bottom)))
            .clipShape(Circle())
            .background(Circle().fill(Color.black.opacity(0.18)).offset(y: size / 24))
    }
}

/// Full-body Frizi (cheer pose) juggling a flame over his head, in a `size` square: a 2 s loop (1 s while `fast`).
/// The flame arcs paw to paw and wobbles ±22°; Frizi squashes on each catch and sways ±4°. Transforms only.
/// Not `animated` (or Reduce Motion): he stands still with the flame on his right paw.
struct TildeJuggle: View {
    var size: CGFloat = 44
    var animated = true
    var fast = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let moving = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { tl in
            frame(at: moving ? tl.date.timeIntervalSinceReferenceDate : nil)
        }
        .frame(width: size, height: size)
    }

    private func frame(at time: TimeInterval?) -> some View {
        let s = size, art = s * 0.76, fh = s * 0.24
        let top = s - art
        // Paw centres in the cheer art, as fractions of the image.
        let left = (s - art) / 2 + art * 0.18, right = (s - art) / 2 + art * 0.81
        let catchY = top + art * 0.14 - fh * 0.4
        let peak = max(0, catchY - fh / 2)
        let period: TimeInterval = fast ? 1 : 2
        let phase = time.map { $0.truncatingRemainder(dividingBy: period) / period } ?? 0
        let firstHalf = phase < 0.5
        let t = time == nil ? 1 : (firstHalf ? phase : phase - 0.5) * 2
        let (a, b) = firstHalf ? (left, right) : (right, left)
        let fx = a + (b - a) * t
        let fy = catchY - 4 * peak * t * (1 - t)
        let spin = time == nil ? 0 : 22 * sin(2 * .pi * t) * (firstHalf ? 1 : -1)
        let c = time == nil ? 0 : exp(-pow((t < 0.5 ? t : 1 - t) / 0.12, 2))
        let lean = time == nil ? 0 : 4 * sin(2 * .pi * phase)
        return ZStack(alignment: .topLeading) {
            Image("tilde.cheer").resizable().interpolation(.high).scaledToFit()
                .frame(width: art, height: art)
                .scaleEffect(x: 1 + 0.06 * c, y: 1 - 0.07 * c, anchor: .bottom)
                .rotationEffect(.degrees(lean), anchor: .bottom)
                .position(x: s / 2, y: top + art / 2)
            Flame(height: fh)
                .scaleEffect(time == nil ? 1 : 1 + 0.05 * sin(2 * .pi * phase * 3))
                .rotationEffect(.degrees(spin))
                .position(x: fx, y: fy)
        }
        .frame(width: s, height: s)
    }
}
