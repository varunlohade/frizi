import SwiftUI

/// The whole keyboard: the chip bar over the keys, or the lesson panel in their place.
struct KeyboardView: View {
    @ObservedObject var model: KeyboardModel
    typealias M = Theme.SystemKeyboard
    /// The last lesson shown. The panel and the keys both stay in the view tree and switch by opacity and hit
    /// testing: removing the panel from inside its own close button did not redraw in the keyboard until the next touch.
    @State private var shown: LessonFlow?

    var body: some View {
        let open = model.flow != nil
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                SystemKeysView(model: model)
                chipBar.frame(height: M.barHeight)
            }
            .opacity(open ? 0 : 1)
            .offset(y: open ? 300 : 0)
            .allowsHitTesting(!open)
            .accessibilityHidden(open)
            if let flow = model.flow ?? shown {
                LessonPanel(flow: flow, close: model.closeLesson)
                    .opacity(open ? 1 : 0)
                    .offset(y: open ? 0 : 300)
                    .allowsHitTesting(open)
                    .accessibilityHidden(!open)
            }
        }
        .animation(Theme.Motion.panel, value: open)
        .onChange(of: model.flow.map(ObjectIdentifier.init)) { _, _ in
            if let f = model.flow { shown = f; return }
            // Once hidden, the panel leaves the tree, so its animations stop. Not from inside its close button.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { if model.flow == nil { shown = nil } }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        // No bed of our own: iOS 26 draws the rounded keyboard container behind us, as for Apple's keyboard.
        .environment(\.colorScheme, model.isDark ? .dark : .light)
    }

    /// "Teach me this" is a small circle at the right end of the bar; blocked and failed states stay calm ice chips.
    private var teachState: Bool {
        switch model.lesson {
        case .tapToTeach, .generating, .ready: true
        default: false
        }
    }

    @ViewBuilder private var chipBar: some View {
        // Suggestions always keep the left of the bar. After a finished sentence the chip joins at the right end.
        // Typing on hides it (the sentence changed); it is gone when the field is cleared or sent.
        HStack(spacing: 4) {
            if model.chipVisible {
                if !model.suggestions.isEmpty {
                    SuggestionBar(items: model.suggestions, dark: model.isDark, tap: model.tapSuggestion, slotCount: teachState ? 2 : 1)
                } else {
                    Spacer(minLength: 0)
                }
                if teachState {
                    TeachCircle(thinking: { if case .generating = model.lesson { return true } else { return false } }(), tap: model.tapChip)
                        .padding(.trailing, 6)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                } else {
                    quietChip.transition(.opacity)
                }
            } else if !model.suggestions.isEmpty {
                SuggestionBar(items: model.suggestions, dark: model.isDark, tap: model.tapSuggestion).transition(.opacity)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Theme.Motion.squash, value: model.chipVisible)
    }

    /// Full Access, consent, no Apple Intelligence, or a failed lesson: a calm ice chip with the reason.
    private var quietChip: some View {
        let blockedTitle: String? = switch model.lesson {
        case .unavailable: "Turn on Apple Intelligence"
        case .needsFullAccess: "Turn on Full Access for lessons"
        case .needsConsent: "Allow cloud lessons in Frizi"
        default: nil
        }
        let title = blockedTitle ?? "Couldn't make a lesson. Tap to retry"
        let failed = blockedTitle == nil
        let iceInk = Color(hex: 0x1F45C9)
        return HStack(spacing: 8) {
            if failed {
                Image("tilde.think").resizable().interpolation(.high).scaledToFit().frame(width: 26, height: 26)
                    .frame(width: 30, height: 30).background(.white, in: Circle())
            } else {
                MascotGlyph()
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(Theme.Font.rounded(failed ? 14 : 15)).foregroundStyle(iceInk)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if failed {
                    Text(model.failReason)
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.gray)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityIdentifier("chip.reason")
                }
            }
        }
        // 44 pt tall (the full bar); it fires on touch-down, not on lift.
        .padding(.leading, 4).padding(.trailing, 12).frame(height: Theme.SystemKeyboard.barHeight)
        .background { Capsule().fill(Color(hex: 0xE8F0FF)).padding(.vertical, 3) }
        .contentShape(Rectangle())
        .gesture(LongPressGesture(minimumDuration: 0, maximumDistance: 40).onEnded { _ in model.tapChip() })
        .accessibilityElement(children: .ignore)
        .accessibilityAction { model.tapChip() }
        .accessibilityLabel(failed ? "\(title). \(model.failReason)" : title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(model.lesson == .needsFullAccess ? "chip.fullaccess" : model.lesson == .needsConsent ? "chip.consent"
                                 : blockedTitle != nil ? "chip.unavailable" : "chip.failed")
    }
}

/// "Teach me this — keep your streak": a 36 pt tangerine circle (the streak colour, unlike any key) with a flame,
/// and a breathing ring so it gets noticed. The hit area is the full 44 pt bar height; it fires on touch-down.
/// Reduce Motion: no ring.
struct TeachCircle: View {
    var thinking = false
    let tap: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathe = false

    var body: some View {
        let tang = Color(hex: 0xFF6414)
        ZStack {
            if !reduceMotion {
                Circle().stroke(tang, lineWidth: 2.5)
                    .frame(width: 36, height: 36)
                    .scaleEffect(breathe ? 1.32 : 1)
                    .opacity(breathe ? 0 : 0.7)
            }
            Circle()
                .fill(LinearGradient(colors: [Color(hex: 0xFF8A3D), tang, Color(hex: 0xE8530A)], startPoint: .top, endPoint: .bottom))
                .overlay(Circle().fill(EllipticalGradient(colors: [Color(hex: 0xFFD27A).opacity(0.85), .clear], center: UnitPoint(x: 0.5, y: -0.1),
                                                          startRadiusFraction: 0, endRadiusFraction: 0.6)))
                .shadow(color: Color(hex: 0xB33F00).opacity(0.5), radius: 0, y: 2)
                .frame(width: 36, height: 36)
                .overlay {
                    Image(systemName: "flame.fill").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                        .scaleEffect(!reduceMotion && breathe ? 1.08 : 1)
                        .rotationEffect(.degrees(thinking && !reduceMotion && breathe ? 8 : 0))
                }
        }
        .frame(width: 44, height: Theme.SystemKeyboard.barHeight)
        .contentShape(Rectangle())
        .gesture(LongPressGesture(minimumDuration: 0, maximumDistance: 40).onEnded { _ in tap() })
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { breathe = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Teach me this — keep your streak")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap() }
        .accessibilityIdentifier("chip.teach")
    }
}
