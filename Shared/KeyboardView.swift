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

/// "Teach me this — keep your streak": one small 36 pt circle at the side of the bar, with Frizi juggling the
/// streak flame inside it. The hit area is the full 44 pt bar height; it fires on touch-down. He juggles twice as fast while the lesson
/// is on its way. Reduce Motion: he stands still with the flame on his paw.
struct TeachCircle: View {
    var thinking = false
    let tap: () -> Void

    var body: some View {
        TildeBadge(size: 36, fast: thinking)
            .frame(width: 44, height: Theme.SystemKeyboard.barHeight)
            .contentShape(Rectangle())
            .gesture(LongPressGesture(minimumDuration: 0, maximumDistance: 40).onEnded { _ in tap() })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Teach me this — keep your streak")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { tap() }
            .accessibilityIdentifier("chip.teach")
    }
}
