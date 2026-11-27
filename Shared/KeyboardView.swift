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

    @ViewBuilder private var chipBar: some View {
        // One bar: suggestions while typing; after a pause the chip shares it, and once the sentence ends in
        // . ! or ? the chip takes it. The next keystroke hides the chip again, so suggestions come back.
        HStack {
            if model.chipVisible, !model.sentenceEnded, !model.suggestions.isEmpty {
                // Until the sentence ends in . ! or ?, the chip never hides the suggestions: they share the bar.
                SuggestionBar(items: model.suggestions, dark: model.isDark, tap: model.tapSuggestion, slotCount: 2)
                chip.transition(.opacity)
            } else if model.chipVisible {
                chip.transition(.opacity)
            } else if !model.suggestions.isEmpty {
                SuggestionBar(items: model.suggestions, dark: model.isDark, tap: model.tapSuggestion).transition(.opacity)
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(Theme.Motion.squash, value: model.chipVisible)
    }

    private var chip: some View {
        let blockedTitle: String? = switch model.lesson {
        case .unavailable: "Turn on Apple Intelligence"
        case .needsFullAccess: "Turn on Full Access for lessons"
        case .needsConsent: "Allow cloud lessons in Frizi"
        default: nil
        }
        let failed = { if case .failed = model.lesson { return true } else { return false } }()
        let thinking = { if case .generating = model.lesson { return true } else { return false } }()
        // Blocked and failed states are calm ice chips; only "Teach me this" is the cobalt call to action.
        let quiet = blockedTitle != nil || failed
        let title = blockedTitle ?? (failed ? "Couldn't make a lesson. Tap to retry" : "Teach me this")
        let cobalt = Color(hex: 0x2B57EE), ice = Color(hex: 0xE8F0FF), iceInk = Color(hex: 0x1F45C9)
        return HStack(spacing: 8) {
            if failed {
                Image("tilde.think").resizable().interpolation(.high).scaledToFit().frame(width: 26, height: 26)
                    .frame(width: 30, height: 30).background(.white, in: Circle())
            } else {
                MascotGlyph(thinking: thinking)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(Theme.Font.rounded(failed ? 14 : 16))
                    .foregroundStyle(quiet ? iceInk : .white)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if failed {
                    Text(model.failReason)
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(.gray)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .accessibilityIdentifier("chip.reason")
                }
            }
        }
        // The whole chip left of the ✕ is the target, 44 pt tall (the full bar). It fires on touch-down, not on lift.
        .padding(.leading, 4).padding(.trailing, 8).frame(height: Theme.SystemKeyboard.barHeight)
        .contentShape(Rectangle())
        .gesture(LongPressGesture(minimumDuration: 0, maximumDistance: 40).onEnded { _ in model.tapChip() })
        .accessibilityElement(children: .ignore)
        .accessibilityAction { model.tapChip() }
        .accessibilityLabel(failed ? "\(title). \(model.failReason)" : title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(model.lesson == .needsFullAccess ? "chip.fullaccess" : model.lesson == .needsConsent ? "chip.consent"
                                 : blockedTitle != nil ? "chip.unavailable" : failed ? "chip.failed" : "chip.teach")
        .modifier(ChipDismiss(quiet: quiet, dismiss: model.dismissChip))
        .background {
            if quiet {
                Capsule().fill(ice).padding(.vertical, 1)
            } else {
                Capsule().fill(LinearGradient(colors: [Color(hex: 0x3563F5), cobalt, Color(hex: 0x2850E3)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().fill(EllipticalGradient(colors: [Color(hex: 0x63E1FF), Color(hex: 0x63E1FF).opacity(0)], center: UnitPoint(x: 0.5, y: -0.2), startRadiusFraction: 0, endRadiusFraction: 0.62)))
                    .shadow(color: Color(hex: 0x1C2F9C).opacity(0.45), radius: 0, y: 3)
                    .padding(.top, 1).padding(.bottom, 3)
            }
        }
    }
}

/// "Not now": a small ✕ inside the chip. It hides the chip and never offers that sentence again.
private struct ChipDismiss: ViewModifier {
    let quiet: Bool
    let dismiss: () -> Void
    func body(content: Content) -> some View {
        HStack(spacing: 0) {
            content
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(quiet ? Color(hex: 0x1F45C9) : .white.opacity(0.9))
                    .frame(width: 36, height: Theme.SystemKeyboard.barHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Not now")
            .accessibilityIdentifier("chip.dismiss")
        }
    }
}
