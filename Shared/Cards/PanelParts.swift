import SwiftUI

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

/// While the lesson is still on its way: Frizi thinks, and three lines shimmer.
struct ThinkingView: View {
    let failed: Bool

    var body: some View {
        VStack(spacing: 18) {
            Mascot(mood: .think, size: 64)
            Text(failed ? "Couldn't make this lesson. Close and tap the chip to retry." : "Frizi is making your lesson…")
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
