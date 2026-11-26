import SwiftUI

/// Pico: a chubby chili pepper, Hybrid Lingo's own mascot. Built from SwiftUI shapes, so it animates smoothly and costs
/// no image memory in the keyboard. `dance` is the cheer state's wiggle for the final card.
enum MascotMood: String, CaseIterable, Equatable { case idle, think, cheer, sulk, dance }

struct Mascot: View {
    var mood: MascotMood
    var size: CGFloat = 64
    @State private var blink = false

    private struct Pose { var y: CGFloat = 0, tilt: Double = 0, sx: CGFloat = 1, sy: CGFloat = 1 }

    private var poses: [Pose] {
        let s = size
        switch mood {
        case .idle: return [Pose(), Pose(sx: 0.99, sy: 1.035)]
        case .think: return [Pose(tilt: -9), Pose(y: -s * 0.03, tilt: -12, sy: 1.02)]
        case .cheer: return [Pose(sx: 1.14, sy: 0.84), Pose(y: -s * 0.24, sx: 0.92, sy: 1.1), Pose(y: -s * 0.24, sx: 0.96, sy: 1.05), Pose(sx: 1.1, sy: 0.88), Pose()]
        case .sulk: return [Pose(y: s * 0.05, tilt: 4, sx: 1.05, sy: 0.9), Pose(y: s * 0.055, tilt: 2, sx: 1.06, sy: 0.88)]
        case .dance: return [Pose(tilt: -13), Pose(y: -s * 0.12, sx: 0.94, sy: 1.07), Pose(tilt: 13), Pose(y: -s * 0.12, sx: 0.94, sy: 1.07)]
        }
    }

    private func motion(_ p: Pose) -> Animation {
        switch mood {
        case .idle: .easeInOut(duration: 1.4)
        case .think: .easeInOut(duration: 0.8)
        case .cheer: .spring(response: 0.22, dampingFraction: 0.6)
        case .sulk: .easeInOut(duration: 1.8)
        case .dance: .spring(response: 0.26, dampingFraction: 0.55)
        }
    }

    var body: some View {
        let s = size
        ZStack {
            Ellipse().fill(Color.black.opacity(0.13))
                .frame(width: s * 0.56, height: s * 0.07)
                .offset(y: s * 0.53)
            character
                .phaseAnimator(Array(poses.indices)) { content, i in
                    let p = poses[min(i, poses.count - 1)]
                    content
                        .scaleEffect(x: p.sx, y: p.sy, anchor: .bottom)
                        .rotationEffect(.degrees(p.tilt), anchor: .bottom)
                        .offset(y: p.y)
                } animation: { i in motion(poses[min(i, poses.count - 1)]) }
                .id(mood)
                .keyframeAnimator(initialValue: CGSize(width: 1, height: 1), trigger: mood) { content, v in
                    content.scaleEffect(x: v.width, y: v.height, anchor: .bottom)
                } keyframes: { _ in
                    KeyframeTrack(\.width) {
                        SpringKeyframe(1.18, duration: 0.09)
                        SpringKeyframe(0.9, duration: 0.12)
                        SpringKeyframe(1, duration: 0.25)
                    }
                    KeyframeTrack(\.height) {
                        SpringKeyframe(0.8, duration: 0.09)
                        SpringKeyframe(1.1, duration: 0.12)
                        SpringKeyframe(1, duration: 0.25)
                    }
                }
        }
        .frame(width: s, height: s)
        .accessibilityElement()
        .accessibilityLabel("Pico, \(mood.rawValue)")
        .accessibilityIdentifier("mascot.\(mood.rawValue)")
        .task(id: mood) {
            guard mood == .idle || mood == .think else { blink = false; return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(Int.random(in: 2200...3800)))
                withAnimation(.easeIn(duration: 0.07)) { blink = true }
                try? await Task.sleep(for: .milliseconds(110))
                withAnimation(.easeOut(duration: 0.09)) { blink = false }
            }
        }
    }

    private var character: some View {
        let s = size
        let happy = mood == .cheer || mood == .dance
        return ZStack(alignment: .topLeading) {
            // Arms sit behind the body.
            arm(left: true).position(x: s * 0.14, y: s * 0.62)
            arm(left: false).position(x: s * 0.86, y: s * 0.62)
            // Stalk and cap: warm brown, never green.
            Stalk().stroke(Theme.Color.dynamic(0x7A3F17, 0xB06A35), style: StrokeStyle(lineWidth: s * 0.07, lineCap: .round))
                .frame(width: s, height: s)
            ChiliBody()
                .fill(LinearGradient(colors: [Theme.Color.tangerine, Theme.Color.chili, Theme.Color.chiliDeep],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: s, height: s)
            Ellipse().fill(Theme.Color.dynamic(0x8E4A1B, 0xB06A35))
                .frame(width: s * 0.3, height: s * 0.1)
                .position(x: s * 0.5, y: s * 0.085)
            // Shine.
            Ellipse().fill(.white.opacity(0.38))
                .frame(width: s * 0.16, height: s * 0.1)
                .rotationEffect(.degrees(-35))
                .position(x: s * 0.24, y: s * 0.25)
            // Cheeks.
            ForEach([0.22, 0.78], id: \.self) { x in
                Ellipse().fill(Color(hex: 0xFF9FB2).opacity(happy ? 0.85 : 0.6))
                    .frame(width: s * 0.13, height: s * 0.07)
                    .position(x: s * x, y: s * 0.6)
            }
            eye.position(x: s * 0.355, y: s * 0.43)
            eye.position(x: s * 0.645, y: s * 0.43)
            brows
            mouth
            if mood == .sulk {
                Image(systemName: "drop.fill").font(.system(size: s * 0.1)).foregroundStyle(Color(hex: 0x7CC4FF))
                    .position(x: s * 0.27, y: s * 0.56)
            }
            if mood == .think { ThoughtDots(size: s).position(x: s * 0.98, y: s * 0.02) }
        }
        .frame(width: s, height: s)
        .animation(Theme.Motion.squash, value: mood)
    }

    private func arm(left: Bool) -> some View {
        let s = size
        let angle: Double = switch mood {
        case .idle: 28
        case .think: left ? 30 : 150
        case .cheer, .dance: 155
        case .sulk: 8
        }
        return Capsule().fill(Theme.Color.chiliDeep)
            .frame(width: s * 0.1, height: s * 0.26)
            .offset(y: s * 0.09)
            .rotationEffect(.degrees(left ? angle : -angle), anchor: .top)
    }

    @ViewBuilder private var eye: some View {
        let s = size, w = s * 0.2, h = s * 0.25
        let ink = Color(hex: 0x2A1420)
        if mood == .cheer || mood == .dance {
            HappyEye().stroke(ink, style: StrokeStyle(lineWidth: s * 0.045, lineCap: .round))
                .frame(width: w * 0.9, height: h * 0.5)
        } else {
            let look: CGSize = switch mood {
            case .think: CGSize(width: w * 0.14, height: -h * 0.18)
            case .sulk: CGSize(width: 0, height: h * 0.2)
            default: .zero
            }
            ZStack {
                Ellipse().fill(.white)
                Circle().fill(ink).frame(width: w * 0.64).offset(look)
                Circle().fill(.white).frame(width: w * 0.24).offset(x: look.width - w * 0.12, y: look.height - h * 0.13)
                Circle().fill(.white.opacity(0.8)).frame(width: w * 0.1).offset(x: look.width + w * 0.1, y: look.height + h * 0.08)
            }
            .frame(width: w, height: h)
            .clipShape(Ellipse())
            .scaleEffect(y: blink ? 0.08 : 1)
        }
    }

    @ViewBuilder private var brows: some View {
        let s = size
        let ink = Color(hex: 0x2A1420)
        if mood == .sulk || mood == .think {
            ForEach([true, false], id: \.self) { left in
                let tilt: Double = mood == .sulk ? (left ? -20 : 20) : (left ? 0 : -14)
                let lift: CGFloat = mood == .think && !left ? -s * 0.03 : 0
                Capsule().fill(ink)
                    .frame(width: s * 0.14, height: s * 0.035)
                    .rotationEffect(.degrees(tilt))
                    .position(x: s * (left ? 0.35 : 0.65), y: s * 0.27 + lift)
            }
        }
    }

    @ViewBuilder private var mouth: some View {
        let s = size
        let ink = Color(hex: 0x2A1420)
        switch mood {
        case .idle:
            Smile(dip: 0.07).stroke(ink, style: StrokeStyle(lineWidth: s * 0.04, lineCap: .round))
                .frame(width: s * 0.16, height: s * 0.08).position(x: s * 0.5, y: s * 0.62)
        case .think:
            Ellipse().fill(ink).frame(width: s * 0.06, height: s * 0.07).position(x: s * 0.56, y: s * 0.64)
        case .cheer, .dance:
            OpenMouth().fill(ink)
                .overlay(alignment: .bottom) {
                    Ellipse().fill(Color(hex: 0xFF7F96)).frame(width: s * 0.12, height: s * 0.07).offset(y: s * 0.005)
                }
                .clipShape(OpenMouth())
                .frame(width: s * 0.24, height: s * 0.15).position(x: s * 0.5, y: s * 0.64)
        case .sulk:
            Smile(dip: -0.07).stroke(ink, style: StrokeStyle(lineWidth: s * 0.04, lineCap: .round))
                .frame(width: s * 0.14, height: s * 0.07).position(x: s * 0.5, y: s * 0.7)
        }
    }
}

/// A round chili: a full dome on top, a chubby middle, a little curled tip at the bottom left.
struct ChiliBody: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var path = Path()
        path.move(to: p(0.5, 0.08))
        path.addCurve(to: p(0.9, 0.45), control1: p(0.8, 0.07), control2: p(0.91, 0.24))
        path.addCurve(to: p(0.5, 0.88), control1: p(0.89, 0.7), control2: p(0.72, 0.86))
        path.addCurve(to: p(0.14, 1.0), control1: p(0.34, 0.9), control2: p(0.24, 0.99))
        path.addQuadCurve(to: p(0.1, 0.9), control: p(0.03, 1.0))
        path.addQuadCurve(to: p(0.19, 0.82), control: p(0.15, 0.87))
        path.addCurve(to: p(0.1, 0.45), control1: p(0.12, 0.72), control2: p(0.09, 0.6))
        path.addCurve(to: p(0.5, 0.08), control1: p(0.1, 0.24), control2: p(0.2, 0.07))
        path.closeSubpath()
        return path
    }
}

struct Stalk: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.width * 0.5, y: r.height * 0.07))
        p.addQuadCurve(to: CGPoint(x: r.width * 0.68, y: -r.height * 0.07), control: CGPoint(x: r.width * 0.48, y: -r.height * 0.06))
        return p
    }
}

struct HappyEye: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height * 0.6))
        return p
    }
}

/// A smile when `dip` is positive, a frown when negative.
struct Smile: Shape {
    var dip: CGFloat
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y = dip > 0 ? r.minY : r.maxY
        p.move(to: CGPoint(x: r.minX, y: y))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: y), control: CGPoint(x: r.midX, y: y + dip * r.width * 8))
        return p
    }
}

struct OpenMouth: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addCurve(to: CGPoint(x: r.minX, y: r.minY), control1: CGPoint(x: r.maxX, y: r.maxY * 1.3), control2: CGPoint(x: r.minX, y: r.maxY * 1.3))
        return p
    }
}

struct ThoughtDots: View {
    let size: CGFloat
    var body: some View {
        let s = size
        PhaseAnimator([0, 1, 2, 3]) { lit in
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(Theme.Color.ink.opacity(i < lit ? 0.75 : 0.18))
                        .frame(width: s * (0.07 + CGFloat(i) * 0.03))
                        .offset(x: CGFloat(i) * s * 0.09, y: -CGFloat(i) * s * 0.1)
                }
            }
        } animation: { _ in .easeInOut(duration: 0.3) }
    }
}

/// All four states side by side, plus the dance, for the mascot sheet.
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
