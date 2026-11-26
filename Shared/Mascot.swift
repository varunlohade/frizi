import SwiftUI

/// Tilde the yeti, cobalt. Four vector moods from design/mascot/final/export.py, animated with transforms only.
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
        .accessibilityLabel("Tilde, \(mood.rawValue)")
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
