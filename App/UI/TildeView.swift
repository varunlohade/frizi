import SwiftUI

/// Tilde in the app, from the design SVGs (App/Assets.xcassets, `art.tilde-<mood>-<cut>`).
/// Idle (micro-animation 6): breathes from the feet, curl sway approximated as a small body sway.
/// `puff` (micro-animation 2 and 5b): bump the value to make the fur puff.
/// `droop` (micro-animation 3): dips and tilts.
struct TildeView: View {
    enum Mood: String { case idle, think, cheer, sulk }
    enum Cut: String { case full = "", ns = "-ns", up = "-up", head = "-head" }

    var mood: Mood = .idle
    var cut: Cut = .ns
    var size: CGFloat = 76
    var breathe = true
    var puff = 0
    var droop = false

    @State private var visible = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image("art.tilde-\(mood.rawValue)\(cut.rawValue)").resizable().interpolation(.high).scaledToFit()
            .frame(width: size, height: size)
            .phaseAnimator([false, true], trigger: puff) { content, on in
                content.scaleEffect(x: on ? 1.08 : 1, y: on ? 0.93 : 1, anchor: .bottom)
            } animation: { _ in .spring(response: 0.3, dampingFraction: 0.5) }
            .rotationEffect(.degrees(droop ? -8 : 0), anchor: .bottom)
            .offset(y: droop ? 10 * size / 270 : 0)
            .animation(.easeOut(duration: 0.35), value: droop)
            .modifier(Breath(on: breathe && visible && !reduceMotion))
            .onAppear { visible = true }
            .onDisappear { visible = false }
            .accessibilityHidden(true)
    }
}

private struct Breath: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        if on {
            content.phaseAnimator([0, 1, 2, 3]) { c, p in
                c.scaleEffect(x: p == 1 || p == 2 ? 1.012 : 1, y: p == 1 || p == 2 ? 1.035 : 1, anchor: .bottom)
                    .rotationEffect(.degrees(p == 1 ? 1.2 : p == 3 ? -1.2 : 0), anchor: .bottom)
            } animation: { _ in .easeInOut(duration: 0.625) }
        } else {
            content
        }
    }
}

/// Mascot, then a short reaction bubble, then the question title.
struct AskHeader: View {
    var mood: TildeView.Mood = .idle
    let reaction: String
    let title: String
    /// The title with a hand-placed line break, used when both lines fit (the design's break, not iOS's balanced one).
    var broken: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom, spacing: 2) {
                TildeView(mood: mood, size: 76).padding(.leading, -8)
                TildeBubble(text: reaction, font: FZ.T.caption).padding(.bottom, 18)
            }
            .padding(.top, 10)
            ViewThatFits(in: .horizontal) {
                if let broken { Text(broken).fzTitle().fixedSize() }
                Text(title).fzTitle().fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 6).padding(.bottom, 20)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
