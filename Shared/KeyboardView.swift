import SwiftUI

/// The whole keyboard: the chip bar over the keys, or the lesson panel in their place.
struct KeyboardView: View {
    @ObservedObject var model: KeyboardModel
    typealias M = Theme.SystemKeyboard

    var body: some View {
        let p = model.isDark ? M.dark : M.light
        ZStack(alignment: .top) {
            if let flow = model.flow {
                LessonPanel(flow: flow, close: model.closeLesson)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                ZStack(alignment: .top) {
                    SystemKeysView(model: model)
                    chipBar.frame(height: M.barHeight)
                }
                .transition(.offset(y: 300).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(p.bed)
        .environment(\.colorScheme, model.isDark ? .dark : .light)
    }

    @ViewBuilder private var chipBar: some View {
        HStack {
            if model.chipVisible { chip.transition(.opacity) }
        }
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
        let unavailable = blockedTitle != nil
        let failed = { if case .failed = model.lesson { return true } else { return false } }()
        let thinking = { if case .generating = model.lesson { return true } else { return false } }()
        let title = blockedTitle ?? (failed ? "Tap to try that lesson again" : "Teach me this in Spanish")
        return HStack(spacing: 8) {
            MascotGlyph(thinking: thinking)
            Text(title)
                .font(Theme.Font.rounded(16))
                .foregroundStyle(unavailable ? Theme.Color.ink2 : .white)
        }
        .padding(.leading, 4).padding(.trailing, 16).frame(height: 42)
        .background {
            Capsule().fill(unavailable ? AnyShapeStyle(Theme.Color.card)
                           : AnyShapeStyle(LinearGradient(colors: [Theme.Color.tangerine, Theme.Color.chili], startPoint: .leading, endPoint: .trailing)))
                .shadow(color: Theme.Color.chiliDeep.opacity(unavailable ? 0 : 0.35), radius: 0, y: 3)
        }
        .contentShape(Capsule())
        .onTapGesture(perform: model.tapChip)
        .accessibilityElement(children: .ignore)
        .accessibilityAction { model.tapChip() }
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(model.lesson == .needsFullAccess ? "chip.fullaccess" : model.lesson == .needsConsent ? "chip.consent" : unavailable ? "chip.unavailable" : "chip.teach")
    }
}
