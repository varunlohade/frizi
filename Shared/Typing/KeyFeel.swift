import UIKit

// From pip-keyboard (MIT, ios/Shared/Typing/KeyFeel.swift): the key press feel only. Pip's FieldKind, Accents,
// AccentPopup and WordRow depend on Pip's own layout and prediction types and are not used in Frizi.

enum HapticStrength { case light, medium }

/// The key taps the phone plays. Tests pass a spy.
@MainActor
protocol KeyHaptics: AnyObject {
    func prepare()
    func tap(_ strength: HapticStrength)
}

/// UIKit's impact generators, kept prepared so the first tap after a pause is not late.
@MainActor
final class SystemHaptics: KeyHaptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)

    func prepare() { light.prepare(); medium.prepare() }

    func tap(_ strength: HapticStrength) {
        guard SharedFlags.keyHaptics else { return }
        let g = strength == .light ? light : medium
        g.impactOccurred()
        g.prepare()
    }
}
